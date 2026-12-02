#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'

build_only = ARGV.delete('--build-only')
abort 'Usage: run.rb [--build-only] TOOLCHAIN DOS_FLOPPY NEW_OUTPUT' unless ARGV.size == 3
toolchain, image, out = ARGV.map { |arg| File.expand_path(arg) }
root = File.realpath(File.join(__dir__, '../../../..'))
abort 'Paths with whitespace are unsupported' if [root, toolchain, image, out].any? { |p| p.match?(/\s/) }
Dir.mkdir(out)
clang = File.join(toolchain, 'bin/clang')
ld = File.join(toolchain, 'bin/ld.lld')
objdump = File.join(toolchain, 'bin/llvm-objdump')
resource, status = Open3.capture2(clang, '-print-resource-dir')
abort 'Unable to locate Clang resources' unless status.success?
inc = File.join(resource.strip, 'include')
headers = %w[ia16intrin.h x86contextintrin.h x86interruptintrin.h].map do |name|
  installed = File.join(inc, name)
  source = File.join(root, 'clang/lib/Headers', name)
  abort "Installed #{name} differs from source" unless FileUtils.compare_file(installed, source)
  installed
end
sources = %w[monitor.c client.c gate.c layout.h runtime.ld run.rb].to_h do |name|
  [name, File.join(__dir__, name)]
end
finish_dir = File.join(__dir__, '../owned-interrupt32-runtime')
finish, finish_ld = %w[finish.c finish.ld].map { |name| File.realpath(File.join(finish_dir, name)) }
inputs = [clang, ld, objdump, image, finish, finish_ld, *headers, *sources.values].to_h do |name|
  [name, Digest::SHA256.file(name).hexdigest]
end
common = [clang, '-std=gnu23', '-ffreestanding', '-fno-builtin', '-fno-pic', '-fno-pie',
          '-fno-stack-protector', '-fno-asynchronous-unwind-tables', '-Werror',
          '-nostdinc', "-I#{inc}", '-O2', '-march=i386']
ia16 = Shellwords.join(common + %w[--target=ia16-pc-msdos -mmemory-model=tiny])
i386 = Shellwords.join(common + %w[--target=i386-unknown-none-elf -mgeneral-regs-only -fomit-frame-pointer])
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  rule ia16
    command = #{ia16} -c $in -o $out
  rule i386
    command = #{i386} -c $in -o $out
  rule link
    command = #{ld} -m elf_ia16 --oformat=binary -T $script -Map=$out.map $in -o $out
  build monitor.o: ia16 #{sources.fetch('monitor.c')} | #{sources.fetch('layout.h')}
  build client.o: i386 #{sources.fetch('client.c')} | #{sources.fetch('layout.h')}
  build gate.o: i386 #{sources.fetch('gate.c')} | #{sources.fetch('layout.h')}
  build PROBE.COM: link monitor.o client.o gate.o | #{sources.fetch('runtime.ld')}
    script = #{sources.fetch('runtime.ld')}
  build finish.o: ia16 #{finish}
  build PASS.COM: link finish.o | #{finish_ld}
    script = #{finish_ld}
NINJA
abort 'Ninja build failed' unless system('ninja', '-C', out, 'PROBE.COM', 'PASS.COM')
gate_dump, status = Open3.capture2(objdump, '-d', File.join(out, 'gate.o'))
abort 'Provider is missing LTR, STR or IRETD' unless status.success? &&
  [/\bltrw?\b/, /\bstrw?\b/, /\biret[ld]?\b/].all? { |instruction| gate_dump.match?(instruction) }
File.write(File.join(out, 'gate.dis'), gate_dump)
exit if build_only

disk = File.join(out, 'guest.img')
FileUtils.cp(image, disk)
batch = File.join(out, 'AUTOEXEC.BAT')
File.binwrite(batch, "@ECHO OFF\r\nPROBE.COM\r\nPASS.COM\r\n")
{'PROBE.COM' => File.join(out, 'PROBE.COM'), 'PASS.COM' => File.join(out, 'PASS.COM'),
 'AUTOEXEC.BAT' => batch, 'FDAUTO.BAT' => batch}.each do |name, file|
  abort "mcopy #{name} failed" unless system('mcopy', '-o', '-i', disk, file, "::#{name}")
end
debugcon = File.join(out, 'debugcon.log')
trace = File.join(out, 'qemu-int.log')
receipt_file = File.join(out, 'receipt.json')
command = [ENV.fetch('QEMU_BIN', 'qemu-system-i386'), '-name', "llvm-cpl3-#{Process.pid}",
           '-machine', 'pc', '-cpu', '486', '-m', '16M', '-display', 'none', '-serial', 'none',
           '-monitor', 'none', '-nic', 'none', '-no-reboot', '-boot', 'a',
           '-drive', "file=#{disk},format=raw,if=floppy",
           '-debugcon', "file:#{debugcon}", '-global', 'isa-debugcon.iobase=0xe9',
           '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04', '-d', 'int', '-D', trace]
pid = Process.spawn(*command, out: File.join(out, 'qemu.log'), err: [:child, :out])
receipt = { inputs: inputs, command: command, pid: pid, exited: false }
File.write(receipt_file, JSON.pretty_generate(receipt))
begin
  _, status = Process.wait2(pid)
  receipt[:exit_status] = status.exitstatus
  receipt[:exited] = true
ensure
  unless receipt[:exited]
    begin
      Process.kill('TERM', pid)
      Process.wait(pid)
    rescue Errno::ESRCH, Errno::ECHILD
    end
  end
  File.write(receipt_file, JSON.pretty_generate(receipt))
end
abort "Guest did not exit through DOS sentinel (#{receipt[:exit_status]})" unless receipt[:exit_status] == 1
markers = File.read(debugcon)
abort 'Missing DOS recovery or batch sentinel' unless
  %w[CPL3_DOS_RECOVERY DOS_SENTINEL].all? { |marker| markers.include?(marker) }
events = File.read(trace).split(/(?=^\s*\d+: v=)/).select do |event|
  event.match?(/\A\s*\d+: v=31\s[^\n]*cpl=3\s+IP=002b:/i)
end
abort "Expected four actual CPL3 INT31 entries, found #{events.size}" unless events.size == 4
hardware_esps = events.map do |event|
  ds_base = event[/^DS\s*=0033\s+([0-9a-f]{8})/i, 1]
  ss_base = event[/^SS\s*=003b\s+([0-9a-f]{8})/i, 1]
  abort 'Expected distinct client segment bases and an active TSS' unless
    ds_base && ss_base && ds_base != ss_base && event.match?(/^TR\s*=0050\s/i)
  event[/\bESP=([0-9a-f]{8})\b/i, 1]
end
saved_esps = markers[/CPL3_SAVED_ESP((?: [0-9a-f]{8}){4})/i, 1]
abort 'Handler snapshot did not match hardware client ESP' unless
  saved_esps && saved_esps.split == hardware_esps
puts 'PASS CPL3 INT31 return, callback IRETD and terminal DOS recovery'
