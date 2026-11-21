#!/usr/bin/env ruby
require 'digest'
require 'fileutils'
require 'open3'
require 'rbconfig'
require 'shellwords'
require 'json'

abort "Usage: #{$PROGRAM_NAME} FRONTEND FIXED_LLC NEW-OUTPUT-DIRECTORY" unless ARGV.size == 3
frontend, llc, output = ARGV.map { |path| File.expand_path(path) }
abort "Output directory already exists: #{output}" if File.exist?(output)
FileUtils.mkdir_p(output)
source = __dir__

Process.setrlimit(:CORE, 0)

def run(log, *args, expected: 0)
  stdout = stderr = status = nil
  if File.basename(args.first).start_with?('qemu-system-')
    ownership = {command: args, state: 'starting'}
    Open3.popen3(*args) do |input, output, error, waiter|
      input.close
      ownership[:pid] = waiter.pid
      ownership[:state] = 'running'
      File.write(log + '.guest.json', JSON.pretty_generate(ownership) + "\n")
      begin
        error_reader = Thread.new { error.read }
        stdout = output.read
        stderr = error_reader.value
        status = waiter.value
      ensure
        if waiter.alive?
          Process.kill('TERM', waiter.pid)
          waiter.join
        end
        ownership[:state] = 'reaped'
        File.write(log + '.guest.json', JSON.pretty_generate(ownership) + "\n")
      end
    end
  else
    stdout, stderr, status = Open3.capture3(*args)
  end
  File.write(log, "$ #{args.shelljoin}\n#{stdout}#{stderr}\nexit: #{status.exitstatus.inspect}\n")
  accepted = Array(expected)
  abort "Unexpected exit #{status.exitstatus.inspect}; see #{log}" unless accepted.include?(status.exitstatus)
  status.exitstatus
end

packer = File.join(output, 'pack.rb')
File.write(packer, <<~'RUBY')
  boot, program, image = ARGV
  sector = File.binread(boot)
  payload = File.binread(program)
  abort 'invalid boot sector' unless sector.bytesize == 512 && sector.byteslice(510, 2) == "\x55\xaa".b
  abort 'payload exceeds boot loader read range' unless payload.bytesize <= 120 * 512
  File.binwrite(image, (sector + payload).ljust(1474560, "\0"))
RUBY

flags = ['--target=ia16-none-elf', '-march=8086', '-mmemory-model=small',
         '-std=gnu23', '-Oz', '-ffreestanding', '-fno-builtin',
         '-fno-stack-protector', '-fno-unwind-tables',
         '-fno-asynchronous-unwind-tables']
boot = File.join(source, 'boot.asm')
start = File.join(source, 'start.S')
script = File.join(source, 'runtime.ld')
entry = File.join(source, 'entry.c')

lanes = [
  ['baseline', frontend, false, [33, 35]],
  ['fixed', frontend, true, 33]
]
lanes.each do |name, cc, use_llc, expected|
  lane = File.join(output, name)
  FileUtils.mkdir_p(lane)
  start_obj = File.join(lane, 'start.o')
  entry_obj = File.join(lane, 'entry.o')
  run(File.join(lane, 'start.log'), cc, *flags, '-c', start, '-o', start_obj)
  if use_llc
    ir = File.join(lane, 'entry.ll')
    run(File.join(lane, 'frontend.log'), cc, *flags, '-emit-llvm', '-S', entry, '-o', ir)
    run(File.join(lane, 'backend.log'), llc, '-O=2', '-verify-machineinstrs',
        '-filetype=obj', ir, '-o', entry_obj)
  else
    run(File.join(lane, 'frontend.log'), cc, *flags, '-c', entry, '-o', entry_obj)
  end

  program = File.join(lane, 'program.bin')
  run(File.join(lane, 'link.log'), File.join(File.dirname(cc), 'ld.lld'),
      '-m', 'elf_ia16', '-T', script, '--oformat=binary', start_obj, entry_obj,
      '-o', program)
  boot_bin = File.join(lane, 'boot.bin')
  run(File.join(lane, 'boot.log'), ENV.fetch('NASM', 'nasm'), '-f', 'bin', boot,
      '-o', boot_bin)
  image = File.join(lane, 'guest.img')
  run(File.join(lane, 'pack.log'), RbConfig.ruby, packer, boot_bin, program, image)
  guest_exit = run(File.join(lane, 'qemu.log'), ENV.fetch('QEMU', 'qemu-system-i386'),
      '-m', '16', '-drive', "file=#{image},format=raw,if=floppy", '-boot', 'a',
      '-display', 'none', '-serial', 'none', '-monitor', 'none', '-no-reboot',
      '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04', expected: expected)
  puts "PASS #{name}: guest exit #{guest_exit}, image sha256 #{Digest::SHA256.file(image).hexdigest}"
end
