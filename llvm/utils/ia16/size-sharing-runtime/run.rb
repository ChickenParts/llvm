#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'digest'

build = ARGV.fetch(0)
Dir.chdir(build)
payload = File.binread('payload.bin')
abort 'Payload exceeds boot loader capacity' if payload.bytesize > 8192
File.binwrite('guest.img', (File.binread('boot.bin') + payload).ljust(1_474_560, "\0"))
args = ['qemu-system-i386', '-name', 'llvm-ia16-size-sharing', '-cpu', '486',
        '-m', '16', '-boot', 'a', '-drive', 'file=guest.img,format=raw,if=floppy',
        '-display', 'none', '-no-reboot', '-serial', 'none', '-monitor', 'none',
        '-nic', 'none', '-device', 'isa-debug-exit,iobase=0xf4,iosize=0x04']
output, result = Open3.capture2e(*args)
File.write('qemu.log', "#{args.join(' ')}\n#{output}\nexit=#{result.exitstatus}\n")
abort "Size-sharing guest failed: #{result.exitstatus}" unless result.exitstatus == 1
puts "PASS #{Digest::SHA256.file('payload.bin').hexdigest}"
