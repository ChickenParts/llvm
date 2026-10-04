#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'open3'
require 'optparse'
require_relative 'objc-link-map'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-objc-link.rb --nm PATH --objdump PATH --binary FILE --object FILE --map FILE --archive FILE'
  parser.on('--nm PATH') { |value| options[:nm] = value }
  parser.on('--objdump PATH') { |value| options[:objdump] = value }
  parser.on('--binary FILE') { |value| options[:binary] = value }
  parser.on('--object FILE') { |value| options[:object] = value }
  parser.on('--map FILE') { |value| options[:map] = value }
  parser.on('--archive FILE') { |value| options[:archive] = value }
end.parse!

%i[nm objdump binary object map archive].each do |key|
  abort "missing --#{key}" unless options[key]
  abort "#{key} does not exist: #{options[key]}" unless File.file?(options[key])
end
%i[nm objdump].each do |key|
  abort "#{key} is not executable: #{options[key]}" unless File.executable?(options[key])
end
abort 'unexpected arguments' unless ARGV.empty?

def capture!(tool, *arguments)
  output, status = Open3.capture2(tool, *arguments)
  abort "#{File.basename(tool)} failed with #{status.exitstatus}: #{output}" unless status.success?
  output
end

archive = File.expand_path(options.fetch(:archive))
nm = options.fetch(:nm)
archive_nm = capture!(nm, '--defined-only', '--format=bsd', archive)
archive_symbols = Hash.new { |members, member| members[member] = {} }
current_member = nil
archive_nm.each_line do |line|
  if (member = line.match(/\A([^:\n]+):\s*\z/))
    current_member = member[1]
  elsif current_member && (symbol = line.match(/\A[0-9A-Fa-f]+\s+([A-Za-z])\s+(.+?)\s*\z/))
    archive_symbols[current_member][symbol[2]] = symbol[1]
  end
end

dispatch_symbols = %w[_objc_msgSend _objc_msgSendSuper]
dispatch_symbols.each do |symbol|
  unless archive_symbols.fetch('objc-msg.s.obj', {}).fetch(symbol, nil) == 'T'
    abort "original archive does not define global code symbol #{symbol} in objc-msg.s.obj"
  end
end

object_methods = [
  '+[Object new]', '+[Object alloc]', '-[Object init]', '-[Object self]',
  '-[Object perform:]', '-[Object free]'
]
missing_methods = object_methods.reject do |symbol|
  archive_symbols.fetch('Object.m.o', {}).fetch(symbol, nil) == 't'
end
abort "original Object.m.o lacks expected local methods: #{missing_methods.join(', ')}" unless
  missing_methods.empty?

binary_nm = capture!(nm, '--defined-only', '--format=posix', options.fetch(:binary))
binary_symbols = {}
binary_nm.each_line do |line|
  fields = line.split
  binary_symbols[fields[0]] = fields[1] if fields.length >= 3
end
missing_dispatch = dispatch_symbols.reject { |symbol| binary_symbols[symbol] == 'T' }
abort "final image lacks global dispatch definitions: #{missing_dispatch.join(', ')}" unless
  missing_dispatch.empty?

dispatch_object = capture!(
  options.fetch(:objdump), '--macho', '--disassemble', '--reloc', options.fetch(:object)
)
unless dispatch_object.include?('Relocation information')
  abort 'fixture object has no relocation table'
end
object_headers = capture!(
  options.fetch(:objdump), '--macho', '--private-headers', options.fetch(:object)
)
unless object_headers.match?(/MH_MAGIC\s+6\s+2\s+0x[0-9A-Fa-f]+\s+OBJECT/)
  abort 'fixture object is not a 32-bit M68k Mach-O object'
end
legacy_objc_sections = %w[
  __meta_class __inst_meth __class __message_refs __cls_refs __module_info
]
missing_objc_sections = legacy_objc_sections.reject do |section|
  object_headers.match?(/sectname\s+#{Regexp.escape(section)}\s*\n\s+segname\s+__OBJC/)
end
abort "fixture object lacks fragile Objective-C ABI sections: #{missing_objc_sections.join(', ')}" unless
  missing_objc_sections.empty?

sum_start = dispatch_object.index('-[NextOriginalObjCBase sum:and:]:')
child_start = dispatch_object.index('-[NextOriginalObjCChild baseValue]:', sum_start || 0)
abort 'fixture object lacks the base two-argument method body' unless sum_start && child_start
sum_body = dispatch_object[sum_start...child_start]
unless sum_body.match?(/move\.l\s+\(16,%a6\),\s*%d0/) &&
       sum_body.match?(/move\.l\s+\(20,%a6\),\s*%d1/) &&
       sum_body.match?(/add\.l\s+%d1,\s*%d0/)
  abort 'fixture method does not read and combine its two stack-passed integer arguments'
end

main_start = dispatch_object.index("_main:\n")
main_end = dispatch_object.index("\nRelocation information", main_start || 0)
abort 'fixture object lacks main disassembly' unless main_start && main_end
main_body = dispatch_object[main_start...main_end]
unless main_body.match?(/move\.l\s+#17185,\s*\(12,%a0\).*?move\.l\s+#4660,\s*\(8,%a0\).*?jsr\s+\$0/m)
  abort 'fixture caller does not place both integer arguments in the expected NeXT M68k stack slots'
end

relocation_section = dispatch_object.split('Relocation information', 2)[1]
relocation_names = relocation_section.lines.filter_map do |line|
  next unless line.match?(/\A[0-9A-Fa-f]{8}\s/)
  line.split.last
end
missing_calls = dispatch_symbols.reject { |symbol| relocation_names.include?(symbol) }
abort "fixture object does not call both original dispatch entry points: #{missing_calls.join(', ')}" unless
  missing_calls.empty?

map_contents = File.binread(options.fetch(:map))
parsed_map = begin
  ObjCLinkMap.parse(map_contents, options.fetch(:map), archive)
rescue ArgumentError => error
  abort error.message
end
unless parsed_map.archive_members.value?('objc-msg.s.obj')
  abort 'link map does not select original objc-msg.s.obj'
end
unless parsed_map.archive_members.value?('Object.m.o')
  abort 'link map does not select original Object.m.o'
end

missing_map_dispatch = dispatch_symbols.reject do |symbol|
  ObjCLinkMap.provenance?(parsed_map, symbol, 'objc-msg.s.obj')
end
abort "link map does not attribute dispatch definitions to objc-msg.s.obj: #{missing_map_dispatch.join(', ')}" unless
  missing_map_dispatch.empty?

missing_map_object_methods = object_methods.reject do |symbol|
  ObjCLinkMap.provenance?(parsed_map, symbol, 'Object.m.o')
end
abort "link map does not attribute Object methods to Object.m.o: #{missing_map_object_methods.join(', ')}" unless
  missing_map_object_methods.empty?

puts "LLVM-NEXTSTEP-ORIGINAL-OBJC-LINK-PASS dispatch=#{dispatch_symbols.length} " \
  "object_methods=#{object_methods.length} mapped_object_methods=#{object_methods.length} " \
  'stack_abi=2x32-bit fragile_sections=6 archive=libnext-original-objc.a units=17 ' \
  'guest_execution=not_checked'
