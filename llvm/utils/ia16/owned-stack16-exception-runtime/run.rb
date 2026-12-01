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
opt_arg = ARGV.find { |arg| arg.start_with?('--opt=') }
ARGV.delete(opt_arg) if opt_arg
opt = opt_arg ? opt_arg.delete_prefix('--opt=') : 'O2'
unless ARGV.size == 3 && %w[O0 O2 Oz].include?(opt)
  abort 'Usage: run.rb [--negative] [--opt=O0|O2|Oz] TOOLCHAIN DOS_IMAGE NEW_OUTPUT'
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
monitor_flags << '-DOWNED_EXC_NEGATIVE' if negative
client_flags << '-DOWNED_EXC_NEGATIVE' if negative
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

abort 'Ninja build failed' unless system(tools.fetch('ninja'), '-C', out, 'acceptance')

%w[monitor.ll client.ll gate.ll].each do |name|
  ir = File.read(File.join(out, name))
  abort "Inline assembly found in #{name}" if ir.match?(/\basm\b/)
end
abort 'Monitor did not use the IA16 context transfer API' unless
  File.read(File.join(out, 'monitor.ll')).include?('@llvm.x86.ia16.context.transfer32')
client_ir = File.read(File.join(out, 'client.ll'))
abort 'Client did not use public LLDT and SLDT intrinsics' unless
  client_ir.include?('@llvm.x86.lldt') && client_ir.include?('@llvm.x86.sldt')
abort 'Client did not use public context transfer' unless
  client_ir.include?('@llvm.x86.context.transfer32')
gate_ir = File.read(File.join(out, 'gate.ll'))
abort 'Provider lacks the owned exception gate attributes' unless
  gate_ir.include?('x86-owned-exception32')
abort 'Terminal path did not use context transfer' unless
  gate_ir.include?('@llvm.x86.context.transfer32')

client_dump, status = Open3.capture2(objdump, '-d', File.join(out, 'client.o'))
abort 'Client disassembly failed' unless status.success?
transfer_header = client_dump.match(/^\s*([0-9a-f]+) <client_ss_transfer>:/i)
abort 'Client disassembly lacks client_ss_transfer' unless transfer_header
transfer_body = client_dump.split(transfer_header[0], 2).last
transfer_body = transfer_body.split(/^\s*[0-9a-f]+ <[^>]+>:/, 2).first
ss_line = transfer_body.lines.find { |line| line.match?(/\bmovw?\s+%dx,\s*%ss\b/i) }
abort 'No compiler-emitted MOV SS found in client_ss_transfer' unless ss_line
ss_instruction = ss_line[/^\s*([0-9a-f]+):/i, 1]
abort 'Cannot parse MOV SS disassembly address' unless ss_instruction
ss_delta = ss_instruction.to_i(16) - transfer_header[1].to_i(16)
File.write(File.join(out, 'client-ss-disassembly.txt'), client_dump)
entry_body = client_dump.split('Disassembly of section .client.entry:', 2).fetch(1).split('Disassembly of section', 2).first
first_lldt = entry_body.match(/^\s*([0-9a-f]+):\s+0f 00 d0\s+lldt/i)
abort 'Cannot locate the first client LLDT instruction' unless first_lldt
first_lldt_offset = first_lldt[1].to_i(16)

gate_dump, status = Open3.capture2(objdump, '-d', File.join(out, 'gate.o'))
abort 'Provider disassembly failed' unless status.success?
abort 'Owned exception gates did not emit IRETD' unless gate_dump.match?(/\biret(?:l|d)?\b/i)
abort 'Provider probe helper call is missing' unless gate_dump.match?(/\bcall[l]?\b/i)
File.write(File.join(out, 'provider-disassembly.txt'), gate_dump)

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
command = [tools.fetch('qemu'), '-name', "llvm-owned375-#{Process.pid}",
           '-machine', 'pc', '-cpu', '486', '-m', '16M', '-display', 'none',
           '-serial', 'none', '-monitor', 'none', '-no-reboot', '-nic', 'none',
           '-boot', 'a', '-drive', "file=#{disk},format=raw,if=floppy",
           '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
           '-debugcon', "file:#{debugcon}", '-global', 'isa-debugcon.iobase=0xe9',
           '-chardev', "socket,id=gdb0,path=#{socket},server=on,wait=off",
           '-gdb', 'chardev:gdb0']
command.concat(['-d', 'int', '-D', trace])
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
        /^OWNED375_READY ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4})\r?$/i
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

  cs, ds, probe_low, release_low, client_stack_low, provider_stack_low,
    provider_stack_top_low, provider_gdt_low, transfer_low, redirect_low,
      redirect_flags_low, gp_gate_low =
    ready.captures.map { |value| value.to_i(16) }
  probe_linear = (ds << 4) + probe_low
  release_linear = (ds << 4) + release_low
  gdt_linear = (ds << 4) + provider_gdt_low
  descriptor_access_linear = gdt_linear + 14 * 8 + 5
  transfer_linear = (cs << 4) + 0x1000 + transfer_low + ss_delta
  redirect_linear = (cs << 4) + 0x1000 + redirect_low
  redirect_offset = 0x10000 + redirect_low
  redirect_flags_linear = (ds << 4) + redirect_flags_low
  expected_ss_eip = 0x10000 + transfer_low + ss_delta
  client_stack_base = ((ds << 4) + 0x1000 - 0x10000 + 0x11000) & 0xffffffff
  provider_rows = OwnedException32Debugger.capture(
    tools.fetch('gdb'), socket, transfer_linear, redirect_linear,
    redirect_offset,
    redirect_flags_linear, probe_linear, release_linear,
    descriptor_access_linear, expected_ss_eip,
    0x10000 + provider_stack_low, 0x10000 + provider_stack_top_low,
    client_stack_base, 4, out, (cs << 4) + 0x1000 + first_lldt_offset,
    (cs << 4) + 0x1000 - 0x10000
  )
  receipt[:provider_observations] = provider_rows
  receipt[:ss_instruction_linear] = transfer_linear
  receipt[:ss_instruction_delta] = ss_delta
  receipt[:gdt_linear] = gdt_linear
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
    processes.lines.any? { |line| line.include?(disk) && line.include?(tools.fetch('qemu')) }
  receipt[:exit_status] = guest[:exit_status]
  File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))
end

expected_exit = negative ? 7 : 1
abort "Guest exited #{guest[:exit_status]}, expected #{expected_exit}" unless
  guest[:exit_status] == expected_exit
guest_text = File.read(debugcon)
if negative
  abort 'Negative wrong-error control was not rejected' unless
    guest_text.include?("NEGATIVE_REJECTED\r\n")
else
  abort 'Monitor did not confirm DOS recovery' unless
    guest_text.include?("DOS_RECOVERY\r\n")
  abort 'DOS batch sentinel did not run' unless
    guest_text.include?("DOS_SENTINEL\r\n")
end

def interrupt_events(text, vector)
  hex = Kernel.format('%02x', vector)
  text.split(/(?=^\s*\d+: v=#{hex}\s)/).select do |event|
    event.match?(/\A\s*\d+: v=#{hex}\s/i) &&
      event.match?(/cpl=0\s+IP=0028:/i)
  end
end

def event_error(event)
  value = event[/\be=([0-9a-f]{4,8})\b/i, 1]
  raise 'Missing exception error code in QEMU trace' unless value
  value.to_i(16)
end

trace_text = File.read(trace)
gp_events = interrupt_events(trace_text, 0x0d)
ss_events = interrupt_events(trace_text, 0x0c)
abort "Expected two #GP entries, found #{gp_events.size}" unless gp_events.size == 2
abort "Expected one #SS entry, found #{ss_events.size}" unless ss_events.size == 1
abort 'Unexpected #GP error-code sequence' unless gp_events.map { |event| event_error(event) } == [0x60, 0x68]
abort 'Unexpected #SS error code' unless event_error(ss_events.fetch(0)) == 0x70

abort 'An input changed during acceptance' unless
  inputs.all? { |path| Digest::SHA256.file(path).hexdigest == hashes[path] }
receipt[:exception_trace] = trace
receipt[:exception_events] = { gp: gp_events.size, gp_errors: [0x60, 0x68],
                               ss: ss_events.size, ss_error: 0x70 }
receipt[:state] = negative ? 'negative-control-passed' : 'passed'
receipt[:assertions] = [
  'C LLDT generates #GP with error 60h, provider repair retries at the unchanged EIP, and SLDT confirms the loaded selector',
  'C LLDT generates a second #GP with error 68h, and the handler redirects EIP while IRETD applies edited EDI and arithmetic flags',
  'QEMU GDB clears P after context-transfer ES load and before its real MOV SS; the #SS handler restores P and IRETD retries',
  'exception states preserve client selectors, CS, ESP, non-arithmetic flags, and record each CPU error code',
  'provider C runs with provider selectors, null FS/GS, and its private stack on all four entries'
]
if negative
  receipt[:assertions] << 'terminal INT21 context transfer reached the expected wrong-error rejection oracle'
  receipt[:assertions] << 'wrong expected #GP error code was rejected'
else
  receipt[:assertions] << 'terminal INT21 context transfer restores DOS state and reaches the batch sentinel'
end
File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))
puts(negative ? 'PASS expected wrong-error rejection' : "PASS owned exception32 at -#{opt}")
