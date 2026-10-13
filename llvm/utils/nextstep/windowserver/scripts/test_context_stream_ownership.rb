#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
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
      depth -= 1
      return source.byteslice(start..offset) if depth.zero?
    end
  end

  abort "unterminated procedure body for #{signature.inspect}"
end

source_root = nil
if ARGV.length == 2 && ARGV[0] == "--source-root"
  source_root = File.realpath(ARGV[1])
else
  abort "usage: test_context_stream_ownership.rb --source-root ORIGINAL_SOURCE_ROOT"
end

relative_path = "product/pscontext.c"
original_path = File.join(source_root, relative_path)
original = File.binread(original_path)
specifications = JSON.parse(File.binread(
  File.expand_path("../adapters/source-patches.json", __dir__)))
specification = specifications.fetch(relative_path)
original_sha256 = Digest::SHA256.hexdigest(original)
assert(original_sha256 == specification.fetch("input_sha256"),
       "original product/pscontext.c hash differs from the pinned adapter input")

staged, receipt = NextstepWindowServerSourceAdapters.apply(
  relative_path, original, specifications)
assert(receipt && receipt.fetch("id") == "product-pscontext-ipc-and-stream-contracts",
       "PSNewContextStms was not staged through its pinned adapter")
assert(Digest::SHA256.file(original_path).hexdigest == original_sha256,
       "original product/pscontext.c changed during staging")

procedure = extract_procedure(
  staged, "public boolean PSNewContextStms(Stm *in, Stm *out)")

harness = <<~'C'
  #include <errno.h>
  #include <fcntl.h>
  #include <setjmp.h>
  #include <stdio.h>
  #include <stdlib.h>
  #include <string.h>
  #include <unistd.h>

  static int system_dup(int fd) { return dup(fd); }
  static int system_close(int fd) { return close(fd); }

  typedef int boolean;
  typedef struct StmProcs { int kind; } StmProcs;
  typedef struct StmRec {
    const StmProcs *procs;
    int fd;
    int closed;
    char pending[16];
    int pending_count;
  } *Stm;
  typedef struct PSContextRec { Stm out; } *PSContext;

  #define public
  #define readonly const
  #define true 1
  #define false 0
  #define NIL ((void *)0)

  static int fixture_fflush(Stm stm);
  static int fixture_fclose(Stm stm);
  int fixture_dup(int fd);
  int fixture_close(int fd);
  void StreamError(Stm stm);
  boolean PSNewContextStms(Stm *in, Stm *out);

  #define fflush(stm) fixture_fflush(stm)
  #define fclose(stm) fixture_fclose(stm)
  #define dup(fd) fixture_dup(fd)
  #define close(fd) fixture_close(fd)

  static StmProcs closedStmProcs = { 1 };
  static const StmProcs ipcStmProcs = { 2 };
  static const StmProcs unixStmProcs = { 3 };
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
  static int live_stms;
  static int event_index;
  static int flush_event;
  static int dup_event;
  static jmp_buf stream_error_jump;
  static int stream_error_jump_active;

  static Stm StmCreate(const StmProcs *procs, int extra_bytes)
  {
    Stm stm;
    (void)extra_bytes;
    if (fail_stm_create)
      return NULL;
    stm = (Stm)calloc(1, sizeof(*stm));
    if (stm != NULL) {
      stm->procs = procs;
      stm->fd = -1;
      live_stms++;
    }
    return stm;
  }

  void StmDestroy(Stm stm)
  {
    if (stm != NULL) {
      free(stm);
      live_stms--;
    }
  }

  int os_fileno(Stm stm)
  {
    return stm->fd;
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
    int status = 0;
    if (stm == NULL)
      return 0;
    if (stm->procs == &unixStmProcs) {
      if (fixture_fflush(stm) == EOF)
        status = EOF;
      if (system_close(stm->fd) < 0)
        status = EOF;
    }
    stm->closed = 1;
    free(stm);
    live_stms--;
    return status;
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

  void StreamError(Stm stm)
  {
    (void)stm;
    stream_error_seen = 1;
    if (stream_error_jump_active)
      longjmp(stream_error_jump, 1);
    abort();
  }

  static Stm make_stream(const StmProcs *procs, int fd)
  {
    Stm stm = StmCreate(procs, 0);
    if (stm != NULL)
      stm->fd = fd;
    return stm;
  }

  static void reset_calls(void)
  {
    fail_stm_create = 0;
    fail_flush = 0;
    fail_dup = 0;
    fail_fdopen = 0;
    stream_error_seen = 0;
    flush_calls = 0;
    dup_calls = 0;
    fdopen_calls = 0;
    close_calls = 0;
    event_index = 0;
    flush_event = 0;
    dup_event = 0;
  }

  static int descriptor_open(int fd)
  {
    return fcntl(fd, F_GETFD) >= 0;
  }

  static int open_descriptor_count(void)
  {
    int fd;
    int count = 0;
    for (fd = 0; fd < 256; fd++)
      if (descriptor_open(fd))
        count++;
    return count;
  }

  static int stream_is_parent_usable(Stm parent)
  {
    return parent != NULL && !parent->closed &&
      parent->procs == &unixStmProcs && descriptor_open(parent->fd);
  }

  static int queue_byte(Stm stm, char value)
  {
    if (stm == NULL || stm->pending_count >= (int)sizeof(stm->pending))
      return 0;
    stm->pending[stm->pending_count++] = value;
    return 1;
  }

  static int test_unix_child_ownership(void)
  {
    int fds[2];
    int baseline;
    char result[4];
    Stm parent;
    Stm child_input = NULL;
    Stm child_output = NULL;

    if (pipe(fds) != 0)
      return 1;
    parent = make_stream(&unixStmProcs, fds[1]);
    activeContext.out = parent;
    if (parent == NULL || !queue_byte(parent, 'A'))
      return 2;
    baseline = open_descriptor_count();
    reset_calls();
    if (!PSNewContextStms(&child_input, &child_output))
      return 3;
    if (child_output == parent)
      return 10; /* RED: the staged source still shares the parent StmRec. */
    if (child_input == NULL || child_output == NULL ||
        child_output->procs != &unixStmProcs || child_output->fd == parent->fd)
      return 4;
    if (flush_calls != 1 || dup_calls != 1 || fdopen_calls != 1 ||
        flush_event == 0 || dup_event <= flush_event)
      return 5;
    if (open_descriptor_count() != baseline + 1 ||
        parent->pending_count != 0 || !stream_is_parent_usable(parent))
      return 6;
    if (!queue_byte(child_output, 'B') || fixture_fclose(child_output) != 0)
      return 7;
    if (!stream_is_parent_usable(parent) || !queue_byte(parent, 'C') ||
        fixture_fflush(parent) != 0)
      return 8;
    if (fixture_fclose(child_input) != 0 || fixture_fclose(parent) != 0)
      return 9;
    if (read(fds[0], result, sizeof(result)) != 3 ||
        memcmp(result, "ABC", 3) != 0)
      return 11;
    if (close(fds[0]) != 0 || live_stms != 0)
      return 12;
    return 0;
  }

  static int test_ipc_path(void)
  {
    int fds[2];
    Stm parent;
    Stm child_input = NULL;
    Stm child_output = NULL;
    int refs_before;
    if (pipe(fds) != 0)
      return 20;
    parent = make_stream(&ipcStmProcs, fds[1]);
    if (parent == NULL)
      return 21;
    activeContext.out = parent;
    stmRef = 4;
    refs_before = stmRef;
    reset_calls();
    if (!PSNewContextStms(&child_input, &child_output))
      return 22;
    if (child_input == NULL || child_output != parent || stmRef != refs_before + 1 ||
        flush_calls != 0 || dup_calls != 0 || fdopen_calls != 0)
      return 23;
    if (fixture_fclose(child_input) != 0)
      return 24;
    if (stmRef != refs_before + 1 || parent->closed || !descriptor_open(parent->fd))
      return 25;
    if (system_close(parent->fd) != 0 || system_close(fds[0]) != 0)
      return 26;
    free(parent);
    live_stms--;
    return live_stms == 0 ? 0 : 27;
  }

  static int test_unix_setup_failures(void)
  {
    int fds[2];
    int baseline_fds;
    int baseline_stms;
    Stm parent;
    Stm child_input;
    Stm child_output;
    int status;

    if (pipe(fds) != 0)
      return 30;
    parent = make_stream(&unixStmProcs, fds[1]);
    if (parent == NULL)
      return 31;
    activeContext.out = parent;

    child_input = NULL;
    child_output = NULL;
    baseline_fds = open_descriptor_count();
    baseline_stms = live_stms;
    reset_calls();
    fail_stm_create = 1;
    if (PSNewContextStms(&child_input, &child_output) ||
        open_descriptor_count() != baseline_fds || live_stms != baseline_stms ||
        !stream_is_parent_usable(parent))
      return 32;

    child_input = NULL;
    child_output = NULL;
    reset_calls();
    fail_flush = 1;
    stream_error_jump_active = 1;
    status = setjmp(stream_error_jump);
    if (status == 0)
      (void)PSNewContextStms(&child_input, &child_output);
    stream_error_jump_active = 0;
    if (!stream_error_seen || flush_calls != 1 || dup_calls != 0 ||
        live_stms != baseline_stms || open_descriptor_count() != baseline_fds ||
        !stream_is_parent_usable(parent))
      return 33;

    reset_calls();
    fail_dup = 1;
    child_input = NULL;
    child_output = NULL;
    if (PSNewContextStms(&child_input, &child_output) ||
        flush_calls != 1 || dup_calls != 1 || fdopen_calls != 0 ||
        live_stms != baseline_stms || open_descriptor_count() != baseline_fds ||
        !stream_is_parent_usable(parent))
      return 34;

    reset_calls();
    fail_fdopen = 1;
    child_input = NULL;
    child_output = NULL;
    if (PSNewContextStms(&child_input, &child_output) ||
        flush_calls != 1 || dup_calls != 1 || fdopen_calls != 1 || close_calls != 1 ||
        live_stms != baseline_stms || open_descriptor_count() != baseline_fds ||
        !stream_is_parent_usable(parent))
      return 35;

    if (system_close(parent->fd) != 0 || system_close(fds[0]) != 0)
      return 36;
    free(parent);
    live_stms--;
    return live_stms == 0 ? 0 : 37;
  }

  int main(void)
  {
    int status;
    status = test_unix_child_ownership();
    if (status != 0) {
      fprintf(stderr, "Unix ownership vector failed: %d\n", status);
      return status;
    }
    status = test_ipc_path();
    if (status != 0) {
      fprintf(stderr, "IPC preservation vector failed: %d\n", status);
      return status;
    }
    status = test_unix_setup_failures();
    if (status != 0) {
      fprintf(stderr, "Unix setup failure vector failed: %d\n", status);
      return status;
    }
    return 0;
  }

  /* INSERT_ACTUAL_STAGED_FUNCTION */
C
harness.sub!("/* INSERT_ACTUAL_STAGED_FUNCTION */", procedure)

FileUtils.mkdir_p("/mnt/build/llvm")
Dir.mktmpdir("issue152-context-stream-test-", "/mnt/build/llvm") do |test_dir|
  harness_path = File.join(test_dir, "context_stream_ownership.c")
  File.binwrite(harness_path, harness)

  host_compiler = Shellwords.split(ENV.fetch("HOST_CC", "cc"))
  abort "HOST_CC must name a compiler" if host_compiler.empty?
  compile_command = Shellwords.join(
    host_compiler + ["-std=c89", "-Wall", "-Wextra", "-Werror",
                     "context_stream_ownership.c", "-o", "context_stream_ownership"]
  ).gsub("$") { "$$" }
  run_command = "./context_stream_ownership"
  build_file = <<~NINJA
    rule compile_context_stream_ownership
      command = #{compile_command}
      description = Compile staged PSNewContextStms host fixture as C89

    rule run_context_stream_ownership
      command = #{run_command} && touch context_stream_ownership.passed
      description = Run staged Unix and IPC stream ownership vectors
      restat = 1

    build context_stream_ownership: compile_context_stream_ownership context_stream_ownership.c
    build context_stream_ownership.passed: run_context_stream_ownership context_stream_ownership
    build test-context-stream-ownership: phony context_stream_ownership.passed
    default test-context-stream-ownership
  NINJA
  File.write(File.join(test_dir, "build.ninja"), build_file)

  ninja = Shellwords.split(ENV.fetch("NINJA", "ninja"))
  stdout, status = Open3.capture2e(
    *ninja, "-C", test_dir, "test-context-stream-ownership"
  )
  abort "Ninja staged context stream target failed (#{status.exitstatus}):\n#{stdout}" unless
    status.success?
end

puts "staged context stream ownership vectors pass (Unix fd copy, IPC reference, and setup failures)"
