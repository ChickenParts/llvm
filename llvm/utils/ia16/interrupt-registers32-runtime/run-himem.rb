#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'json'
require 'open3'
require 'shellwords'

abort "usage: #{$PROGRAM_NAME} TOOLCHAIN NEW_OUTPUT" unless ARGV.size == 2
toolchain, output = ARGV.map { |path| File.expand_path(path) }
clang, ld, objcopy, nm = %w[clang ld.lld llvm-objcopy llvm-nm].map do |tool|
  File.join(toolchain, 'bin', tool)
end
tool_hashes = [clang, ld, objcopy, nm].to_h { |path| [path, Digest::SHA256.file(path).hexdigest] }
fixture = File.expand_path(__dir__)
boot = File.join(File.dirname(fixture), 'interrupt-runtime/boot.asm')
script = File.join(fixture, 'himem-service.ld')
flags = %w[--target=ia16-none-elf -march=8086 -std=c23 -ffreestanding
           -fno-stack-protector -Werror -Oz -flto -ffunction-sections
           -DHIMEM_SERVICE_QUALIFICATION]

def command(*argv)
  Shellwords.join(argv).gsub('$', '$$')
end

Dir.mkdir(output)
{ core: ['small', '0x1000'], driver: ['tiny', '0x1800'] }.each do |profile, (model, segment)|
  [0, 1].each do |cf|
    lane = "#{profile}-cf#{cf}"
    directory = File.join(output, lane)
    Dir.mkdir(directory)
    Dir.chdir(directory) do
      File.write('build.ninja', <<~NINJA)
        rule boot
          command = #{command('nasm', '-f', 'bin', "-DBOOT_SEGMENT=#{segment}", boot, '-o')} boot.bin
        rule firmware
          command = #{command('nasm', '-f', 'elf32', "-DFIRMWARE_CF=#{cf}", File.join(fixture, 'registers32.asm'), '-o')} firmware.o
        rule cc
          command = #{command(clang, *flags, "-mmemory-model=#{model}", "-DFIRMWARE_CF=#{cf}", "-DPROVIDER_SEGMENT=#{segment}")} -c $in -o $out
        rule link
          command = #{command(ld, '-m', 'elf_ia16', "--defsym=HIMEM_LOAD_SEGMENT=#{segment}", '-T', script)} $in -o $out
        rule binary
          command = #{command(objcopy, '-O', 'binary')} $in $out
        build boot.bin: boot
        build firmware.o: firmware
        build hook.o: cc #{command(File.join(fixture, 'registers32.c'))}
        build service.o: cc #{command(File.join(fixture, 'himem-service.c'))}
        build runtime.elf: link firmware.o hook.o service.o
        build runtime.bin: binary runtime.elf
        default boot.bin runtime.bin
      NINJA
      abort "#{lane}: Ninja failed" unless system('ninja')
      boot_bytes = File.binread('boot.bin')
      payload = File.binread('runtime.bin')
      abort "#{lane}: invalid boot input" unless boot_bytes.bytesize == 512 &&
        boot_bytes.byteslice(510, 2) == "\x55\xaa".b && payload.bytesize <= 8192
      disk = File.join(directory, 'runtime.img')
      File.binwrite(disk, (boot_bytes + payload).ljust(1_474_560, "\0"))
      symbols, status = Open3.capture2(nm, '--print-size', 'runtime.elf')
      abort "#{lane}: llvm-nm failed" unless status.success?
      sizes = %w[int15_handler e820_service e820_service_marker].to_h do |name|
        size = symbols[/^\h+\s+(\h+)\s+[Tt]\s+#{name}$/i, 1]
        abort "#{lane}: missing resident symbol #{name}" unless size && size.to_i(16) > 0
        [name, size.to_i(16)]
      end

      argv = ['qemu-system-i386', '-name', "ia16-himem-#{lane}", '-machine', 'pc',
              '-cpu', '486', '-m', '16', '-display', 'none', '-serial', 'none',
              '-monitor', 'none', '-no-reboot', '-boot', 'a', '-nic', 'none',
              '-drive', "file=#{disk},format=raw,if=floppy",
              '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04']
      pid = Process.spawn(*argv, out: 'qemu.log', err: [:child, :out])
      result = { pid: pid, argv: argv, tool_sha256: tool_hashes, resident_bytes: sizes,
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
        File.write('receipt.json', JSON.pretty_generate(result) + "\n")
      end
      abort "#{lane}: unexpected QEMU exit #{status.inspect}" unless status.exitstatus == 33
      puts "#{lane}: INT 15h, full-width firmware chain and far SERVICE passed, #{sizes}"
    end
  end
end
