#!/usr/bin/env ruby

path = ARGV.fetch(0)
bytes = File.binread(path)

def read_be32(bytes, offset)
  field = bytes.byteslice(offset, 4)
  raise "truncated 32-bit field at offset #{offset}" unless field&.bytesize == 4

  field.unpack1("N")
end

raise "not a big-endian 32-bit Mach-O executable" unless
  read_be32(bytes, 0) == 0xfeedface && read_be32(bytes, 12) == 2

ncmds = read_be32(bytes, 16)
sizeofcmds = read_be32(bytes, 20)
commands_end = 28 + sizeofcmds
raise "load-command table extends past end of file" if commands_end > bytes.bytesize

offset = 28
libraries = []
segments = []
sections = []
ncmds.times do
  raise "truncated load command" if offset + 8 > commands_end

  command = read_be32(bytes, offset)
  cmdsize = read_be32(bytes, offset + 4)
  raise "invalid load command size #{cmdsize}" if cmdsize < 8 || cmdsize % 4 != 0
  raise "load command extends past declared table" if offset + cmdsize > commands_end

  if command == 1 # LC_SEGMENT
    raise "truncated LC_SEGMENT" if cmdsize < 56

    segments << bytes.byteslice(offset + 8, 16).delete("\0")
    nsects = read_be32(bytes, offset + 48)
    raise "truncated LC_SEGMENT section table" if 56 + nsects * 68 > cmdsize
    nsects.times do |index|
      section = offset + 56 + index * 68
      sections << bytes.byteslice(section, 16).delete("\0")
    end
  elsif command == 6 # LC_LOADFVMLIB
    raise "truncated LC_LOADFVMLIB" if cmdsize < 20

    name_offset = read_be32(bytes, offset + 8)
    minor_version = read_be32(bytes, offset + 12)
    header_address = read_be32(bytes, offset + 16)
    raise "LC_LOADFVMLIB name offset is outside its command" if
      name_offset < 20 || name_offset >= cmdsize

    name_bytes = bytes.byteslice(offset + name_offset, cmdsize - name_offset)
    name_end = name_bytes&.index("\0")
    raise "LC_LOADFVMLIB name is not terminated" unless name_end
    libraries << [cmdsize, name_offset, minor_version, header_address,
                  name_bytes.byteslice(0, name_end)]
  end
  offset += cmdsize
end

raise "load commands do not cover sizeofcmds" unless offset == commands_end
raise "runtime sections were copied to the executable" if
  (segments + sections).any? { |name| name == "__RUNTIME" || name == "__runtime" }
raise "expected one LC_LOADFVMLIB, got #{libraries.length}" unless libraries.length == 1
expected = [44, 20, 55, 0x05000000, "/usr/lib/libsys_s.shlib"]
raise "unexpected LC_LOADFVMLIB fields: #{libraries.first.inspect}" unless
  libraries.first == expected
