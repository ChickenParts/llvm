#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'

abort "usage: ruby #{__FILE__} LLVM_PREFIX NEW_OUTPUT [LLD_PATH]" unless (2..3).cover?(ARGV.size)
prefix, out = ARGV.first(2).map { |p| File.expand_path(p) }
linker = ARGV[2] ? File.expand_path(ARGV[2]) : File.join(prefix, 'bin', 'ld.lld')
compiler = File.join(prefix, 'bin', 'clang')
abort 'compiler or linker missing' unless File.executable?(compiler) && File.executable?(linker)
abort "output exists: #{out}" if File.exist?(out)
abort 'unsupported characters in Ninja path' unless [compiler, linker, out].all? { |p| p.match?(/\A[[:alnum:]_.\/+\-]+\z/) }
FileUtils.mkdir_p(out)
%w[probe.c start.S].each { |name| FileUtils.cp(File.join(__dir__, name), out) }
template = File.read(File.join(__dir__, 'build.ninja.in'))
File.write(File.join(out, 'build.ninja'), template.gsub('@CLANG@', compiler).gsub('@LLD@', linker))
puts "ninja -C #{out}"
