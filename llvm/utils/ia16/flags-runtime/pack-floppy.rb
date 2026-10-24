#!/usr/bin/env ruby
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'

abort 'usage: pack-floppy.rb BOOT_SECTOR PAYLOAD OUTPUT_IMAGE' unless ARGV.size == 3
boot_path, payload_path, image_path = ARGV.map { |path| File.expand_path(path) }
boot = File.binread(boot_path)
payload = File.binread(payload_path)
abort "boot sector must be 512 bytes: #{boot.bytesize}" unless boot.bytesize == 512
abort 'boot sector has no 0xaa55 signature' unless boot.byteslice(510, 2) == "\x55\xaa".b
abort "payload exceeds the eight-sector loader limit: #{payload.bytesize} bytes" if
  payload.bytesize > 4096
FileUtils.mkdir_p(File.dirname(image_path))
image = (boot + payload).ljust(1_474_560, "\0")
File.binwrite(image_path, image)
