#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'json'
require 'shellwords'

abort "usage: #{$PROGRAM_NAME} TOOLCHAIN NEW_OUTPUT qemu|bochs" unless
  ARGV.size == 3 && %w[qemu bochs].include?(ARGV[2])
toolchain, output = ARGV.take(2).map { |path| File.expand_path(path) }
bochs = ARGV[2] == 'bochs'
fixture = File.expand_path(__dir__)
boot = File.join(File.dirname(fixture), 'interrupt-runtime/boot.asm')
script = File.join(File.dirname(fixture), 'flags-restricted-runtime/runtime.ld')
clang, ld, objcopy = %w[clang ld.lld llvm-objcopy].map { |tool| File.join(toolchain, 'bin', tool) }
tools = [clang, ld, objcopy].to_h { |path| [path, Digest::SHA256.file(path).hexdigest] }
flags = %w[--target=ia16-none-elf -march=i386 -mmemory-model=tiny -std=c23
           -ffreestanding -fno-stack-protector -Werror -mllvm -verify-machineinstrs]
Dir.mkdir(output)

def command(*argv)
  Shellwords.join(argv).gsub('$', '$$')
end

def run_guest(argv, disk, log, marker_log, tools, bochs)
  pid = Process.spawn(*argv, out: log, err: [:child, :out])
  record = { pid: pid, argv: argv, tool_sha256: tools,
             image_sha256: Digest::SHA256.file(disk).hexdigest }
  reaped = false
  begin
    if bochs
      loop do
        markers = File.read(marker_log)
        break if markers.match?(/PM_COPY_(OK|FAIL|FATAL)[^\n]*\n/)
        if Process.waitpid2(pid, Process::WNOHANG)
          reaped = true
          break
        end
        sleep 0.01
      end
    else
      _, status = Process.wait2(pid)
      reaped = true
      record[:exit_status] = status.exitstatus
    end
  ensure
    unless reaped
      begin
        Process.kill('TERM', pid)
        Process.wait(pid)
      rescue Errno::ESRCH, Errno::ECHILD
        # The owned guest has already exited.
      end
    end
    File.write("#{disk}.json", JSON.pretty_generate(record) + "\n")
  end

  markers = File.read(marker_log)
  abort "#{disk}: protected-mode copy failed: #{markers.lines.grep(/PM_COPY/).join}" unless
    markers.include?('PM_COPY_OK') && !markers.match?(/PM_COPY_(FAIL|FATAL)/)
  if bochs
    abort "#{disk}: missing cached DS/ES limit faults" unless markers.include?('PM_COPY_OK limits=3')
  else
    abort "#{disk}: unexpected QEMU exit #{record[:exit_status]}" unless record[:exit_status] == 1
  end
  puts "#{File.basename(disk)}: #{markers.lines.grep(/PM_COPY_OK/).last.strip}"
end

Dir.chdir(output) do
  File.write('build.ninja', <<~NINJA)
    rule boot
      command = #{command('nasm', '-f', 'bin', boot, '-o')} boot.bin
    rule monitor
      command = #{command('nasm', '-f', 'elf32', File.join(fixture, 'start.asm'), '-o')} monitor.o
    rule cc
      command = #{command(clang, *flags)} $opt -c #{command(File.join(fixture, 'probe.c'))} -o $out
    rule ir
      command = #{command(clang, *flags)} -Oz -S -emit-llvm #{command(File.join(fixture, 'probe.c'))} -o $out
    rule link
      command = #{command(ld, '-m', 'elf_ia16', '-T', script)} $in -o $out
    rule binary
      command = #{command(objcopy, '-O', 'binary', '-R', '.bss')} $in $out
    build boot.bin: boot
    build monitor.o: monitor
    build probe.ll: ir
    build o0.o: cc
      opt = -O0
    build oz-lto.o: cc
      opt = -Oz -flto -ffunction-sections
    build o0.elf: link monitor.o o0.o
    build oz-lto.elf: link monitor.o oz-lto.o
    build o0.bin: binary o0.elf
    build oz-lto.bin: binary oz-lto.elf
    default boot.bin probe.ll o0.bin oz-lto.bin
  NINJA
  abort 'Ninja failed' unless system('ninja')
  ir = File.read('probe.ll')
  abort 'Expected native IA16 copy with no inline assembly' unless
    ir.include?('@llvm.x86.ia16.pm.memmove32(ptr addrspace(2)') && !ir.match?(/\basm\b/)
  boot_bytes = File.binread('boot.bin')
  abort 'invalid boot sector' unless
    boot_bytes.bytesize == 512 && boot_bytes.byteslice(510, 2) == "\x55\xaa".b

  %w[o0 oz-lto].each do |lane|
    payload = File.binread("#{lane}.bin")
    abort 'payload exceeds boot sector read' if payload.bytesize > 8192
    disk = File.join(output, "#{lane}.img")
    File.binwrite(disk, (boot_bytes + payload).ljust(1_474_560, "\0"))
    log = "#{lane}.log"
    if bochs
      bios = ENV.fetch('BOCHS_SHARE', '/usr/share/bochs')
      config = "#{lane}.bochsrc"
      File.write(config, <<~BOCHS)
        config_interface: textconfig
        display_library: nogui
        cpu: model=i386, count=1, ips=12000000, reset_on_triple_fault=0
        megs: 32
        romimage: file="#{bios}/BIOS-bochs-legacy"
        vgaromimage: file="#{bios}/VGABIOS-lgpl-latest.bin"
        floppya: 1_44=#{disk}, status=inserted
        boot: floppy
        port_e9_hack: enabled=1
        log: #{lane}.bochs.log
        panic: action=fatal
        sound: driver=dummy
      BOCHS
      run_guest(['bochs', '-q', '-f', config], disk, log, log, tools, true)
    else
      markers = "#{lane}.debugcon"
      argv = ['qemu-system-i386', '-name', "ia16-pm-copy-#{lane}", '-machine', 'pc',
              '-cpu', '486', '-m', '32', '-display', 'none', '-serial', 'none',
              '-monitor', 'none', '-no-reboot', '-boot', 'a', '-nic', 'none',
              '-drive', "file=#{disk},format=raw,if=floppy", '-debugcon', "file:#{markers}",
              '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04']
      run_guest(argv, disk, log, markers, tools, false)
    end
  end
end
