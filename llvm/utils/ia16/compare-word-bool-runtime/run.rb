#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'open3'
require 'shellwords'
require 'json'

abort 'usage: run.rb TOOLCHAIN OUTPUT' unless ARGV.size == 2
compiler, out = ARGV.map { |p| File.expand_path(p) }
root = File.expand_path(__dir__)
boot = File.expand_path('../interrupt-runtime', __dir__)
rows = []
%w[native lto].each do |mode|
  lane = File.join(out, mode)
  FileUtils.mkdir_p(lane)
  lto = mode == 'lto' ? '-flto' : ''
  File.write(File.join(lane, 'build.ninja'), <<~NINJA)
    rule cc
      command = #{compiler}/bin/clang --target=ia16-none-elf -march=8086 -mmemory-model=small -Oz -ffreestanding -mllvm -verify-machineinstrs #{lto} -c $in -o $out
    rule nasm
      command = nasm -f elf32 $in -o $out
    rule boot
      command = nasm -f bin $in -o $out
    rule link
      command = #{compiler}/bin/ld.lld -m elf_ia16 -plugin-opt=mcpu=8086 -T #{boot}/runtime.ld $in -o $out
    rule binary
      command = #{compiler}/bin/llvm-objcopy -O binary $in $out
    build compare.o: cc #{root}/compare.c
    build start.o: nasm #{root}/start.asm
    build boot.bin: boot #{boot}/boot.asm
    build runtime.elf: link start.o compare.o | #{boot}/runtime.ld
    build runtime.bin: binary runtime.elf
    default runtime.bin boot.bin
  NINJA
  log, status = Open3.capture2e('ninja', '-C', lane)
  File.write(File.join(lane, 'build.log'), log)
  abort log unless status.success?
  data = File.binread(File.join(lane, 'runtime.bin'))
  abort 'oversized payload' if data.bytesize > 8192
  img = File.join(lane, 'runtime.img')
  File.binwrite(img, (File.binread(File.join(lane, 'boot.bin')) + data).ljust(1474560, "\0"))
  args = [ENV.fetch('QEMU_I386', 'qemu-system-i386'), '-machine', 'pc', '-cpu', '486', '-m', '16M',
          '-display', 'none', '-serial', 'none', '-monitor', 'none', '-no-reboot',
          '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04', '-drive', "file=#{img},format=raw,if=floppy", '-boot', 'a']
  ownership = { command: args, state: 'running' }
  status = nil
  File.open(File.join(lane, 'qemu.log'), 'w') do |log|
    log.puts(args.shelljoin)
    log.flush
    pid = Process.spawn(*args, out: log, err: [:child, :out])
    ownership[:pid] = pid
    File.write(File.join(lane, 'guest-ownership.json'), JSON.pretty_generate(ownership))
    begin
      _, status = Process.wait2(pid)
    ensure
      unless status
        begin
          Process.kill('TERM', pid)
          Process.wait(pid)
        rescue Errno::ESRCH, Errno::ECHILD
        end
      end
      ownership[:state] = 'reaped'
      File.write(File.join(lane, 'guest-ownership.json'), JSON.pretty_generate(ownership))
    end
  end
  abort "#{mode}: guest exit #{status.exitstatus}" unless status.exitstatus == 33
  rows << { mode: mode, exit: status.exitstatus, pairs: 144, comparisons: 1296, payload_bytes: data.bytesize }
  puts "#{mode}: 1296 boolean and live-value checks passed"
end
File.write(File.join(out, 'results.json'), JSON.pretty_generate(rows) + "\n")
