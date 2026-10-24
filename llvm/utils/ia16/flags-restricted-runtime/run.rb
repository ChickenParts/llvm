#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'

abort 'usage: ruby run.rb TOOLCHAIN OUTPUT --header-root CLANG_LIB_HEADERS' unless ARGV.length == 4 && ARGV[2] == '--header-root'
toolchain, output, _, header_root = ARGV
toolchain = File.expand_path(toolchain)
output = File.expand_path(output)
header_root = File.expand_path(header_root)
root = File.expand_path(__dir__)
boot = File.expand_path('../interrupt-runtime/boot.asm', __dir__)
FileUtils.mkdir_p(output)

def ninja_arg(arg)
  arg.to_s.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end

def command(*args)
  args.map { |arg| Shellwords.escape(arg.to_s).gsub('$', '$$') }.join(' ')
end

optimizations = %w[O0 O2 Oz]
rows = []
optimizations.each do |opt|
  lane = File.join(output, opt)
  FileUtils.mkdir_p(lane)
  clang = File.join(toolchain, 'bin/clang')
  lld = File.join(toolchain, 'bin/ld.lld')
  objcopy = File.join(toolchain, 'bin/llvm-objcopy')
  cc = [clang, '--target=ia16-none-elf', '-march=8086', '-mmemory-model=small',
        "-#{opt}", '-ffreestanding', '-fno-builtin', '-fno-stack-protector',
        '-fno-asynchronous-unwind-tables', '-Werror', '-mllvm',
        '-verify-machineinstrs', '-isystem', header_root]
  File.write(File.join(lane, 'build.ninja'), <<~NINJA)
    rule cc
      command = #{command(*cc, '-c', File.join(root, 'probe.c'), '-o', 'probe.o')}
    rule cc_asm
      command = #{command(*cc, '-S', File.join(root, 'probe.c'), '-o', 'probe.s')}
    rule fixture
      command = #{command('nasm', '-f', 'elf32', File.join(root, 'protected.asm'), '-o', 'protected.o')}
    rule boot
      command = #{command('nasm', '-f', 'bin', boot, '-o', 'boot.bin')}
    rule link
      command = #{command(lld, '-m', 'elf_ia16', '-T', File.join(root, 'runtime.ld'), 'protected.o', 'probe.o', '-o', 'runtime.elf')}
    rule binary
      command = #{command(objcopy, '-O', 'binary', 'runtime.elf', 'runtime.bin')}
    build probe.o: cc #{ninja_arg(File.join(root, 'probe.c'))} | #{ninja_arg(File.join(header_root, 'ia16intrin.h'))} #{ninja_arg(clang)}
    build probe.s: cc_asm #{ninja_arg(File.join(root, 'probe.c'))} | #{ninja_arg(File.join(header_root, 'ia16intrin.h'))} #{ninja_arg(clang)}
    build protected.o: fixture #{ninja_arg(File.join(root, 'protected.asm'))}
    build boot.bin: boot #{ninja_arg(boot)}
    build runtime.elf: link protected.o probe.o | #{ninja_arg(File.join(root, 'runtime.ld'))} #{ninja_arg(lld)}
    build runtime.bin: binary runtime.elf | #{ninja_arg(objcopy)}
    default runtime.elf runtime.bin boot.bin probe.s
  NINJA
  log, status = Open3.capture2e('ninja', '-C', lane)
  File.write(File.join(lane, 'build.log'), log)
  abort "Ninja #{opt} failed:\n#{log}" unless status.success?

  payload = File.binread(File.join(lane, 'runtime.bin'))
  abort "#{opt} payload exceeds bootloader's 8192-byte read" if payload.bytesize > 8192
  boot_image = File.binread(File.join(lane, 'boot.bin'))
  abort 'boot sector is not 512 bytes with the 0xaa55 signature' unless
    boot_image.bytesize == 512 && boot_image.byteslice(510, 2) == "\x55\xaa".b
  image = boot_image + payload
  image = image.ljust(1_474_560, "\0")
  image_path = File.join(lane, 'runtime.img')
  File.binwrite(image_path, image)
  rows << {
    optimization: opt,
    image: image_path,
    image_bytes: image.bytesize,
    image_sha256: Digest::SHA256.file(image_path).hexdigest,
    payload_bytes: payload.bytesize,
    payload_sha256: Digest::SHA256.file(File.join(lane, 'runtime.bin')).hexdigest,
    compiler: clang,
    header_root: header_root,
    header_sha256: Digest::SHA256.file(File.join(header_root, 'ia16intrin.h')).hexdigest,
    expected_debug_exit_al: 0,
    qemu_exit_status_on_success: 1,
    qemu_launched: false
  }
  puts "Built #{opt}: #{payload.bytesize} byte payload, SHA256 #{rows.last[:image_sha256]}"
end
File.write(File.join(output, 'results.json'), JSON.pretty_generate(rows) + "\n")
