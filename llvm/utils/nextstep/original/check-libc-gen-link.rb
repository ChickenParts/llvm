#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'optparse'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-gen-link.rb --nm PATH --ar PATH --binary PATH --map PATH --archive PATH --makefile PATH --fixture PATH'
  parser.on('--nm PATH') { |value| options[:nm] = value }
  parser.on('--ar PATH') { |value| options[:ar] = value }
  parser.on('--binary PATH') { |value| options[:binary] = value }
  parser.on('--map PATH') { |value| options[:map] = value }
  parser.on('--archive PATH') { |value| options[:archive] = value }
  parser.on('--makefile PATH') { |value| options[:makefile] = value }
  parser.on('--fixture PATH') { |value| options[:fixture] = value }
end.parse!

required = %i[nm ar binary map archive makefile fixture]
abort 'missing required option' unless required.all? { |key| options.key?(key) }
abort 'unexpected arguments' unless ARGV.empty?
required.each do |key|
  abort "missing #{key}: #{options.fetch(key)}" unless File.file?(options.fetch(key))
end

lines = File.readlines(options.fetch(:makefile))
start = lines.index { |line| line.start_with?('CFILES=') }
abort 'original libc/gen Makefile has no CFILES assignment' unless start
text = +''
index = start
loop do
  line = lines.fetch(index)
  line = line.sub(/\ACFILES=/, '') if index == start
  continued = line.match?(/\\\s*\z/)
  text << line.sub(/\\\s*\z/, ' ')
  break unless continued
  index += 1
  abort 'unterminated original libc/gen Makefile CFILES continuation' if index >= lines.length
end
makefile_sources = text.split
abort "original libc/gen Makefile CFILES count is not 71: #{makefile_sources.length}" unless
  makefile_sources.length == 71
abort 'original libc/gen Makefile CFILES contains duplicate sources' unless
  makefile_sources.uniq.length == makefile_sources.length

archive_out, archive_status = Open3.capture2(options.fetch(:ar), 't', options.fetch(:archive))
abort "llvm-ar failed with #{archive_status.exitstatus}" unless archive_status.success?
archive_members = archive_out.lines.map(&:strip).reject(&:empty?)
expected_members = makefile_sources.map { |source| "#{source}.obj" }
unless archive_members.sort == expected_members.sort &&
       archive_members.length == expected_members.length
  missing = expected_members - archive_members
  extra = archive_members - expected_members
  abort "archive membership differs from original 71-unit recipe (missing=#{missing.join(',')} extra=#{extra.join(',')})"
end

required_symbols = {
  'qsort' => 'qsort.c.obj',
  'initstate' => 'random.c.obj',
  'random' => 'random.c.obj',
  'strcasecmp' => 'strcasecmp.c.obj',
  'swab' => 'swab.c.obj'
}
fixture = File.binread(options.fetch(:fixture))
missing_fixture_calls = required_symbols.keys.reject do |name|
  fixture.match?(/\b#{Regexp.escape(name)}\s*;/) ||
    fixture.match?(/\b#{Regexp.escape(name)}\s*\(/)
end
abort "fixture does not reference required original entry points: #{missing_fixture_calls.join(', ')}" unless
  missing_fixture_calls.empty?

archive_nm, archive_nm_status = Open3.capture2(
  options.fetch(:nm), '--defined-only', '--format=posix', options.fetch(:archive)
)
abort "llvm-nm failed for libc/gen archive with #{archive_nm_status.exitstatus}" unless archive_nm_status.success?
definitions = Hash.new { |members, symbol| members[symbol] = [] }
member = nil
archive_nm.each_line do |line|
  fields = line.split
  if fields.length == 1 && fields.first.end_with?(':')
    member = fields.first.delete_suffix(':')
  elsif fields.length >= 3 && member && fields[1] == 'T'
    definitions[fields[0]] << member
  end
end

spellings = {}
missing_definitions = []
wrong_members = []
required_symbols.each do |name, expected_member|
  spelling = [name, "_#{name}"].find { |candidate| !definitions[candidate].empty? }
  unless spelling
    missing_definitions << name
    next
  end
  actual_members = definitions[spelling].uniq
  if actual_members != [expected_member]
    wrong_members << "#{name}=#{actual_members.join(',')} (expected #{expected_member})"
    next
  end
  spellings[name] = spelling
end
abort "archive lacks required code definitions: #{missing_definitions.join(', ')}" unless
  missing_definitions.empty?
abort "required symbols are attributed to unexpected archive members: #{wrong_members.join('; ')}" unless
  wrong_members.empty?

binary_nm, binary_nm_status = Open3.capture2(
  options.fetch(:nm), '--defined-only', '--format=posix', options.fetch(:binary)
)
abort "llvm-nm failed for final image with #{binary_nm_status.exitstatus}" unless binary_nm_status.success?
binary_types = {}
binary_nm.each_line do |line|
  fields = line.split
  binary_types[fields[0]] = fields[1] if fields.length >= 3
end
missing_image_symbols = required_symbols.keys.reject do |name|
  binary_types[spellings.fetch(name)] == 'T'
end
abort "final image lacks required global code definitions: #{missing_image_symbols.join(', ')}" unless
  missing_image_symbols.empty?

map_lines = File.binread(options.fetch(:map)).lines
object_start = map_lines.index { |line| line.match?(/\A# Object files:\s*\z/) }
object_end = map_lines.index { |line| line.match?(/\A# Sections:\s*\z/) }
abort 'link map has no Object files section' unless object_start && object_end
abort 'link map Object files section is unterminated' unless object_end > object_start

archive_path = File.expand_path(options.fetch(:archive))
map_directory = File.dirname(options.fetch(:map))
object_members = {}
map_lines[(object_start + 1)...object_end].each do |line|
  match = line.match(/\A\[\s*(\d+)\]\s+(.+?)\s*\z/)
  next unless match
  object = match[2].match(/\A(.+?)\(([^()]*)\)\z/)
  next unless object
  object_members[match[1].to_i] = object[2] if
    File.expand_path(object[1], map_directory) == archive_path
end
abort "link map has no selected members from #{File.basename(archive_path)}" if object_members.empty?

symbol_start = map_lines.index { |line| line.match?(/\A# Symbols:\s*\z/) }
abort 'link map has no Symbols section' unless symbol_start
symbol_indices = Hash.new { |symbols, name| symbols[name] = [] }
map_lines[(symbol_start + 1)..].each do |line|
  match = line.match(/\A\S+\s+\S+\s+\[\s*(\d+)\]\s+(\S+)/)
  next unless match
  symbol_indices[match[2]] << match[1].to_i
end

bad_provenance = required_symbols.filter_map do |name, expected_member|
  indices = symbol_indices[spellings.fetch(name)].uniq
  mapped_member = indices.length == 1 ? object_members[indices.first] : nil
  "#{name}(#{expected_member})" unless mapped_member == expected_member
end
abort "link map does not prove original libc/gen symbol provenance: #{bad_provenance.join(', ')}" unless
  bad_provenance.empty?

symbols_path = "#{options.fetch(:binary)}.symbols"
File.binwrite(symbols_path, binary_nm)
puts "LLVM-NEXTSTEP-LIBC-GEN-LINK-PASS defined=#{required_symbols.length} archive=#{File.basename(archive_path)} units=#{archive_members.length} mapped=#{required_symbols.length} symbols=#{symbols_path}"
