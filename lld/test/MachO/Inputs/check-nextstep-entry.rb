# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

path, expected_symbol = ARGV
abort 'usage: check-nextstep-entry.rb FILE SYMBOL' unless expected_symbol
bytes = File.binread(path)

def require_match(condition, message)
  abort message unless condition
end

require_match(bytes.bytesize >= 28, 'truncated Mach-O header')
magic, cpu_type, _cpu_subtype, file_type, command_count, command_bytes, =
  bytes.unpack('N7')
require_match(magic == 0xfeedface,
              'expected a big-endian 32-bit Mach-O header')
require_match(cpu_type == 6, 'expected an M68k image')
require_match(file_type == 2, 'expected MH_EXECUTE')
header_end = 28 + command_bytes
require_match(header_end <= bytes.bytesize,
              'load-command table exceeds file')

entry = nil
symtab = nil
offset = 28
command_count.times do
  require_match(offset + 8 <= header_end, 'truncated load command')
  command, size = bytes.byteslice(offset, 8).unpack('N2')
  require_match(size >= 8 && offset + size <= header_end,
                'invalid load-command size')
  if command == 5 # LC_UNIXTHREAD
    require_match(size >= 16, 'truncated LC_UNIXTHREAD')
    flavor, count = bytes.byteslice(offset + 8, 8).unpack('N2')
    require_match(flavor == 1 && count == 18,
                  'expected NeXT M68k register thread state')
    require_match(size == 16 + count * 4,
                  'unexpected M68k thread-state size')
    entry = bytes.byteslice(offset + size - 4, 4).unpack1('N')
  elsif command == 2 # LC_SYMTAB
    symtab = bytes.byteslice(offset + 8, 16).unpack('N4')
  end
  offset += size
end
require_match(offset == header_end, 'load-command byte count mismatch')
require_match(entry, 'missing LC_UNIXTHREAD entry')
require_match(symtab, 'missing LC_SYMTAB')

symbol_offset, symbol_count, string_offset, string_size = symtab
require_match(symbol_offset + symbol_count * 12 <= bytes.bytesize,
              'symbol table exceeds file')
require_match(string_offset + string_size <= bytes.bytesize,
              'string table exceeds file')
strings = bytes.byteslice(string_offset, string_size)
symbol_values = []
symbol_count.times do |index|
  symbol = bytes.byteslice(symbol_offset + index * 12, 12)
  name_offset, = symbol.unpack('N')
  next if name_offset.zero? || name_offset >= string_size

  name = strings.byteslice(name_offset..).split("\0", 2).first
  symbol_values << symbol.byteslice(8, 4).unpack1('N') if name == expected_symbol
end
require_match(symbol_values.length == 1,
              "expected one symbol named #{expected_symbol}, found #{symbol_values.length}")
expected = symbol_values.first
require_match(entry == expected,
              "LC_UNIXTHREAD PC 0x#{entry.to_s(16)} does not match #{expected_symbol} at 0x#{expected.to_s(16)}")
puts "LC_UNIXTHREAD PC 0x#{entry.to_s(16)} matches #{expected_symbol}"
