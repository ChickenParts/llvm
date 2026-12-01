#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'

require_relative 'debugger'

transparent = ARGV.delete('--transparent')
optimization = ARGV.find { |arg| arg.start_with?('--opt=') }
ARGV.delete(optimization) if optimization
optimization = optimization ? optimization.delete_prefix('--opt=') : 'O2'
unless ARGV.size == 3 && %w[O0 O2 Oz].include?(optimization)
  abort 'Usage: run.rb [--transparent] [--opt=O0|O2|Oz] TOOLCHAIN DOS_IMAGE NEW_OUTPUT'
end

toolchain, dos_image, output = ARGV.map { |path| File.expand_path(path) }
source_root = File.realpath(File.join(__dir__, '../../../..'))
abort "Output already exists: #{output}" if File.exist?(output)
FileUtils.mkdir_p(output)

%w[toolchain dos_image output source_root].each do |name|
  value = binding.local_variable_get(name)
  abort "Paths with whitespace are unsupported: #{value}" if value.match?(/\s/)
end

clang = File.join(toolchain, 'bin/clang')
ld = File.join(toolchain, 'bin/ld.lld')
objdump = File.join(toolchain, 'bin/llvm-objdump')
%w[clang ld.lld llvm-objdump].zip([clang, ld, objdump]).each do |name, path|
  abort "Missing executable: #{path}" unless File.executable?(path)
end
%w[ninja mcopy gdb].each do |tool|
  abort "Missing executable: #{tool}" unless system('which', tool, out: File::NULL)
end

resource_dir, status = Open3.capture2(clang, '-print-resource-dir')
abort 'Cannot locate Clang resource directory' unless status.success?
resource_include = File.join(resource_dir.strip, 'include')
source_header = File.join(source_root, 'clang/lib/Headers/ia16intrin.h')
installed_header = File.join(resource_include, 'ia16intrin.h')
abort 'Installed IA16 intrinsic header is missing' unless File.file?(installed_header)
abort 'Installed IA16 intrinsic header differs from this source revision' unless
  FileUtils.compare_file(installed_header, source_header)

monitor = File.join(__dir__, 'monitor.c')
finish = File.join(__dir__, 'finish.c')
runtime_script = File.join(__dir__, 'runtime.ld')
finish_script = File.join(__dir__, 'finish.ld')
debugger = File.join(__dir__, 'debugger.rb')
inputs = [clang, ld, objdump, dos_image, monitor, finish, runtime_script,
          finish_script, debugger, source_header, installed_header,
          File.join(resource_include, 'x86contextintrin.h'), __FILE__]
input_hashes = inputs.to_h { |path| [path, Digest::SHA256.file(path).hexdigest] }

build_dir = output
flags = [
  '--target=ia16-pc-msdos', '-march=i386', '-mmemory-model=tiny',
  '-std=gnu23', '-ffreestanding', '-fno-builtin', '-fno-stack-protector',
  '-fno-pic', '-fno-pie', '-fno-asynchronous-unwind-tables', '-Werror',
  "-#{optimization}", '-nostdinc', "-I#{resource_include}"
]
finish_flags = flags.dup
flags << '-DTEST_TRANSPARENT_RETURN' if transparent
compile_monitor_command = ([clang] + flags + ['-c', monitor, '-o']).shelljoin + ' $out'
monitor_ir_command = ([clang] + flags + ['-S', '-emit-llvm', monitor, '-o']).shelljoin + ' $out'
compile_finish_command = ([clang] + finish_flags + ['-c', finish, '-o']).shelljoin + ' $out'
link_probe_command = ([ld, '--oformat=binary', '-m', 'elf_ia16', '-T', runtime_script]).shelljoin + ' $in -o $out'
link_finish_command = ([ld, '--oformat=binary', '-m', 'elf_ia16', '-T', finish_script]).shelljoin + ' $in -o $out'
build_ninja = <<~NINJA
  rule compile_monitor
    command = #{compile_monitor_command}
  rule monitor_ir
    command = #{monitor_ir_command}
  rule compile_finish
    command = #{compile_finish_command}
  rule link_probe
    command = #{link_probe_command}
  rule link_finish
    command = #{link_finish_command}
  build monitor.o: compile_monitor #{monitor}
  build monitor.ll: monitor_ir #{monitor}
  build PROBE.COM: link_probe monitor.o | #{runtime_script}
  build finish.o: compile_finish #{finish}
  build PASS.COM: link_finish finish.o | #{finish_script}
  build acceptance: phony PROBE.COM PASS.COM monitor.ll
  default acceptance
NINJA
File.write(File.join(build_dir, 'build.ninja'), build_ninja)
abort 'Ninja build failed' unless system('ninja', '-C', build_dir, 'acceptance')

ir = File.read(File.join(build_dir, 'monitor.ll'))
abort 'Monitor used inline assembly' if ir.match?(/\basm\b/)
abort 'Monitor is missing the IA16 context transfer intrinsic' unless
  ir.include?('@llvm.x86.ia16.context.transfer32')
abort 'Monitor is missing the far-entry32 function attribute' unless
  ir.include?('ia16-far-entry32')

disassembly, status = Open3.capture2(objdump, '-d', '--mattr=+16bit-mode',
                                    File.join(build_dir, 'monitor.o'))
abort 'Monitor disassembly failed' unless status.success?
abort 'The C foreign caller did not emit an indirect CALL FAR' unless
  disassembly.match?(/\blcall(?:w|l)?\s+\*[^\n]*/i)
abort 'The foreign entry did not emit a far return' unless
  disassembly.match?(/<foreign_entry>:[\s\S]*?\blret(?:w|l)?\b/i)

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
trace = File.join(output, 'qemu-int.log')
qemu_log = File.join(output, 'qemu.log')
qemu = ENV.fetch('QEMU_BIN', 'qemu-system-i386')
command = [qemu, '-name', "llvm-ia16-far373-#{Process.pid}", '-machine', 'pc',
           '-cpu', '486', '-m', '16M', '-display', 'none', '-serial', 'none',
           '-monitor', 'none', '-no-reboot', '-nic', 'none', '-boot', 'a',
           '-drive', "file=#{disk},format=raw,if=floppy",
           '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
           '-debugcon', "file:#{debugcon}", '-global', 'isa-debugcon.iobase=0xe9',
           '-chardev', "socket,id=gdb0,path=#{socket},server=on,wait=off",
           '-gdb', 'chardev:gdb0', '-d', 'int', '-D', trace]
pid = Process.spawn(*command, out: qemu_log, err: [:child, :out])
guest = { pid: pid, reaped: false, exit_status: nil }
receipt = {
  state: 'running', optimization: optimization, pid: pid, command: command,
  toolchain: toolchain, inputs: input_hashes, image: disk,
  expected: {
    entry_outcomes: transparent ? %w[transparent transparent success] : %w[failure failure success],
    high_words: IA16FarEntryDebugger::HIGH_WORDS,
    protected_selectors: { cs: 8, ds: 16, es: 24, ss: 16 }
  }
}
File.write(File.join(output, 'receipt.json'), JSON.pretty_generate(receipt))

begin
  ready = nil
  loop do
    if File.file?(debugcon)
      ready = File.read(debugcon).match(/^(?:IBK)?FAR373_READY ([0-9a-f]{4}) ([0-9a-f]{4}) ([0-9a-f]{8})$/i)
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

  entry_segment = Integer(ready[1], 16)
  entry_offset = Integer(ready[2], 16)
  gate_address = Integer(ready[3], 16)
  receipt[:guest_ready] = {
    entry_segment: entry_segment, entry_offset: entry_offset,
    gate_linear_address: gate_address
  }
  File.write(File.join(output, 'receipt.json'), JSON.pretty_generate(receipt))

  oracle = IA16FarEntryDebugger.seed(
    socket, entry_segment, entry_offset, gate_address, 3, output,
    outcomes: transparent ? %i[transparent transparent success] : %i[failure failure success],
    failure_segments: { ds: 0x2345, es: 0x3456, fs: 0x4567, gs: 0x5678 },
    success_segments: { fs: 0x4567, gs: 0x5678 },
    protected_selectors: { cs: 8, ds: 16, es: 24, ss: 16 }
  )
  receipt[:entry_observations] = oracle[:entries]
  receipt[:return_observations] = oracle[:returns]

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
  receipt[:exit_status] = guest[:exit_status]
  receipt[:state] = guest[:reaped] ? 'guest-exited' : 'guest-running'
  File.write(File.join(output, 'receipt.json'), JSON.pretty_generate(receipt))
end

visible_processes, ps_status = Open3.capture2('ps', '-eo', 'args')
abort 'Could not inspect host-visible guest processes' unless ps_status.success?
abort 'Owned QEMU remains after acceptance' if
  visible_processes.lines.any? { |line| line.include?(qemu) && line.include?(disk) }
abort "Guest exited #{guest[:exit_status]}, expected DOS batch completion exit 1" unless
  guest[:exit_status] == 1
abort 'Input changed during acceptance' unless
  inputs.all? { |path| Digest::SHA256.file(path).hexdigest == input_hashes[path] }

receipt[:state] = 'passed'
receipt[:assertions] = [
  'C-only indirect CALL FAR reaches the annotated entry',
  'two failure entries capture seeded full-width GPR and distinct segment state',
  (transparent ?
    'two RETF continuations preserve full GPRs, segments and FLAGS with both IF states and an intact scratch-floor canary' :
    'two RETF continuations preserve full GPRs and segments and set CF'),
  'successful entry resumes the original 16-bit protected continuation',
  'protected continuation uses selectors 8/16/24/16 and clears CF',
  'DOS restoration and AUTOEXEC batch completion succeed'
]
File.write(File.join(output, 'receipt.json'), JSON.pretty_generate(receipt))
mode = transparent ? 'transparent far entry32' : 'foreign far entry32'
puts "PASS IA16 #{mode} at -#{optimization}"
