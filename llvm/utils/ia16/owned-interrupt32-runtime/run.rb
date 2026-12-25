#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'
require_relative 'debugger'

negative = ARGV.delete('--negative')
far_relative = ARGV.delete('--far-entry-cs-relative')
far_entry = ARGV.delete('--far-entry') || far_relative
opt_arg = ARGV.find { |arg| arg.start_with?('--opt=') }
ARGV.delete(opt_arg) if opt_arg
opt = opt_arg ? opt_arg.delete_prefix('--opt=') : 'O2'
unless ARGV.size == 3 && %w[O0 O2 Oz].include?(opt)
  abort 'Usage: run.rb [--negative] [--far-entry|--far-entry-cs-relative] [--opt=O0|O2|Oz] TOOLCHAIN DOS_IMAGE NEW_OUTPUT'
end

toolchain, image, out = ARGV.map { |path| File.expand_path(path) }
root = File.realpath(File.join(__dir__, '../../../..'))
abort "Output already exists: #{out}" if File.exist?(out)
FileUtils.mkdir_p(out)
abort 'Paths with whitespace are unsupported' if
  [toolchain, image, out, root].any? { |path| path.match?(/\s/) }

clang = File.join(toolchain, 'bin/clang')
ld = File.join(toolchain, 'bin/ld.lld')
objdump = File.join(toolchain, 'bin/llvm-objdump')
%w[clang ld.lld llvm-objdump].zip([clang, ld, objdump]).each do |name, path|
  abort "Missing #{name}: #{path}" unless File.executable?(path)
end
resolve_executable = lambda do |program|
  path = if program.include?(File::SEPARATOR)
           File.expand_path(program)
         else
           found, found_status = Open3.capture2('which', program)
           abort "Missing required program: #{program}" unless found_status.success?
           File.expand_path(found.strip)
         end
  abort "Missing executable: #{path}" unless File.executable?(path)
  # Preserve command-specific symlink names (mtools dispatches by argv[0]).
  File.expand_path(path)
end
qemu_request = ENV.fetch('QEMU_BIN', 'qemu-system-i386')
tools = %w[ninja mcopy gdb ps].to_h do |name|
  [name, resolve_executable.call(name)]
end
tools['qemu'] = resolve_executable.call(qemu_request)
resource, status = Open3.capture2(clang, '-print-resource-dir')
abort 'Cannot locate Clang resource directory' unless status.success?
include_dir = File.join(resource.strip, 'include')
source_headers = File.join(root, 'clang/lib/Headers')
%w[ia16intrin.h x86contextintrin.h x86interruptintrin.h].each do |name|
  installed = File.join(include_dir, name)
  source = File.join(source_headers, name)
  abort "Missing installed header: #{installed}" unless File.file?(installed)
  abort "Installed #{name} differs from source tree" unless
    FileUtils.compare_file(installed, source)
end

files = %w[monitor.c client.c gate.c finish.c runtime.ld finish.ld debugger.rb run.rb]
inputs = [clang, ld, objdump, image, *tools.values] + files.map do |name|
  File.join(__dir__, name)
end
inputs += %w[ia16intrin.h x86contextintrin.h x86interruptintrin.h].map do |name|
  [File.join(source_headers, name), File.join(include_dir, name)]
end.flatten
hashes = inputs.to_h { |path| [path, Digest::SHA256.file(path).hexdigest] }

quote = ->(args) { args.map { |arg| Shellwords.escape(arg) }.join(' ') }
monitor_flags = [clang, '--target=ia16-pc-msdos', '-march=i386',
                 '-mmemory-model=tiny', '-std=gnu23', '-ffreestanding',
                 '-fno-builtin', '-fno-stack-protector', '-fno-pic', '-fno-pie',
                 '-fno-asynchronous-unwind-tables', '-Werror', '-Oz',
                 '-nostdinc', "-I#{include_dir}"]
client_flags = [clang, '--target=i386-unknown-none-elf', '-march=i486',
                '-std=gnu23', '-ffreestanding', '-fno-builtin',
                '-fno-stack-protector', '-fno-pic', '-fno-pie',
                '-fno-asynchronous-unwind-tables', '-fomit-frame-pointer',
                '-mgeneral-regs-only', '-Werror', '-Werror=excessive-regsave',
                "-#{opt}", '-nostdinc', "-I#{include_dir}"]
monitor_flags << '-DOWNED32_NEGATIVE' if negative
client_flags << '-DOWNED32_NEGATIVE' if negative
monitor_flags << '-DOWNED32_FAR_ENTRY' if far_entry
client_flags << '-DOWNED32_FAR_ENTRY' if far_entry
monitor_flags << '-DOWNED32_FAR_ENTRY_CS_RELATIVE' if far_relative
client_flags << '-DOWNED32_FAR_ENTRY_CS_RELATIVE' if far_relative
client_flags[client_flags.index('-march=i486')] = '-march=i386' if far_relative
finish_flags = [clang, '--target=ia16-pc-msdos', '-march=i386',
                '-mmemory-model=tiny', '-std=gnu23', '-ffreestanding',
                '-fno-builtin', '-fno-stack-protector', '-fno-pic', '-fno-pie',
                '-fno-asynchronous-unwind-tables', '-Werror', '-Oz',
                '-nostdinc', "-I#{include_dir}"]
compile = lambda do |flags, source|
  "#{quote.call(flags + ['-c', source, '-o'])} $out"
end
emit_ir = lambda do |flags, source|
  "#{quote.call(flags + ['-S', '-emit-llvm', source, '-o'])} $out"
end
link = quote.call([ld, '-m', 'elf_ia16', '--oformat=binary',
                   "-T#{File.join(__dir__, 'runtime.ld')}",
                   "-Map=#{File.join(out, 'probe.map')}"])
finish_link = quote.call([ld, '-m', 'elf_ia16', '--oformat=binary',
                          "-T#{File.join(__dir__, 'finish.ld')}"])
sources = files.to_h { |name| [name, Shellwords.escape(File.join(__dir__, name))] }
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  rule monitor
    command = #{compile.call(monitor_flags, sources.fetch('monitor.c'))}
  rule monitor_ir
    command = #{emit_ir.call(monitor_flags, sources.fetch('monitor.c'))}
  rule client
    command = #{compile.call(client_flags, sources.fetch('client.c'))}
  rule client_ir
    command = #{emit_ir.call(client_flags, sources.fetch('client.c'))}
  rule gate
    command = #{compile.call(client_flags, sources.fetch('gate.c'))}
  rule gate_ir
    command = #{emit_ir.call(client_flags, sources.fetch('gate.c'))}
  rule finish
    command = #{compile.call(finish_flags, sources.fetch('finish.c'))}
  rule probe_link
    command = #{link} $in -o $out
  rule finish_link
    command = #{finish_link} $in -o $out
  build monitor.o: monitor #{sources.fetch('monitor.c')}
  build monitor.ll: monitor_ir #{sources.fetch('monitor.c')}
  build client.o: client #{sources.fetch('client.c')}
  build client.ll: client_ir #{sources.fetch('client.c')}
  build gate.o: gate #{sources.fetch('gate.c')}
  build gate.ll: gate_ir #{sources.fetch('gate.c')}
  build finish.o: finish #{sources.fetch('finish.c')}
  build PROBE.COM: probe_link monitor.o client.o gate.o | #{sources.fetch('runtime.ld')}
  build PASS.COM: finish_link finish.o | #{sources.fetch('finish.ld')}
  build acceptance: phony monitor.ll client.ll gate.ll PROBE.COM PASS.COM
  default acceptance
NINJA

qemu = tools.fetch('qemu')
abort 'Ninja build failed' unless system(tools.fetch('ninja'), '-C', out, 'acceptance')

%w[monitor.ll client.ll gate.ll].each do |name|
  ir = File.read(File.join(out, name))
  abort "Inline assembly found in #{name}" if ir.match?(/\basm\b/)
end
abort 'Monitor did not use the IA16 context transfer API' unless
  File.read(File.join(out, 'monitor.ll')).include?('@llvm.x86.ia16.context.transfer32')
client_ir = File.read(File.join(out, 'client.ll'))
abort 'Client did not use public intcall32' unless client_ir.include?('@llvm.x86.intcall32')
gate_ir = File.read(File.join(out, 'gate.ll'))
abort 'Provider did not use the owned interrupt attribute' unless
  gate_ir.include?('x86-owned-interrupt32')
abort 'Terminal path did not use context transfer' unless
  gate_ir.include?('@llvm.x86.context.transfer32')

client_dump, status = Open3.capture2(objdump, '-d', File.join(out, 'client.o'))
abort 'Client disassembly failed' unless status.success?
abort 'Client did not emit real INT31 and INT21 instructions' unless
  client_dump.match?(/\bcd 31\b/i) && client_dump.match?(/\bcd 21\b/i)
gate_dump, status = Open3.capture2(objdump, '-d', File.join(out, 'gate.o'))
abort 'Gate disassembly failed' unless status.success?
abort 'Owned gates did not emit IRETD' unless gate_dump.match?(/\biret(?:l|d)?\b/i)
abort 'Provider probe helper call is missing' unless gate_dump.match?(/\bcall[l]?\b/i)

disk = File.join(out, 'guest.img')
FileUtils.cp(image, disk)
autoexec = File.join(out, 'AUTOEXEC.BAT')
File.binwrite(autoexec, "@ECHO OFF\r\nPROBE.COM\r\nPASS.COM\r\n")
[['PROBE.COM', File.join(out, 'PROBE.COM')],
 ['PASS.COM', File.join(out, 'PASS.COM')],
 ['AUTOEXEC.BAT', autoexec], ['FDAUTO.BAT', autoexec]].each do |name, path|
  abort "mcopy #{name} failed" unless
    system(tools.fetch('mcopy'), '-o', '-i', disk, path, "::#{name}")
end

socket = File.join(out, 'qemu-gdb.sock')
debugcon = File.join(out, 'debugcon.log')
trace = File.join(out, 'qemu-int.log')
qemu_log = File.join(out, 'qemu.log')
command = [qemu, '-name', "llvm-owned374-#{Process.pid}", '-machine', 'pc',
           '-cpu', '486', '-m', '16M', '-display', 'none', '-serial', 'none',
           '-monitor', 'none', '-no-reboot', '-nic', 'none', '-boot', 'a',
           '-drive', "file=#{disk},format=raw,if=floppy",
           '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
           '-debugcon', "file:#{debugcon}", '-global', 'isa-debugcon.iobase=0xe9',
           '-chardev', "socket,id=gdb0,path=#{socket},server=on,wait=off",
           '-gdb', 'chardev:gdb0', '-d', 'int', '-D', trace]
pid = Process.spawn(*command, out: qemu_log, err: [:child, :out])
guest = { pid: pid, reaped: false, exit_status: nil }
receipt = { state: 'running', opt: opt, negative: !!negative, pid: pid,
            command: command, toolchain: toolchain, inputs: hashes }
File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))

begin
  ready = nil
  loop do
    if File.file?(debugcon)
      ready = File.read(debugcon).match(
        /^OWNED374_READY ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4})\r?$/i
      )
      break if ready
    end
    exited = Process.waitpid2(pid, Process::WNOHANG)
    if exited
      guest[:reaped] = true
      guest[:exit_status] = exited[1].exitstatus
      raise "Guest exited before readiness (#{guest[:exit_status]})"
    end
    sleep 0.01
  end

  cs, ds, probe_low, release_low, stack_low, stack_top_low =
    ready.captures.map { |value| value.to_i(16) }
  far_call_layout = nil
  if far_entry
    map = File.read(File.join(out, 'probe.map'))
    offsets = %w[client_far_site provider_far_entry].map do |name|
      address = map[/^\s*([0-9a-f]+)\s+[^\n]*\s#{name}\s*$/i, 1]
      abort "Missing far-call symbol #{name}" unless address
      Integer(address, 16)
    end
    far_call_layout = offsets + [(cs << 4) - 0xf000, (ds << 4) - 0xe000]
    if far_relative
      probe = map[/^\s*([0-9a-f]+)\s+[^\n]*\sprovider_far_probe\s*$/i, 1]
      abort 'Missing CS-relative far probe' unless probe
      far_call_layout << ((cs << 4) - 0x10000 + Integer(probe, 16))
      far_call_layout << (0x10000 + stack_low)
      far_call_layout << (0x10000 + stack_top_low)
      canaries = map[/^\s*([0-9a-f]+)\s+[^\n]*\sclient_far_canaries\s*$/i, 1]
      abort 'Missing client DS/ES canaries' unless canaries
      far_call_layout << ((ds << 4) - 0xf000 + Integer(canaries, 16))
    end
  end
  provider_rows = OwnedInterrupt32Debugger.capture(
    tools.fetch('gdb'), socket, (cs << 4) + probe_low, (ds << 4) + release_low,
    5, stack_low, stack_top_low, out,
    allow_terminal_disconnect: !!negative, far_call_layout: far_call_layout
  )
  receipt[:provider_observations] = provider_rows
  _, status = Process.wait2(pid)
  guest[:reaped] = true
  guest[:exit_status] = status.exitstatus
ensure
  unless guest[:reaped]
    begin
      Process.kill('TERM', pid)
      _, status = Process.wait2(pid)
      guest[:reaped] = true
      guest[:exit_status] = status.exitstatus
    rescue Errno::ESRCH, Errno::ECHILD
      guest[:reaped] = true
    end
  end
  processes, ps_status = Open3.capture2(tools.fetch('ps'), '-eo', 'pid,args')
  abort 'Could not inspect host-visible QEMU process list' unless ps_status.success?
  abort 'Owned QEMU guest remains after acceptance' if
    processes.lines.any? { |line| line.include?(disk) && line.include?(qemu) }
  receipt[:exit_status] = guest[:exit_status]
  File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))
end

expected_exit = negative ? 7 : 1
abort "Guest exited #{guest[:exit_status]}, expected #{expected_exit}" unless
  guest[:exit_status] == expected_exit

guest_text = File.read(debugcon)
if negative
  abort 'Negative control was not rejected by the monitor' unless
    guest_text.include?("NEGATIVE_REJECTED\r\n")
else
  abort 'Monitor did not confirm DOS recovery' unless
    guest_text.include?("DOS_RECOVERY\r\n")
  abort 'DOS batch sentinel did not run' unless guest_text.include?("DOS_SENTINEL\r\n")
end

trace_text = File.read(trace)
def interrupt_events(text, vector)
  hex = Kernel.format('%02x', vector)
  text.split(/(?=^\s*\d+: v=#{hex}\s)/).select do |event|
    event.match?(/\A\s*\d+: v=#{hex}\s/i) &&
      event.match?(/cpl=0\s+IP=0028:/i)
  end
end

def register(event, name)
  value = event[/\b#{name}=([0-9a-f]{8})\b/i, 1]
  raise "Missing #{name} in QEMU trace" unless value
  value.to_i(16)
end

def segment(event, name)
  match = event.match(/^\s*#{name}\s*=\s*([0-9a-f]{4})\s+([0-9a-f]{8})/i)
  raise "Missing #{name} in QEMU trace" unless match
  match.captures.map { |value| value.to_i(16) }
end

int31 = interrupt_events(trace_text, 0x31)
int21 = interrupt_events(trace_text, 0x21)
abort "Expected four client INT31 entries, found #{int31.size}" unless int31.size == 4
abort "Expected one client terminal INT21 entry, found #{int21.size}" unless int21.size == 1
expected = 2.times.flat_map do |iteration|
  tag = iteration * 0x101
  [0, 1].map do |error_case|
    [0x12340020 + iteration * 0x100 + error_case, 0x23450031 + tag,
     0x34560042 + tag, 0x45670053 + tag, 0x56780064 + tag,
     0x67890075 + tag, 0x789a0086 + tag,
     error_case.zero? ? 0x41 : 0x81]
  end
end
client_cs_base = ((cs << 4) + 0x1000 - 0x10000) & 0xffff_ffff
client_ds_base = ((ds << 4) + 0x1000 - 0x10000) & 0xffff_ffff
client_ss_base = (client_ds_base + 0x1000) & 0xffff_ffff
abort 'Client DS and SS bases are not distinct' if client_ds_base == client_ss_base

int31.each_with_index do |event, index|
  expected.fetch(index).first(7).zip(%w[EAX EBX ECX EDX ESI EDI EBP]).each do |value, reg|
    abort "INT31 #{reg} mismatch at #{index}" unless register(event, reg) == value
  end
  eflags = register(event, 'EFL')
  abort "INT31 arithmetic flags mismatch at #{index}" unless
    (eflags & 0x8d5) == expected[index][7]
  abort "INT31 DF mismatch at #{index}" unless
    (eflags & 0x400) == (index.zero? ? 0x400 : 0)
  abort "INT31 IF unexpectedly enabled at #{index}" unless (eflags & 0x200).zero?
  selectors = %w[CS DS ES SS FS GS].map { |name| segment(event, name) }
  abort "INT31 selectors/bases changed at #{index}" unless
    selectors == [[40, client_cs_base], [48, client_ds_base],
                  [48, client_ds_base], [56, client_ss_base],
                  [48, client_ds_base], [56, client_ss_base]]
  esp = register(event, 'ESP')
  abort "INT31 stack offset lost high word at #{index}" unless
    esp >= 0x10000 && esp < 0x12000
  eip = register(event, 'EIP')
  abort "INT31 did not originate in client code at #{index}" unless
    eip >= 0x10000 && eip < 0x12000
end

terminal = int21.fetch(0)
[0x0a214c01, 0x0b220002, 0x0c230003, 0x0d240004,
 0x0e250005, 0x0f260006, 0x10270007].zip(%w[EAX EBX ECX EDX ESI EDI EBP]).each do |value, reg|
  abort "INT21 #{reg} mismatch" unless register(terminal, reg) == value
end
abort 'Client did not issue AH=4Ch INT21' unless
  (register(terminal, 'EAX') & 0xffff) == 0x4c01

abort 'An input changed during acceptance' unless
  inputs.all? { |path| Digest::SHA256.file(path).hexdigest == hashes[path] }
receipt[:state] = negative ? 'negative-control-passed' : 'passed'
receipt[:exit_status] = guest[:exit_status]
receipt[:debugcon] = debugcon
receipt[:qemu_trace] = trace
receipt[:assertions] = [
  'four real INT31 returns preserve the original client context',
  'seven GPRs and arithmetic flags are edited and checked',
  'IF/DF restoration is checked, including one DF-set return',
  'volatile structural edits to the state image do not change the return frame',
  'client CS/DS/ES/SS/FS/GS selectors and nonflat bases are checked',
  'provider selectors, null FS/GS and owned stack are checked with GDB',
  'provider data and stack bases are checked through physical aliases',
  'client AH=4Ch INT21 transfers to 16-bit DOS recovery and batch sentinel'
]
receipt[:assertions] << 'altered expected register result was rejected' if negative
if far_entry
  receipt[:assertions] << 'four 32-bit LCALL/RETF pairs preserve GPRs, selectors, FLAGS, the caller stack and the untouched far frame'
  receipt[:assertions] << 'each AL operation and IF state reaches C with high EDI and intact scratch-floor canaries'
  receipt[:assertions] << 'one CS-relative entry uses both GDT triplets and distinct client DS/ES canaries' if far_relative
end
File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))
mode = far_entry ? 'owned far entry32' : 'owned interrupt32'
puts(negative ? 'PASS expected negative rejection' : "PASS #{mode} at -#{opt}")
