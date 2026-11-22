#!/usr/bin/env ruby

path, symbol_name, storage_class = ARGV
abort "usage: #{$PROGRAM_NAME} object symbol storage-class" unless storage_class

data = File.binread(path)
abort "not a COFF object" if data.bytesize < 20

symbol_table = data.byteslice(8, 4).unpack1("V")
symbol_count = data.byteslice(12, 4).unpack1("V")
index = 0
found = false

while index < symbol_count
  offset = symbol_table + index * 18
  abort "truncated COFF symbol table" if offset + 18 > data.bytesize

  name = data.byteslice(offset, 8).split("\0", 2).first
  if name == symbol_name
    data.setbyte(offset + 16, Integer(storage_class, 0))
    found = true
    break
  end

  index += data.getbyte(offset + 17) + 1
end

abort "symbol #{symbol_name.inspect} not found" unless found
File.binwrite(path, data)
