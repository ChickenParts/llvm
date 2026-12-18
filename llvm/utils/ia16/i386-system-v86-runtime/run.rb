#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'

mode, output = ARGV
abort 'Usage: run.rb qemu|bochs BUILD_DIRECTORY' unless %w[qemu bochs].include?(mode) && output
Dir.chdir(output)
payload = File.binread('payload.bin')
abort 'Payload exceeds boot loader capacity' if payload.bytesize > 8192
File.binwrite('guest.img', (File.binread('boot.bin') + payload).ljust(1_474_560, "\0"))

if mode == 'qemu'
  argv = ['qemu-system-i386', '-name', 'llvm-i386-system-v86', '-cpu', ENV.fetch('QEMU_CPU', '486'),
          '-m', '16', '-boot', 'a', '-drive', 'file=guest.img,format=raw,if=floppy',
          '-display', 'none', '-no-reboot', '-serial', 'none', '-monitor', 'none',
          '-nic', 'none', '-debugcon', 'file:debugcon.log',
          '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04']
  if ENV['SHARED_V86'] == '1'
    argv += ['-chardev', 'null,id=irq5', '-device',
             'isa-serial,iobase=0x3e8,irq=5,chardev=irq5']
  end
  output_options = {out: 'qemu.log', err: [:child, :out]}
else
  File.write('bochsrc', <<~CONFIG)
    config_interface: textconfig
    display_library: nogui
    cpu: model=i386, count=1, ips=12000000, reset_on_triple_fault=0
    megs: 16
    romimage: file="/usr/share/bochs/BIOS-bochs-legacy"
    vgaromimage: file="/usr/share/bochs/VGABIOS-lgpl-latest.bin"
    floppya: 1_44=guest.img, status=inserted
    boot: floppy
    port_e9_hack: enabled=1
    log: bochs.log
    panic: action=fatal
    error: action=report
    info: action=report
    sound: driver=dummy
  CONFIG
  argv = ['bochs', '-q', '-f', 'bochsrc']
  output_options = {out: 'debugcon.log', err: [:child, :out]}
end
File.delete('debugcon.log') if File.exist?('debugcon.log')
pid = Process.spawn(*argv, in: File::NULL, **output_options)
ownership = {pid: pid, command: argv}
File.write('ownership.json', JSON.generate(ownership.merge(state: 'running')))
begin
  if mode == 'qemu'
    status = Process.wait2(pid).last
    abort "QEMU exit #{status.exitstatus}" unless status.exitstatus == 1
  else
    until File.binread('debugcon.log').match?(/I386_SYSTEM_V86_(PASS|FAIL)/)
      abort 'Bochs exited before the result' if Process.waitpid(pid, Process::WNOHANG)
      sleep 0.05
    end
  end
ensure
  if mode == 'bochs'
    begin
      Process.kill('TERM', pid)
      Process.waitpid(pid)
    rescue Errno::ESRCH, Errno::ECHILD
    end
  end
  File.write('ownership.json', JSON.generate(ownership.merge(state: 'reaped')))
end
abort 'Missing success marker' unless File.binread('debugcon.log').include?('I386_SYSTEM_V86_PASS')
puts "#{mode}: I386_SYSTEM_V86_PASS #{Digest::SHA256.file('payload.bin').hexdigest}"
