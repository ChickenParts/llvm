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
oracle = ARGV.delete('--oracle')
opt_arg = ARGV.find { |arg| arg.start_with?('--opt=') }
ARGV.delete(opt_arg) if opt_arg
opt = opt_arg ? opt_arg.delete_prefix('--opt=') : 'O2'
unless ARGV.size == 3 && %w[O0 O2 Oz].include?(opt) && !(negative && oracle)
  abort 'Usage: run.rb [--negative|--oracle] [--opt=O0|O2|Oz] TOOLCHAIN DOS_IMAGE NEW_OUTPUT'
end

sdk, image, out = ARGV.map { |path| File.expand_path(path) }
abort "Output already exists: #{out}" if File.exist?(out)
FileUtils.mkdir_p(out)
clang = File.join(sdk, 'bin/clang')
lld = File.join(sdk, 'bin/ld.lld')
resource, status = Open3.capture2(clang, '-print-resource-dir')
abort 'Cannot locate Clang resource directory' unless status.success?
header = File.join(resource.strip, 'include', 'ia16intrin.h')
source = File.join(__dir__, 'reflect.c')
finish_source = File.join(__dir__, 'finish.c')
script = File.join(__dir__, 'runtime.ld')
objdump = File.join(sdk, 'bin/llvm-objdump')
inputs = [clang, lld, header, image, source, finish_source, script, __FILE__]
inputs.concat([objdump, File.join(__dir__, 'debugger.rb')]) if oracle
hashes = inputs.to_h { |path| [path, Digest::SHA256.file(path).hexdigest] }
flags = [clang, '--target=ia16-pc-msdos', '-march=i386',
         '-mmemory-model=tiny', '-std=gnu23', '-ffreestanding',
         '-fno-builtin', '-fno-stack-protector', '-fno-pic', '-fno-pie',
         '-fno-asynchronous-unwind-tables', '-mgeneral-regs-only',
         '-Werror', "-#{opt}"]
flags << '-DREFLECT_NEGATIVE' if negative
flags << '-DREFLECT_ORACLE' if oracle
quote = ->(args) { Shellwords.join(args).gsub('$', '$$') }
abort 'Newline or pipe in fixture path' if
  [source, finish_source, script].any? { |p| p.match?(/[\n\r|]/) }
ninja_path = ->(path) { path.gsub('$', '$$').gsub(' ', '$ ').gsub(':', '$:') }
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  rule compile
    command = #{quote.call(flags + ['-c', source, '-o'])} $out
  rule ir
    command = #{quote.call(flags + ['-S', '-emit-llvm', source, '-o'])} $out
  rule finish
    command = #{quote.call(flags + ['-c', finish_source, '-o'])} $out
  rule link
    command = #{quote.call([lld, '-m', 'elf_ia16', '--oformat=binary', "-T#{script}"])} -Map=${out}.map $in -o $out
  build reflect.o: compile #{ninja_path.call(source)} | #{ninja_path.call(header)}
  build reflect.ll: ir #{ninja_path.call(source)} | #{ninja_path.call(header)}
  build finish.o: finish #{ninja_path.call(finish_source)}
  build REFLECT.COM: link reflect.o | #{ninja_path.call(script)}
  build PASS.COM: link finish.o | #{ninja_path.call(script)}
  build acceptance: phony REFLECT.COM PASS.COM reflect.ll
NINJA
abort 'Ninja build failed' unless system('ninja', '-C', out, 'acceptance')
ir = File.read(File.join(out, 'reflect.ll'))
abort 'Inline assembly found in the fixture' if ir.match?(/\basm\b/)
abort 'Fixture did not lower through the reflection intrinsic' unless
  ir.include?('@llvm.x86.ia16.firmware.intrchain32.stack')
oracle_offsets = ReflectionDebugger.offsets(objdump, out) if oracle

disk = File.join(out, 'guest.img')
FileUtils.cp(image, disk)
autoexec = File.join(out, 'AUTOEXEC.BAT')
File.binwrite(autoexec, "@ECHO OFF\r\nREFLECT.COM\r\nPASS.COM\r\n")
[['REFLECT.COM', File.join(out, 'REFLECT.COM')],
 ['PASS.COM', File.join(out, 'PASS.COM')], ['AUTOEXEC.BAT', autoexec],
 ['FDAUTO.BAT', autoexec]].each do |name, path|
  abort "mcopy #{name} failed" unless system('mcopy', '-o', '-i', disk, path, "::#{name}")
end

debug_log = File.join(out, 'debugcon.log')
command = [ENV.fetch('QEMU_BIN', 'qemu-system-i386'),
           '-name', "llvm-reflect376-#{Process.pid}",
           '-machine', 'pc', '-cpu', '486', '-m', '16M', '-display', 'none',
           '-serial', 'none', '-monitor', 'none', '-no-reboot', '-nic', 'none',
           '-boot', 'a', '-drive', "file=#{disk},format=raw,if=floppy",
           '-debugcon', "file:#{debug_log}",
           '-qmp', "unix:#{File.join(out, 'qmp.sock')},server=on,wait=off",
           '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04']
gdb_socket = File.join(out, 'gdb.sock')
command.concat(['-chardev', "socket,id=gdb0,path=#{gdb_socket},server=on,wait=off",
                '-gdb', 'chardev:gdb0']) if oracle
log = File.join(out, 'qemu.log')
receipt_path = File.join(out, 'receipt.json')
receipt = { state: 'running', command: command, inputs: hashes,
            binary_sha256: Digest::SHA256.file(File.join(out, 'REFLECT.COM')).hexdigest,
            optimization: opt, negative: !!negative, debugger_oracle: !!oracle }
taken = false
pid = Process.spawn(*command, out: log, err: [:child, :out])
begin
  receipt[:pid] = pid
  File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
  oracle_ready = nil
  if oracle
    loop do
      if File.file?(debug_log)
        oracle_ready = File.binread(debug_log)[/\AS([0-9a-f]{4})\n/, 0]
        break if oracle_ready
      end
      if (exited = Process.waitpid2(pid, Process::WNOHANG))
        taken = true
        receipt[:exit_status] = exited.last.exitstatus
        abort 'Guest exited before debugger rendezvous'
      end
      sleep 0.01
    end
    cs = Integer(oracle_ready[1, 4], 16)
    ReflectionDebugger.observe(gdb_socket, oracle_offsets, cs, out)
  end
  _, status = Process.waitpid2(pid)
  taken = true
  receipt[:exit_status] = status.exitstatus
  expected = negative ? (13 << 1) | 1 : 1
  abort "Expected QEMU exit #{expected}, got #{status.inspect}" unless status.exitstatus == expected
  expected_markers = if oracle
                       oracle_ready + '0123RP'
                     elsif negative
                       'S'
                     else
                       'S0123RP'
                     end
  markers = File.binread(debug_log)
  abort "Expected guest markers #{expected_markers}, got #{markers.inspect}" unless
    markers == expected_markers
  receipt[:markers] = markers
  abort 'Inputs changed while the guest ran' unless hashes.all? do |path, hash|
    Digest::SHA256.file(path).hexdigest == hash
  end
  receipt[:passed] = true
  label = negative ? 'bad EBP result rejected' : 'four real IRET returns and DOS batch continuation'
  puts "PASS #{opt} #{label}"
ensure
  unless taken
    begin
      Process.kill('TERM', pid)
    rescue Errno::ESRCH
    end
    Process.waitpid(pid)
  end
  receipt[:state] = 'reaped'
  File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
end
