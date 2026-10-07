#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'optparse'
require 'pathname'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-inet-link.rb --nm PATH --binary PATH --map PATH --archive PATH'
  parser.on('--nm PATH') { |value| options[:nm] = value }
  parser.on('--binary PATH') { |value| options[:binary] = value }
  parser.on('--map PATH') { |value| options[:map] = value }
  parser.on('--archive PATH') { |value| options[:archive] = value }
end.parse!

required = %i[nm binary map archive]
abort 'missing required option' unless required.all? { |key| options.key?(key) }
abort 'all paths must be absolute' unless required.all? do |key|
  Pathname.new(options.fetch(key)).absolute?
end
abort 'unexpected arguments' unless ARGV.empty?
required.each do |key|
  abort "missing #{key}: #{options.fetch(key)}" unless File.file?(options.fetch(key))
end

stdout, stderr, status = Open3.capture3(
  options.fetch(:nm), '--defined-only', '--format=posix', options.fetch(:binary)
)
abort "llvm-nm could not inspect inet smoke binary: #{stderr}#{stdout}" unless status.success?
symbol_types = {}
stdout.each_line do |line|
  fields = line.split
  symbol_types[fields.first] = fields[1] if fields.length >= 3
end

required_symbols = %w[inet_addr inet_network inet_netof inet_ntoa inet_lnaof inet_makeaddr]
missing_symbols = required_symbols.reject do |name|
  symbol_types[name] == 'T' || symbol_types["_#{name}"] == 'T'
end
abort "linked image lacks original inet code symbols: #{missing_symbols.join(', ')}" unless
  missing_symbols.empty?

map = File.binread(options.fetch(:map))
archive_name = Regexp.escape(File.basename(options.fetch(:archive)))
missing_members = required_symbols.reject do |name|
  member = Regexp.escape("#{name}.c.obj")
  map.lines.any? { |line| line.match?(/#{archive_name}\(#{member}\)/) }
end
abort "link map lacks original inet archive members: #{missing_members.join(', ')}" unless
  missing_members.empty?

symbols_path = "#{options.fetch(:binary)}.symbols"
File.binwrite(symbols_path, stdout)
puts "LLVM-NEXTSTEP-LIBC-INET-LINK-PASS symbols=#{required_symbols.length} original-members=#{required_symbols.length}"
