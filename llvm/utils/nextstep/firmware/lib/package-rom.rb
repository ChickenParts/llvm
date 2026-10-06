#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'zlib'
require_relative 'check-preload'
require_relative 'prepare-standalone-c'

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

  def payload(bytes, address:, with_layout: false)
    magic, cpu, subtype, type, count, size, flags = NeXTPreload.words(bytes, 0, 7)
    require_format([magic, cpu, subtype, type] == [0xfeedface, 6, 2, 5], 'expected big-endian M68040 MH_PRELOAD')
    require_format((flags & 4).zero?, 'ROM monitor must not require dyld')
    require_format(bytes.bytesize <= 65536, 'historical raw monitor file exceeds 65536 bytes')
    limit = 28 + size
    require_format(limit <= bytes.bytesize && count <= size / 8, 'invalid load command extent')
    segments = []
    offset = 28
    count.times do
      command, length = NeXTPreload.words(bytes, offset, 2)
      require_format(length >= 8 && length % 4 == 0 && offset + length <= limit, 'invalid load command size')
      if command == 1
        require_format(length >= 56, 'truncated segment')
        vmaddr, vmsize, fileoff, filesize, _maxprot, _initprot, nsects = NeXTPreload.words(bytes, offset + 24, 7)
        require_format(length == 56 + 68 * nsects && filesize <= vmsize &&
                       fileoff + filesize <= bytes.bytesize && vmaddr + vmsize <= 0x100000000, 'invalid segment extent')
        name = bytes.byteslice(offset + 8, 16).split("\0").first
        segments << {name: name, address: vmaddr, file_offset: fileoff, size: filesize}
      end
      offset += length
    end
    require_format(offset == limit, 'load command count/size mismatch')
    require_format(segments.first(2).map { |s| s[:name] } == %w[__TEXT __DATA], 'expected text/data segment order')
    text, data = segments.first(2)
    require_format(segments.drop(2).all? { |s| s[:name] == '__LINKEDIT' }, 'unsupported ROM payload segment')
    require_format(text[:address] == address && text[:file_offset] >= limit && text[:size] >= 30, 'invalid monitor text address/header placement')
    require_format(data[:address] == address + text[:size] &&
                   data[:file_offset] == text[:file_offset] + text[:size], 'monitor text/data are not contiguous')
    size = text[:size] + data[:size]
    require_format(size <= ROM_BYTES, 'monitor payload exceeds 128 KB PROM')
    result = bytes.byteslice(text[:file_offset], size)
    with_layout ? {bytes: result, segment_sizes: [text[:size], data[:size]]} : result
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

  def image(bytes, address:)
    require_format(address.is_a?(Integer) && address.between?(0, 0xffffffff) &&
                   (address & 0xffffff).zero?, 'ROM base must match the original 24-bit reset-offset contract')
    require_format(bytes.bytesize.between?(30, ROM_BYTES), 'invalid ROM payload length')
    reset = bytes.byteslice(4, 4).unpack1('N')
    reset_offset = reset - address
    # sys/locore.s places two CRC words directly before the reset entry.
    require_format(reset_offset >= 30 && reset_offset.even? && reset_offset < bytes.bytesize, 'reset PC is outside the monitor payload')
    result = bytes.ljust(ROM_BYTES, "\0")
    ethernet_crc = Zlib.crc32(result.byteslice(0, reset_offset - 8))
    monitor_crc = Zlib.crc32(result.byteslice(reset_offset, ROM_BYTES - reset_offset))
    result[reset_offset - 8, 8] = [ethernet_crc, monitor_crc].pack('N2')
    [result, {reset_pc: reset, reset_offset: reset_offset, ethernet_crc: ethernet_crc,
              monitor_crc: monitor_crc, byte_sum: result.bytes.sum & 0xffffffff}]
  end

  def package(input:, rom_root:, output_dir:, address:, nm:)
    root = File.realpath(rom_root)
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
    layout = payload(File.binread(input), address: address, with_layout: true)
    original = layout.fetch(:bytes)
    symbols, status = Open3.capture2e(nm, '--format=posix', input)
    require_format(status.success?, 'could not inspect original monitor symbols')
    reset = original.byteslice(4, 4).unpack1('N')
    {'_entry' => reset, '_enet_crc' => reset - 8, '_monitor_crc' => reset - 4}.each do |name, expected|
      rows = symbols.lines.map(&:split).select { |fields| fields.first == name }
      require_format(rows.size == 1 && rows.first[1]&.match?(/\A[tT]\z/) &&
                     Integer(rows.first[2], 16) == expected, "ROM header symbol contract differs: #{name}")
    end
    binary, checksums = image(original, address: address)
    emitted = binary.byteslice(0, original.bytesize)
    outputs = {'mon.bin' => binary,
               'mon.srec' => srecords(emitted, width: 4, entry: address, segment_sizes: layout.fetch(:segment_sizes)),
               'mon.prom' => srecords(emitted, width: 3, entry: address & 0xffffff, segment_sizes: layout.fetch(:segment_sizes))}
    report = {schema: 'next-rom-package-v1', input: input, input_sha256: Digest::SHA256.file(input).hexdigest,
              original_host_input_sha256: pins, payload_bytes: original.bytesize,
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
    %i[input rom_root output_dir nm].each do |name|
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
