require 'minitest/autorun'
require_relative '../lib/package-rom'
require_relative 'rom_macho_fixture'

class ROMPackageTest < Minitest::Test
  include NeXTRomMachOFixture
  ADDRESS = 0x01000000

  def monitor_payload
    bytes = 'A'.b * 64
    bytes[0, 8] = [0, ADDRESS + 32].pack('N2')
    bytes[24, 8] = [0xffffffff, 0x18c25014].pack('N2')
    bytes
  end

  def macho
    header = [0xfeedface, 6, 2, 5, 2, 112, 0].pack('N*')
    offset = header.bytesize + 112
    segment = lambda do |name, address, size, fileoff|
      [1, 56].pack('N2') + name.ljust(16, "\0") + [address, size, fileoff, size, 7, 7, 0, 0].pack('N*')
    end
    header + segment.call('__TEXT', ADDRESS, 48, offset) +
      segment.call('__DATA', ADDRESS + 48, 16, offset + 48) + monitor_payload
  end

  def bitwise_crc(bytes)
    remainder = 0xffffffff
    bytes.each_byte do |byte|
      8.times do |bit|
        quotient = ((remainder >> 31) ^ (byte >> bit)) & 1
        remainder = (remainder << 1) & 0xffffffff
        remainder ^= 0x04c11db7 unless quotient.zero?
      end
    end
    complement = (~remainder) & 0xffffffff
    32.times.reduce(0) { |result, bit| (result << 1) | ((complement >> bit) & 1) }
  end

  def test_original_ethernet_crc_algorithm_matches_independent_standard_vector
    assert_equal 0xcbf43926, bitwise_crc('123456789')
    assert_equal 0xcbf43926, Zlib.crc32('123456789')
    bytes, checksums = NeXTROMPackage.image(monitor_payload, address: ADDRESS)
    assert_equal 128 * 1024, bytes.bytesize
    assert_equal bitwise_crc(bytes.byteslice(0, 24)), checksums[:ethernet_crc]
    assert_equal bitwise_crc(bytes.byteslice(32, bytes.bytesize - 32)), checksums[:monitor_crc]
    assert_equal [checksums[:ethernet_crc], checksums[:monitor_crc]], bytes.byteslice(24, 8).unpack('N2')
    assert_equal monitor_payload.byteslice(32, 32), bytes.byteslice(32, 32)
    assert_equal [0], bytes.byteslice(64, bytes.bytesize - 64).bytes.uniq
  end

  def test_srecord_address_bytes_count_checksum_and_payload_roundtrip
    assert_equal "S3090000012301020304C8\n", NeXTROMPackage.record(3, 0x123, 4, [1, 2, 3, 4].pack('C*'))
    [3, 4].each do |width|
      data = (0..96).to_a.pack('C*')
      lines = NeXTROMPackage.srecords(data, width: width, entry: 0x1234).lines
      recovered = ''.b
      lines.each do |line|
        encoded = [line[2..].strip].pack('H*').bytes
        assert_equal encoded.length - 1, encoded.first
        assert_equal 255, encoded.sum & 255
        next unless line[1].to_i == width - 1
        address = encoded[1, width].reduce(0) { |result, byte| (result << 8) | byte }
        assert_equal recovered.bytesize, address
        recovered << encoded[(1 + width)...-1].pack('C*')
      end
      assert_equal data, recovered
      assert_equal (11 - width).to_s, lines.last[1]
    end
  end

  def test_flattening_excludes_headers_and_keeps_big_endian_vectors
    assert_equal monitor_payload, NeXTROMPackage.payload(macho, address: ADDRESS)
    assert_equal [48, 16], NeXTROMPackage.payload(macho, address: ADDRESS, with_layout: true).fetch(:segment_sizes)
    bad = macho.dup
    bad[12, 4] = [2].pack('N')
    assert_raises(ArgumentError) { NeXTROMPackage.payload(bad, address: ADDRESS) }
    bad = macho.dup
    bad[24, 4] = [4].pack('N')
    assert_raises(ArgumentError) { NeXTROMPackage.payload(bad, address: ADDRESS) }
    bad = macho.dup
    bad[28 + 56 + 24, 4] = [ADDRESS + 49].pack('N')
    assert_raises(ArgumentError) { NeXTROMPackage.payload(bad, address: ADDRESS) }
    assert_raises(ArgumentError) { NeXTROMPackage.payload(macho.byteslice(0, 50), address: ADDRESS) }
  end

  def test_payload_gate_counts_bss_but_excludes_headers_and_linkedit_metadata
    bytes = make_rom_macho(linkedit_vm_size: 48_000)
    assert_operator bytes.bytesize, :>, 65_536

    layout = NeXTROMPackage.payload(bytes, address: ADDRESS, with_layout: true)

    assert_equal 65_536, layout.fetch(:allocation_bytes)
    assert_equal 30_000, layout.fetch(:linkedit_metadata_bytes)
    assert_equal 48_000, layout.fetch(:linkedit_virtual_size_bytes)
    assert_equal 40_000, layout.fetch(:bytes).bytesize
    assert_equal [32_000, 8_000], layout.fetch(:segment_sizes)

    too_large = make_rom_macho(data_size: 33_537)
    assert_raises(ArgumentError) do
      NeXTROMPackage.payload(too_large, address: ADDRESS)
    end
  end

  def test_payload_rejects_unhandled_loadable_segment
    bytes = make_rom_macho(text_size: 32_000, data_size: 32_000,
                           data_file_size: 8_000,
                           other_segments: [{name: '__OTHER', size: 1_537}])

    assert_raises(ArgumentError) do
      NeXTROMPackage.payload(bytes, address: ADDRESS)
    end
  end

  def test_invalid_reset_vector_and_srecord_ranges_fail_closed
    bad = monitor_payload
    bad[4, 4] = [ADDRESS + 65].pack('N')
    assert_raises(ArgumentError) { NeXTROMPackage.image(bad, address: ADDRESS) }
    assert_raises(ArgumentError) { NeXTROMPackage.record(2, 0x1000000, 3) }
    assert_raises(ArgumentError) { NeXTROMPackage.record(3, 0, 4, 'x' * 61) }
    assert_raises(ArgumentError) { NeXTROMPackage.image(monitor_payload, address: ADDRESS + 2) }
  end

  def test_prom_image_keeps_the_physical_128_kb_bound
    oversized = monitor_payload.ljust(NeXTROMPackage::ROM_BYTES + 1, "\0")

    assert_raises(ArgumentError) do
      NeXTROMPackage.image(oversized, address: ADDRESS)
    end
  end

  def test_srecord_chunks_restart_at_original_segment_boundary
    data = (0...50).to_a.pack('C*')
    [3, 4].each do |width|
      records = NeXTROMPackage.srecords(data, width: width, entry: 0,
                                        segment_sizes: [13, 37]).lines[1...-1]
      decoded = records.map { |line| [line[2..].strip].pack('H*').bytes }
      assert_equal [13, 32, 5], decoded.map { |row| row.first - width - 1 }
      assert_equal [0, 13, 45], decoded.map { |row| row[1, width].reduce(0) { |n, byte| (n << 8) | byte } }
      assert_equal data.bytes, decoded.flat_map { |row| row[(1 + width)...-1] }
      decoded.each { |row| assert_equal 255, row.sum & 255 }
    end
    assert_raises(ArgumentError) do
      NeXTROMPackage.srecords(data, width: 4, entry: 0, segment_sizes: [13, 36])
    end
  end
end
