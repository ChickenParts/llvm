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
unless ARGV.size == 3 && %w[O0 O2 Oz].include?(opt)
  abort 'Usage: run.rb [--opt=O0|O2|Oz] TOOLCHAIN DOS_IMAGE NEW_OUTPUT'
end

sdk, image, out = ARGV.map { |path| File.expand_path(path) }
abort "Output already exists: #{out}" if File.exist?(out)
FileUtils.mkdir_p(out)
clang = File.join(sdk, 'bin/clang')
lld = File.join(sdk, 'bin/ld.lld')
objdump = File.join(sdk, 'bin/llvm-objdump')
abort "Missing executable: #{clang}" unless File.executable?(clang)
abort "Missing executable: #{lld}" unless File.executable?(lld)
abort "Missing executable: #{objdump}" unless File.executable?(objdump)
%w[ninja mcopy gdb ps].each do |tool|
  abort "Missing executable: #{tool}" unless system('which', tool, out: File::NULL)
end
qemu = ENV.fetch('QEMU_BIN', 'qemu-system-i386')
qemu_available = qemu.include?('/') ? File.executable?(qemu) :
                                     system('which', qemu, out: File::NULL)
abort "Missing executable: #{qemu}" unless qemu_available
resource, status = Open3.capture2(clang, '-print-resource-dir')
abort 'Cannot locate Clang resource directory' unless status.success?
header = File.join(resource.strip, 'include', 'ia16intrin.h')
source = File.join(__dir__, 'farcall.c')
finish_source = File.join(__dir__, 'finish.c')
linker_script = File.join(__dir__, 'runtime.ld')
inputs = [clang, lld, objdump, header, image, source, finish_source,
          linker_script, __FILE__, File.join(__dir__, 'debugger.rb')]
hashes = inputs.to_h { |path| [path, Digest::SHA256.file(path).hexdigest] }
flags = [clang, '--target=ia16-pc-msdos', '-march=i386',
         '-mmemory-model=tiny', '-std=gnu23', '-ffreestanding',
         '-fno-builtin', '-fno-stack-protector', '-fno-pic', '-fno-pie',
         '-fno-asynchronous-unwind-tables', '-fwatcom-compat',
         '-mgeneral-regs-only',
         '-Werror', "-#{opt}"]
quote = ->(args) { Shellwords.join(args).gsub('$', '$$') }
abort 'Newline or pipe in fixture path' if
  [source, finish_source, linker_script].any? { |path| path.match?(/[\n\r|]/) }
ninja_path = ->(path) { path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  rule compile
    command = #{quote.call(flags + ['-c', source, '-o'])} $out
  rule ir
    command = #{quote.call(flags + ['-S', '-emit-llvm', source, '-o'])} $out
  rule finish
    command = #{quote.call(flags + ['-c', finish_source, '-o'])} $out
  rule link
    command = #{quote.call([lld, '-m', 'elf_ia16', '--oformat=binary', "-T#{linker_script}"])} -Map=${out}.map $in -o $out
  build farcall.o: compile #{ninja_path.call(source)} | #{ninja_path.call(header)}
  build farcall.ll: ir #{ninja_path.call(source)} | #{ninja_path.call(header)}
  build finish.o: finish #{ninja_path.call(finish_source)}
  build FARCALL.COM: link farcall.o | #{ninja_path.call(linker_script)}
  build PASS.COM: link finish.o | #{ninja_path.call(linker_script)}
  build acceptance: phony FARCALL.COM PASS.COM farcall.ll
NINJA
abort 'Ninja build failed' unless system('ninja', '-C', out, 'acceptance')
ir = File.read(File.join(out, 'farcall.ll'))
abort 'Inline assembly found in the fixture' if ir.match?(/\basm\b/)
abort 'Fixture did not lower through the RETF call intrinsic' unless
  ir.include?('@llvm.x86.ia16.firmware.farcall32.stack')
debugger_offsets = FarCallDebugger.offsets(objdump, out)

disk = File.join(out, 'guest.img')
FileUtils.cp(image, disk)
autoexec = File.join(out, 'AUTOEXEC.BAT')
File.binwrite(autoexec, "@ECHO OFF\r\nFARCALL.COM\r\nPASS.COM\r\n")
[['FARCALL.COM', File.join(out, 'FARCALL.COM')],
 ['PASS.COM', File.join(out, 'PASS.COM')], ['AUTOEXEC.BAT', autoexec],
 ['FDAUTO.BAT', autoexec]].each do |name, path|
  abort "mcopy #{name} failed" unless system('mcopy', '-o', '-i', disk, path, "::#{name}")
end
disk_sha256 = Digest::SHA256.file(disk).hexdigest

debug_log = File.join(out, 'debugcon.log')
gdb_socket = File.join(out, 'gdb.sock')
qemu_name = "llvm-farcall379-#{Process.pid}"
command = [qemu,
           '-name', qemu_name,
           '-machine', 'pc', '-cpu', '486', '-m', '16M', '-display', 'none',
           '-serial', 'none', '-monitor', 'none', '-no-reboot', '-nic', 'none',
           '-boot', 'a', '-drive', "file=#{disk},format=raw,if=floppy",
           '-global', 'isa-debugcon.iobase=0xe9',
           '-debugcon', "file:#{debug_log}",
           '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04',
           '-chardev', "socket,id=gdb0,path=#{gdb_socket},server=on,wait=off",
           '-gdb', 'chardev:gdb0']
log = File.join(out, 'qemu.log')
receipt_path = File.join(out, 'receipt.json')
receipt = {
  state: 'running', command: command, inputs: hashes,
  binary_sha256: Digest::SHA256.file(File.join(out, 'FARCALL.COM')).hexdigest,
  finish_binary_sha256: Digest::SHA256.file(File.join(out, 'PASS.COM')).hexdigest,
  ninja_sha256: Digest::SHA256.file(File.join(out, 'build.ninja')).hexdigest,
  disk_sha256: disk_sha256, optimization: opt, debugger_oracle: true,
  expected: {
    calls: 2, input_gprs: FarCallDebugger::INPUT_GPRS,
    output_gprs: FarCallDebugger::OUTPUT_GPRS,
    entry_flags: 0x0cd7, output_flags: FarCallDebugger::OUTPUT_FLAGS,
    register_image_bytes: 38, scratch_bytes_below_sp: 46,
    debug_traps: 4, restored_monitor_if: true, returned_df: false
  }
}
taken = false
pid = Process.spawn(*command, out: log, err: [:child, :out])
begin
  receipt[:pid] = pid
  receipt[:qemu_name] = qemu_name
  File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
  cs_marker = nil
  marker_prefix = ''
  loop do
    if File.file?(debug_log)
      debug_contents = File.binread(debug_log)
      marker_prefix = 'IBK' if debug_contents.start_with?('IBK')
      cs_marker = debug_contents.delete_prefix(marker_prefix)[
        /\AS([0-9a-f]{4})\n/, 0
      ]
      break if cs_marker
    end
    if (exited = Process.waitpid2(pid, Process::WNOHANG))
      taken = true
      receipt[:exit_status] = exited.last.exitstatus
      abort 'Guest exited before the RETF debugger rendezvous'
    end
    sleep 0.01
  end
  cs = Integer(cs_marker[1, 4], 16)
  FarCallDebugger.observe(gdb_socket, debugger_offsets, cs, out)
  _, qemu_status = Process.waitpid2(pid)
  taken = true
  receipt[:exit_status] = qemu_status.exitstatus
  abort "Expected QEMU exit 1, got #{qemu_status.inspect}" unless qemu_status.exitstatus == 1
  expected_markers = marker_prefix + cs_marker + '01RP'
  markers = File.binread(debug_log)
  abort "Expected guest markers #{expected_markers.inspect}, got #{markers.inspect}" unless
    markers == expected_markers
  receipt[:markers] = markers
  abort 'Inputs changed while the guest ran' unless hashes.all? do |path, hash|
    Digest::SHA256.file(path).hexdigest == hash
  end
  receipt[:passed] = true
  puts "PASS #{opt}: two C far procedures returned with RETF; input/output register images, flags, stack, and DOS continuation matched"
ensure
  unless taken
    begin
      Process.kill('TERM', pid)
    rescue Errno::ESRCH
    end
    Process.waitpid(pid)
  end
  visible_processes, ps_status = Open3.capture2('ps', '-eo', 'args')
  raise 'Could not inspect host-visible guest processes during cleanup' unless ps_status.success?
  raise 'Owned QEMU remains after cleanup' if
    visible_processes.lines.any? { |line| line.include?(qemu_name) }
  receipt[:state] = receipt[:passed] ? 'passed' : 'reaped'
  File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
end
