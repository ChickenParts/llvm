#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'open3'
require 'optparse'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-next-sys-asm-link.rb --nm PATH --ar PATH --binary PATH --map PATH --archive PATH --manifest PATH'
  parser.on('--nm PATH') { |value| options[:nm] = value }
  parser.on('--ar PATH') { |value| options[:ar] = value }
  parser.on('--binary PATH') { |value| options[:binary] = value }
  parser.on('--map PATH') { |value| options[:map] = value }
  parser.on('--archive PATH') { |value| options[:archive] = value }
  parser.on('--manifest PATH') { |value| options[:manifest] = value }
end.parse!

%i[nm ar binary map archive manifest].each do |key|
  abort "missing --#{key}" unless options[key]
  abort "#{key} does not exist: #{options[key]}" unless File.file?(options[key])
end
abort 'unexpected arguments' unless ARGV.empty?
abort 'guest fixture must link the STD profile archive' unless
  File.basename(File.dirname(options[:archive])) == 'STD'

manifest_sources = File.readlines(options[:manifest], chomp: true)
abort 'original libc/next/sys manifest must contain exactly 127 units' unless
  manifest_sources.length == 127
abort 'original libc/next/sys manifest contains duplicate units' unless
  manifest_sources.uniq.length == manifest_sources.length
abort 'original libc/next/sys manifest contains an invalid unit' unless
  manifest_sources.all? { |source| source.match?(/\A[A-Za-z0-9_]+\.s\z/) }

expected_members = manifest_sources.map { |source| "#{File.basename(source, '.s')}.o" }
archive_output, archive_status = Open3.capture2(options[:ar], 't', options[:archive])
abort "llvm-ar failed with #{archive_status.exitstatus}" unless archive_status.success?
archive_members = archive_output.lines.map(&:strip).reject(&:empty?)
unless archive_members == expected_members
  abort 'STD archive members do not match the 127-unit source manifest in order'
end

archive_nm_output, archive_nm_status = Open3.capture2(
  options[:nm], '--defined-only', '--format=posix', options[:archive]
)
abort "llvm-nm failed for STD archive with #{archive_nm_status.exitstatus}" unless
  archive_nm_status.success?
archive_code_members_by_symbol = Hash.new { |members, symbol| members[symbol] = [] }
current_member = nil
archive_nm_output.each_line do |line|
  fields = line.split
  if fields.length == 1 && fields.first.end_with?(':')
    current_member = fields.first.delete_suffix(':')
  elsif fields.length >= 3 && current_member && fields[1] == 'T'
    archive_code_members_by_symbol[fields[0]] << current_member
  end
end

expected_symbols = {
  '_getpid' => 'getpid.o',
  '_write' => 'write.o',
  '_open' => 'open.o',
  '_read' => 'read.o',
  '_close' => 'close.o',
  'cerror' => 'cerror.o'
}
archive_symbol_provenance = {}
expected_symbols.each do |symbol, expected_member|
  members = archive_code_members_by_symbol[symbol].uniq
  abort "STD archive does not define #{symbol} in #{expected_member}" unless
    members == [expected_member]
  archive_symbol_provenance[symbol] = expected_member
end

binary_nm_output, binary_nm_status = Open3.capture2(
  options[:nm], '--defined-only', '--format=posix', options[:binary]
)
abort "llvm-nm failed for final image with #{binary_nm_status.exitstatus}" unless
  binary_nm_status.success?
binary_code_symbols = {}
binary_nm_output.each_line do |line|
  fields = line.split
  binary_code_symbols[fields[0]] = fields[1] if fields.length >= 3
end
missing_binary_symbols = expected_symbols.keys.reject do |symbol|
  binary_code_symbols[symbol] == 'T'
end
abort "final image lacks syscall wrapper code definitions: #{missing_binary_symbols.join(', ')}" unless
  missing_binary_symbols.empty?

map_lines = File.binread(options[:map]).lines
objects_section_start = map_lines.index { |line| line.match?(/\A# Object files:\s*\z/) }
objects_section_end = map_lines.index { |line| line.match?(/\A# Sections:\s*\z/) }
abort 'link map has no Object files section' unless objects_section_start && objects_section_end
abort 'link map Object files section is unterminated' unless
  objects_section_end > objects_section_start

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
  next unless File.expand_path(match[1], map_directory) == archive_path
  map_archive_members[object_index] = match[2]
end
abort "link map does not select members from #{File.basename(options[:archive])}" if
  map_archive_members.empty?

symbol_section_start = map_lines.index { |line| line.match?(/\A# Symbols:\s*\z/) }
abort 'link map has no Symbols section' unless symbol_section_start
map_symbol_object_indices = Hash.new { |symbols, name| symbols[name] = [] }
map_lines[(symbol_section_start + 1)..].each do |line|
  match = line.match(/\A\S+\s+\S+\s+\[\s*(\d+)\]\s+(\S+)/)
  next unless match
  map_symbol_object_indices[match[2]] << match[1].to_i
end

map_symbol_provenance = {}
expected_symbols.each do |symbol, expected_member|
  indices = map_symbol_object_indices[symbol].uniq
  matching_member = indices.length == 1 &&
                    map_archive_members[indices.first] == expected_member
  abort "link map does not attribute #{symbol} to STD archive member #{expected_member}" unless
    matching_member
  map_symbol_provenance[symbol] = {
    'object_index' => indices.first,
    'archive_member' => expected_member
  }
end

receipt_path = "#{options[:binary]}.syscalls-link.json"
receipt = {
  'schema_version' => 1,
  'status' => 'static-link-provenance-pass',
  'profile' => 'STD',
  'guest_runtime' => 'not-executed-by-link-checker',
  'expected_guest_output' => "LLVM-NEXTSTEP-LIBC-NEXT-SYS-SMOKE-PASS checks=11\n",
  'binary' => File.expand_path(options[:binary]),
  'binary_sha256' => Digest::SHA256.file(options[:binary]).hexdigest,
  'link_map' => File.expand_path(options[:map]),
  'link_map_sha256' => Digest::SHA256.file(options[:map]).hexdigest,
  'archive' => archive_path,
  'archive_sha256' => Digest::SHA256.file(options[:archive]).hexdigest,
  'manifest_sha256' => Digest::SHA256.file(options[:manifest]).hexdigest,
  'archive_units' => archive_members.length,
  'symbol_provenance' => map_symbol_provenance
}
File.binwrite(receipt_path, JSON.pretty_generate(receipt) + "\n")
puts "LLVM-NEXTSTEP-LIBC-NEXT-SYS-ASM-LINK-PASS profile=STD units=#{archive_members.length} symbols=#{expected_symbols.length} receipt=#{receipt_path}"
