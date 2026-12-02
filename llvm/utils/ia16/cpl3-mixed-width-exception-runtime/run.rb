#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'

bochs = !!ARGV.delete('--bochs')
build_only = !!ARGV.delete('--build-only')
abort 'Usage: run.rb [--bochs] [--build-only] TOOLCHAIN DOS_FLOPPY NEW_OUTPUT' unless ARGV.size == 3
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
sources = %w[monitor.c client.c stack_switch.S gate.c layout.h runtime.ld finish.c finish.ld run.rb README.md].to_h do |name|
  [name, File.join(__dir__, name)]
end
inputs = [clang, ld, objdump, image, *headers, *sources.values].to_h do |name|
  [name, Digest::SHA256.file(name).hexdigest]
end

common = [clang, '-std=gnu23', '-ffreestanding', '-fno-builtin', '-fno-pic', '-fno-pie',
          '-fno-stack-protector', '-fno-asynchronous-unwind-tables', '-Werror',
          '-nostdinc', "-I#{inc}", '-O2', '-march=i386']
ia16 = Shellwords.join(common + %w[--target=ia16-pc-msdos -mmemory-model=tiny])
ia16asm = Shellwords.join([clang, '--target=ia16-pc-msdos', '-march=i386', '-x', 'assembler'])
i386 = Shellwords.join(common + %w[--target=i386-unknown-none-elf -mgeneral-regs-only -fomit-frame-pointer])
link = Shellwords.join([ld, '-m', 'elf_ia16', '--defsym=stack16=1', '--oformat=binary'])
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  rule ia16
    command = #{ia16} -c $in -o $out
  rule ia16asm
    command = #{ia16asm} -c $in -o $out
  rule i386
    command = #{i386} -c $in -o $out
  rule link
    command = #{link} -T $script -Map=$out.map $in -o $out
  build monitor.o: ia16 #{sources.fetch('monitor.c')} | #{sources.fetch('layout.h')}
  build client.o: ia16 #{sources.fetch('client.c')} | #{sources.fetch('layout.h')}
  build stack_switch.o: ia16asm #{sources.fetch('stack_switch.S')}
  build gate.o: i386 #{sources.fetch('gate.c')} | #{sources.fetch('layout.h')}
  build PROBE.COM: link monitor.o client.o stack_switch.o gate.o | #{sources.fetch('runtime.ld')}
    script = #{sources.fetch('runtime.ld')}
  build finish.o: ia16 #{sources.fetch('finish.c')}
  build PASS.COM: link finish.o | #{sources.fetch('finish.ld')}
    script = #{sources.fetch('finish.ld')}
NINJA
abort 'Ninja build failed' unless system('ninja', '-C', out, 'PROBE.COM', 'PASS.COM')

gate_dump, status = Open3.capture2(objdump, '-d', File.join(out, 'gate.o'))
abort 'Provider object did not disassemble' unless status.success?
abort 'Provider object is missing LSS or IRETD' unless gate_dump.match?(/\blssl?\b/) && gate_dump.match?(/\biretl?\b/)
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

if bochs
  config = File.join(out, 'bochsrc')
  bios_dir = ENV.fetch('BOCHS_SHARE', '/usr/share/bochs')
  File.write(config, <<~BOCHS)
    config_interface: textconfig
    display_library: nogui
    cpu: model=i386, count=1, ips=12000000, reset_on_triple_fault=0
    megs: 16
    romimage: file="#{bios_dir}/BIOS-bochs-legacy"
    vgaromimage: file="#{bios_dir}/VGABIOS-lgpl-latest.bin"
    floppya: 1_44=guest.img, status=inserted
    boot: floppy
    port_e9_hack: enabled=1
    log: bochs.log
    panic: action=fatal
    error: action=report
    info: action=report
    sound: driver=dummy
  BOCHS
  command = [ENV.fetch('BOCHS_BIN', 'bochs'), '-q', '-f', config]
  debugcon = File.join(out, 'debugcon.log')
  pid = Process.spawn(*command, chdir: out, out: debugcon, err: [:child, :out])
  receipt = { inputs: inputs, command: command, pid: pid, passed: false }
  reaped = false
  begin
    loop do
      markers = File.read(debugcon)
      abort 'Bochs mixed-width guest failed' if markers.include?('MIXED_STACK_FAIL')
      if markers.include?('MIXED_STACK_SEQUENCE_PASS') && markers.include?('MIXED_DOS_RECOVERY') && markers.include?('DOS_SENTINEL')
        receipt[:passed] = true
        break
      end
      if Process.waitpid2(pid, Process::WNOHANG)
        reaped = true
        abort 'Bochs exited before the DOS sentinel'
      end
      sleep 0.01
    end
  ensure
    unless reaped
      begin
        Process.kill('TERM', pid)
        Process.wait(pid)
      rescue Errno::ESRCH, Errno::ECHILD
      end
    end
    File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))
  end
else
  trace = File.join(out, 'qemu-int.log')
  debugcon = File.join(out, 'debugcon.log')
  command = [ENV.fetch('QEMU_BIN', 'qemu-system-i386'), '-name', "llvm-cpl3-mixed-#{Process.pid}",
             '-machine', 'pc', '-cpu', '486', '-m', '16M', '-display', 'none', '-serial', 'none',
             '-monitor', 'none', '-nic', 'none', '-no-reboot', '-boot', 'a',
             '-drive', "file=#{disk},format=raw,if=floppy", '-debugcon', "file:#{debugcon}",
             '-global', 'isa-debugcon.iobase=0xe9', '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
             '-d', 'int', '-D', trace]
  pid = Process.spawn(*command, out: File.join(out, 'qemu.log'), err: [:child, :out])
  receipt = { inputs: inputs, command: command, pid: pid, exited: false }
  File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))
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
    File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))
  end
  abort "QEMU guest failed (#{receipt[:exit_status]})" unless receipt[:exit_status] == 1
end

markers = File.read(File.join(out, 'debugcon.log'))
abort 'Missing mixed-width completion or DOS sentinel' unless
  %w[MIXED_STACK_SEQUENCE_PASS MIXED_DOS_RECOVERY DOS_SENTINEL].all? { |marker| markers.include?(marker) }
records = markers.scan(/MIXED_FAULT_([0-2]) ss=([0-9a-f]{8}) esp=([0-9a-f]{8}) error=([0-9a-f]{8}) eip=([0-9a-f]{8})/i)
abort "Unexpected fault records: #{records.inspect}" unless records.size == 3
abort "Wrong SS/error sequence: #{records.inspect}" unless
  records.map { |record| [record[1].downcase, record[3].downcase] } ==
    [['0000003b', '00000000'], ['0000006b', '00000060'], ['0000003b', '00000000']]
abort "B=0 full ESP sentinel was lost: #{records.inspect}" unless records[1][2].downcase.start_with?('a5c3')
abort "B=1 ESP high half was unexpected: #{records.inspect}" unless
  records.values_at(0, 2).all? { |record| record[2].to_i(16) < 0x10000 }

if File.file?(File.join(out, 'qemu-int.log'))
  events = File.read(File.join(out, 'qemu-int.log')).lines
  faults = events.filter_map do |line|
    match = line.match(/^\s*\d+: v=(0[bd]) e=([0-9a-f]{4}).*cpl=3/i)
    [match[1], match[2]] if match
  end
  expected = [['0d', '0000'], ['0b', '0060'], ['0d', '0000']]
  abort "QEMU interrupt trace differs: #{faults.inspect}" unless faults == expected
end

File.write(File.join(out, 'summary.txt'), "#{records.map { |r| "#{r[0]} SS=#{r[1]} ESP=#{r[2]} error=#{r[3]} EIP=#{r[4]}" }.join("\n")}\n")
puts "PASS one #GP/#NP gate across CPL3 B=1 -> B=0 -> B=1 on #{bochs ? 'Bochs i386' : 'QEMU 486'}; DOS sentinel observed"
