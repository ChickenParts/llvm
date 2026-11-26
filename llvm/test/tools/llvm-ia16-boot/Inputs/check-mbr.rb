sector = File.binread(ARGV.fetch(0))
abort 'wrong sector size' unless sector.bytesize == 512
abort 'wrong signature' unless sector.byteslice(510, 2) == "\x55\xaa".b
abort 'wrong disk signature' unless sector.byteslice(440, 4).unpack1('V') == 0x12345678
entry = sector.byteslice(446, 16)
abort 'wrong partition' unless entry.getbyte(0) == 0x80 && entry.getbyte(4) == 6 && entry.byteslice(8, 8).unpack('V2') == [2048, 65536]
abort 'unused partitions not zero' unless sector.byteslice(462, 48) == "\0" * 48
require 'json'
report = JSON.parse(File.read(ARGV.fetch(0) + '.json'))
abort 'wrong report source' unless report.fetch('disk_signature') == {'value' => 0x12345678, 'source' => 'json'}
abort 'wrong CHS source' unless report.fetch('partitions').first.fetch('chs_source') == 'generated'
