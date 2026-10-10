require 'minitest/autorun'
require_relative '../lib/firmware'
require_relative '../lib/package-rom'
require_relative 'rom_macho_fixture'

class ROMCapacityTest < Minitest::Test
  include NeXTRomMachOFixture

  def test_effective_megabit_setting_selects_physical_capacity
    assert_equal 65_536, NextFirmware.rom_capacity(options: [])
    assert_equal 65_536, NextFirmware.rom_capacity(options: %w[NETBOOT MEGABIT=0])
    assert_equal 131_072, NextFirmware.rom_capacity(options: %w[MEGABIT])
    assert_equal 131_072, NextFirmware.rom_capacity(options: %w[MEGABIT=1])
    assert_equal 131_072, NextFirmware.rom_capacity(options: %w[MEGABIT=0x1])
    assert_equal 65_536, NextFirmware.rom_capacity(options: %w[NOT_MEGABIT])
    assert_raises(ArgumentError) { NextFirmware.rom_capacity(options: %w[MEGABIT=unknown]) }
    assert_raises(ArgumentError) { NextFirmware.rom_capacity(options: %w[MEGABIT MEGABIT=0]) }
  end

  def test_release_parser_uses_active_options_not_comments
    common = "machine next\ncpu MC68040\nident GENERIC\n"
    assert_equal 65_536, NextFirmware.rom_capacity(NextFirmware.parse_release(common + "#options MEGABIT\n"))
    assert_equal 131_072, NextFirmware.rom_capacity(NextFirmware.parse_release(common + "options MEGABIT\n"))
  end

  def test_each_capacity_counts_bss_and_excludes_linkedit
    [65_536, 131_072].each do |capacity|
      bytes = make_rom_macho(data_size: capacity - 32_000, linkedit_vm_size: 100_000)
      layout = NeXTROMPackage.payload(bytes, address: ADDRESS, capacity: capacity, with_layout: true)
      assert_equal capacity, layout.fetch(:allocation_bytes)
      assert_equal 100_000, layout.fetch(:linkedit_virtual_size_bytes)
      assert_raises(ArgumentError) do
        NeXTROMPackage.payload(make_rom_macho(data_size: capacity - 32_000 + 1), address: ADDRESS, capacity: capacity)
      end
    end
    assert_raises(ArgumentError) do
      NeXTROMPackage.payload(make_rom_macho, address: ADDRESS, capacity: 262_144)
    end
  end

  def test_image_crc_covers_exactly_the_configured_prom_capacity
    # Independent bitwise CRC, using the Ethernet reflected polynomial.
    crc = lambda do |bytes|
      value = 0xffffffff
      bytes.each_byte do |byte|
        value ^= byte
        8.times { value = (value >> 1) ^ ((value & 1).zero? ? 0 : 0xedb88320) }
      end
      value ^ 0xffffffff
    end
    payload = Array.new(64, 0).pack('C*')
    payload[4, 4] = [ADDRESS + 32].pack('N')
    payload[32, 32] = (1..32).to_a.pack('C*')
    [65_536, 131_072].each do |capacity|
      image, checksums = NeXTROMPackage.image(payload, address: ADDRESS, capacity: capacity)
      assert_equal capacity, image.bytesize
      assert_equal crc.call(image.byteslice(0, 24)), checksums.fetch(:ethernet_crc)
      assert_equal crc.call(image.byteslice(32, capacity - 32)), checksums.fetch(:monitor_crc)
      assert_raises(ArgumentError) do
        NeXTROMPackage.image(payload.ljust(capacity + 1, "\0"), address: ADDRESS, capacity: capacity)
      end
    end
  end
end
