#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "fileutils"
require "json"
require "open3"
require "shellwords"
require "tmpdir"
require_relative "source_adapters"

def assert(condition, message)
  abort message unless condition
end

def extract_procedure(source, signature)
  start = source.index(signature)
  abort "staged source omitted #{signature.inspect}" unless start

  open_brace = source.index("{", start)
  abort "staged source omitted procedure body for #{signature.inspect}" unless
    open_brace

  depth = 0
  source.each_char.with_index do |character, offset|
    next if offset < open_brace

    depth += 1 if character == "{"
    if character == "}"
      depth -= 1 if depth > 0
      return source.byteslice(start..offset) if depth.zero?
    end
  end

  abort "unterminated procedure body for #{signature.inspect}"
end

abort "usage: test_context_stream_rollback.rb --source-root ORIGINAL_SOURCE_ROOT" unless
  ARGV.length == 2 && ARGV[0] == "--source-root"
source_root = File.realpath(ARGV[1])
adapter_path = File.expand_path("../adapters/source-patches.json", __dir__)
specifications = JSON.parse(File.binread(adapter_path))

def stage_pinned_source(source_root, relative_path, specifications, expected_sha256,
                        expected_adapter)
  original_path = File.join(source_root, relative_path)
  original = File.binread(original_path)
  original_sha256 = Digest::SHA256.hexdigest(original)
  assert(original_sha256 == expected_sha256,
         "original #{relative_path} hash changed: #{original_sha256}")
  adapted, receipt = NextstepWindowServerSourceAdapters.apply(
    relative_path, original, specifications)
  assert(receipt && receipt.fetch("id") == expected_adapter,
         "#{relative_path} was not staged by #{expected_adapter}")
  assert(Digest::SHA256.file(original_path).hexdigest == original_sha256,
         "original #{relative_path} changed during staging")
  adapted
end

product = stage_pinned_source(
  source_root, "product/pscontext.c", specifications,
  "6fee8b06b9246c713abe87fe21775eda3d20e3a61ee549c74ff0dbb6be286d08",
  "product-pscontext-ipc-and-stream-contracts")
context = stage_pinned_source(
  source_root, "postscript/contextimpl.c", specifications,
  "c6797cabc835688bc06cb65e9ed7f8a3fcc66fa471de17618b9bc4564d0a6092",
  "postscript-contextimpl-unix-fork-stream-rollback")

stream_path = File.join(source_root, "language/stream.c")
stream = File.binread(stream_path)
stream_sha256 = Digest::SHA256.hexdigest(stream)
assert(stream_sha256 ==
         "4526e2d1cf5aa8d764bc77026d05b9de31faf2df809bcef19561a44f579e9f3a",
       "original language/stream.c hash changed: #{stream_sha256}")
assert(Digest::SHA256.file(stream_path).hexdigest == stream_sha256,
       "original language/stream.c changed during staging")

new_context_stms = extract_procedure(
  product, "public boolean PSNewContextStms(Stm *in, Stm *out)")
discard_stms = extract_procedure(
  product, "public procedure PSDiscardFailedUnixContextStms(Stm in, Stm out)")
cleanup_bodies = extract_procedure(
  context,
  "public procedure PSCleanupFailedUnixContextStms(in, out, parentOut)")
fork = extract_procedure(context, "public procedure PSFork ()")
assert(fork.include?("if (ctx == NIL)\n      PSCleanupFailedUnixContextStms(in, out, old->out);"),
       "PSFork must roll back only failed constructors after restoring the parent")
restore_index = fork.index("b = SwitchPSContext (old);")
cleanup_index = fork.index("PSCleanupFailedUnixContextStms(in, out, old->out);")
reraise_index = fork.index("RERAISE;\t/* Assert safe because Exception.{code,message} local */")
assert(restore_index && cleanup_index && reraise_index &&
         restore_index < cleanup_index && cleanup_index < reraise_index,
       "failed Unix stream cleanup must follow parent restoration and precede reraising")
assert(fork.scan("PSCleanupFailedUnixContextStms(in, out, old->out);").length == 1,
       "PSFork must invoke failed Unix stream cleanup exactly once")

close_body = extract_procedure(stream, "private boolean CloseStmForSB(sb)")
finalize_body = extract_procedure(stream, "private procedure StmFinalize(obj, reason)")

harness = <<~'C'
  #include <errno.h>
  #include <fcntl.h>
  #include <stdio.h>
  #include <stdlib.h>
  #include <string.h>
  #include <unistd.h>

  static int system_dup(int fd) { return dup(fd); }
  static int system_close(int fd) { return close(fd); }

  typedef int boolean;
  typedef int integer;
  typedef int FinalizeReason;
  typedef struct StmProcs { int kind; } StmProcs;
  typedef struct StmRec {
    const StmProcs *procs;
    int fd;
    int closed;
    int error;
    char pending[8];
    int pending_count;
  } StmRec, *Stm;
  typedef struct _t_StmBody {
    struct _t_StmBody *link;
    Stm stm;
    unsigned short generation;
    int shared;
  } StmBody, *PStmBody;
  typedef struct _t_VMRoot { PStmBody stms; } VMRoot, *PVMRoot;
  typedef struct Object { union { PStmBody stmval; } val; } Object;
  typedef struct PSContextRec { Stm out; } *PSContext;

  #define public
  #define private static
  #define procedure void
  #define readonly const
  #define true 1
  #define false 0
  #define NIL ((void *)0)
  #define ferror(stm) ((stm)->error)
  #define fflush(stm) fixture_fflush(stm)
  #define fclose(stm) fixture_fclose(stm)
  #define dup(fd) fixture_dup(fd)
  #define close(fd) fixture_close(fd)

  StmProcs closedStmProcs = { 1 };
  const StmProcs ipcStmProcs = { 2 };
  const StmProcs unixStmProcs = { 3 };
  static VMRoot privateRoot, sharedRoot;
  PVMRoot rootPrivate = &privateRoot;
  PVMRoot rootShared = &sharedRoot;
  static struct PSContextRec activeContext;
  static PSContext currentPSContext = &activeContext;
  static int stmRef;
  static int fail_stm_create;
  static int fail_flush;
  static int fail_dup;
  static int fail_fdopen;
  static int stream_error_seen;
  static int flush_calls;
  static int dup_calls;
  static int fdopen_calls;
  static int close_calls;
  static int fclose_calls;
  static int live_stms;
  static int event_index;
  static int flush_event;
  static int dup_event;
  static Stm all_stms[64];
  static int all_stm_count;

  Stm StmCreate(const StmProcs *procs, int extra_bytes)
  {
    Stm stm;
    (void)extra_bytes;
    if (fail_stm_create || all_stm_count >= 64)
      return NULL;
    stm = (Stm)calloc(1, sizeof(*stm));
    if (stm != NULL) {
      stm->procs = procs;
      stm->fd = -1;
      all_stms[all_stm_count++] = stm;
      live_stms++;
    }
    return stm;
  }

  void StmDestroy(Stm stm)
  {
    if (stm != NULL && !stm->closed) {
      stm->closed = 1;
      live_stms--;
    }
  }

  int os_fileno(Stm stm) { return stm->fd; }
  Stm os_fdopen(int fd, char *mode);
  void StreamError(Stm stm);
  boolean PSNewContextStms(Stm *in, Stm *out);
  void PSDiscardFailedUnixContextStms(Stm in, Stm out);
  void PSCleanupFailedUnixContextStms(Stm in, Stm out, Stm parentOut);
  private boolean CloseStmForSB(PStmBody sb);
  private procedure StmFinalize(Object obj, FinalizeReason reason);
  void CantHappen(void) { abort(); }

  static int fixture_fflush(Stm stm)
  {
    int written;
    flush_calls++;
    flush_event = ++event_index;
    if (fail_flush)
      return EOF;
    if (stm->pending_count == 0)
      return 0;
    written = (int)write(stm->fd, stm->pending, (size_t)stm->pending_count);
    if (written != stm->pending_count)
      return EOF;
    stm->pending_count = 0;
    return 0;
  }

  static int fixture_fclose(Stm stm)
  {
    int result = 0;
    fclose_calls++;
    if (stm == NULL || stm->closed)
      return EOF;
    if (stm->procs == &unixStmProcs) {
      if (fixture_fflush(stm) == EOF)
        result = EOF;
      if (system_close(stm->fd) != 0)
        result = EOF;
    } else if (stm->procs == &ipcStmProcs) {
      --stmRef;
      if (stmRef == 0)
        stm->closed = 1;
      return 0;
    } else {
      return EOF;
    }
    stm->closed = 1;
    live_stms--;
    return result;
  }

  int fixture_dup(int fd)
  {
    dup_calls++;
    dup_event = ++event_index;
    if (fail_dup) {
      errno = EMFILE;
      return -1;
    }
    return system_dup(fd);
  }

  int fixture_close(int fd)
  {
    close_calls++;
    return system_close(fd);
  }

  Stm os_fdopen(int fd, char *mode)
  {
    Stm stm;
    fdopen_calls++;
    if (fail_fdopen || strcmp(mode, "w") != 0)
      return NULL;
    stm = StmCreate(&unixStmProcs, 0);
    if (stm != NULL)
      stm->fd = fd;
    return stm;
  }

  void StreamError(Stm stm)
  {
    (void)stm;
    stream_error_seen = 1;
  }

  static Stm make_stream(const StmProcs *procs, int fd)
  {
    Stm stm = StmCreate(procs, 0);
    if (stm != NULL)
      stm->fd = fd;
    return stm;
  }

  static void register_body(PVMRoot root, PStmBody body, Stm stm, int shared)
  {
    body->link = root->stms;
    body->stm = stm;
    body->generation = 7;
    body->shared = shared;
    root->stms = body;
  }

  static int body_is_linked(PVMRoot root, PStmBody wanted)
  {
    PStmBody body;
    for (body = root->stms; body != NULL; body = body->link)
      if (body == wanted)
        return 1;
    return 0;
  }

  static int descriptor_open(int fd)
  {
    return fcntl(fd, F_GETFD) >= 0;
  }

  static int queue_byte(Stm stm, char value)
  {
    if (stm == NULL || stm->pending_count >= (int)sizeof(stm->pending))
      return 0;
    stm->pending[stm->pending_count++] = value;
    return 1;
  }

  /* The original MakePStm links a fresh non-reusable body into the VM root.
     This is the state left by staticsCreate when later CreateContext work fails. */
  static int test_late_unix_constructor_failure(void)
  {
    int fds[2];
    char data[3];
    Stm parent, in = NULL, out = NULL;
    StmBody parent_body, child_in_body, child_out_body;
    Object obj;
    unsigned short input_generation, output_generation;
    int close_count;

    if (pipe(fds) != 0)
      return 1;
    parent = make_stream(&unixStmProcs, fds[1]);
    if (parent == NULL || !queue_byte(parent, 'P'))
      return 2;
    activeContext.out = parent;
    register_body(rootPrivate, &parent_body, parent, 0);
    if (!PSNewContextStms(&in, &out))
      return 3;
    if (out == parent || out == NULL || in == NULL || out->fd == parent->fd)
      return 4;

    register_body(rootPrivate, &child_in_body, in, 0);
    register_body(rootShared, &child_out_body, out, 1);
    input_generation = child_in_body.generation;
    output_generation = child_out_body.generation;
    close_count = fclose_calls;

    /* Simulate CreateContext failing after both MakePStm registrations. */
    PSCleanupFailedUnixContextStms(in, out, parent);
    if (child_in_body.stm != NULL || child_out_body.stm != NULL ||
        child_in_body.generation != (unsigned short)(input_generation + 1) ||
        child_out_body.generation != (unsigned short)(output_generation + 1))
      return 5;
    if (parent_body.stm != parent || parent_body.generation != 7 ||
        !descriptor_open(parent->fd) || live_stms != 1 ||
        fclose_calls != close_count + 1)
      return 6;

    /* Real StmFinalize must unlink the registered bodies without touching
       either freed child Stm again. */
    obj.val.stmval = &child_in_body;
    StmFinalize(obj, 0);
    obj.val.stmval = &child_out_body;
    StmFinalize(obj, 0);
    if (body_is_linked(rootPrivate, &child_in_body) ||
        body_is_linked(rootShared, &child_out_body) ||
        !body_is_linked(rootPrivate, &parent_body) || fclose_calls != close_count + 1)
      return 7;

    if (!queue_byte(parent, 'Q') || fixture_fflush(parent) != 0)
      return 8;
    obj.val.stmval = &parent_body;
    StmFinalize(obj, 0);
    if (read(fds[0], data, sizeof(data)) != 2 || memcmp(data, "PQ", 2) != 0)
      return 9;
    if (close(fds[0]) != 0 || rootPrivate->stms != NULL ||
        rootShared->stms != NULL || live_stms != 0)
      return 10;
    return 0;
  }

  static int test_ipc_registered_body_lifetime(void)
  {
    Stm parent, in = NULL, out = NULL;
    StmBody parent_body, child_in_body, child_out_body;
    Object obj;
    int refs;

    parent = make_stream(&ipcStmProcs, -1);
    if (parent == NULL)
      return 20;
    activeContext.out = parent;
    stmRef = 1;
    register_body(rootPrivate, &parent_body, parent, 0);
    if (!PSNewContextStms(&in, &out))
      return 21;
    if (in == NULL || out != parent || stmRef != 2)
      return 22;
    register_body(rootPrivate, &child_in_body, in, 0);
    register_body(rootPrivate, &child_out_body, out, 0);
    refs = stmRef;

    /* The Unix-only rollback must leave both IPC bodies and their reference
       reservation for the existing finalizer path. */
    PSCleanupFailedUnixContextStms(in, out, parent);
    if (stmRef != refs || child_in_body.stm != in || child_out_body.stm != parent ||
        parent_body.stm != parent)
      return 23;

    /* Existing IPC finalization owns the child reservation; rollback must not
       invalidate the parent's body or manually decrement this reference. */
    obj.val.stmval = &child_out_body;
    StmFinalize(obj, 0);
    if (stmRef != refs - 1 || parent_body.stm != parent || parent->closed ||
        !body_is_linked(rootPrivate, &parent_body))
      return 24;
    obj.val.stmval = &child_in_body;
    StmFinalize(obj, 0);
    if (parent_body.stm != parent || stmRef != 1)
      return 25;
    obj.val.stmval = &parent_body;
    StmFinalize(obj, 0);
    if (stmRef != 0 || !parent->closed || rootPrivate->stms != NULL)
      return 26;
    return 0;
  }

  int main(void)
  {
    int status = test_late_unix_constructor_failure();
    if (status != 0) {
      fprintf(stderr, "late Unix CreateContext rollback failed: %d\n", status);
      return status;
    }
    status = test_ipc_registered_body_lifetime();
    if (status != 0) {
      fprintf(stderr, "IPC registered-body lifetime changed: %d\n", status);
      return status;
    }
    return 0;
  }

  /* INSERT_STAGED_PSNEWCONTEXTSTMS */
  /* INSERT_STAGED_DISCARD */
  /* INSERT_STAGED_BODY_CLEANUP */
  /* INSERT_ORIGINAL_CLOSE_BODY */
  /* INSERT_ORIGINAL_FINALIZER */
C

harness.sub!("/* INSERT_STAGED_PSNEWCONTEXTSTMS */", new_context_stms)
harness.sub!("/* INSERT_STAGED_DISCARD */", discard_stms)
harness.sub!("/* INSERT_STAGED_BODY_CLEANUP */", cleanup_bodies)
harness.sub!("/* INSERT_ORIGINAL_CLOSE_BODY */", close_body)
harness.sub!("/* INSERT_ORIGINAL_FINALIZER */", finalize_body)

FileUtils.mkdir_p("/mnt/build/llvm")
Dir.mktmpdir("issue152-stream-rollback-test-", "/mnt/build/llvm") do |test_dir|
  File.write(File.join(test_dir, "rollback.c"), harness)
  compiler = Shellwords.split(ENV.fetch("HOST_CC", "cc"))
  abort "HOST_CC must name a compiler" if compiler.empty?
  command = Shellwords.join(
    compiler + ["-std=c89", "-Wall", "-Wextra", "-Werror",
                "-Wno-unused-parameter",
                "rollback.c", "-o", "rollback"]
  ).gsub("$") { "$$" }
  File.write(File.join(test_dir, "build.ninja"), <<~NINJA)
    rule compile
      command = #{command}
      description = Compile actual staged stream cleanup and finalization C as C89
    rule run
      command = ./rollback && touch rollback.passed
      description = Run registered Unix rollback and IPC finalizer vectors
      restat = 1
    build rollback: compile rollback.c
    build rollback.passed: run rollback
    build test-context-stream-rollback: phony rollback.passed
    default test-context-stream-rollback
  NINJA

  ninja = Shellwords.split(ENV.fetch("NINJA", "ninja"))
  stdout, status = Open3.capture2e(
    *ninja, "-C", test_dir, "test-context-stream-rollback")
  abort "Ninja staged stream rollback target failed (#{status.exitstatus}):\n#{stdout}" unless
    status.success?
end

puts "staged stream rollback and registered IPC finalizer vectors pass"
