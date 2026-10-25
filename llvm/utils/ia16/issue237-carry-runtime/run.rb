#!/usr/bin/env ruby
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'shellwords'
require 'rbconfig'

# Legacy compiler controls can abort while reproducing the bug.
Process.setrlimit(Process::RLIMIT_CORE, 0)

options = { optimizations: %w[O0 O2 Os Oz] }
parser = OptionParser.new do |opts|
  opts.banner = "Usage: #{$PROGRAM_NAME} TOOLCHAIN OUTPUT-DIRECTORY"
  opts.on('--optimizations LIST', 'Comma-separated optimization levels (default: O0,O2,Os,Oz)') do |value|
    options[:optimizations] = value.split(',')
  end
end
parser.parse!
abort parser.to_s unless ARGV.size == 2
abort 'select at least one optimization' if options[:optimizations].empty?

valid_optimizations = %w[O0 O1 O2 O3 Os Oz]
abort "unsupported optimization: #{(options[:optimizations] - valid_optimizations).join(', ')}" unless
  (options[:optimizations] - valid_optimizations).empty?

toolchain, output = ARGV.map { |path| File.expand_path(path) }
abort 'output directory must be under /mnt/build/llvm/' unless output.start_with?('/mnt/build/llvm/')
clang = File.join(toolchain, 'bin/clang')
linker = File.join(toolchain, 'bin/ld.lld')
objcopy = File.join(toolchain, 'bin/llvm-objcopy')
[clang, linker, objcopy].each do |path|
  abort "missing tool #{path}" unless File.executable?(path)
end

source = File.expand_path(__dir__)
shared = File.expand_path('../flags-runtime', source)
boot = File.join(shared, 'boot.asm')
packer = File.join(shared, 'pack-floppy.rb')
start = File.join(source, 'start.asm')
linker_script = File.join(source, 'runtime.ld')
carry = File.join(source, 'carry.c')
support = File.join(source, 'support.c')
[boot, packer, start, linker_script, carry, support].each do |path|
  abort "missing fixture file #{path}" unless File.file?(path)
end

ninja_path = File.join(output, 'build.ninja')
FileUtils.mkdir_p(output)
ninja = <<~NINJA
  ninja_required_version = 1.3
  clang = #{Shellwords.escape(clang)}
  linker = #{Shellwords.escape(linker)}
  objcopy = #{Shellwords.escape(objcopy)}
  nasm = #{Shellwords.escape(ENV.fetch('NASM', 'nasm'))}
  ruby = #{Shellwords.escape(RbConfig.ruby)}

  rule compile
    command = $clang --target=ia16-none-elf -march=8086 -mmemory-model=small -std=gnu23 -ffreestanding -fno-builtin -fno-stack-protector -fno-pic -fno-asynchronous-unwind-tables -$optimization -c $in -o $out
    description = Clang $optimization $in
  rule compile_support
    command = $clang --target=ia16-none-elf -march=8086 -mmemory-model=small -std=gnu23 -ffreestanding -fno-builtin -fno-stack-protector -fno-pic -fno-asynchronous-unwind-tables -O0 -c $in -o $out
    description = Clang support
  rule assemble_elf
    command = $nasm -f elf32 $in -o $out
    description = NASM $out
  rule assemble_bin
    command = $nasm -f bin $in -o $out
    description = NASM boot sector
  rule link
    command = $linker -m elf_ia16 -T #{Shellwords.escape(linker_script)} $in -o $out
    description = Link $out
  rule objcopy
    command = $objcopy -O binary $in $out
    description = Payload $out
  rule pack_floppy
    command = $ruby #{Shellwords.escape(packer)} boot.bin $in $out
    description = Pack $out

  build boot.bin: assemble_bin #{Shellwords.escape(boot)}
  build start.o: assemble_elf #{Shellwords.escape(start)}
  build support.o: compile_support #{Shellwords.escape(support)}
NINJA

options[:optimizations].each do |optimization|
  ninja << <<~NINJA
    build #{optimization}-carry.o: compile #{Shellwords.escape(carry)}
      optimization = #{optimization}
    build #{optimization}.elf: link start.o #{optimization}-carry.o support.o | #{Shellwords.escape(linker_script)}
    build #{optimization}.bin: objcopy #{optimization}.elf
    build #{optimization}.img: pack_floppy #{optimization}.bin | boot.bin #{Shellwords.escape(packer)}
  NINJA
end
ninja << "\nbuild all: phony #{options[:optimizations].map { |opt| "#{opt}.img" }.join(' ')}\n"
File.write(ninja_path, ninja)
abort 'ninja build failed' unless system('ninja', '-C', output, 'all')

expected_output = "444F,444F,444E,444F\r\n"
qemu = ENV.fetch('QEMU', 'qemu-system-i386')
results = {}
options[:optimizations].each do |optimization|
  image = File.join(output, "#{optimization}.img")
  debug = File.join(output, "#{optimization}.debug")
  host_log = File.join(output, "#{optimization}.host.log")
  command = [
    qemu, '-machine', 'pc', '-cpu', '486', '-m', '16', '-display', 'none',
    '-monitor', 'none', '-serial', 'none', '-no-reboot',
    '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
    '-debugcon', "file:#{debug}", '-global', 'isa-debugcon.iobase=0xe9',
    '-drive', "file=#{image},format=raw,if=floppy", '-boot', 'order=a'
  ]
  # A failed launch must not reuse a previous run's successful guest receipt.
  FileUtils.rm_f(debug)
  stdout, stderr, status = Open3.capture3(*command)
  File.write(host_log, "$ #{command.join(' ')}\n#{stdout}#{stderr}\n[exit #{status.exitstatus.inspect}]\n")
  debug_output = File.file?(debug) ? File.binread(debug) : ''
  passed = status.exitstatus == 1 && debug_output == expected_output
  results[optimization] = {
    command: command,
    qemu_exit_status: status.exitstatus,
    expected_qemu_exit_status: 1,
    debug_output: debug_output,
    expected_debug_output: expected_output,
    image_sha256: Digest::SHA256.file(image).hexdigest,
    passed: passed
  }
  puts "#{passed ? 'PASS' : 'FAIL'} #{optimization}: QEMU exit #{status.exitstatus}, debug #{debug_output.inspect}"
end

receipt = {
  toolchain: toolchain,
  clang_version: Open3.capture2(clang, '--version').first.lines.first.chomp,
  source_sha256: Digest::SHA256.file(carry).hexdigest,
  results: results
}
File.write(File.join(output, 'results.json'), JSON.pretty_generate(receipt) + "\n")
abort "IA16 carry runtime failed; see #{File.join(output, 'results.json')}" unless
  results.values.all? { |result| result[:passed] }
puts 'IA16 issue #237 runtime PASS'
