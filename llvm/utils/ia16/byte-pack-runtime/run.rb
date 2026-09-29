# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'

abort 'usage: ruby run.rb LLVM_BUILD OUTPUT_DIRECTORY' unless ARGV.size == 2
build, output = ARGV.map { |path| File.expand_path(path) }
root = File.expand_path(__dir__)
runtime = File.expand_path('../interrupt-runtime', __dir__)
qemu = ENV.fetch('QEMU_I386', 'qemu-system-i386')
FileUtils.mkdir_p(output)

def ninja_arg(path)
  path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end

def command(*args)
  args.map { |arg| Shellwords.escape(arg.to_s).gsub('$', '$$') }.join(' ')
end

rows = []
%w[O0 O2 Os Oz].each do |opt|
  lane = File.join(output, opt)
  FileUtils.mkdir_p(lane)
  cc = [File.join(build, 'bin/clang'), '-target', 'ia16-none-elf',
        '-march=8086', '-mmemory-model=small', "-#{opt}", '-ffreestanding',
        '-fno-builtin', '-fno-stack-protector',
        '-fno-asynchronous-unwind-tables', '-mllvm', '-verify-machineinstrs']

  File.write(File.join(lane, 'build.ninja'), <<~NINJA)
    rule pack
      command = #{command(*cc, '-c', File.join(root, 'pack.c'), '-o', 'pack.o')}
    rule runtime
      command = #{command(*cc, '-c', File.join(root, 'runtime.c'), '-o', 'runtime.o')}
    rule assembly
      command = #{command(*cc, '-S', File.join(root, 'pack.c'), '-o', 'pack.s')}
    rule fixture
      command = #{command('nasm', '-f', 'elf32', File.join(root, 'start.asm'), '-o', 'start.o')}
    rule boot
      command = #{command('nasm', '-f', 'bin', File.join(runtime, 'boot.asm'), '-o', 'boot.bin')}
    rule link
      command = #{command('ld', '-m', 'elf_i386', '-T', File.join(runtime, 'runtime.ld'), 'start.o', 'pack.o', 'runtime.o', '-o', 'runtime.elf')}
    rule binary
      command = #{command(File.join(build, 'bin/llvm-objcopy'), '-O', 'binary', 'runtime.elf', 'runtime.bin')}
    build pack.o: pack #{ninja_arg(File.join(root, 'pack.c'))} | #{ninja_arg(File.join(build, 'bin/clang'))}
    build runtime.o: runtime #{ninja_arg(File.join(root, 'runtime.c'))} | #{ninja_arg(File.join(build, 'bin/clang'))}
    build pack.s: assembly #{ninja_arg(File.join(root, 'pack.c'))} | #{ninja_arg(File.join(build, 'bin/clang'))}
    build start.o: fixture #{ninja_arg(File.join(root, 'start.asm'))}
    build boot.bin: boot #{ninja_arg(File.join(runtime, 'boot.asm'))}
    build runtime.elf: link start.o pack.o runtime.o | #{ninja_arg(File.join(runtime, 'runtime.ld'))}
    build runtime.bin: binary runtime.elf | #{ninja_arg(File.join(build, 'bin/llvm-objcopy'))}
    default runtime.bin boot.bin pack.s
  NINJA

  log, status = Open3.capture2e('ninja', '-C', lane)
  File.write(File.join(lane, 'build.log'), log)
  abort log unless status.success?

  payload = File.binread(File.join(lane, 'runtime.bin'))
  abort "oversized payload: #{payload.bytesize} bytes" if payload.bytesize > 8192
  image = File.binread(File.join(lane, 'boot.bin')) + payload
  File.binwrite(File.join(lane, 'runtime.img'), image.ljust(1_474_560, "\0"))

  args = [qemu, '-machine', 'pc', '-cpu', '486', '-m', '16M', '-display', 'none',
          '-serial', 'none', '-monitor', 'none', '-no-reboot', '-device',
          'isa-debug-exit,iobase=0xf4,iosize=0x04', '-drive',
          "file=#{File.join(lane, 'runtime.img')},format=raw,if=floppy", '-boot', 'a']
  output_text, status = Open3.capture2e(*args)
  File.write(File.join(lane, 'qemu.log'), args.shelljoin + "\n" + output_text)
  abort "FAIL #{opt}: QEMU exit #{status.exitstatus}" unless status.exitstatus == 33

  rows << { opt: opt, exit: status.exitstatus, payload_bytes: payload.bytesize,
            byte_pairs: 65_536 }
  puts "PASS #{opt}: exhaustive byte pairs, dirty argument slots/registers, memory, live values, constants"
end

File.write(File.join(output, 'results.json'), JSON.pretty_generate(rows) + "\n")
