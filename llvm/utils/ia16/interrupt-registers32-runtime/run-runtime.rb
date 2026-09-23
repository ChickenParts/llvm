#!/usr/bin/env ruby
# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'

root = File.expand_path(__dir__)
bin = ENV.fetch('IA16_BIN')
source = File.expand_path('../../../..', root)
out_root = ENV.fetch('IA16_RUNS', File.join(Dir.tmpdir, 'ia16-interrupt-registers32-runtime'))

%w[clang llvm-objcopy].each do |tool|
  abort "missing executable: #{File.join(bin, tool)}" unless File.executable?(File.join(bin, tool))
end

def run!(*command)
  puts "+ #{command.join(' ')}"
  abort "command failed: #{command.join(' ')}" unless system(*command)
end

def write_floppy(boot_path, binary_path, image_path)
  boot = File.binread(boot_path)
  binary = File.binread(binary_path)
  abort "runtime exceeds boot loader limit: #{binary.bytesize} bytes" if binary.bytesize > 8192
  image = boot + binary
  abort "floppy image is too large: #{image.bytesize} bytes" if image.bytesize > 1_474_560
  File.binwrite(image_path, image.ljust(1_474_560, "\0"))
end

FileUtils.mkdir_p(out_root)
boot = File.join(out_root, 'boot.bin')
fixture = File.join(out_root, 'fixture.o')
run!('nasm', '-f', 'bin', File.join(source, 'llvm/utils/ia16/interrupt-runtime/boot.asm'), '-o', boot)
run!('nasm', '-f', 'elf32', File.join(root, 'registers32.asm'), '-o', fixture)

%w[0 2].each do |opt|
  out = File.join(out_root, "O#{opt}")
  FileUtils.mkdir_p(out)
  object = File.join(out, 'registers32.o')
  elf = File.join(out, 'runtime.elf')
  binary = File.join(out, 'runtime.bin')
  image = File.join(out, 'runtime.img')
  compile_log = File.join(out, 'compile.log')
  File.open(compile_log, 'w') do |log|
    ok = system(File.join(bin, 'clang'), '-target', 'ia16-none-elf', '-march=8086',
                '-mmemory-model=small', '-std=gnu23', "-O#{opt}", '-ffreestanding',
                '-fno-stack-protector', '-fno-asynchronous-unwind-tables', '-Werror',
                '-I', File.join(source, 'clang/lib/Headers'), '-c',
                File.join(root, 'registers32.c'), '-o', object, out: log, err: log)
    abort "clang failed; see #{compile_log}" unless ok
  end
  run!('ld', '-m', 'elf_i386', '-T', File.join(source, 'llvm/utils/ia16/interrupt-runtime/runtime.ld'),
       fixture, object, '-o', elf)
  run!(File.join(bin, 'llvm-objcopy'), '-O', 'binary', elf, binary)
  write_floppy(boot, binary, image)
  qemu_log = File.join(out, 'qemu.log')
  File.open(qemu_log, 'w') do |log|
    system(ENV.fetch('QEMU_BIN', 'qemu-system-i386'), '-display', 'none',
           '-monitor', 'none', '-serial', 'none', '-no-reboot', '-boot', 'a',
           '-nic', 'none', '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
           '-drive', "file=#{image},format=raw,if=floppy", out: log, err: log)
  end
  status = $?
  abort "#{out}: QEMU exited #{status&.exitstatus || 'by signal'}; see #{qemu_log}" unless
    status&.exitstatus == 33
  puts "#{out}: QEMU exit 33 (full-width E820, legacy services, and fallback passed)"
end
