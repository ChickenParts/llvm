# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'minitest/autorun'
require_relative '../lib/check-preload'

class PreloadTest < Minitest::Test
  BASE = 0x04380000

  def image(type: 5, base: BASE, data_address: BASE + 8192, file_offset: 256)
    segment = lambda do |name, address, offset|
      [1, 56].pack('N*') + name.ljust(16, "\0") +
        [address, 8192, offset, 8192, 7, 7, 0, 0].pack('N*')
    end
    header = [0xfeedface, 6, 2, type, 2, 112, 1].pack('N*')
    commands = segment.call('__TEXT', base, file_offset) +
      segment.call('__DATA', data_address, file_offset + 8192)
    (header + commands).ljust(file_offset + 16384, "\0")
  end

  def test_accepts_preload_with_external_headers_and_contiguous_payload
    result = NeXTPreload.validate(image, address: BASE, entry: BASE)
    assert_equal BASE, result.fetch(:load_address)
    assert_equal 16384, result.fetch(:payload_bytes)
  end

  def test_rejects_ordinary_executable_despite_successful_link
    error = assert_raises(ArgumentError) { NeXTPreload.validate(image(type: 2), address: BASE) }
    assert_match(/MH_PRELOAD/, error.message)
  end

  def test_rejects_wrong_address_and_entry
    assert_raises(ArgumentError) { NeXTPreload.validate(image(base: 8192), address: BASE) }
    assert_raises(ArgumentError) { NeXTPreload.validate(image, address: BASE, entry: BASE + 4) }
  end

  def test_rejects_headers_mapped_into_text
    assert_raises(ArgumentError) { NeXTPreload.validate(image(file_offset: 0), address: BASE) }
  end

  def test_rejects_payload_beyond_original_loader_initial_read
    assert_raises(ArgumentError) { NeXTPreload.validate(image(file_offset: 8192), address: BASE) }
  end

  def test_rejects_payload_smaller_than_initial_buffer_copy
    corrupt = image
    {56 => 32, 64 => 32, 108 => BASE + 32, 112 => 32,
     116 => 288, 120 => 32}.each do |offset, value|
      corrupt[offset, 4] = [value].pack('N')
    end
    assert_raises(ArgumentError) { NeXTPreload.validate(corrupt, address: BASE) }
  end

  def test_rejects_noncontiguous_data_and_truncated_payload
    assert_raises(ArgumentError) { NeXTPreload.validate(image(data_address: BASE + 16384), address: BASE) }
    assert_raises(ArgumentError) { NeXTPreload.validate(image.byteslice(0, 300), address: BASE) }
  end

  def test_rejects_truncated_commands
    assert_raises(ArgumentError) { NeXTPreload.validate(image.byteslice(0, 40), address: BASE) }
    corrupt = image
    corrupt[32, 4] = [4].pack('N')
    assert_raises(ArgumentError) { NeXTPreload.validate(corrupt, address: BASE) }
  end

  def test_rejects_text_zero_fill_overlapping_data
    corrupt = image
    corrupt[28 + 28, 4] = [16384].pack('N')
    assert_raises(ArgumentError) { NeXTPreload.validate(corrupt, address: BASE) }
  end

  def test_entry_requires_a_unique_defined_text_symbol
    assert_equal BASE, NeXTPreload.entry_address("_entry T 4380000 0\n", '_entry')
    assert_raises(ArgumentError) { NeXTPreload.entry_address("_entry U 0 0\n", '_entry') }
    assert_raises(ArgumentError) { NeXTPreload.entry_address("_entry T 4380000 0\n_entry T 4380004 0\n", '_entry') }
  end
end
