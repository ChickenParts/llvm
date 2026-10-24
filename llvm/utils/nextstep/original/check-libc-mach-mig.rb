#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'
require 'digest'
require 'pathname'

abort 'usage: check-libc-mach-mig.rb GENERATED_DIR RECEIPT SOURCE_ROOT KERNEL_ROOT RELEASE_DIR' unless ARGV.size == 5
root, receipt_path, source_root, kernel_root, release_dir = ARGV.map { |p| File.realpath(p) }
receipt = JSON.parse(File.read(receipt_path))
abort 'wrong original libc MIG receipt format' unless receipt['format'] == 'next-libc-mach-mig-v1'
required = %w[exc_u.c mach_u.c mach_host_u.c exc_server.c servers/netname_u.c servers/bootstrap_u.c mach_interface.h exc.h mach_host.h servers/netname.h servers/bootstrap.h migcom]
files = receipt.fetch('files')
required.each do |relative|
  expected = files.fetch(relative)
  abort "invalid MIG hash: #{relative}" unless expected.match?(/\A[0-9a-f]{64}\z/)
  path = File.realpath(File.join(root, relative))
  abort "MIG input escapes external root: #{relative}" unless path.start_with?(root + '/')
  abort "generated MIG bytes changed: #{relative}" unless Digest::SHA256.file(path).hexdigest == expected
end
expected_interfaces = %w[bootstrap exc mach mach_host netname]
statuses = receipt.fetch('observed_exit_codes')
abort 'original MIG generation failed' unless expected_interfaces.all? { |n| statuses[n] == 0 }
inputs = receipt.fetch('source_inputs')
required_inputs = %w[libc-34.1/libc/mach/Makefile libc-34.1/usr.include/Makefile libc-34.1/usr.include/mach.defs libc-34.1/usr.include/exc.defs libc-34.1/usr.include/mach_host.defs libc-34.1/usr.include/servers/bootstrap.defs libc-34.1/usr.include/servers/netname.defs]
abort 'original recipe pins missing' unless (required_inputs - inputs.keys).empty?
generator_inputs = receipt.fetch('generator_source_inputs')
abort 'original MIG generator source pins missing' if generator_inputs.empty?
inputs = inputs.merge(generator_inputs)
inputs.each do |relative, expected|
  abort "unsafe source input: #{relative}" if Pathname.new(relative).absolute? || relative.split('/').include?('..')
  path = File.realpath(File.join(source_root, relative))
  abort "source input escapes archive: #{relative}" unless path.start_with?(source_root + '/')
  abort "original MIG source input changed: #{relative}" unless Digest::SHA256.file(path).hexdigest == expected
end
{'kernel_inputs' => kernel_root, 'release_inputs' => release_dir}.each do |key, input_root|
  pins = receipt.fetch(key)
  abort "missing #{key} identity" if pins.empty?
  pins.each do |relative, expected|
    abort "unsafe #{key} path" if Pathname.new(relative).absolute? || relative.split('/').include?('..')
    path = File.realpath(File.join(input_root, relative))
    abort "#{key} escapes root" unless path.start_with?(input_root + '/')
    abort "#{key} changed: #{relative}" unless Digest::SHA256.file(path).hexdigest == expected
  end
end
puts "Verified #{required.size} original MIG outputs and #{inputs.size} original source/recipe inputs"
