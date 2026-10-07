#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'optparse'
require 'pathname'

COMPONENT_SYMBOLS = {
  'ns' => {
    'ns_addr' => 'ns_addr.c.obj',
    'ns_ntoa' => 'ns_ntoa.c.obj'
  },
  'des' => {
    'cbc_crypt' => 'des_crypt.c.obj',
    'ecb_crypt' => 'des_crypt.c.obj',
    'des_setparity' => 'des_soft.c.obj'
  }
}.freeze

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-ns-des-link.rb --group ns|des --nm PATH --binary PATH --map PATH --archive PATH'
  parser.on('--group NAME') { |value| options[:group] = value }
  parser.on('--nm PATH') { |value| options[:nm] = value }
  parser.on('--binary PATH') { |value| options[:binary] = value }
  parser.on('--map PATH') { |value| options[:map] = value }
  parser.on('--archive PATH') { |value| options[:archive] = value }
end.parse!

abort 'missing required option' unless %i[group nm binary map archive].all? do |key|
  options.key?(key)
end
abort 'unknown libc component group' unless COMPONENT_SYMBOLS.key?(options[:group])
abort 'all paths must be absolute' unless %i[nm binary map archive].all? do |key|
  Pathname.new(options.fetch(key)).absolute?
end
abort 'unexpected arguments' unless ARGV.empty?
%i[nm binary map archive].each do |key|
  abort "missing #{key}: #{options.fetch(key)}" unless File.file?(options.fetch(key))
end

stdout, stderr, status = Open3.capture3(
  options.fetch(:nm), '--defined-only', '--format=posix', options.fetch(:binary)
)
abort "llvm-nm could not inspect libc/#{options[:group]} fixture: #{stderr}#{stdout}" unless
  status.success?
symbols = {}
stdout.each_line do |line|
  fields = line.split
  symbols[fields.first] = fields[1] if fields.length >= 3
end

symbol_members = COMPONENT_SYMBOLS.fetch(options.fetch(:group))
missing_symbols = symbol_members.keys.reject do |name|
  symbols[name] == 'T' || symbols["_#{name}"] == 'T'
end
abort "linked libc/#{options[:group]} fixture lacks code symbols: #{missing_symbols.join(', ')}" unless
  missing_symbols.empty?

map = File.binread(options.fetch(:map))
archive_name = Regexp.escape(File.basename(options.fetch(:archive)))
required_members = symbol_members.values.uniq
missing_members = required_members.reject do |member|
  escaped_member = Regexp.escape(member)
  map.lines.any? { |line| line.match?(/#{archive_name}\(#{escaped_member}\)/) }
end
abort "libc/#{options[:group]} link map lacks original archive members: #{missing_members.join(', ')}" unless
  missing_members.empty?

File.binwrite("#{options.fetch(:binary)}.symbols", stdout)
puts "LLVM-NEXTSTEP-LIBC-#{options[:group].upcase}-LINK-PASS symbols=#{symbol_members.length} original-members=#{required_members.length}"
