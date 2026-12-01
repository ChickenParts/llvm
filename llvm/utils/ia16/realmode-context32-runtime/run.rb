#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'
require_relative 'debugger'

negative = ARGV.delete('--negative=ebx')
opt_arg = ARGV.find { |arg| arg.start_with?('--opt=') }
ARGV.delete(opt_arg) if opt_arg
optimization = opt_arg ? opt_arg.delete_prefix('--opt=') : 'O2'
unless ARGV.size == 3 && %w[O0 O2 Oz].include?(optimization) &&
       !ARGV.any? { |arg| arg.start_with?('--negative=') }
  abort 'Usage: run.rb [--opt=O0|O2|Oz] [--negative=ebx] TOOLCHAIN DOS_IMAGE NEW_OUTPUT'
end

toolchain, dos_image, output = ARGV.map { |path| File.expand_path(path) }
abort "Output already exists: #{output}" if File.exist?(output)
FileUtils.mkdir_p(output)

[toolchain, dos_image, output].each do |path|
  abort "Paths with whitespace are unsupported: #{path}" if path.match?(/\s/)
end

clang = File.join(toolchain, 'bin/clang')
lld = File.join(toolchain, 'bin/ld.lld')
objdump = File.join(toolchain, 'bin/llvm-objdump')
[[clang, 'clang'], [lld, 'ld.lld'], [objdump, 'llvm-objdump']].each do |path, name|
  abort "Missing executable: #{path}" unless File.executable?(path)
end
%w[ninja mcopy gdb].each do |tool|
  abort "Missing executable: #{tool}" unless system('which', tool, out: File::NULL)
end
qemu = ENV.fetch('QEMU_BIN', 'qemu-system-i386')
abort "Missing executable: #{qemu}" unless
  qemu.include?('/') ? File.executable?(qemu) : system('which', qemu, out: File::NULL)

resource_dir, status = Open3.capture2(clang, '-print-resource-dir')
abort 'Cannot locate Clang resource directory' unless status.success?
resource_include = File.join(resource_dir.strip, 'include')
installed_header = File.join(resource_include, 'ia16intrin.h')
source_root = File.realpath(File.join(__dir__, '../../../..'))
source_header = File.join(source_root, 'clang/lib/Headers/ia16intrin.h')
abort 'Installed IA16 intrinsic header is missing' unless File.file?(installed_header)
abort 'Installed IA16 intrinsic header differs from this source revision' unless
  FileUtils.compare_file(installed_header, source_header)

monitor = File.join(__dir__, 'monitor.c')
finish = File.join(__dir__, 'finish.c')
runtime_script = File.join(__dir__, 'runtime.ld')
finish_script = File.join(__dir__, 'finish.ld')
debugger = File.join(__dir__, 'debugger.rb')
inputs = [clang, lld, objdump, dos_image, monitor, finish, runtime_script,
          finish_script, debugger, source_header, installed_header, __FILE__]
inputs << File.join(resource_include, 'x86contextintrin.h')
input_hashes = inputs.to_h { |path| [path, Digest::SHA256.file(path).hexdigest] }

quote = ->(args) { Shellwords.join(args).gsub('$', '$$') }
ninja_path = lambda do |path|
  path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:')
end
flags = [clang, '--target=ia16-pc-msdos', '-march=i386', '-mmemory-model=tiny',
         '-std=gnu23', '-ffreestanding', '-fno-builtin', '-fno-stack-protector',
         '-fno-pic', '-fno-pie', '-fno-asynchronous-unwind-tables',
         '-Werror', "-#{optimization}", '-nostdinc', "-I#{resource_include}"]
compile_command = ->(source) { quote.call(flags + ['-c', source, '-o']) + ' $out' }
ir_command = quote.call(flags + ['-S', '-emit-llvm', monitor, '-o']) + ' $out'
link_command = lambda do |script|
  quote.call([lld, '-m', 'elf_ia16', '--oformat=binary', "-T#{script}"]) +
    ' -Map=$out.map $in -o $out'
end
File.write(File.join(output, 'build.ninja'), <<~NINJA)
  rule compile_monitor
    command = #{compile_command.call(monitor)}
  rule monitor_ir
    command = #{ir_command}
  rule compile_finish
    command = #{compile_command.call(finish)}
  rule link_probe
    command = #{link_command.call(runtime_script)}
  rule link_finish
    command = #{link_command.call(finish_script)}
  build monitor.o: compile_monitor #{ninja_path.call(monitor)} | #{ninja_path.call(installed_header)}
  build monitor.ll: monitor_ir #{ninja_path.call(monitor)} | #{ninja_path.call(installed_header)}
  build PROBE.COM: link_probe monitor.o | #{ninja_path.call(runtime_script)}
  build finish.o: compile_finish #{ninja_path.call(finish)}
  build PASS.COM: link_finish finish.o | #{ninja_path.call(finish_script)}
  build acceptance: phony PROBE.COM PASS.COM monitor.ll
  default acceptance
NINJA

abort 'Ninja build failed' unless system('ninja', '-C', output, 'acceptance')

ir = File.read(File.join(output, 'monitor.ll'))
abort 'Inline assembly found in the C guest' if ir.match?(/\basm\b/)
abort 'Guest did not lower through the real-mode context transfer builtin' unless
  ir.include?('@llvm.x86.ia16.realmode.context.transfer32')
abort 'Guest is missing the IA16 foreign far-entry32 boundary' unless
  ir.include?('ia16-far-entry32')
disassembly, status = Open3.capture2(objdump, '-d', '--mattr=+16bit-mode',
                                    File.join(output, 'monitor.o'))
abort 'Monitor disassembly failed' unless status.success?
File.write(File.join(output, 'monitor.dis'), disassembly)
abort 'Guest caller did not emit an indirect CALL FAR' unless
  disassembly.match?(/\blcall(?:w|l)?\s+\*[^\n]*/i)
abort 'Terminal transfer did not emit IRET' unless
  disassembly.match?(/\biret(?:w|l)?\b/i)

disk = File.join(output, 'guest.img')
FileUtils.cp(dos_image, disk)
autoexec = File.join(output, 'AUTOEXEC.BAT')
File.binwrite(autoexec, "@ECHO OFF\r\nPROBE.COM\r\nPASS.COM\r\n")
[['PROBE.COM', File.join(output, 'PROBE.COM')],
 ['PASS.COM', File.join(output, 'PASS.COM')],
 ['AUTOEXEC.BAT', autoexec], ['FDAUTO.BAT', autoexec]].each do |name, path|
  abort "mcopy #{name} failed" unless system('mcopy', '-o', '-i', disk, path, "::#{name}")
end

socket = File.join(output, 'qemu-gdb.sock')
debugcon = File.join(output, 'debugcon.log')
qemu_log = File.join(output, 'qemu.log')
qemu_command = [qemu, '-name', "llvm-ia16-context378-#{Process.pid}",
                '-machine', 'pc', '-cpu', '486', '-m', '16M', '-display', 'none',
                '-serial', 'none', '-monitor', 'none', '-no-reboot', '-nic', 'none',
                '-boot', 'a', '-drive', "file=#{disk},format=raw,if=floppy",
                '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
                '-debugcon', "file:#{debugcon}", '-global', 'isa-debugcon.iobase=0xe9',
                '-chardev', "socket,id=gdb0,path=#{socket},server=on,wait=off",
                '-gdb', 'chardev:gdb0']
guest = { pid: nil, reaped: false, exit_status: nil }
receipt = {
  state: 'prepared', optimization: optimization, negative_wrong_ebx_expectation: !!negative,
  pid: nil, command: qemu_command, toolchain: toolchain, inputs: input_hashes,
  image: disk, binary_sha256: Digest::SHA256.file(File.join(output, 'PROBE.COM')).hexdigest,
  expected: {
    gprs: IA16RealModeContext32Debugger::OUTPUT_GPRS,
    flags: IA16RealModeContext32Debugger::NORMALIZED_FLAGS,
    sp: 42, scratch_bytes: 42,
    incoming_high_words: IA16RealModeContext32Debugger::SEED_HIGH_WORDS
  }
}
receipt_path = File.join(output, 'receipt.json')
File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
pid = Process.spawn(*qemu_command, out: qemu_log, err: [:child, :out])
guest[:pid] = pid

begin
  receipt[:state] = 'running'
  receipt[:pid] = pid
  File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
  ready_line = nil
  ready_values = nil
  loop do
    if File.file?(debugcon)
      ready_line = File.binread(debugcon).lines.find do |line|
        line.match?(/^CTX378_READY /)
      end
      ready_values = ready_line&.match(
        /\ACTX378_READY ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{8}) ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{4})\n\z/i
      )
      break if ready_values
    end
    exited = Process.waitpid2(pid, Process::WNOHANG)
    if exited
      guest[:reaped] = true
      guest[:exit_status] = exited[1].exitstatus
      raise "Guest exited before debugger readiness (#{guest[:exit_status]})"
    end
    sleep 0.01
  end

  entry_segment = Integer(ready_values[1], 16)
  entry_offset = Integer(ready_values[2], 16)
  release_address = Integer(ready_values[3], 16)
  landing_offset = Integer(ready_values[4], 16)
  scratch_offset = Integer(ready_values[5], 16)
  stack_segment = Integer(ready_values[6], 16)
  expected_stack_segment = (entry_segment + (scratch_offset >> 4)) & 0xffff
  raise 'Terminal SS is not the paragraph alias of the scratch region' unless
    stack_segment == expected_stack_segment && (scratch_offset & 15).zero?
  receipt[:guest_ready] = {
    line: ready_line, entry_segment: entry_segment, entry_offset: entry_offset,
    release_address: release_address, landing_offset: landing_offset,
    scratch_offset: scratch_offset, stack_segment: stack_segment
  }
  File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")

  oracle = IA16RealModeContext32Debugger.observe(
    socket, entry_segment, entry_offset, release_address, landing_offset,
    scratch_offset, output, negative: !!negative
  )
  receipt[:entry_observation] = oracle[:entry]
  receipt[:seeded_observation] = oracle[:seeded]
  receipt[:terminal_observation] = oracle[:output]
  receipt[:oracle_mismatches] = oracle[:mismatches]

  _, status = Process.wait2(pid)
  guest[:reaped] = true
  guest[:exit_status] = status.exitstatus
  markers = File.binread(debugcon)
  expected_markers = "#{ready_line}CTX378_LAND\nP"
  abort "Expected guest markers #{expected_markers.inspect}, got #{markers.inspect}" unless
    markers == expected_markers
  abort "Guest exited #{guest[:exit_status]}, expected DOS batch completion exit 1" unless
    guest[:exit_status] == 1
  abort 'Input changed during acceptance' unless
    input_hashes.all? { |path, hash| Digest::SHA256.file(path).hexdigest == hash }

  visible_processes, ps_status = Open3.capture2('ps', '-eo', 'args')
  abort 'Could not inspect host-visible guest processes' unless ps_status.success?
  abort 'Owned QEMU remains after acceptance' if
    visible_processes.lines.any? { |line| line.include?(qemu) && line.include?(disk) }

  receipt[:state] = 'passed'
  receipt[:exit_status] = guest[:exit_status]
  receipt[:markers] = markers
  receipt[:assertions] = [
    'C-only indirect CALL FAR reaches the annotated foreign entry',
    'foreign entry receives debugger-seeded, distinct full GPR upper halves',
    'terminal transfer restores seven edited full-width GPR values',
    'terminal transfer restores DS/ES/FS/GS and CS:IP',
    'terminal transfer zero-extends ESP and restores the exact SS:SP boundary',
    'terminal transfer applies the requested low FLAGS mask and reserved bit',
    '42-byte scratch and adjacent guard regions stay in owned disjoint storage',
    'terminal C continuation recovers a monitor stack and exits through DOS'
  ]
  receipt[:negative_oracle_control] = 'wrong EBX expectation is rejected in isolation' if negative
  File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
  puts "PASS IA16 real-mode context32 -#{optimization}#{negative ? ' wrong-EBX oracle control' : ''}"
ensure
  unless guest[:reaped] || !guest[:pid]
    begin
      Process.kill('TERM', pid)
      _, status = Process.wait2(pid)
      guest[:reaped] = true
      guest[:exit_status] = status.exitstatus
    rescue Errno::ESRCH, Errno::ECHILD
      guest[:reaped] = true
    end
  end
  receipt[:exit_status] = guest[:exit_status]
  receipt[:state] = 'guest-exited' unless receipt[:state] == 'passed'
  File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
end
