#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

# Independent format gate, not an executable writer or a guest execution test.
require 'json'

abort "usage: #{$PROGRAM_NAME} EXECUTABLE" unless ARGV.length == 1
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
entry = nil
count.times do
  require_format(offset + 8 <= limit, 'truncated load command header')
  command, length = words(bytes, offset, 2)
  require_format(length >= 8 && (length % 4).zero? && offset + length <= limit,
                 'invalid load command size')
  require_format(![0xe, 0x22, 0x80000022, 0x80000028].include?(command),
                 'modern dynamic loader or entry command')
  case command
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
                           guest_execution: 'not checked'})
