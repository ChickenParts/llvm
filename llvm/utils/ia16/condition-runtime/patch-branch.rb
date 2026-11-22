#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

# Patch one two-byte conditional branch in an IA16 ELF32 relocatable object.
# This is for diagnosing generated-code paths only; it is not an acceptance
# test and must not be used to alter consumer sources or production binaries.

abort "usage: #{$PROGRAM_NAME} INPUT.o OUTPUT.o SECTION_OFFSET EXPECTED_HEX" unless
  ARGV.length == 4

input, output, section_offset, expected_hex = ARGV
section_offset = Integer(section_offset, 0)
abort 'expected branch bytes must be exactly four hexadecimal digits' unless
  expected_hex.match?(/\A[0-9a-fA-F]{4}\z/)
expected = [expected_hex].pack('H*')
abort 'expected bytes are not a short x86 conditional branch' unless
  (0x70..0x7f).cover?(expected.getbyte(0))

data = File.binread(input)
abort 'expected ELF32 little-endian input' unless
  data.byteslice(0, 6) == "\x7fELF\x01\x01".b

section_table = data.byteslice(32, 4).unpack1('V')
section_entry_size = data.byteslice(46, 2).unpack1('v')
section_count = data.byteslice(48, 2).unpack1('v')
string_table_index = data.byteslice(50, 2).unpack1('v')
section = lambda do |index|
  data.byteslice(section_table + index * section_entry_size, section_entry_size)
      .unpack('V10')
end

string_header = section.call(string_table_index)
section_names = data.byteslice(string_header[4], string_header[5])
section_index = (0...section_count).find do |index|
  name_offset = section.call(index)[0]
  section_names.byteslice(name_offset..).split("\0", 2).first == '.text.main'
end
abort 'input object has no .text.main section' unless section_index

text_header = section.call(section_index)
text_file_offset = text_header[4]
text_size = text_header[5]
abort 'branch offset lies outside .text.main' if
  section_offset.negative? || section_offset + 2 > text_size

branch_at = text_file_offset + section_offset
actual = data.byteslice(branch_at, 2)
abort "branch bytes mismatch: expected #{expected_hex}, got #{actual.unpack1('H*')}" unless
  actual == expected

data[branch_at, 2] = "\x90\x90".b
File.binwrite(output, data)
puts "NOPed #{expected_hex} at .text.main+0x#{section_offset.to_s(16)} in #{output}"
