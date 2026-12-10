#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'json'
require 'shellwords'

abort "usage: #{$PROGRAM_NAME} TOOLCHAIN NEW_OUTPUT" unless ARGV.size == 2
toolchain, output = ARGV.map { |path| File.expand_path(path) }
fixture = File.expand_path(__dir__)
boot = File.join(File.dirname(fixture), 'interrupt-runtime/boot.asm')
script = File.join(File.dirname(fixture), 'flags-restricted-runtime/runtime.ld')
clang = File.join(toolchain, 'bin/clang')
ld = File.join(toolchain, 'bin/ld.lld')
objcopy = File.join(toolchain, 'bin/llvm-objcopy')
tool_hashes = [clang, ld, objcopy].to_h { |path| [path, Digest::SHA256.file(path).hexdigest] }
Dir.mkdir(output)

flags = %w[--target=ia16-none-elf -march=80286 -mmemory-model=tiny -std=c23
           -ffreestanding -fno-stack-protector -Werror]

def command(*argv)
  Shellwords.join(argv).gsub('$', '$$')
end

Dir.chdir(output) do
  File.write('build.ninja', <<~NINJA)
    rule boot
      command = #{command('nasm', '-f', 'bin', boot, '-o')} boot.bin
    rule monitor
      command = #{command('nasm', '-f', 'elf32', File.join(fixture, 'v86.asm'), '-o')} monitor.o
    rule cc
      command = #{command(clang, *flags)} $opt -c #{command(File.join(fixture, 'probe.c'))} -o $out
    rule link
      command = #{command(ld, '-m', 'elf_ia16', '-T', script)} $in -o $out
    rule binary
      command = #{command(objcopy, '-O', 'binary')} $in $out
    build boot.bin: boot
    build monitor.o: monitor
    build o0.o: cc
      opt = -O0
    build oz-lto.o: cc
      opt = -Oz -flto -ffunction-sections
    build o0.elf: link monitor.o o0.o
    build oz-lto.elf: link monitor.o oz-lto.o
    build o0.bin: binary o0.elf
    build oz-lto.bin: binary oz-lto.elf
    default boot.bin o0.bin oz-lto.bin
  NINJA
  abort 'Ninja failed' unless system('ninja')
  boot_bytes = File.binread('boot.bin')
  abort 'invalid boot sector' unless
    boot_bytes.bytesize == 512 && boot_bytes.byteslice(510, 2) == "\x55\xaa".b

  %w[o0 oz-lto].each do |lane|
    payload = File.binread("#{lane}.bin")
    abort 'payload exceeds boot sector read' if payload.bytesize > 8192
    disk = File.join(output, "#{lane}.img")
    File.binwrite(disk, (boot_bytes + payload).ljust(1_474_560, "\0"))
    argv = ['qemu-system-i386', '-name', "ia16-msw-#{lane}",
            '-machine', 'pc', '-cpu', '486', '-m', '16', '-display', 'none',
            '-serial', 'none', '-monitor', 'none', '-no-reboot', '-boot', 'a',
            '-nic', 'none', '-drive', "file=#{disk},format=raw,if=floppy",
            '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04']
    pid = Process.spawn(*argv, out: "#{lane}.log", err: [:child, :out])
    result = { pid: pid, argv: argv, tool_sha256: tool_hashes,
               image_sha256: Digest::SHA256.file(disk).hexdigest }
    reaped = false
    begin
      _, status = Process.wait2(pid)
      reaped = true
      result[:exit_status] = status.exitstatus
    ensure
      unless reaped
        begin
          Process.kill('TERM', pid)
          Process.wait(pid)
        rescue Errno::ESRCH, Errno::ECHILD
          # The owned guest has already exited.
        end
      end
      File.write("#{lane}.json", JSON.pretty_generate(result) + "\n")
    end
    abort "#{lane}: unexpected guest exit #{status.inspect}" unless status.exitstatus == 1
    puts "#{lane}: real-mode PE=0 and V86 PE=1"
  end
end
