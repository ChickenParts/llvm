#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'
require_relative 'debugger'

opt_arg = ARGV.find { |arg| arg.start_with?('--opt=') }
ARGV.delete(opt_arg) if opt_arg
opt = opt_arg ? opt_arg.delete_prefix('--opt=') : 'O2'
hardware_only = ARGV.delete('--hardware-only')
unless ARGV.size == 3 && %w[O0 O2 Oz].include?(opt)
  abort 'Usage: run.rb [--hardware-only] [--opt=O0|O2|Oz] TOOLCHAIN DOS_IMAGE NEW_OUTPUT'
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
           found, status = Open3.capture2('which', program)
           abort "Missing required program: #{program}" unless status.success?
           File.expand_path(found.strip)
         end
  abort "Missing executable: #{path}" unless File.executable?(path)
  path
end
tools = %w[ninja mcopy gdb ps].to_h do |name|
  [name, resolve_executable.call(name)]
end
tools['qemu'] = resolve_executable.call(ENV.fetch('QEMU_BIN', 'qemu-system-i386'))

resource, status = Open3.capture2(clang, '-print-resource-dir')
abort 'Cannot locate Clang resource directory' unless status.success?
include_dir = File.join(resource.strip, 'include')
source_headers = File.join(ENV.fetch('LLVM_SOURCE_ROOT', root), 'clang/lib/Headers')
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
inputs += %w[ia16intrin.h x86contextintrin.h x86interruptintrin.h].flat_map do |name|
  [File.join(source_headers, name), File.join(include_dir, name)]
end
hashes = inputs.to_h { |path| [path, Digest::SHA256.file(path).hexdigest] }

quote = ->(args) { args.map { |arg| Shellwords.escape(arg) }.join(' ') }
monitor_flags = [clang, '--target=ia16-pc-msdos', '-march=i386',
                 '-mmemory-model=tiny', '-std=gnu23', '-ffreestanding',
                 '-fno-builtin', '-fno-stack-protector', '-fno-pic', '-fno-pie',
                 '-fno-asynchronous-unwind-tables', '-Werror', '-Oz',
                 '-nostdinc', "-I#{include_dir}"]
client_flags = [clang, '--target=i386-unknown-none-elf', '-march=i386',
                '-std=gnu23', '-ffreestanding', '-fno-builtin',
                '-fno-stack-protector', '-fno-pic', '-fno-pie',
                '-fno-asynchronous-unwind-tables', '-fomit-frame-pointer',
                '-mgeneral-regs-only', '-Werror', '-Werror=excessive-regsave',
                "-#{opt}", '-nostdinc', "-I#{include_dir}"]
if hardware_only
  monitor_flags << '-DOWNED388_HARDWARE_ONLY'
  client_flags << '-DOWNED388_HARDWARE_ONLY'
end
finish_flags = monitor_flags.dup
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

%w[monitor.c client.c gate.c finish.c].each do |name|
  source = File.read(File.join(__dir__, name))
  abort "Literal assembly found in #{name}" if source.match?(/\b(?:__asm__|asm)\b/)
end
%w[monitor.ll client.ll gate.ll].each do |name|
  ir = File.read(File.join(out, name))
  abort "Malformed LLVM IR in #{name}" unless ir.include?('target triple')
end
client_ir = File.read(File.join(out, 'client.ll'))
abort 'Client did not lower the public intcall32 intrinsic' unless
  client_ir.include?('@llvm.x86.intcall32')
gate_ir = File.read(File.join(out, 'gate.ll'))
%w[x86-owned-interrupt32 x86-owned-interrupt32-resume-flag].each do |attribute|
  abort "Provider missing #{attribute} LLVM attribute" unless gate_ir.include?(attribute)
end
attributes_for = lambda do |name|
  line = gate_ir.lines.find do |candidate|
    candidate.match?(/^define .*@#{Regexp.escape(name)}\(/)
  end
  abort "Missing LLVM definition for #{name}" unless line
  group = line[/#(\d+)\s*\{\s*$/, 1]
  abort "Missing LLVM attribute group for #{name}" unless group
  definition = gate_ir.match(/^attributes ##{group} = \{([^}]*)\}/m)
  abort "Missing LLVM attribute group ##{group}" unless definition
  definition[1]
end
abort 'Default handler unexpectedly has the RF opt-in' unless
  attributes_for.call('owned_int32').include?('x86-owned-interrupt32') &&
  !attributes_for.call('owned_int32').include?('x86-owned-interrupt32-resume-flag')
abort 'Opt-in handler is missing the resume-flag attribute' unless
  attributes_for.call('owned_int31').include?('x86-owned-interrupt32-resume-flag')

gate_dump, status = Open3.capture2(objdump, '-d', File.join(out, 'gate.o'))
abort 'Provider disassembly failed' unless status.success?
abort 'Owned gates did not emit IRETD' unless gate_dump.match?(/\biret(?:l|d)?\b/i)
abort 'Provider does not call ordinary C handlers' unless gate_dump.match?(/\bcall[l]?\b/i)

map = File.read(File.join(out, 'probe.map'))
symbol_address = lambda do |name|
  address = map[/^\s*([0-9a-f]+)\s+[^\n]*\s#{Regexp.escape(name)}\s*$/i, 1]
  abort "Missing linker-map symbol #{name}" unless address
  Integer(address, 16)
end
function_iret = lambda do |name|
  start = gate_dump.match(/^([0-9a-f]+) <#{Regexp.escape(name)}>:\s*$/i)
  abort "Missing disassembly for #{name}" unless start
  start_offset = Integer(start[1], 16)
  tail = gate_dump[start.end(0)..]
  next_symbol = tail.index(/^\s*[0-9a-f]+ <[^>]+>:\s*$/i)
  body = next_symbol ? tail[0...next_symbol] : tail
  iret_line = body.lines.find { |line| line.match?(/\biret(?:l|d)?\b/i) }
  abort "Missing IRETD in #{name}" unless iret_line
  instruction = iret_line[/^\s*([0-9a-f]+):/, 1]
  abort "Cannot parse IRETD address in #{name}" unless instruction
  vma = symbol_address.call(name) + Integer(instruction, 16) - start_offset
  File.open(File.join(out, 'iretd-addresses.txt'), 'a') do |file|
    file.puts format('%s 0x%08x', name, vma)
  end
  vma
end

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
if hardware_only
  bochs = resolve_executable.call(ENV.fetch('BOCHS_BIN', 'bochs'))
  bios_dir = ENV.fetch('BOCHS_SHARE', '/usr/share/bochs')
  rom = File.join(bios_dir, 'BIOS-bochs-legacy')
  vga = File.join(bios_dir, 'VGABIOS-lgpl-latest.bin')
  config = File.join(out, 'bochsrc')
  File.write(config, <<~BOCHS)
    config_interface: textconfig
    display_library: nogui
    cpu: model=i386, count=1, ips=12000000, reset_on_triple_fault=0
    megs: 16
    romimage: file="#{rom}"
    vgaromimage: file="#{vga}"
    floppya: 1_44=guest.img, status=inserted
    boot: floppy
    port_e9_hack: enabled=1
    log: bochs.log
    panic: action=fatal
    error: action=report
    info: action=report
    sound: driver=dummy
  BOCHS
  receipt_path = File.join(out, 'receipt.json')
  [bochs, rom, vga, config].each { |file| hashes[file] = Digest::SHA256.file(file).hexdigest }
  command = [bochs, '-q', '-f', config]
  pid = Process.spawn(*command, chdir: out, out: debugcon, err: [:child, :out])
  reaped = false
  receipt = {state: 'running', command: command, pid: pid, inputs: hashes}
  File.write(receipt_path, JSON.pretty_generate(receipt))
  begin
    loop do
      markers = File.read(debugcon)
      abort 'Bochs guest reported a failed assertion' if markers.include?('RF_GUEST_FAIL')
      if markers.include?('DOS_RECOVERY') && markers.include?('DOS_SENTINEL')
        receipt[:state] = 'passed'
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
    File.write(receipt_path, JSON.pretty_generate(receipt))
  end
  puts "PASS two armed execute breakpoints and one data watchpoint on Bochs i386 at -#{opt}"
  exit
end
trace = File.join(out, 'qemu-int.log')
qemu_log = File.join(out, 'qemu.log')
qemu = tools.fetch('qemu')
command = [qemu, '-name', "llvm-owned388-#{Process.pid}", '-machine', 'pc',
           '-cpu', '486', '-m', '16M', '-display', 'none', '-serial', 'none',
           '-monitor', 'none', '-no-reboot', '-nic', 'none', '-boot', 'a',
           '-drive', "file=#{disk},format=raw,if=floppy",
           '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
           '-debugcon', "file:#{debugcon}", '-global', 'isa-debugcon.iobase=0xe9',
           '-d', 'int', '-D', trace]
command += ['-chardev', "socket,id=gdb0,path=#{socket},server=on,wait=off",
            '-gdb', 'chardev:gdb0']
pid = Process.spawn(*command, out: qemu_log, err: [:child, :out])
guest = { pid: pid, reaped: false, exit_status: nil }
receipt = { state: 'running', opt: opt, pid: pid, command: command,
            toolchain: toolchain, inputs: hashes }
File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))

begin
  ready = nil
  loop do
    if File.file?(debugcon)
      ready = File.read(debugcon).match(
        /^OWNED388_READY ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4})\r?$/i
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

  cs, ds, _probe_low, release_low, _stack_low, _stack_top_low =
    ready.captures.map { |value| value.to_i(16) }
  linear = ->(offset) { ((cs << 4) + offset) & 0xffffffff }
  entries = %w[owned_int31 owned_int32 owned_rf_preserve owned_debug].map do |name|
    label = { 'owned_int31' => 'int31', 'owned_int32' => 'int32',
              'owned_rf_preserve' => 'preserve', 'owned_debug' => 'debug' }.fetch(name)
    [label, linear.call(symbol_address.call(name) - 0x10000)]
  end
  returns = %w[owned_int31 owned_int32 owned_rf_preserve owned_debug].map do |name|
    label = { 'owned_int31' => 'int31', 'owned_int32' => 'int32',
              'owned_rf_preserve' => 'preserve', 'owned_debug' => 'debug' }.fetch(name)
    [label, linear.call(function_iret.call(name) - 0x10000)]
  end
  client_ss_base = ((ds << 4) - 0xe000) & 0xffffffff
  debugger_rows = OwnedInterrupt32ResumeFlagDebugger.capture(
    tools.fetch('gdb'), socket, ((ds << 4) + release_low) & 0xffffffff,
    client_ss_base, entries, returns, out
  )
  receipt[:debugger_observations] = debugger_rows
  _, status = Process.wait2(pid)
  guest[:reaped] = true
  guest[:exit_status] = status.exitstatus
  receipt[:guest_signal] = status.termsig if status.signaled?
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

abort "Debugger-controlled guest exited #{guest[:exit_status]}" unless guest[:exit_status] == 0
abort 'A source, tool, or image changed during acceptance' unless
  inputs.all? { |path| Digest::SHA256.file(path).hexdigest == hashes[path] }

receipt[:state] = 'passed'
receipt[:exit_status] = guest[:exit_status]
receipt[:debugcon] = debugcon
receipt[:qemu_trace] = trace
File.write(File.join(out, 'receipt.json'), JSON.pretty_generate(receipt))
puts "PASS owned interrupt RF hardware-frame merge at -#{opt}"
