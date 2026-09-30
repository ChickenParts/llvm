#!/usr/bin/env ruby

path = ARGV.fetch(0)
bytes = File.binread(path)

def read_be32(bytes, offset)
  field = bytes.byteslice(offset, 4)
  raise "truncated 32-bit field at offset #{offset}" unless field&.bytesize == 4

  field.unpack("N").first
end

raise "not a big-endian 32-bit Mach-O executable" unless
  read_be32(bytes, 0) == 0xfeedface && read_be32(bytes, 12) == 2

ncmds = read_be32(bytes, 16)
sizeofcmds = read_be32(bytes, 20)
offset = 28
libraries = []
segments = []
ncmds.times do
  cmd = read_be32(bytes, offset)
  cmdsize = read_be32(bytes, offset + 4)
  raise "invalid load command size #{cmdsize}" if cmdsize < 8

  if cmd == 1 # LC_SEGMENT
    segments << bytes.byteslice(offset + 8, 16).delete("\0")
  elsif cmd == 6 # LC_LOADFVMLIB
    name_offset = read_be32(bytes, offset + 8)
    minor_version = read_be32(bytes, offset + 12)
    header_address = read_be32(bytes, offset + 16)
    name_bytes = bytes.byteslice(offset + name_offset, cmdsize - name_offset)
    name = name_bytes&.split("\0", 2)&.first
    libraries << [cmdsize, name_offset, minor_version, header_address, name]
  end
  offset += cmdsize
end

raise "load commands do not cover sizeofcmds" unless offset == 28 + sizeofcmds
raise "fixed-VM reservations were copied to the executable" if
  segments.include?("__FIXED_VM")
raise "expected one deduplicated LC_LOADFVMLIB, got #{libraries.length}" unless
  libraries.length == 1
raise "unexpected LC_LOADFVMLIB fields: #{libraries.first.inspect}" unless
  libraries.first == [44, 20, 7, 0x20000000, "/usr/lib/libsys_s.shlib"]
