#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

# Independent format gate, not an executable writer or a guest execution test.
require 'json'

allow_fvmlib = ARGV.delete('--allow-fvmlib')
abort "usage: #{$PROGRAM_NAME} [--allow-fvmlib] EXECUTABLE" unless ARGV.length == 1
bytes = File.binread(ARGV.fetch(0))
def require_format(condition, message)
  abort "invalid NeXT static executable: #{message}" unless condition
end
def words(bytes, offset, count)
  part = bytes.byteslice(offset, count * 4)
  require_format(part && part.bytesize == count * 4, 'truncated record')
  part.unpack('N*')
end

magic, cpu, subtype, type, count, size, flags = words(bytes, 0, 7)
require_format(magic == 0xfeedface, 'expected 32-bit big-endian Mach-O')
require_format(cpu == 6 && [1, 2].include?(subtype), 'expected MC68030/MC68040')
require_format(type == 2, 'expected MH_EXECUTE')
require_format((flags & 4).zero?, 'MH_DYLDLINK requires an unsupported runtime')
require_format(size <= bytes.bytesize - 28, 'load commands exceed file')
offset = 28
limit = offset + size
segments = []
libraries = []
entry = nil
count.times do
  require_format(offset + 8 <= limit, 'truncated load command header')
  command, length = words(bytes, offset, 2)
  require_format(length >= 8 && (length % 4).zero? && offset + length <= limit,
                 'invalid load command size')
  require_format([1, 2, 5, 6].include?(command),
                 format('unsupported load command 0x%08x', command))
  case command
  when 6 # LC_LOADFVMLIB, the historical fixed-address loader (not dyld).
    require_format(allow_fvmlib, 'fixed-VM library requires --allow-fvmlib')
    require_format(length >= 20, 'truncated fixed-VM library command')
    name_offset, minor_version, header_address = words(bytes, offset + 8, 3)
    require_format(name_offset >= 20 && name_offset < length,
                   'invalid fixed-VM library name offset')
    name_bytes = bytes.byteslice(offset + name_offset, length - name_offset)
    terminator = name_bytes.index("\0")
    require_format(terminator && terminator > 0, 'missing fixed-VM library name')
    libraries << {name: name_bytes.byteslice(0, terminator),
                  minor_version: minor_version, header_address: header_address}
  when 1 # LC_SEGMENT
    require_format(length >= 56, 'truncated segment')
    name = bytes.byteslice(offset + 8, 16).delete("\0")
    address, vm_size, file_offset, file_size, = words(bytes, offset + 24, 8)
    require_format((address % 8192).zero?, 'segment address is not page aligned')
    require_format(file_offset + file_size <= bytes.bytesize, 'segment exceeds file')
    require_format(file_size <= vm_size, 'segment file size exceeds virtual size')
    segments << {name: name, address: address, size: vm_size}
  when 5 # LC_UNIXTHREAD: flavor, count, D0..D7, A0..A7, padding/SR, PC.
    require_format(entry.nil?, 'multiple Unix thread commands')
    require_format(length == 88, 'unexpected Unix thread command size')
    flavor, state_count = words(bytes, offset + 8, 2)
    require_format(flavor == 1 && state_count == 18, 'unexpected thread state')
    entry = words(bytes, offset + 16, 18).last
  end
  offset += length
end
require_format(offset == limit, 'load command count/size disagree')
require_format(!entry.nil?, 'missing Unix thread entry')
require_format(segments.any? { |s| s[:name] == '__TEXT' &&
               entry >= s[:address] && entry < s[:address] + s[:size] },
               'entry is outside __TEXT')
puts JSON.pretty_generate({file: File.expand_path(ARGV.fetch(0)), cpu: cpu,
                           subtype: subtype, entry: entry, segments: segments,
                           fixed_vm_libraries: libraries,
                           guest_execution: 'not checked'})
