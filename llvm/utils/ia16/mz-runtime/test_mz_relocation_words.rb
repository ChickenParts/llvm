#!/usr/bin/env ruby
# Host-side tests for the far-call probe's DOS loader relocation gate.
require_relative 'check_mz'
require 'tempfile'

unless MZRuntime::Header.respond_to?(:segment_relocation_words)
  warn 'RED: MZRuntime::Header.segment_relocation_words is not implemented'
  exit 1
end

def make_mz(words)
  header_bytes = 48
  relocation_table_offset = 28
  load_bytes = [words.length * 2, 16].max
  bytes = Array.new(header_bytes + load_bytes, 0).pack('C*')
  bytes[0, 2] = [0x5a4d].pack('v')
  file_bytes = bytes.bytesize
  bytes[2, 2] = [file_bytes % 512].pack('v')
  bytes[4, 2] = [(file_bytes + 511) / 512].pack('v')
  bytes[6, 2] = [words.length].pack('v')
  bytes[8, 2] = [header_bytes / 16].pack('v')
  bytes[24, 2] = [relocation_table_offset].pack('v')

  words.each_with_index do |word, index|
    entry = relocation_table_offset + index * 4
    bytes[entry, 4] = [index * 2, 0].pack('v2')
    bytes[header_bytes + index * 2, 2] = [word].pack('v')
  end
  bytes
end

def expect_rejected(fragment)
  begin
    yield
  rescue ArgumentError => error
    raise unless error.message.include?(fragment)
  else
    raise "malformed MZ input was accepted; expected #{fragment.inspect}"
  end
end

expected = [0x80, 0x100]
Tempfile.create('mz-relocations') do |file|
  file.binmode
  file.write(make_mz(expected))
  file.flush
  actual = MZRuntime::Header.segment_relocation_words(file.path)
  raise "expected #{expected.inspect}, got #{actual.inspect}" unless actual == expected
  MZRuntime::Header.require_segment_relocation_words(file.path, required_words: expected)

  file.rewind
  file.write(make_mz([0x80]))
  file.flush
  begin
    MZRuntime::Header.require_segment_relocation_words(file.path, required_words: expected)
  rescue ArgumentError => error
    raise unless error.message.include?('0x0100')
  else
    raise 'negative control without the DGROUP selector was accepted'
  end

  file.rewind
  malformed = make_mz(expected)
  malformed[6, 2] = [6].pack('v')
  file.write(malformed)
  file.flush
  expect_rejected('relocation table exceeds') do
    MZRuntime::Header.segment_relocation_words(file.path)
  end

  file.rewind
  malformed = make_mz([0x80])
  malformed[28, 2] = [0xffff].pack('v')
  file.write(malformed)
  file.flush
  expect_rejected('outside the load image') do
    MZRuntime::Header.segment_relocation_words(file.path)
  end
end

puts 'PASS MZ relocation words are read from DOS loader relocation sites'
