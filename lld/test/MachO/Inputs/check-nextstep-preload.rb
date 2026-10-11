# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

path, expected_base, expected_entry, expected_fileoff = ARGV
abort 'usage: check-nextstep-preload.rb FILE BASE ENTRY [FILEOFF|headers]' unless expected_entry
expected_base = Integer(expected_base, 0)
expected_entry = Integer(expected_entry, 0)
bytes = File.binread(path)

def require_match(condition, message)
  abort "#{message}" unless condition
end

require_match(bytes.bytesize >= 28, 'truncated Mach-O header')
magic, cpu_type, _cpu_subtype, file_type, command_count, command_bytes, =
  bytes.unpack('N7')
require_match(magic == 0xfeedface, 'expected a big-endian 32-bit Mach-O header')
require_match(cpu_type == 6, 'expected an M68k image')
require_match(file_type == 5, 'expected MH_PRELOAD')
header_end = 28 + command_bytes
require_match(header_end <= bytes.bytesize, 'load-command table exceeds file')

commands = []
segments = []
thread_entry = nil
offset = 28
command_count.times do
  require_match(offset + 8 <= header_end, 'truncated load command')
  command, size = bytes.byteslice(offset, 8).unpack('N2')
  require_match(size >= 8 && offset + size <= header_end,
                'invalid load-command size')
  commands << command
  if command == 1 # LC_SEGMENT
    require_match(size >= 56, 'truncated LC_SEGMENT')
    name = bytes.byteslice(offset + 8, 16).split("\0", 2).first
    vmaddr, vmsize, fileoff, filesize = bytes.byteslice(offset + 24, 16).unpack('N4')
    section_count = bytes.byteslice(offset + 48, 4).unpack1('N')
    require_match(size == 56 + section_count * 68,
                  'unexpected LC_SEGMENT section table size')
    sections = section_count.times.map do |index|
      section = offset + 56 + index * 68
      {
        name: bytes.byteslice(section, 16).split("\0", 2).first,
        address: bytes.byteslice(section + 32, 4).unpack1('N'),
        size: bytes.byteslice(section + 36, 4).unpack1('N'),
        fileoff: bytes.byteslice(section + 40, 4).unpack1('N')
      }
    end
    segments << {name: name, vmaddr: vmaddr, vmsize: vmsize,
                 fileoff: fileoff, filesize: filesize, sections: sections}
  elsif command == 5 # LC_UNIXTHREAD
    require_match(size >= 16, 'truncated LC_UNIXTHREAD')
    state_words = bytes.byteslice(offset + 12, 4).unpack1('N')
    require_match(size == 16 + state_words * 4,
                  'unexpected M68k thread-state size')
    thread_entry = bytes.byteslice(offset + size - 4, 4).unpack1('N')
  end
  offset += size
end
require_match(offset == header_end, 'load-command byte count mismatch')
require_match(segments.map { |segment| segment[:name] }.first(2) ==
                  ['__TEXT', '__DATA'],
              'preload must place __TEXT and __DATA first')
require_match(segments.none? { |segment| segment[:name] == '__PAGEZERO' },
              'preload must not contain __PAGEZERO')
require_match((commands - [1, 2, 5]).empty?,
              'preload contains a dynamic-linker or fixed-VM dependency command')

text, data = segments
require_match(text[:vmaddr] == expected_base,
              '__TEXT does not start at the requested base')
expected_fileoff = case expected_fileoff
                   when 'headers' then header_end
                   when nil then header_end + 32 # ld64's default -headerpad
                   else Integer(expected_fileoff, 0)
                   end
require_match(text[:fileoff] == expected_fileoff,
              "__TEXT fileoff #{text[:fileoff]} does not equal header end #{expected_fileoff}")
require_match(text[:vmsize] == text[:filesize],
              '__TEXT VM and file extents differ')
require_match(data[:fileoff] == text[:fileoff] + text[:filesize],
              '__TEXT and __DATA file payloads are not contiguous')
require_match(data[:vmaddr] == text[:vmaddr] + text[:vmsize],
              '__DATA does not immediately follow __TEXT in memory')
require_match(thread_entry == expected_entry,
              "LC_UNIXTHREAD entry 0x#{thread_entry&.to_s(16)} does not match expected 0x#{expected_entry.to_s(16)}")

text_section = text[:sections].find { |section| section[:name] == '__text' }
bss_section = data[:sections].find { |section| section[:name] == '__bss' }
require_match(text_section && bss_section, 'missing __text or __bss section')
require_match(text_section[:address] == expected_base,
              'first __TEXT instruction does not begin at the requested base')
require_match(text_section[:fileoff] == expected_fileoff,
              '__text bytes do not begin immediately after the external Mach-O header')
data_end = data[:vmaddr] + data[:vmsize]
bss_begin = bss_section[:address]
text_bytes = bytes.byteslice(text_section[:fileoff], text_section[:size])
require_match(text_bytes && text_bytes.bytesize >= 8,
              'truncated preload text section')
require_match(text_bytes.byteslice(0, 4).unpack1('N') == 0x70004e75,
              'first instruction bytes do not match the expected M68k entry')
require_match(text_bytes.byteslice(4, 4).unpack1('N') == data_end,
              '__DATA__end relocation has the wrong value')
require_match(text_bytes.byteslice(8, 4).unpack1('N') == bss_begin,
              '__DATA__bss__begin relocation has the wrong value')
data_section = data[:sections].find { |section| section[:name] == '__data' }
require_match(data_section, 'missing __data section')
require_match(text_bytes.byteslice(16, 4).unpack1('N') == data_section[:address],
              '__DATAdata__begin relocation has the wrong value')
