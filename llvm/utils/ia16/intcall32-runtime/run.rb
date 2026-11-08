#!/usr/bin/env ruby
# frozen_string_literal: true

require 'fileutils'
require 'open3'
require 'shellwords'
require 'tmpdir'

root = File.expand_path(__dir__)
source = File.expand_path('../../../..', root)
bin = ENV.fetch('IA16_BIN')
out_root = ENV.fetch('IA16_RUNS', File.join(Dir.tmpdir, 'ia16-intcall32-runtime'))
models = ENV.fetch('IA16_MODELS', 'tiny small medium compact large').split
opts = ENV.fetch('IA16_OPTS', 'O0 O2').split
lto_models = ENV.fetch('IA16_LTO_MODELS', models.join(' ')).split
lto_modes = ENV.fetch('IA16_LTO_MODES', 'full thin').split
abort 'IA16_LTO_MODES must contain only full and/or thin' unless
  (lto_modes - %w[full thin]).empty?

lanes = models.product(opts).map { |model, opt| [model, opt, nil] }
unless ENV['IA16_SKIP_LTO'] == '1'
  lanes.concat(lto_models.product(lto_modes).map do |model, mode|
    [model, "O2-LTO-#{mode}", mode]
  end)
end

%w[clang ld.lld llvm-objcopy].each do |tool|
  abort "missing executable: #{File.join(bin, tool)}" unless File.executable?(File.join(bin, tool))
end

def run!(*command)
  puts "+ #{command.shelljoin}"
  abort "command failed: #{command.shelljoin}" unless system(*command)
end

FileUtils.mkdir_p(out_root)
boot = File.join(out_root, 'boot.bin')
run!('nasm', '-f', 'bin', File.join(source, 'llvm/utils/ia16/interrupt-runtime/boot.asm'), '-o', boot)

lanes.each do |model, opt, lto_mode|
  name = "#{model}-#{opt}"
  lane = File.join(out_root, name)
  FileUtils.mkdir_p(lane)
  code_model = %w[medium large].include?(model) ? ['-DFAR_CODE'] : []
  fixture = File.join(lane, 'start.o')
  c_object = File.join(lane, 'intcall32.o')
  elf = File.join(lane, 'runtime.elf')
  binary = File.join(lane, 'runtime.bin')
  image = File.join(lane, 'runtime.img')

  run!('nasm', *code_model, '-f', 'elf32', File.join(root, 'start.asm'), '-o', fixture)
  flags = ['--target=ia16-none-elf', '-march=8086', "-mmemory-model=#{model}",
           '-std=gnu23', '-ffreestanding', '-fno-builtin', '-fno-stack-protector',
           '-fno-asynchronous-unwind-tables', '-fno-pic', '-fomit-frame-pointer',
           '-Werror']
  flags << (lto_mode ? "-flto=#{lto_mode}" : "-#{opt}")
  run!(File.join(bin, 'clang'), *flags, '-I', File.join(source, 'clang/lib/Headers'),
       '-c', File.join(root, 'intcall32.c'), '-o', c_object)
  link = [File.join(bin, 'ld.lld'), '-m', 'elf_ia16', '-T', File.join(root, 'runtime.ld'),
          fixture, c_object, '-o', elf]
  if lto_mode
    link = [File.join(bin, 'clang'), '--target=ia16-none-elf', '-march=8086',
            "-mmemory-model=#{model}", '-B', bin, '-fuse-ld=lld', '-nostdlib',
            "-flto=#{lto_mode}",
            '-Wl,-T,' + File.join(root, 'runtime.ld'), fixture, c_object, '-o', elf]
  end
  run!(*link)
  run!(File.join(bin, 'llvm-objcopy'), '-O', 'binary', elf, binary)
  payload = File.binread(binary)
  abort "runtime payload exceeds boot loader limit: #{payload.bytesize}" if payload.bytesize > 8192
  File.binwrite(image, (File.binread(boot) + payload).ljust(1_474_560, "\0"))

  args = [ENV.fetch('QEMU_BIN', 'qemu-system-i386'), '-machine', 'pc', '-cpu', '486',
          '-m', '16M', '-display', 'none', '-serial', 'none', '-monitor', 'none',
          '-no-reboot', '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
          '-drive', "file=#{image},format=raw,if=floppy", '-boot', 'a']
  output, status = Open3.capture2e(*args)
  File.write(File.join(lane, 'qemu.log'), args.shelljoin + "\n" + output)
  abort "FAIL #{name}: QEMU exit #{status.exitstatus}; see #{File.join(lane, 'qemu.log')}" unless status.exitstatus == 33
  lto_desc = lto_mode ? " #{lto_mode} LTO" : ''
  puts "PASS #{name}:#{lto_desc} full-width request/results, CF/DF, foreign DS/SS, and caller frame"
end
