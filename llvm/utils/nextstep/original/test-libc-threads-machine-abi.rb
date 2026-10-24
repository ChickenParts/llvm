#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'open3'
require 'rbconfig'
require 'tmpdir'

checker = File.expand_path('check-libc-threads-machine-abi.rb', __dir__)
abort "missing machine-thread ABI checker: #{checker}" unless File.file?(checker)

def assert(condition, message)
  abort message unless condition
end

def write_input(root, relative, contents)
  path = File.join(root, relative)
  FileUtils.mkdir_p(File.dirname(path))
  File.binwrite(path, contents)
  path
end

def source_rows(root)
  paths = %w[
    libc-34.1/libc/threads/Makefile
    libc-34.1/libc/threads/next/thread.c
    libc-34.1/libc/threads/cthread_internals.h
    libc-34.1/usr.include/cthreads.h
  ]
  paths.map do |relative|
    "INPUT #{relative} #{Digest::SHA256.file(File.join(root, relative)).hexdigest}"
  end
end

def run_checker(checker, root, manifest, object: nil, disassembly: nil)
  fake_objdump = nil
  env = {}
  extra = []
  if object
    FileUtils.mkdir_p(File.dirname(object))
    File.binwrite(object, 'synthetic m68k object')
    fake_objdump = File.join(root, 'fake-objdump.rb')
    File.write(fake_objdump, <<~'FAKE_OBJDUMP')
      #!/usr/bin/env ruby
      print ENV.fetch('FAKE_DISASSEMBLY')
    FAKE_OBJDUMP
    File.chmod(0o755, fake_objdump)
    env['FAKE_DISASSEMBLY'] = disassembly
    extra = ['--object', object, '--objdump', fake_objdump]
  end
  Open3.capture3(env, RbConfig.ruby, checker,
    '--source-root', root, '--manifest', manifest, *extra)
end

valid_disassembly = <<~'ASM'
  (__TEXT,__text) section
  _cthread_set_self:
         0: suba.l #4, %sp
         6: move.l (8, %sp), (0, %sp)
        12: move.l (0, %sp), %d0
        18: trap #6
        20: adda.l #4, %sp
        26: rts
  _ur_cthread_self:
        28: suba.l #4, %sp
        34: trap #5
        36: move.l %d0, (0, %sp)
        42: adda.l #4, %sp
        48: rts
ASM

Dir.mktmpdir('next-thread-machine-abi') do |root|
  write_input(root, 'libc-34.1/libc/threads/Makefile', <<~'MAKEFILE')
    MACHINE = next
    CFILES= cprocs.c cthreads.c threads_data.c mig_support.c \\
      stack.c cthreads_sync.c cthreads_time.c sched.c \\
      ipc.c unix.c spin.c thread.c
    SFILES= csw.s lock.s
    STD_COPTS= -O -g
    thread.c: $(MACHINE)/thread.c
    \tcp $(MACHINE)/thread.c .
  MAKEFILE
  write_input(root, 'libc-34.1/libc/threads/next/thread.c',
    "ur_cthread_t ur_cthread_self() { asm(\"trap #5\"); }\n")
  write_input(root, 'libc-34.1/libc/threads/cthread_internals.h',
    "#define cproc_self() ((cproc_t) ur_cthread_self())\n")
  write_input(root, 'libc-34.1/usr.include/cthreads.h',
    "typedef struct ur_cthread *ur_cthread_t;\n")
  manifest = File.join(root, 'thread-machine-abi-manifest.txt')
  File.write(manifest, "# original machine-thread STD input identity\n#{source_rows(root).join("\n")}\n")

  out, err, status = run_checker(checker, root, manifest)
  assert(status.success?, "valid original thread inputs were rejected:\n#{out}#{err}")

  object = File.join(root, 'thread.o')
  out, err, status = run_checker(checker, root, manifest,
    object: object, disassembly: valid_disassembly)
  assert(status.success?, "valid O1 thread ABI was rejected:\n#{out}#{err}")

  bad_setter = valid_disassembly.sub(
    'move.l (0, %sp), %d0', 'move.l #0, %d0')
  out, err, status = run_checker(checker, root, manifest,
    object: object, disassembly: bad_setter)
  assert(!status.success? && (out + err).include?('trap #6'),
    "setter that does not pass the first argument in D0 was accepted:\n#{out}#{err}")

  bad_getter = valid_disassembly.sub(
    'move.l %d0, (0, %sp)', "move.l %d0, (0, %sp)\n        40: moveq #0, %d0")
  out, err, status = run_checker(checker, root, manifest,
    object: object, disassembly: bad_getter)
  assert(!status.success? && (out + err).include?('trap #5'),
    "getter that overwrites trap #5's D0 result was accepted:\n#{out}#{err}")

  source = File.join(root, 'libc-34.1/libc/threads/next/thread.c')
  original = File.binread(source)
  File.binwrite(source, "changed thread source\n")
  out, err, status = run_checker(checker, root, manifest)
  assert(!status.success? && (out + err).include?('SHA-256 mismatch'),
    "changed machine-thread source was accepted:\n#{out}#{err}")
  File.binwrite(source, original)
end

puts 'original machine-thread source identity and trap ABI checks passed'
