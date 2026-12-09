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
mixed_stack = !!ARGV.delete('--mixed-stack')
bochs_model = ARGV.delete('--bochs')
exception = !!ARGV.delete('--exception')
resume_ac_arg = ARGV.find { |arg| arg.start_with?('--resume-ac=') }
ARGV.delete(resume_ac_arg) if resume_ac_arg
resume_ac = resume_ac_arg &&
  File.realpath(resume_ac_arg.delete_prefix('--resume-ac='))
mixed_debug = !!ARGV.delete('--mixed-debug')
chain = !!ARGV.delete('--chain')
vector_table = !!ARGV.delete('--vector-table')
far_return = !!ARGV.delete('--far-return')
far_handler = !!ARGV.delete('--far-handler')
segment_access = !!ARGV.delete('--segment-access')
exact_alloca = !!ARGV.delete('--exact-alloca')
wrong_error = !!ARGV.delete('--wrong-error')
opt_level_arg = ARGV.find { |arg| arg.start_with?('--opt-level=') }
opt_level = opt_level_arg&.split('=', 2)&.last
ARGV.delete(opt_level_arg) if opt_level_arg
opt_level ||= 'O2'
abort '--opt-level must be O0, O2 or Oz' unless %w[O0 O2 Oz].include?(opt_level)
abort '--opt-level is only supported with --far-handler' if opt_level_arg && !far_handler
abort 'Choose only one guest profile' if [exception, !!resume_ac, mixed_debug, chain, vector_table, far_return, far_handler, segment_access, exact_alloca].count(true) > 1
abort 'Segment-access and exact-alloca use the ordinary 32-bit stack profile' if (segment_access || exact_alloca) && stack16
abort '--mixed-stack requires --vector-table and already selects the alias' if mixed_stack && (!vector_table || stack16)
abort '--stack16 is unavailable for the mixed debug and far return profiles' if stack16 && (mixed_debug || far_return || far_handler)
abort 'Wrong-error control requires the exception profile' if wrong_error && !exception
stack16 ||= mixed_stack
exception ||= !!resume_ac
bochs_model ||= !!resume_ac
bochs_model ||= mixed_debug
ia16_client = stack16 || exception
abort 'Usage: run.rb [--build-only] [--stack16] [--exception [--wrong-error]] [--resume-ac=ENABLEAM.COM] [--mixed-debug] [--chain] [--vector-table [--mixed-stack]] [--far-return] [--far-handler [--opt-level=O0|O2|Oz]] [--segment-access] [--exact-alloca] [--bochs] TOOLCHAIN DOS_FLOPPY NEW_OUTPUT' unless ARGV.size == 3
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
header_names = %w[ia16intrin.h x86contextintrin.h x86interruptintrin.h]
header_names << 'x86systemintrin.h' if vector_table
headers = header_names.map do |name|
  installed = File.join(inc, name)
  source = File.join(root, 'clang/lib/Headers', name)
  abort "Installed #{name} differs from source" unless FileUtils.compare_file(installed, source)
  installed
end
client = case
         when vector_table then 'client_vector.c'
         when far_handler then 'client_far_handler.c'
         when resume_ac then 'client_alignment.c'
         when chain then 'client_chain.c'
         when exception then 'client_exception.c'
         when stack16 then 'client16.c'
         when mixed_debug then 'client_debug.c'
         else 'client.c'
         end
source_names = ['monitor.c', client, 'gate.c', 'layout.h', 'runtime.ld', 'run.rb']
source_names << 'stack_switch.S' if mixed_stack
source_names.concat(%w[far_return_test.c far_return_probe.S]) if far_return
source_names.concat(%w[far_handler.c far_handler_probe.S]) if far_handler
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
inputs = [clang, ld, objdump, image, finish, finish_ld, *[resume_ac].compact, *headers, *sources.values,
          *host_tools, emulator_path, *bochs_bios].to_h do |name|
  [name, Digest::SHA256.file(name).hexdigest]
end
common = [clang, '-std=gnu23', '-ffreestanding', '-fno-builtin', '-fno-pic', '-fno-pie',
          '-fno-stack-protector', '-fno-asynchronous-unwind-tables', '-Werror',
          '-nostdinc', "-I#{inc}", '-O2', '-march=i386',
          "-DCPL3_STACK16=#{stack16 ? 1 : 0}", "-DCPL3_EXCEPTION=#{exception ? 1 : 0}",
          "-DCPL3_MIXED_DEBUG=#{mixed_debug ? 1 : 0}", "-DCPL3_WRONG_ERROR=#{wrong_error ? 1 : 0}",
          "-DCPL3_CHAIN=#{chain ? 1 : 0}", "-DCPL3_VECTOR=#{vector_table ? 1 : 0}",
          "-DCPL3_MIXED_STACK=#{mixed_stack ? 1 : 0}", "-DCPL3_FAR_RETURN=#{far_return ? 1 : 0}",
          "-DCPL3_FAR_HANDLER=#{far_handler ? 1 : 0}",
          "-DCPL3_RESUME_AC=#{resume_ac ? 1 : 0}",
          "-DCPL3_SEGMENT_ACCESS=#{segment_access ? 1 : 0}",
          "-DCPL3_EXACT_ALLOCA=#{exact_alloca ? 1 : 0}"]
common << '-fomit-frame-pointer' if resume_ac
ia16 = Shellwords.join(common + %w[--target=ia16-pc-msdos -mmemory-model=tiny])
i386 = Shellwords.join(common + %w[--target=i386-unknown-none-elf -mgeneral-regs-only -fomit-frame-pointer])
handler_i386 = Shellwords.join((common - ['-O2']) + ["-#{opt_level}", '--target=i386-unknown-none-elf', '-mgeneral-regs-only', '-fomit-frame-pointer'])
stack_switch = if mixed_stack
                 "build stack_switch.o: ia16_asm #{sources.fetch('stack_switch.S')}"
               end
assembler = Shellwords.join([clang, '--target=i386-unknown-none-elf', '-march=i386', '-c'])
probe_objects = %w[monitor.o client.o gate.o]
probe_objects << 'stack_switch.o' if mixed_stack
probe_objects.concat(%w[far_return_test.o far_return_probe.o]) if far_return
probe_objects.concat(%w[far_handler.o far_handler_probe.o]) if far_handler
far_return_build = if far_return
                     <<~NINJA
                       build far_return_test.o: i386 #{sources.fetch('far_return_test.c')} | #{sources.fetch('layout.h')}
                       build far_return_probe.o: i386_asm #{sources.fetch('far_return_probe.S')}
                     NINJA
                   else
                     ''
                   end
far_handler_build = if far_handler
                      <<~NINJA
                        build far_handler.o: i386_handler #{sources.fetch('far_handler.c')} | #{sources.fetch('layout.h')}
                        build far_handler_probe.o: i386_asm #{sources.fetch('far_handler_probe.S')}
                      NINJA
                    else
                      ''
                    end
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  rule ia16
    command = #{ia16} -c $in -o $out
  rule i386
    command = #{i386} -c $in -o $out
  rule i386_handler
    command = #{handler_i386} -c $in -o $out
  rule ia16_asm
    command = #{clang} --target=ia16-pc-msdos -march=i386 -c $in -o $out
  rule i386_asm
    command = #{assembler} $in -o $out
  rule link
    command = #{ld} -m elf_ia16 $opts --oformat=binary -T $script -Map=$out.map $in -o $out
  build monitor.o: ia16 #{sources.fetch('monitor.c')} | #{sources.fetch('layout.h')}
  build client.o: #{ia16_client ? "ia16" : "i386"} #{sources.fetch(client)} | #{sources.fetch('layout.h')}
  build gate.o: i386 #{sources.fetch('gate.c')} | #{sources.fetch('layout.h')}
  #{stack_switch}
  #{far_return_build.rstrip}
  #{far_handler_build.rstrip}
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
if far_handler
  handler_dump, handler_status = Open3.capture2(objdump, '-dr', File.join(out, 'far_handler.o'))
  abort 'Unable to disassemble far handler' unless handler_status.success?
  helper_call = handler_dump.lines.each_cons(2).any? do |instruction, relocation|
    instruction.match?(/\bcalll?\b/) &&
      relocation.match?(/R_386_PC32\s+far_handler_edit_image\b/)
  end
  abort 'Far handler is missing its ordinary near helper call' unless helper_call
  abort 'Far handler is missing the compiler far return' unless handler_dump.match?(/\blretl\b/)
  File.write(File.join(out, 'far_handler.dis'), handler_dump)
end
exit if build_only

disk = File.join(out, 'guest.img')
FileUtils.cp(image, disk)
batch = File.join(out, 'AUTOEXEC.BAT')
File.binwrite(batch, "@ECHO OFF\r\n#{resume_ac ? "ENABLEAM.COM\r\n" : ''}PROBE.COM\r\nPASS.COM\r\n")
files = {'PROBE.COM' => File.join(out, 'PROBE.COM'), 'PASS.COM' => File.join(out, 'PASS.COM'),
         'AUTOEXEC.BAT' => batch, 'FDAUTO.BAT' => batch}
files['ENABLEAM.COM'] = resume_ac if resume_ac
files.each do |name, file|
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
    cpu: model=#{resume_ac ? 'i486dx4' : 'i386'}, count=1, ips=12000000, reset_on_triple_fault=0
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
      if markers.include?('CPL3_GUEST_FAIL')
        abort 'Bochs guest failed unexpectedly' unless
          wrong_error && markers.include?('CPL3_GUEST_FAIL 00000004')
        receipt[:expected_failure] = true
        break
      end
      if markers.include?('CPL3_DOS_RECOVERY') && markers.include?('DOS_SENTINEL')
        abort 'Wrong-error control unexpectedly recovered DOS' if wrong_error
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
  if wrong_error
    puts 'PASS expected rejection of wrong exception error on Bochs i386'
    exit
  end
  if vector_table
    stack_mode = ' across live B=1/B=0/B=1 transitions' if mixed_stack
    puts "PASS 256-vector CPL3 IDT table, software INTs and repeated IRQ0#{stack_mode} on Bochs i386"
    exit
  end
  if chain
    puts "PASS CPL3 #{stack16 ? 16 : 32}-bit default chain on Bochs i386"
    exit
  end
  if mixed_debug
    puts 'PASS one mixed-CPL #DB gate for execute, data and single-step on Bochs i386'
    exit
  end
  if resume_ac
    puts "PASS CPL3 B=#{stack16 ? 0 : 1} #AC resume with AC set then clear on Bochs i486"
    exit
  end
  profile = if exception && stack16
              'B=0 error-code gate'
            elsif exception
              'error-code gate'
            elsif stack16
              '16-bit stack'
            elsif far_return
              'IOPL0 LCALL/RETF leaf'
            elsif far_handler
              "IOPL0 nonempty C far handler (#{opt_level})"
            elsif segment_access
              'provider segment reads and selector-relative stores'
            elsif exact_alloca
              'provider exact interrupt stack allocation'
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
if wrong_error
  markers = File.read(debugcon)
  abort 'Wrong-error control did not reach the expected rejection' unless
    receipt[:exit_status] == 9 && markers.include?('CPL3_GUEST_FAIL 00000004')
  puts 'PASS expected rejection of wrong exception error on QEMU'
  exit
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
    faults == ['0d e=0000', '0d e=0000', '0b e=0060']
end
events = trace_events.select do |event|
  event.match?(/\A\s*\d+: v=31\s[^\n]*cpl=3\s+IP=002b:/i)
end
event_count = vector_table ? 1 : chain ? 9 : exception ? 2 : (stack16 || far_handler) ? 3 : 4
abort "Expected #{event_count} actual CPL3 INT31 entries, found #{events.size}" unless events.size == event_count
hardware_esps = events.map do |event|
  ds_base = event[/^DS\s*=0033\s+([0-9a-f]{8})/i, 1]
  ss_base = event[/^SS\s*=003b\s+([0-9a-f]{8})/i, 1]
  abort 'Unexpected client segment bases or inactive TSS' unless
    ds_base && ss_base && (ia16_client || ds_base != ss_base) && event.match?(/^TR\s*=0050\s/i)
  if stack16 && !mixed_stack
    abort 'Expected CS.D=0 and SS.B=0' unless
      event.match?(/^CS =002b .* CS16 /i) && event.match?(/^SS =003b [0-9a-f]{8} [0-9a-f]{8} 00[0-3][0-9a-f]f300\b/i)
  end
  event[/\bESP=([0-9a-f]{8})\b/i, 1]
end
saved_esps = markers[/CPL3_SAVED_ESP((?: [0-9a-f]{8}){#{event_count}})/i, 1]
abort 'Handler snapshot did not match hardware client ESP' unless
  saved_esps && saved_esps.split == hardware_esps
if vector_table
  vectors = trace_events.filter_map do |event|
    match = event.match(/\A\s*\d+: v=(00|08|7f|80|ff) [^\n]*i=([01]) cpl=3/i)
    [match[1], match[2]] if match
  end
  software = vectors.filter_map { |vector, source| vector if source == '1' }
  abort "Unexpected hardware/software vector events #{vectors.inspect}" unless
    software == %w[00 7f 80 ff] && vectors.count { |vector, source| vector == '08' && source == '0' } == 2
  if mixed_stack
    stacks = trace_events.filter_map do |event|
      next unless event.match?(/\A\s*\d+: v=(00|7f|80|ff|31) [^\n]*i=1 cpl=3/i)

      descriptor = event.match(/^SS =(003b|006b) [0-9a-f]{8} [0-9a-f]{8} ([0-9a-f]{8}) DPL=3\b/i)
      abort 'Expected a CPL3 stack descriptor' unless descriptor
      esp = event[/\bESP=([0-9a-f]{8})\b/i, 1].to_i(16)
      [descriptor[1], (descriptor[2].to_i(16) >> 22) & 1, esp >> 16]
    end
    abort "Expected dynamic B=1/B=0/B=1 stack widths, saw #{stacks.inspect}" unless
      stacks == [['003b', 1, 0], ['006b', 0, 0xa5c3], ['006b', 0, 0xa5c3],
                 ['003b', 1, 0], ['003b', 1, 0]]
    puts 'PASS single alias-backed IDT table across live B=1/B=0/B=1 transitions'
  end
  puts 'PASS 256-vector CPL3 IDT table, software INTs and repeated IRQ0'
elsif chain
  abort 'Lost high ESP in B=0 chaining' if stack16 && hardware_esps.any? { |esp| !esp.start_with?('a5c3') }
  puts "PASS CPL3 #{stack16 ? 16 : 32}-bit default chain and DOS recovery"
elsif stack16
  abort 'Lost high ESP in a 16-bit stack transition' unless hardware_esps.all? { |esp| esp.start_with?('a5c3') }
  if exception
    puts 'PASS CPL3 B=0 error-code returns, full ESP and DOS recovery'
  else
    puts 'PASS CPL3 16-bit stack launch, two normal INT31 returns and DOS recovery'
  end
elsif exception
  puts 'PASS CPL3 CLI/STI and selector-error return, then DOS recovery'
elsif far_return
  puts 'PASS CPL3 IOPL0 LCALL/RETF AL=0/1, GPR/flags/segments/ESP and DOS recovery'
elsif far_handler
  puts "PASS CPL3 nonempty C far handler (#{opt_level}), helper call, IRETD/LCALL/LRETL and DOS recovery"
elsif segment_access
  puts 'PASS provider segment reads, three ES store widths, ES restoration and DOS recovery'
elsif exact_alloca
  puts 'PASS byte-exact odd i386 interrupt stack allocations and DOS recovery'
else
  puts 'PASS CPL3 INT31 return, callback IRETD and terminal DOS recovery'
end
