# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

module NeXTRomMachOFixture
  ADDRESS = 0x01000000

  def make_rom_macho(text_size: 32_000, data_size: 33_536, data_file_size: 8_000,
                     linkedit_size: 30_000, linkedit_vm_size: linkedit_size,
                     other_segments: [])
    raise ArgumentError unless data_file_size <= data_size

    command_bytes = 56 + 68 + 56 + 68 * 2 +
      other_segments.sum { 56 + 68 * _1.fetch(:sections, []).length } + 56 + 24
    file_offset = 28 + command_bytes
    text_offset = file_offset
    data_offset = text_offset + text_size
    linkedit_offset = data_offset + data_file_size

    section = lambda do |name, segment, address, size, offset, flags|
      name.ljust(16, "\0") + segment.ljust(16, "\0") +
        [address, size, offset, 0, 0, 0, flags, 0, 0].pack('N*')
    end
    segment = lambda do |name, address, vm_size, offset, file_size, sections|
      [1, 56 + sections.sum(&:bytesize)].pack('N2') + name.ljust(16, "\0") +
        [address, vm_size, offset, file_size, 7, 7, sections.length, 0].pack('N*') +
        sections.join
    end

    text_section = section.call('__text', '__TEXT', ADDRESS, text_size, text_offset, 0)
    data_address = ADDRESS + text_size
    data_section = section.call('__data', '__DATA', data_address, data_file_size, data_offset, 0)
    bss_section = section.call('__bss', '__DATA', data_address + data_file_size,
                               data_size - data_file_size, 0, 1)
    commands = [segment.call('__TEXT', ADDRESS, text_size, text_offset, text_size,
                             [text_section]),
                segment.call('__DATA', data_address, data_size, data_offset,
                             data_file_size, [data_section, bss_section])]

    other_address = data_address + data_size
    other_segments.each do |other|
      sections = other.fetch(:sections, []).map do |spec|
        section.call(spec.fetch(:name), other.fetch(:name), other_address,
                     spec.fetch(:size), 0, spec.fetch(:flags, 0))
      end
      commands << segment.call(other.fetch(:name), other_address, other.fetch(:size),
                               linkedit_offset, 0, sections)
      other_address += other.fetch(:size)
    end

    linkedit_address = other_address
    commands << segment.call('__LINKEDIT', linkedit_address, linkedit_vm_size,
                             linkedit_offset, linkedit_size, [])
    commands << [2, 24, linkedit_offset, 1, linkedit_offset + 16, 4].pack('N*')
    command_bytes = commands.join
    header = [0xfeedface, 6, 2, 5, commands.length, command_bytes.bytesize, 0].pack('N*')
    header + command_bytes + ('T'.b * text_size) + ('D'.b * data_file_size) +
      ('L'.b * linkedit_size)
  end
end
