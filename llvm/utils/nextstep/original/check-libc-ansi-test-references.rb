#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'optparse'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-ansi-test-references.rb --source PATH --object PATH --nm PATH'
  parser.on('--source PATH', 'Original ANSI_TEST.c source') { |value| options[:source] = value }
  parser.on('--object PATH', 'Compiled ANSI_TEST object') { |value| options[:object] = value }
  parser.on('--nm PATH', 'llvm-nm executable') { |value| options[:nm] = value }
end.parse!

%i[source object nm].each do |key|
  abort "missing --#{key}" unless options[key]
end
abort 'unexpected arguments' unless ARGV.empty?
%i[source object].each do |key|
  path = options.fetch(key)
  abort "#{key} does not exist: #{path}" unless File.file?(path)
end
nm = options.fetch(:nm)
abort "nm does not exist or is not executable: #{nm}" unless
  File.file?(nm) && File.executable?(nm)

source = File.read(options.fetch(:source))
# Match the reference extraction used while deriving the original archive's
# IND_LIST, without loading or running that archive builder.
code = source.gsub(%r{/\*.*?\*/}m, '').gsub(%r{//[^\n]*}, '')
expected = code.scan(/\(([A-Za-z_][A-Za-z0-9_]*)\)\s*\(/).flatten
                 .map { |name| "_#{name}" }.uniq.sort
abort 'ANSI_TEST source has no parenthesized function references' if expected.empty?

begin
  nm_output, nm_error, nm_status = Open3.capture3(
    nm, '--undefined-only', '--format=posix', options.fetch(:object)
  )
rescue SystemCallError => error
  abort "could not execute llvm-nm: #{error.message}"
end
unless nm_status.success?
  detail = nm_error.strip
  abort "llvm-nm failed with #{nm_status.exitstatus}#{": #{detail}" unless detail.empty?}"
end

observed = nm_output.each_line.filter_map do |line|
  fields = line.split
  fields.first if fields.length >= 2 && fields[1] == 'U'
end.uniq
missing = expected - observed
unless missing.empty?
  abort "ANSI_TEST object is missing declaration-check references: #{missing.join(' ')}"
end

puts "LLVM-NEXTSTEP-LIBC-ANSI-REFERENCES-PASS references=#{expected.length} object=#{options.fetch(:object)}"
