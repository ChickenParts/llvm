#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Execute an MZ parent and child under FreeDOS to verify bounded allocation.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'
require_relative 'check_mz'

abort 'usage: test_exec_maxalloc.rb CLANG LLD FREEDOS-IMAGE OUTPUT-DIRECTORY' unless ARGV.size == 4
clang, linker, freedos, output = ARGV.map { |path| File.expand_path(path) }
abort 'output must be under /mnt/build/llvm/' unless output.start_with?('/mnt/build/llvm/')
{ 'Clang' => clang, 'LLD' => linker, 'FreeDOS image' => freedos }.each do |name, path|
  abort "missing #{name}: #{path}" unless File.file?(path)
end

FileUtils.mkdir_p(output)
source_dir = __dir__
qemu = ENV.fetch('QEMU', 'qemu-system-i386')
assembler = ENV.fetch('NASM', 'nasm')
tools_dir = File.dirname(linker)

def run(label, output, command, expected: 0)
  stdout, stderr, status = Open3.capture3(*command)
  code = status.exitstatus
  File.write(File.join(output, "#{label}.log"),
             "$ #{Shellwords.join(command)}\n#{stdout}#{stderr}\n[exit #{code.inspect}]\n")
  abort "#{label} exited #{code.inspect}, expected #{expected}; see #{label}.log" unless code == expected
  [stdout, stderr]
end

def link_mz(clang, linker, source, output, maxalloc: nil)
  name = maxalloc || 'default'
  executable = File.join(output, "parent-#{name}.exe")
  command = [clang, '--target=ia16-pc-msdos', '-march=8086', '-mmemory-model=medium',
             '-ffreestanding', '-fno-stack-protector', '-nostdlib', '-fuse-ld=lld',
             "-B#{File.dirname(linker)}", '-Wl,-m,elf_ia16', '-Wl,--oformat=mz',
             '-Wl,-e,_start']
  command << "-Wl,--mz-maxalloc=#{maxalloc}" if maxalloc
  command.concat([source, '-o', executable])
  run("link-parent-#{name}", output, command)
  executable
end

def install_file(mcopy, image, host_file, dos_name, output, label)
  run(label, output, [mcopy, '-i', image, '-o', host_file, "::#{dos_name}"])
end

def make_disk(freedos, parent, child, cap_parent, fallback, output, label)
  directory = File.join(output, label)
  FileUtils.mkdir_p(directory)
  image = File.join(directory, 'freedos.img')
  FileUtils.cp(freedos, image)
  autoexec = File.join(directory, 'AUTOEXEC.BAT')
  File.binwrite(autoexec, "@ECHO OFF\r\nMZRUN.COM\r\nMZFAIL.COM\r\n")
  mcopy = ENV.fetch('MCOPY', 'mcopy')
  install_file(mcopy, image, cap_parent, 'MZRUN.COM', output,
               "#{label}-cap-parent-mcopy")
  install_file(mcopy, image, fallback, 'MZFAIL.COM', output,
               "#{label}-fallback-mcopy")
  install_file(mcopy, image, parent, 'MZTEST.EXE', output,
               "#{label}-parent-mcopy")
  install_file(mcopy, image, child, 'MZCHILD.EXE', output,
               "#{label}-child-mcopy")
  install_file(mcopy, image, autoexec, 'AUTOEXEC.BAT', output,
               "#{label}-autoexec-mcopy")
  image
end

def boot(label, qemu, image, output, expected_exit, expected_output)
  debug = File.join(output, "#{label}-debug.log")
  command = [qemu, '-machine', 'pc', '-m', '16', '-display', 'none', '-monitor', 'none',
             '-serial', 'none', '-no-reboot', '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
             '-debugcon', "file:#{debug}", '-global', 'isa-debugcon.iobase=0xe9',
             '-drive', "file=#{image},format=raw,if=floppy", '-boot', 'order=a']
  run("#{label}-qemu", output, command, expected: expected_exit)
  guest_output = File.file?(debug) ? File.binread(debug) : ''
  abort "#{label}: expected guest output #{expected_output.inspect}, got #{guest_output.inspect}" unless
    guest_output.include?(expected_output)
  puts "PASS #{label}: guest output #{guest_output.inspect}; QEMU exit #{expected_exit}"
  { 'exit' => expected_exit, 'guest_output' => guest_output,
    'disk_sha256' => Digest::SHA256.file(image).hexdigest }
end

child_source = File.join(source_dir, 'exec-child.S')
parent_source = File.join(source_dir, 'exec-parent.S')
child = File.join(output, 'child.exe')
run('link-child', output,
    [clang, '--target=ia16-pc-msdos', '-march=8086', '-mmemory-model=medium',
     '-ffreestanding', '-fno-stack-protector', '-nostdlib', '-fuse-ld=lld',
     "-B#{tools_dir}", '-Wl,-m,elf_ia16', '-Wl,--oformat=mz', '-Wl,-e,_start',
     child_source, '-o', child])

cap_parent = File.join(output, 'MZRUN.COM')
fallback = File.join(output, 'MZFAIL.COM')
run('assemble-cap-parent', output,
    [assembler, '-f', 'bin', File.join(source_dir, 'dos-parent.asm'), '-o', cap_parent])
run('assemble-fallback', output,
    [assembler, '-f', 'bin', File.join(source_dir, 'fallback.asm'), '-o', fallback])

default_parent = link_mz(clang, linker, parent_source, output)
minimum_parent = link_mz(clang, linker, parent_source, output, maxalloc: 'minimum')
default_header = MZRuntime::Header.parse(default_parent)
minimum_header = MZRuntime::Header.parse(minimum_parent)
abort 'default parent maxalloc is not 65535' unless default_header[:maxalloc] == 0xffff
abort 'minimum parent maxalloc does not equal minalloc' unless
  minimum_header[:maxalloc] == minimum_header[:minalloc]
abort 'test does not distinguish default and bounded allocation' unless
  default_header[:maxalloc] > minimum_header[:maxalloc]

default_disk = make_disk(freedos, default_parent, child, cap_parent, fallback, output, 'default')
minimum_disk = make_disk(freedos, minimum_parent, child, cap_parent, fallback, output, 'minimum')
results = {
  'default' => boot('default', qemu, default_disk, output, 35, 'PARENT-EXEC-NOMEM'),
  'minimum' => boot('minimum', qemu, minimum_disk, output, 33, 'PARENT-EXEC-PASS')
}
abort 'bounded child did not execute' unless
  results['minimum']['guest_output'].include?('CHILD-EXECUTED')
abort 'default parent did not fail from the low-memory control' unless
  results['default']['guest_output'].include?('CHILDFAIL')
File.write(File.join(output, 'results.json'), JSON.pretty_generate(results) + "\n")
puts "MZ EXEC allocation regression PASS: minalloc=#{minimum_header[:minalloc]}, maxalloc=#{minimum_header[:maxalloc]}"
