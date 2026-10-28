#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'
require 'open3'
require 'tmpdir'
build = ARGV.fetch(0)
record = JSON.parse(File.read(File.join(build, 'sound-providers', 'editsound.o.provenance.json')))
argv = record.fetch('argv').dup
abort 'missing scoped K&R mode' unless argv.include?('-fgnu-knr-calls')
Dir.mktmpdir('sound-werror-') do |dir|
  argv.insert(1, '-Werror=deprecated-non-prototype')
  argv[argv.index('-MF') + 1] = File.join(dir, 'editsound.d')
  argv[argv.index('-o') + 1] = File.join(dir, 'editsound.o')
  _, err, status = Open3.capture3(*argv)
  abort "non-prototype warnings did not escalate: #{err}" if status.success? || !err.include?('-Werror,-Wdeprecated-non-prototype')
end
puts 'sound K&R non-prototype warnings honor explicit Werror'
