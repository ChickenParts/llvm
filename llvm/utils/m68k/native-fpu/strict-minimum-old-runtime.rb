#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Confirm that a new constrained-minimum object cannot link to older builtins.
require 'digest'
require 'fileutils'
require 'open3'
require 'shellwords'

abort 'usage: strict-minimum-old-runtime.rb LLC LLD OLD_ARCHIVE SHA256 NEW_OUT_DIR' unless ARGV.size == 5
llc, lld, archive, expected, out = ARGV
[llc, lld, archive].each { |p| abort "missing input: #{p}" unless File.file?(p) }
actual = Digest::SHA256.file(archive).hexdigest
abort "archive hash mismatch: #{actual}" unless actual == expected
abort "output exists: #{out}" if File.exist?(out)
FileUtils.mkdir_p(out)
source = File.expand_path('../../../test/CodeGen/M68k/hard-float-strict-minimum.ll', __dir__)
quote = ->(s) { Shellwords.escape(File.expand_path(s)).gsub('$', '$$') }
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  rule ir
    command = #{quote.call(llc)} -O2 -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -filetype=obj #{quote.call(source)} -o $out
  rule link
    command = #{quote.call(lld)} -e minimum32_bits -o $out minimum.o #{quote.call(archive)}
  build minimum.o: ir
  build old.elf: link minimum.o
NINJA
output, result = Open3.capture2e('ninja', '-C', out, '-v', 'old.elf')
puts output
abort 'older runtime unexpectedly linked' if result.success?
%w[minimumsf minimumdf maximumsf maximumdf].each do |name|
  abort "missing expected undefined symbol #{name}" unless
    output.include?("undefined symbol: __m68k_strict_#{name}_raw")
end
puts "PASS older runtime rejected (SHA-256 #{actual})"
