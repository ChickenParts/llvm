# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'optparse'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libm-link.rb --nm PATH --binary PATH --map PATH --archive PATH'
  parser.on('--nm PATH') { |value| options[:nm] = value }
  parser.on('--binary PATH') { |value| options[:binary] = value }
  parser.on('--map PATH') { |value| options[:map] = value }
  parser.on('--archive PATH') { |value| options[:archive] = value }
end.parse!

%i[nm binary map archive].each do |key|
  abort "missing --#{key}" unless options[key]
  abort "#{key} does not exist: #{options[key]}" unless File.file?(options[key])
end

nm_output, nm_status = Open3.capture2(options[:nm], '--defined-only', '--format=posix', options[:binary])
abort "llvm-nm failed with #{nm_status.exitstatus}" unless nm_status.success?
symbol_names = nm_output.lines.filter_map do |line|
  fields = line.split
  if fields.length >= 3 && fields[1] == 'T'
    fields.first
  end
end

required_symbols = %w[
  sqrt sin cos tan asin acos atan exp log log10 log1p expm1 pow floor ceil fmod
  drem scalb logb hypot rint cosh sinh tanh atanh next_libm_inline_smoke
]
missing_symbols = required_symbols.reject do |name|
  symbol_names.include?(name) || symbol_names.include?("_#{name}")
end
abort "final image lacks defined code symbols: #{missing_symbols.join(', ')}" unless missing_symbols.empty?

map = File.binread(options[:map])
archive_basename = File.basename(options[:archive])
archive_member_lines = map.lines.select do |line|
  line.include?("#{archive_basename}(")
end
abort "link map does not show members from #{archive_basename}" if archive_member_lines.empty?

required_members = %w[
  asincos.c
  atan.c
  cabs.c
  atanh.c
  cosh.c
  exp.c
  expm1.c
  floor.c
  log.c
  log10.c
  log1p.c
  pow.c
  sinh.c
  tanh.c
  trig.c
  fmod.c
  support.c
  sqrt.c
]
missing_members = required_members.reject do |member|
  member_pattern = /\b#{Regexp.escape(member)}(?:\.obj|\.o)?\)/
  archive_member_lines.any? { |line| line.match?(member_pattern) }
end
abort "link map does not show original libm archive members: #{missing_members.join(', ')}" unless missing_members.empty?

symbols_path = "#{options[:binary]}.symbols"
File.binwrite(symbols_path, nm_output)
puts "LLVM-NEXTSTEP-LIBM-LINK-PASS defined=#{required_symbols.length} archive=#{archive_basename} members=#{required_members.length} symbols=#{symbols_path}"
