#!/usr/bin/env ruby
# Validate local allocation after raw-entry FLAGS capture with guest exits.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'rbconfig'
require 'shellwords'

Process.setrlimit(:CORE, 0)

abort "Usage: #{$PROGRAM_NAME} TOOLCHAIN NEW-OUTPUT-DIRECTORY" unless ARGV.size == 2
build, output = ARGV.map { |path| File.expand_path(path) }
abort "Output directory already exists: #{output}" if File.exist?(output)
FileUtils.mkdir_p(output)
source = __dir__

def command(*args)
  args.map { |arg| Shellwords.escape(arg.to_s) }.join(' ').gsub('$', '$$')
end

def ninja_path(path)
  path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end

def run(log_path, *args, expected: 0)
  stdout, stderr, status = Open3.capture3(*args)
  File.write(log_path, "$ #{args.shelljoin}\n#{stdout}#{stderr}\nexit: #{status.exitstatus.inspect}\n")
  abort "Unexpected exit #{status.exitstatus.inspect}; see #{log_path}" unless status.exitstatus == expected
end

# This file also builds the floppy image as a Ninja rule, using the existing
# 120-sector boot loader. It intentionally has no execution deadline.
packer = File.join(output, 'pack.rb')
File.write(packer, <<~'RUBY')
  boot, program, image = ARGV
  sector = File.binread(boot)
  payload = File.binread(program)
  abort 'invalid boot sector' unless sector.bytesize == 512 && sector.byteslice(510, 2) == "\x55\xaa".b
  abort 'payload exceeds boot loader read range' unless payload.bytesize <= 120 * 512
  File.binwrite(image, (sector + payload).ljust(1474560, "\0"))
RUBY

lanes = %w[O0 Oz].product(%w[tiny small], [0, 1]).map { |opt, model, enable| [opt, model, enable, 0] }
lanes << ['Oz', 'small', 1, 1]
results = []
lanes.each do |opt, model, enable, negative|
  sp = enable.zero? ? 0x200 : 0x10
  name = "#{opt}-#{model}-if#{enable}-negative#{negative}"
  lane = File.join(output, name)
  FileUtils.mkdir_p(lane)
  flags = [File.join(build, 'bin/clang'), '--target=ia16-none-elf', '-march=8086',
           "-mmemory-model=#{model}", "-#{opt}", '-ffreestanding', '-fno-builtin',
           '-fno-crash-diagnostics',
           '-fno-stack-protector', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables']
  definitions = ["-DENTRY_SP=#{sp}", '-DENTRY_FLAGS=0xe45', "-DENABLE_IF=#{enable}", "-DNEGATIVE=#{negative}"]
  start = File.join(source, 'start.S')
  entry = File.join(source, 'local-stack.c')
  script = File.join(source, 'runtime.ld')
  boot = File.join(source, 'boot.asm')
  File.write(File.join(lane, 'build.ninja'), <<~NINJA)
    rule start
      command = #{command(*flags, *definitions, '-c', start, '-o', 'start.o')}
    rule entry
      command = #{command(*flags, *definitions, '-std=gnu23', '-c', entry, '-o', 'entry.o')}
    rule link
      command = #{command(File.join(build, 'bin/ld.lld'), '-m', 'elf_ia16', '-T', script, '--oformat=binary', 'start.o', 'entry.o', '-o', 'program.bin')}
    rule boot
      command = #{command(ENV.fetch('NASM', 'nasm'), '-f', 'bin', boot, '-o', 'boot.bin')}
    rule image
      command = #{command(RbConfig.ruby, packer, 'boot.bin', 'program.bin', 'boot.img')}
    build start.o: start #{ninja_path(start)}
    build entry.o: entry #{ninja_path(entry)}
    build program.bin: link start.o entry.o | #{ninja_path(script)}
    build boot.bin: boot #{ninja_path(boot)}
    build boot.img: image boot.bin program.bin | #{ninja_path(packer)}
  NINJA
  run(File.join(lane, 'build.log'), 'ninja', '-C', lane, 'boot.img')
  image = File.join(lane, 'boot.img')
  expected = negative.zero? ? 33 : 35
  run(File.join(lane, 'qemu.log'), ENV.fetch('QEMU', 'qemu-system-i386'),
      '-m', '16', '-drive', "file=#{image},format=raw,if=floppy", '-boot', 'a',
      '-display', 'none', '-serial', 'none', '-monitor', 'none', '-no-reboot',
      '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04', expected: expected)
  results << { lane: name, exit: expected, image_sha256: Digest::SHA256.file(image).hexdigest }
  puts "PASS #{name}: guest exit #{expected}"
end
File.write(File.join(output, 'results.json'), JSON.pretty_generate(results) + "\n")
puts "PASS: #{results.size} raw-entry local-stack lanes"
