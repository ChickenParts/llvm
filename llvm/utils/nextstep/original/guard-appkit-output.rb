#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'find'
path = ARGV.fetch(0)
abort 'expected one output directory' unless ARGV.size == 1
cursor = '/'
File.expand_path(path).split('/').reject(&:empty?).each do |part|
  cursor = File.join(cursor, part)
  abort "refusing symlinked output path: #{cursor}" if File.symlink?(cursor)
end
if File.exist?(path)
  abort "output is not a directory: #{path}" unless File.directory?(path)
  Find.find(path) { |entry| abort "refusing symlink in output: #{entry}" if File.symlink?(entry) }
end
