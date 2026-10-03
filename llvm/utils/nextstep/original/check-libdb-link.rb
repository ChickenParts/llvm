# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'optparse'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libdb-link.rb --nm PATH --ar PATH --binary PATH --map PATH --archive PATH --makefile PATH --fixture PATH'
  parser.on('--nm PATH') { |value| options[:nm] = value }
  parser.on('--ar PATH') { |value| options[:ar] = value }
  parser.on('--binary PATH') { |value| options[:binary] = value }
  parser.on('--map PATH') { |value| options[:map] = value }
  parser.on('--archive PATH') { |value| options[:archive] = value }
  parser.on('--makefile PATH') { |value| options[:makefile] = value }
  parser.on('--fixture PATH') { |value| options[:fixture] = value }
end.parse!

%i[nm ar binary map archive makefile fixture].each do |key|
  abort "missing --#{key}" unless options[key]
  abort "#{key} does not exist: #{options[key]}" unless File.file?(options[key])
end
abort 'unexpected arguments' unless ARGV.empty?

makefile_lines = File.readlines(options[:makefile])
cfiles_start = makefile_lines.index { |line| line.match?(/\ACFILES\s*=/) }
abort 'original libdb Makefile has no CFILES assignment' unless cfiles_start
cfiles_text = +''
index = cfiles_start
loop do
  line = makefile_lines.fetch(index)
  line = line.sub(/\ACFILES\s*=\s*/, '') if index == cfiles_start
  continued = line.match?(/\\\s*\z/)
  cfiles_text << line.sub(/\\\s*\z/, ' ')
  break unless continued
  index += 1
  abort 'unterminated original libdb Makefile CFILES continuation' if index >= makefile_lines.length
end
makefile_sources = cfiles_text.split
abort "original libdb Makefile CFILES count is not 11: #{makefile_sources.length}" unless
  makefile_sources.length == 11
abort 'original libdb Makefile CFILES contains duplicate sources' unless
  makefile_sources.uniq.length == makefile_sources.length
expected_archive_members = makefile_sources.map { |name| "#{name}.obj" }

archive_output, archive_status = Open3.capture2(options[:ar], 't', options[:archive])
abort "llvm-ar failed with #{archive_status.exitstatus}" unless archive_status.success?
archive_members = archive_output.lines.map(&:strip).reject(&:empty?)
unless archive_members.sort == expected_archive_members.sort &&
       archive_members.length == expected_archive_members.length
  missing = expected_archive_members - archive_members
  extra = archive_members - expected_archive_members
  abort "archive membership differs from the original 11-unit Makefile (missing=#{missing.join(',')} extra=#{extra.join(',')})"
end

nm_output, nm_status = Open3.capture2(
  options[:nm], '--defined-only', '--format=posix', options[:archive]
)
abort "llvm-nm failed for archive with #{nm_status.exitstatus}" unless nm_status.success?
archive_text_members_by_symbol = Hash.new { |members, symbol| members[symbol] = [] }
current_member = nil
nm_output.each_line do |line|
  fields = line.split
  if fields.length == 1 && fields.first.end_with?(':')
    current_member = fields.first.delete_suffix(':')
  elsif fields.length >= 3 && current_member && fields[1] == 'T'
    archive_text_members_by_symbol[fields[0]] << current_member
  end
end

required_symbols = %w[dbCreate dbInit dbStore dbFetch dbDelete dbClose]
fixture = File.binread(options[:fixture])
missing_fixture_calls = required_symbols.reject do |name|
  fixture.match?(/\b#{Regexp.escape(name)}\s*\(/)
end
abort "libdb smoke fixture does not call required database functions: #{missing_fixture_calls.join(', ')}" unless
  missing_fixture_calls.empty?

archive_symbol_spellings = {}
archive_members_by_required_symbol = {}
missing_archive_definitions = []
ambiguous_archive_definitions = []
required_symbols.each do |name|
  spellings = [name, "_#{name}"]
  spelling = spellings.find do |candidate|
    !archive_text_members_by_symbol[candidate].empty?
  end
  unless spelling
    missing_archive_definitions << name
    next
  end

  members = archive_text_members_by_symbol[spelling].uniq
  if members.length != 1
    ambiguous_archive_definitions << "#{name}=#{members.join(',')}"
    next
  end
  archive_symbol_spellings[name] = spelling
  archive_members_by_required_symbol[name] = members.first
end
abort "archive lacks global code definitions: #{missing_archive_definitions.join(', ')}" unless
  missing_archive_definitions.empty?
abort "archive has ambiguous global code definitions: #{ambiguous_archive_definitions.join('; ')}" unless
  ambiguous_archive_definitions.empty?

binary_output, binary_status = Open3.capture2(
  options[:nm], '--defined-only', '--format=posix', options[:binary]
)
abort "llvm-nm failed for final image with #{binary_status.exitstatus}" unless binary_status.success?
binary_symbol_types = {}
binary_output.each_line do |line|
  fields = line.split
  binary_symbol_types[fields[0]] = fields[1] if fields.length >= 3
end
missing_image_definitions = required_symbols.reject do |name|
  binary_symbol_types[archive_symbol_spellings.fetch(name)] == 'T'
end
abort "final image lacks global defined code symbols: #{missing_image_definitions.join(', ')}" unless
  missing_image_definitions.empty?

map_lines = File.binread(options[:map]).lines
objects_section_start = map_lines.index { |line| line.match?(/\A# Object files:\s*\z/) }
objects_section_end = map_lines.index { |line| line.match?(/\A# Sections:\s*\z/) }
abort 'link map has no Object files section' unless objects_section_start && objects_section_end
abort 'link map Object files section is unterminated' unless objects_section_end > objects_section_start

archive_basename = File.basename(options[:archive])
archive_path = File.expand_path(options[:archive])
map_directory = File.dirname(options[:map])
map_objects = {}
map_lines[(objects_section_start + 1)...objects_section_end].each do |line|
  match = line.match(/\A\[\s*(\d+)\]\s+(.+?)\s*\z/)
  next unless match
  map_objects[match[1].to_i] = match[2]
end
map_archive_members = {}
map_objects.each do |object_index, object_path|
  match = object_path.match(/\A(.+?)\(([^()]*)\)\z/)
  next unless match
  mapped_archive_path = File.expand_path(match[1], map_directory)
  map_archive_members[object_index] = match[2] if mapped_archive_path == archive_path
end
abort "link map does not select members from #{archive_basename}" if map_archive_members.empty?

symbol_section_start = map_lines.index { |line| line.match?(/\A# Symbols:\s*\z/) }
abort 'link map has no Symbols section' unless symbol_section_start
map_symbol_object_indices = Hash.new { |symbols, name| symbols[name] = [] }
map_lines[(symbol_section_start + 1)..].each do |line|
  match = line.match(/\A\S+\s+\S+\s+\[\s*(\d+)\]\s+(\S+)/)
  next unless match
  map_symbol_object_indices[match[2]] << match[1].to_i
end

missing_map_provenance = []
required_symbols.each do |name|
  spelling = archive_symbol_spellings.fetch(name)
  indices = map_symbol_object_indices[spelling].uniq
  expected_member = archive_members_by_required_symbol.fetch(name)
  matching_member = indices.length == 1 &&
                    map_archive_members[indices.first] == expected_member
  missing_map_provenance << "#{name}(#{expected_member})" unless matching_member
end
abort "link map does not attribute required code symbols to their defining archive members: #{missing_map_provenance.join(', ')}" unless
  missing_map_provenance.empty?

symbols_path = "#{options[:binary]}.symbols"
File.binwrite(symbols_path, binary_output)
puts "LLVM-NEXTSTEP-LIBDB-LINK-PASS defined=#{required_symbols.length} archive=#{archive_basename} units=#{archive_members.length} mapped=#{required_symbols.length} symbols=#{symbols_path}"
