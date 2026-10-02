# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'optparse'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-ansi-link.rb --nm PATH --ar PATH --binary PATH --map PATH --archive PATH --makefile PATH'
  parser.on('--nm PATH') { |value| options[:nm] = value }
  parser.on('--ar PATH') { |value| options[:ar] = value }
  parser.on('--binary PATH') { |value| options[:binary] = value }
  parser.on('--map PATH') { |value| options[:map] = value }
  parser.on('--archive PATH') { |value| options[:archive] = value }
  parser.on('--makefile PATH') { |value| options[:makefile] = value }
end.parse!

%i[nm ar binary map archive makefile].each do |key|
  abort "missing --#{key}" unless options[key]
  abort "#{key} does not exist: #{options[key]}" unless File.file?(options[key])
end
abort 'unexpected arguments' unless ARGV.empty?

makefile_lines = File.readlines(options[:makefile])
cfiles_start = makefile_lines.index { |line| line.start_with?('CFILES=') }
abort 'original ANSI Makefile has no CFILES assignment' unless cfiles_start
cfiles_text = +''
index = cfiles_start
loop do
  line = makefile_lines.fetch(index)
  line = line.sub(/\ACFILES=/, '') if index == cfiles_start
  continued = line.match?(/\\\s*\z/)
  cfiles_text << line.sub(/\\\s*\z/, ' ')
  break unless continued
  index += 1
  abort 'unterminated original ANSI Makefile CFILES continuation' if index >= makefile_lines.length
end
expected_archive_members = cfiles_text.split.map { |name| "#{name}.obj" }
abort "original ANSI Makefile CFILES count is not 42: #{expected_archive_members.length}" unless
  expected_archive_members.length == 42
archive_output, archive_status = Open3.capture2(options[:ar], 't', options[:archive])
abort "llvm-ar failed with #{archive_status.exitstatus}" unless archive_status.success?
archive_members = archive_output.lines.map(&:strip).reject(&:empty?)
unless archive_members.sort == expected_archive_members.sort && archive_members.length == 42
  missing = expected_archive_members - archive_members
  extra = archive_members - expected_archive_members
  abort "archive membership differs from the original 42-unit Makefile (missing=#{missing.join(',')} extra=#{extra.join(',')})"
end

nm_output, nm_status = Open3.capture2(
  options[:nm], '--defined-only', '--format=posix', options[:binary]
)
abort "llvm-nm failed with #{nm_status.exitstatus}" unless nm_status.success?
symbol_types = {}
nm_output.each_line do |line|
  fields = line.split
  symbol_types[fields.first] = fields[1] if fields.length >= 3
end

required_symbols = %w[localeconv setlocale strftime strtol strstr]
missing_symbols = required_symbols.reject do |name|
  symbol_types[name] == 'T' || symbol_types["_#{name}"] == 'T'
end
abort "final image lacks global defined code symbols: #{missing_symbols.join(', ')}" unless missing_symbols.empty?

map = File.binread(options[:map])
archive_basename = File.basename(options[:archive])
archive_lines = map.lines.select { |line| line.include?("#{archive_basename}(") }
abort "link map does not show members from #{archive_basename}" if archive_lines.empty?

required_members = %w[localeconv.c setlocale.c strftime.c strtol.c strstr.c]
missing_members = required_members.reject do |member|
  member_pattern = /\b#{Regexp.escape(member)}(?:\.obj|\.o)?\)/
  archive_lines.any? { |line| line.match?(member_pattern) }
end
abort "link map does not show original ANSI archive members: #{missing_members.join(', ')}" unless missing_members.empty?

symbols_path = "#{options[:binary]}.symbols"
File.binwrite(symbols_path, nm_output)
puts "LLVM-NEXTSTEP-LIBC-ANSI-LINK-PASS defined=#{required_symbols.length} archive=#{archive_basename} units=#{archive_members.length} mapped=#{required_members.length} symbols=#{symbols_path}"
