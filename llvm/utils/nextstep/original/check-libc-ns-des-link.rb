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

def link_map_tables(map)
  object_files = {}
  symbol_owners = Hash.new { |owners, name| owners[name] = [] }
  section = nil

  map.each_line do |line|
    case line.strip
    when '# Object files:'
      section = :objects
      next
    when '# Sections:'
      section = nil
      next
    when '# Symbols:'
      section = :symbols
      next
    end

    if section == :objects
      match = line.match(/\A\[\s*(\d+)\]\s+(.+?)\s*\z/)
      next unless match
      index = Integer(match[1], 10)
      abort "duplicate link-map object index #{index}" if object_files.key?(index)
      object_files[index] = match[2]
    elsif section == :symbols
      match = line.match(
        /\A0x[0-9A-Fa-f]+\s+0x[0-9A-Fa-f]+\s+\[\s*(\d+)\]\s+(\S+)\s*\z/
      )
      next unless match
      symbol_owners[match[2]] << Integer(match[1], 10)
    end
  end

  [object_files, symbol_owners]
end

def archive_object?(object, archive_path, map_path, member)
  match = object.match(/\A(.+)\(([^()]*)\)\z/)
  return false unless match && match[2] == member

  map_archive_path = File.expand_path(match[1], File.dirname(map_path))
  File.realpath(map_archive_path) == File.realpath(archive_path)
rescue Errno::ENOENT
  false
end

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
object_files, symbol_owners = link_map_tables(map)
symbol_members.each do |symbol, member|
  owners = [symbol, "_#{symbol}"].flat_map do |map_name|
    symbol_owners.fetch(map_name, [])
  end
  expected_owner = owners.find do |index|
    object = object_files[index]
    object && archive_object?(
      object, options.fetch(:archive), options.fetch(:map), member
    )
  end
  next if expected_owner

  owner_names = owners.map { |index| "[#{index}] #{object_files[index] || 'unknown object'}" }
  owner_description = owner_names.empty? ? 'no link-map symbol entry' : owner_names.join(', ')
  abort "libc/#{options[:group]} symbol #{symbol} is not owned by expected archive member #{member} (#{owner_description})"
end

required_members = symbol_members.values.uniq
missing_members = required_members.reject do |member|
  object_files.values.any? do |object|
    archive_object?(
      object, options.fetch(:archive), options.fetch(:map), member
    )
  end
end
abort "libc/#{options[:group]} link map lacks original archive members: #{missing_members.join(', ')}" unless
  missing_members.empty?

File.binwrite("#{options.fetch(:binary)}.symbols", stdout)
puts "LLVM-NEXTSTEP-LIBC-#{options[:group].upcase}-LINK-PASS symbols=#{symbol_members.length} original-members=#{required_members.length}"
