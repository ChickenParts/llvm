#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'open3'
require 'optparse'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-allocator-subset.rb --ar FILE --nm FILE --archive FILE --makefile FILE'
  parser.on('--ar FILE') { |value| options[:ar] = value }
  parser.on('--nm FILE') { |value| options[:nm] = value }
  parser.on('--archive FILE') { |value| options[:archive] = value }
  parser.on('--makefile FILE') { |value| options[:makefile] = value }
end.parse!

required = %i[ar nm archive makefile]
abort 'missing required option' unless required.all? { |key| options.key?(key) }
abort 'unexpected arguments' unless ARGV.empty?
required.each do |key|
  path = options.fetch(key)
  abort "missing #{key}: #{path}" unless File.file?(path)
end

def run!(*command)
  stdout, stderr, status = Open3.capture3(*command)
  unless status.success?
    warn(stderr)
    abort("command failed (#{status}): #{command.join(' ')}")
  end
  stdout
end

lines = File.binread(options.fetch(:makefile)).lines
assignments = lines.each_index.select { |index| lines[index].start_with?('CFILES=') }
abort "original libc/gen Makefile must have one CFILES assignment, found #{assignments.length}" unless
  assignments.length == 1
index = assignments.fetch(0)
text = +''
loop do
  line = lines.fetch(index)
  line = line.sub(/\ACFILES=/, '') if index == assignments.fetch(0)
  continued = line.match?(/\\\s*\z/)
  text << line.sub(/\\\s*\z/, ' ')
  break unless continued

  index += 1
  abort 'unterminated original libc/gen CFILES continuation' if index >= lines.length
end
cfiles = text.split
abort 'original libc/gen CFILES list contains duplicates' unless cfiles.uniq == cfiles
abort "original libc/gen CFILES count changed: expected 71, got #{cfiles.length}" unless
  cfiles.length == 71
expected_sources = %w[malloc.c cfree.c malloc_server.c]
missing_sources = expected_sources - cfiles
abort "allocator subset sources are absent from original CFILES: #{missing_sources.join(',')}" unless
  missing_sources.empty?

members = run!(options.fetch(:ar), 't', options.fetch(:archive)).lines.map(&:strip).reject(&:empty?)
abort 'allocator subset archive contains duplicate members' unless members.uniq == members
member_stems = members.map { |member| File.basename(member).sub(/(?:\.c)?\.(?:obj|o)\z/, '') }
expected_stems = %w[malloc cfree malloc_server]
unless members.length == expected_stems.length && member_stems.sort == expected_stems.sort
  abort "allocator subset archive membership mismatch; expected=#{expected_stems.inspect} actual=#{members.inspect}"
end

defined = run!(options.fetch(:nm), '-g', '--defined-only', options.fetch(:archive))
expected_symbols = %w[
  _malloc _free __malloc_fork_prepare __malloc_fork_parent
  __malloc_fork_child _cfree _mallocProtocol_server
]
missing_symbols = expected_symbols.reject do |symbol|
  defined.lines.any? { |line| line.match?(/(?:^|\s)#{Regexp.escape(symbol)}(?:\s|$)/) }
end
abort "allocator subset definitions are missing: #{missing_symbols.join(',')}" unless
  missing_symbols.empty?

puts "validated #{members.length} original libc/gen allocator subset members and #{expected_symbols.length} symbols"
