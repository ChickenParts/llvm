require 'minitest/autorun'
require_relative 'sound279-wire-model'

class Sound279WireModelTest < Minitest::Test
  # SDK GET_STREAM/NDMA trace, before IPC receive; port values are task-local.
  SDK_NDMA = ['000000000000003800000000000000030000000d00000000' \
              '0220001800000000062000180000000c0220001800000004' \
              '0220001800000004'].pack('H*')
  # Native sound-33 constructor constants from the pinned fixture, with the
  # dynamic ports and NDMA value populated as in the SDK trace.
  LEGACY_NDMA = ['000000010000003000000000000000030000000d00000000' \
                 '022000180000000002200018000000040220001800000004'].pack('H*')

  def test_observed_sdk_ndma_owner_and_component
    result = Sound279WireModel.decode_ndma(SDK_NDMA)
    assert_equal :sdk31, result.fetch(:wire)
    assert_equal 12, result.fetch(:owner)
    assert_equal 0, result.fetch(:tag)
    assert_equal 4, result.fetch(:ndma)
  end

  def test_native_constructor_ndma_has_no_owner_field
    result = Sound279WireModel.decode_ndma(LEGACY_NDMA)
    assert_equal :legacy, result.fetch(:wire)
    assert_nil result.fetch(:owner)
    assert_equal 0, result.fetch(:tag)
    assert_equal 4, result.fetch(:ndma)
  end

  # First 96 bytes were captured from the SDK write; the last two option
  # words follow the pinned fixture arguments and the constructor's layout.
  SDK_WRITE = ['000000000000006800000000000000030000000d00000000' \
               '0220001800000265062000180000000c0220001800000000' \
               '022000180000000006200018000000000000000400090008' \
               '000056200003601c02200018000000020220003800080000' \
               '0004000000002000'].pack('H*')

  def test_sdk_play_and_options_component_boundaries
    result = Sound279WireModel.decode_stream(SDK_WRITE)
    assert_equal :sdk31, result.fetch(:wire)
    assert_equal 0x265, result.fetch(:tag)
    assert_equal [[0, 40, 40], [2, 80, 24]], result.fetch(:components)
  end

  def test_non_simple_legacy_write_is_still_legacy
    legacy = SDK_WRITE.dup
    legacy[4, 4] = [96].pack('N')
    legacy.slice!(32, 8)
    result = Sound279WireModel.decode_stream(legacy)
    assert_equal :legacy, result.fetch(:wire)
    assert_nil result.fetch(:owner)
    assert_equal [[0, 32, 40], [2, 72, 24]], result.fetch(:components)
  end
  # Exact SDK fixed-VM nsamples request template before dynamic port writes.
  SDK_NSAMPLES = ['000000010000001800000000000000000000000000000001'].pack('H*')

  def test_nsamples_is_a_separate_header_only_request
    assert_equal :nsamples, Sound279WireModel.classify(SDK_NSAMPLES)
    assert_equal :stream, Sound279WireModel.classify(SDK_NDMA)
  end

  def test_sdk_control_template_has_the_same_16_byte_component_boundary
    control = SDK_NDMA.dup
    control[44, 4] = [3].pack('N')
    control[52, 4] = [4].pack('N')
    result = Sound279WireModel.decode_stream(control)
    assert_equal :sdk31, result.fetch(:wire)
    assert_equal [[3, 40, 16]], result.fetch(:components)
  end

end
