#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'

def executable_path(name)
  candidates = if name.include?(File::SEPARATOR)
                 [name]
               else
                 ENV.fetch('PATH').split(File::PATH_SEPARATOR).map do |dir|
                   File.join(dir, name)
                 end
               end
  path = candidates.find { |candidate| File.file?(candidate) && File.executable?(candidate) }
  abort "Unable to find executable #{name}" unless path
  File.realpath(path)
end

build_only = ARGV.delete('--build-only')
stack16 = !!ARGV.delete('--stack16')
bochs_model = ARGV.delete('--bochs')
exception = !!ARGV.delete('--exception')
mixed_debug = !!ARGV.delete('--mixed-debug')
far_return = !!ARGV.delete('--far-return')
abort 'Choose only one guest profile' if
  [stack16, exception, mixed_debug, far_return].count(true) > 1
bochs_model ||= mixed_debug
ia16_client = stack16 || exception
abort 'Usage: run.rb [--build-only] [--stack16 | --exception | --mixed-debug | --far-return] [--bochs] TOOLCHAIN DOS_FLOPPY NEW_OUTPUT' unless ARGV.size == 3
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
client = case
         when exception then 'client_exception.c'
         when stack16 then 'client16.c'
         when mixed_debug then 'client_debug.c'
         else 'client.c'
         end
source_names = ['monitor.c', client, 'gate.c', 'layout.h', 'runtime.ld', 'run.rb']
source_names.concat(%w[far_return_test.c far_return_probe.S]) if far_return
sources = source_names.to_h do |name|
  [name, File.join(__dir__, name)]
end
finish_dir = File.join(__dir__, '../owned-interrupt32-runtime')
finish, finish_ld = %w[finish.c finish.ld].map { |name| File.realpath(File.join(finish_dir, name)) }
emulator = bochs_model ? ENV.fetch('BOCHS_BIN', 'bochs') : ENV.fetch('QEMU_BIN', 'qemu-system-i386')
host_tools = %w[ninja mcopy].map { |name| executable_path(name) }
emulator_path = executable_path(emulator)
bochs_bios = if bochs_model
               share = ENV.fetch('BOCHS_SHARE', '/usr/share/bochs')
               %w[BIOS-bochs-legacy VGABIOS-lgpl-latest.bin].map do |name|
                 File.realpath(File.join(share, name))
               end
             else
               []
             end
inputs = [clang, ld, objdump, image, finish, finish_ld, *headers, *sources.values,
          *host_tools, emulator_path, *bochs_bios].to_h do |name|
  [name, Digest::SHA256.file(name).hexdigest]
end
common = [clang, '-std=gnu23', '-ffreestanding', '-fno-builtin', '-fno-pic', '-fno-pie',
          '-fno-stack-protector', '-fno-asynchronous-unwind-tables', '-Werror',
          '-nostdinc', "-I#{inc}", '-O2', '-march=i386',
          "-DCPL3_STACK16=#{stack16 ? 1 : 0}", "-DCPL3_EXCEPTION=#{exception ? 1 : 0}",
          "-DCPL3_MIXED_DEBUG=#{mixed_debug ? 1 : 0}",
          "-DCPL3_FAR_RETURN=#{far_return ? 1 : 0}"]
ia16 = Shellwords.join(common + %w[--target=ia16-pc-msdos -mmemory-model=tiny])
i386 = Shellwords.join(common + %w[--target=i386-unknown-none-elf -mgeneral-regs-only -fomit-frame-pointer])
assembler = Shellwords.join([clang, '--target=i386-unknown-none-elf', '-march=i386', '-c'])
probe_objects = ['monitor.o', 'client.o', 'gate.o']
probe_objects.concat(%w[far_return_test.o far_return_probe.o]) if far_return
far_return_build = if far_return
                     <<~NINJA
                       build far_return_test.o: i386 #{sources.fetch('far_return_test.c')} | #{sources.fetch('layout.h')}
                       build far_return_probe.o: i386_asm #{sources.fetch('far_return_probe.S')}
                     NINJA
                   else
                     ''
                   end
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  rule ia16
    command = #{ia16} -c $in -o $out
  rule i386
    command = #{i386} -c $in -o $out
  rule i386_asm
    command = #{assembler} $in -o $out
  rule link
    command = #{ld} -m elf_ia16 $opts --oformat=binary -T $script -Map=$out.map $in -o $out
  build monitor.o: ia16 #{sources.fetch('monitor.c')} | #{sources.fetch('layout.h')}
  build client.o: #{ia16_client ? "ia16" : "i386"} #{sources.fetch(client)} | #{sources.fetch('layout.h')}
  build gate.o: i386 #{sources.fetch('gate.c')} | #{sources.fetch('layout.h')}
  #{far_return_build.rstrip}
  build PROBE.COM: link #{probe_objects.join(' ')} | #{sources.fetch('runtime.ld')}
    script = #{sources.fetch('runtime.ld')}
    opts = #{ia16_client ? "--defsym=stack16=1" : ""}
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
guest_artifacts = {
  guest_disk_sha256: Digest::SHA256.file(disk).hexdigest,
  probe_com_sha256: Digest::SHA256.file(File.join(out, 'PROBE.COM')).hexdigest,
  pass_com_sha256: Digest::SHA256.file(File.join(out, 'PASS.COM')).hexdigest
}
debugcon = File.join(out, 'debugcon.log')
if bochs_model
  bochs = ENV.fetch('BOCHS_BIN', 'bochs')
  bios_dir = ENV.fetch('BOCHS_SHARE', '/usr/share/bochs')
  config = File.join(out, 'bochsrc')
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
  command = [bochs, '-q', '-f', config]
  pid = Process.spawn(*command, chdir: out, out: debugcon, err: [:child, :out])
  receipt = { inputs: inputs, artifacts: guest_artifacts, command: command, pid: pid,
              passed: false }
  reaped = false
  begin
    loop do
      markers = File.read(debugcon)
      abort 'Bochs guest reported a failed assertion' if markers.include?('CPL3_GUEST_FAIL')
      if markers.include?('CPL3_DOS_RECOVERY') && markers.include?('DOS_SENTINEL')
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
  if mixed_debug
    puts 'PASS one mixed-CPL #DB gate for execute, data and single-step on Bochs i386'
    exit
  end
  profile = if exception
              'error-code gate'
            elsif stack16
              '16-bit stack'
            elsif far_return
              'IOPL0 LCALL/RETF leaf'
            else
              '32-bit stack'
            end
  puts "PASS CPL3 #{profile} on Bochs i386"
  exit
end

trace = File.join(out, 'qemu-int.log')
receipt_file = File.join(out, 'receipt.json')
command = [ENV.fetch('QEMU_BIN', 'qemu-system-i386'), '-name', "llvm-cpl3-#{Process.pid}",
           '-machine', 'pc', '-cpu', '486', '-m', '16M', '-display', 'none', '-serial', 'none',
           '-monitor', 'none', '-nic', 'none', '-no-reboot', '-boot', 'a',
           '-drive', "file=#{disk},format=raw,if=floppy",
           '-debugcon', "file:#{debugcon}", '-global', 'isa-debugcon.iobase=0xe9',
           '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04', '-d', 'int', '-D', trace]
pid = Process.spawn(*command, out: File.join(out, 'qemu.log'), err: [:child, :out])
receipt = { inputs: inputs, artifacts: guest_artifacts, command: command, pid: pid,
            exited: false }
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
trace_events = File.read(trace).split(/(?=^\s*\d+: v=)/)
if exception
  faults = trace_events.filter_map do |event|
    event[/\A\s*\d+: v=(0[bd] e=[0-9a-f]{4})[^\n]*cpl=3\s+IP=002b:/i, 1]
  end
  abort "Expected real #GP, #GP, #NP frames, saw #{faults.inspect}" unless
    faults == ['0d e=0000', '0d e=0000', '0b e=0058']
end
events = trace_events.select do |event|
  event.match?(/\A\s*\d+: v=31\s[^\n]*cpl=3\s+IP=002b:/i)
end
event_count = exception ? 2 : stack16 ? 3 : 4
abort "Expected #{event_count} actual CPL3 INT31 entries, found #{events.size}" unless events.size == event_count
hardware_esps = events.map do |event|
  ds_base = event[/^DS\s*=0033\s+([0-9a-f]{8})/i, 1]
  ss_base = event[/^SS\s*=003b\s+([0-9a-f]{8})/i, 1]
  abort 'Unexpected client segment bases or inactive TSS' unless
    ds_base && ss_base && (ia16_client || ds_base != ss_base) && event.match?(/^TR\s*=0050\s/i)
  if stack16
    abort 'Expected CS.D=0 and SS.B=0' unless
      event.match?(/^CS =002b .* CS16 /i) && event.match?(/^SS =003b [0-9a-f]{8} [0-9a-f]{8} 00[0-3][0-9a-f]f300\b/i)
  end
  event[/\bESP=([0-9a-f]{8})\b/i, 1]
end
saved_esps = markers[/CPL3_SAVED_ESP((?: [0-9a-f]{8}){#{event_count}})/i, 1]
abort 'Handler snapshot did not match hardware client ESP' unless
  saved_esps && saved_esps.split == hardware_esps
if stack16
  abort 'Lost high ESP in a 16-bit stack transition' unless hardware_esps.all? { |esp| esp.start_with?('a5c3') }
  puts 'PASS CPL3 16-bit stack launch, two normal INT31 returns and DOS recovery'
elsif exception
  puts 'PASS CPL3 CLI/STI and selector-error return, then DOS recovery'
elsif far_return
  puts 'PASS CPL3 IOPL0 LCALL/RETF AL=0/1, GPR/flags/segments/ESP and DOS recovery'
else
  puts 'PASS CPL3 INT31 return, callback IRETD and terminal DOS recovery'
end
