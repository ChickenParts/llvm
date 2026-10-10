#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'zlib'
require_relative 'check-preload'
require_relative 'prepare-standalone-c'
require_relative 'firmware'

module NeXTROMPackage
  module_function

  HOST_INPUTS = {
    'srec/srec.c' => '43015b4a1e071188abf56bda73e2e7e02919b7404e554f3e41227888e166148f',
    'srec2crc/main.c' => '592e4de64e927d1fbb6899494d1ac71dea33218c6cb9d34cfcaa4d3bf2075223',
    'srec2crc/calculateCRC.s' => '252c8db8da9ca82a3a5055a8b6bec0e620153b6f32800ed70e189c296cbd2d3e'
  }.freeze
  ROM_BYTES = 128 * 1024

  def require_format(condition, message)
    raise ArgumentError, message unless condition
  end

  def payload(bytes, address:, with_layout: false, capacity: 65_536)
    require_format([65_536, 131_072].include?(capacity), 'unsupported ROM capacity')
    macho = NeXTPreload.parse_macho(bytes)
    segments = macho.fetch(:segments)
    require_format(segments.first(2).map { |s| s[:name] } == %w[__TEXT __DATA], 'expected text/data segment order')
    text, data = segments.first(2)
    require_format(segments.drop(2).all? { |s| s[:name] == '__LINKEDIT' }, 'unsupported ROM loadable segment')
    require_format(text[:address] == address &&
                   text[:file_offset] >= macho.fetch(:commands_end) &&
                   text[:file_size] >= 30, 'invalid monitor text address/header placement')
    require_format(text[:size] == text[:file_size], 'ROM text segment contains zero-fill')
    require_format(data[:address] == address + text[:size] &&
                   data[:file_offset] == text[:file_offset] + text[:file_size],
                   'monitor text/data are not contiguous')
    allocation_size = text[:size] + data[:size]
    require_format(allocation_size <= capacity,
                   "ROM loadable allocation exceeds configured #{capacity} bytes")
    payload_size = text[:file_size] + data[:file_size]
    require_format(payload_size <= capacity, 'monitor payload exceeds configured PROM capacity')
    result = bytes.byteslice(text[:file_offset], payload_size)
    if with_layout
      {bytes: result, segment_sizes: [text[:file_size], data[:file_size]],
       allocation_bytes: allocation_size,
       linkedit_metadata_bytes: segments.drop(2).sum { |segment| segment[:file_size] },
       linkedit_virtual_size_bytes: segments.drop(2).sum { |segment| segment[:size] }}
    else
      result
    end
  end

  def record(type, address, width, data = ''.b)
    require_format(width.between?(2, 4) && address.between?(0, (1 << (width * 8)) - 1), 'S-record address is out of range')
    require_format(data.bytesize <= 60, 'S-record payload exceeds historical record limit')
    body = [width + data.bytesize + 1] + width.times.map { |i| (address >> ((width - i - 1) * 8)) & 255 } + data.bytes
    "S#{type}" + (body + [(~body.sum) & 255]).pack('C*').unpack1('H*').upcase + "\n"
  end

  def srecords(bytes, width:, entry:, segment_sizes: [bytes.bytesize])
    # The original srec tool uses the selected address width even in its S0
    # header; preserve that historical behavior rather than assume width two.
    result = record(0, 0, width, '(c) NeXT, Inc., 1987'.b)
    require_format(segment_sizes.all? { |size| size.is_a?(Integer) && size >= 0 } &&
                   segment_sizes.sum == bytes.bytesize, 'invalid S-record segment ranges')
    offset = 0
    segment_sizes.each do |size|
      # Original srec.c invokes its record writer separately for text and data.
      bytes.byteslice(offset, size).bytes.each_slice(32).with_index do |chunk, index|
        result << record(width - 1, offset + index * 32, width, chunk.pack('C*'))
      end
      offset += size
    end
    result << record(11 - width, entry, width)
  end

  def image(bytes, address:, capacity: ROM_BYTES)
    require_format([65_536, 131_072].include?(capacity), 'unsupported ROM capacity')
    require_format(address.is_a?(Integer) && address.between?(0, 0xffffffff) &&
                   (address & 0xffffff).zero?, 'ROM base must match the original 24-bit reset-offset contract')
    require_format(bytes.bytesize.between?(30, capacity), 'invalid ROM payload length')
    reset = bytes.byteslice(4, 4).unpack1('N')
    reset_offset = reset - address
    # sys/locore.s places two CRC words directly before the reset entry.
    require_format(reset_offset >= 30 && reset_offset.even? && reset_offset < bytes.bytesize, 'reset PC is outside the monitor payload')
    result = bytes.ljust(capacity, "\0")
    ethernet_crc = Zlib.crc32(result.byteslice(0, reset_offset - 8))
    monitor_crc = Zlib.crc32(result.byteslice(reset_offset, capacity - reset_offset))
    result[reset_offset - 8, 8] = [ethernet_crc, monitor_crc].pack('N2')
    [result, {reset_pc: reset, reset_offset: reset_offset, ethernet_crc: ethernet_crc,
              monitor_crc: monitor_crc, byte_sum: result.bytes.sum & 0xffffffff}]
  end

  def package(input:, rom_root:, output_dir:, address:, nm:, release: nil)
    root = File.realpath(rom_root)
    release_path = File.realpath(release || File.join(root, 'conf/RELEASE040'))
    require_format(release_path.start_with?(root + '/'), 'release configuration is outside ROM source root')
    configuration = NextFirmware.parse_release(File.read(release_path))
    capacity = NextFirmware.rom_capacity(configuration)
    pins = HOST_INPUTS.to_h do |relative, expected|
      path = File.join(root, relative)
      require_format(Digest::SHA256.file(path).hexdigest == expected, "original host algorithm changed: #{relative}")
      [relative, expected]
    end
    destination = NextStandaloneC.output_path(output_dir, root, 'ROM package directory')
    require_format(destination.start_with?(File.realpath('/mnt/build/llvm') + '/'), 'ROM package output must be under /mnt/build/llvm')
    require_format(!File.exist?(destination) || File.directory?(destination), 'package output is not a directory')
    input = File.realpath(input)
    require_format(!input.start_with?(destination + '/'), 'package output must not overlap its input')
    layout = payload(File.binread(input), address: address, with_layout: true, capacity: capacity)
    original = layout.fetch(:bytes)
    symbols, status = Open3.capture2e(nm, '--format=posix', input)
    require_format(status.success?, 'could not inspect original monitor symbols')
    reset = original.byteslice(4, 4).unpack1('N')
    {'_entry' => reset, '_enet_crc' => reset - 8, '_monitor_crc' => reset - 4}.each do |name, expected|
      rows = symbols.lines.map(&:split).select { |fields| fields.first == name }
      require_format(rows.size == 1 && rows.first[1]&.match?(/\A[tT]\z/) &&
                     Integer(rows.first[2], 16) == expected, "ROM header symbol contract differs: #{name}")
    end
    binary, checksums = image(original, address: address, capacity: capacity)
    emitted = binary.byteslice(0, original.bytesize)
    outputs = {'mon.bin' => binary,
               'mon.srec' => srecords(emitted, width: 4, entry: address, segment_sizes: layout.fetch(:segment_sizes)),
               'mon.prom' => srecords(emitted, width: 3, entry: address & 0xffffff, segment_sizes: layout.fetch(:segment_sizes))}
    report = {schema: 'next-rom-package-v1', input: input, input_sha256: Digest::SHA256.file(input).hexdigest,
              release_configuration: release_path, release_sha256: Digest::SHA256.file(release_path).hexdigest,
              release_options: configuration.fetch(:options), rom_capacity_bytes: capacity,
              original_host_input_sha256: pins, payload_bytes: original.bytesize,
              raw_macho_file_bytes: File.size(input),
              allocated_text_data_bytes: layout.fetch(:allocation_bytes),
              linkedit_metadata_bytes: layout.fetch(:linkedit_metadata_bytes),
              linkedit_virtual_size_bytes: layout.fetch(:linkedit_virtual_size_bytes),
              image_bytes: binary.bytesize, checksums: checksums,
              crc_fields_updated_in_generated_output_only: true, guest_execution: 'not checked',
              output_sha256: outputs.transform_values { |data| Digest::SHA256.hexdigest(data) }}
    FileUtils.mkdir_p(destination)
    (outputs.keys + ['package-receipt.json']).each do |name|
      require_format(!File.symlink?(File.join(destination, name)), 'package output must not be a symlink')
    end
    outputs.each { |name, data| File.binwrite(File.join(destination, name), data) }
    File.write(File.join(destination, 'package-receipt.json'), JSON.pretty_generate(report) + "\n")
    report
  end
end

if $PROGRAM_NAME == __FILE__
  options = {}
  OptionParser.new do |parser|
    %i[input rom_root output_dir nm release].each do |name|
      parser.on("--#{name.to_s.tr('_', '-')} PATH") { |value| options[name] = value }
    end
    parser.on('--address VALUE') { |value| options[:address] = Integer(value, 0) }
  end.parse!
  begin
    puts JSON.pretty_generate(NeXTROMPackage.package(**options))
  rescue StandardError => error
    warn "package-rom: #{error.message}"
    exit 1
  end
end
