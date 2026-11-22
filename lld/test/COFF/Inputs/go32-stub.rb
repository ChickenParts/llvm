#!/usr/bin/env ruby
# frozen_string_literal: true

def write_stub(path, size, declared_size, magic = 'MZ')
  bytes = "\0".b * size
  bytes[0, 2] = magic
  bytes_in_last_page = declared_size % 512
  page_count = (declared_size + 511) / 512
  bytes[2, 4] = [bytes_in_last_page, page_count].pack('v2')
  File.binwrite(path, bytes)
end

case ARGV[0]
when 'valid'
  write_stub(ARGV.fetch(1), 512, 512)
when 'bad-magic'
  write_stub(ARGV.fetch(1), 512, 512, 'NZ')
when 'bad-length'
  write_stub(ARGV.fetch(1), 512, 1024)
when 'misaligned'
  write_stub(ARGV.fetch(1), 513, 513)
when 'check'
  stub = File.binread(ARGV.fetch(1))
  output = File.binread(ARGV.fetch(2))
  abort 'GO32 stub prefix changed' unless output.byteslice(0, stub.bytesize) == stub
  abort 'GO32 COFF body is not directly after the stub' unless
    output.byteslice(stub.bytesize, 2) == "\x4c\x01".b
else
  abort "usage: #{File.basename($PROGRAM_NAME)} valid|bad-magic|bad-length|misaligned PATH | check STUB OUTPUT"
end
