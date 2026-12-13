#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'digest'
require 'json'
def run_guest(args, **options)
  pid = Process.spawn(*args, in: File::NULL, **options)
  record = {pid: pid, command: args}
  File.write('ownership.json', JSON.generate(record.merge(state: 'running')))
  begin
    yield pid if block_given?
  ensure
    if block_given?
      begin
        Process.kill('TERM', pid)
      rescue Errno::ESRCH
        # The guest may have stopped by itself.
      end
    end
    status = Process.wait2(pid).last rescue nil
    File.write('ownership.json', JSON.generate(record.merge(state: 'reaped')))
  end
  status
end

mode, image = ARGV
abort 'Usage: ruby run.rb qemu|bochs file.com' unless %w[qemu bochs].include?(mode) && image
image = File.realpath(image)
base = File.realpath(ENV.fetch('IA16_GUEST_BASE'))
test_dir = File.expand_path("#{mode}-#{File.basename(image, '.COM')}-#{Process.pid}", File.dirname(image))
FileUtils.mkdir(test_dir)
Dir.chdir(test_dir) do
  disk = 'guest.img'
  FileUtils.cp(base, disk)
  File.write('autoexec.bat', "@ECHO OFF\r\nISSUE431.COM\r\n")
  abort 'Could not stage COM' unless system('mcopy', '-o', '-i', disk, image, '::ISSUE431.COM')
  abort 'Could not stage AUTOEXEC' unless system('mcopy', '-o', '-i', disk, 'autoexec.bat', '::AUTOEXEC.BAT')
  if mode == 'qemu'
    args = ['qemu-system-i386', '-name', "llvm-431-#{Process.pid}", '-cpu', '486', '-m', '16',
           '-display', 'none', '-serial', 'none', '-monitor', 'none', '-no-reboot', '-boot', 'a',
           '-nic', 'none', '-drive', "file=#{disk},format=raw,if=floppy",
           '-debugcon', 'file:debugcon.log', '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04']
    status = run_guest(args)
    abort "QEMU exit #{status.exitstatus}" unless status.exitstatus == 1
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
    run_guest(['bochs', '-q', '-f', 'bochsrc'],
              out: 'debugcon.log', err: [:child, :out]) do |pid|
      until File.binread('debugcon.log').match?(/ISSUE431_(PASS|FAIL)/)
        abort 'Bochs exited early' if Process.waitpid(pid, Process::WNOHANG)
        sleep 0.05
      end
    end
  end
  abort 'Missing success marker' unless File.binread('debugcon.log').scan('ISSUE431_PASS').length == 1
  puts "#{mode}: ISSUE431_PASS #{Digest::SHA256.file(image).hexdigest} #{test_dir}"
end
