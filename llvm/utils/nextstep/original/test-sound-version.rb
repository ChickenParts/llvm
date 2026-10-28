#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'
require 'open3'
build, nm, version_source = ARGV
abort 'missing arguments' unless version_source
object = File.join(build, 'sound-providers', 'sound_vers.o')
source = File.binread(version_source)
match = source.match(/\Astatic const char SGS_VERS\[160\] = "([^"\\]*\\n)";\n\z/n)
abort 'invalid generated version source in test' unless match
stamp = match[1].sub(/\\n\z/, "\n") + "\0"
record = JSON.parse(File.read(object + '.provenance.json'))
abort 'version retention flag missing' unless record.fetch('argv').include?('-fkeep-static-consts')
symbols, err, status = Open3.capture3(nm, '--defined-only', object)
abort "version local symbol missing: #{err}" unless status.success? && symbols.lines.any? { |line| line.match?(/\bs _SGS_VERS$/) }
abort 'exact generated version stamp missing' unless File.binread(object).include?(stamp)
puts 'sound version object retains local SGS_VERS and exact generated stamp'
