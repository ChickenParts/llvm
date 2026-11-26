require 'json'
mode, path, extra = ARGV
sector = File.binread(path)
abort 'wrong sector size' unless sector.bytesize == 512
abort 'bad boot signature' unless sector.byteslice(510, 2) == "\x55\xaa".b
abort 'wrong jump' unless sector.byteslice(0, 3) == "\xeb\x3c\x90".b
abort 'wrong BPB' unless sector.byteslice(11, 2).unpack1('v') == 512 && sector.getbyte(13) == 1 && sector.byteslice(19, 2).unpack1('v') == 2880
case mode
when 'fresh'
  report = JSON.parse(File.read(path + '.json'))
  abort 'missing JSON provenance' unless report.fetch('bpb').fetch('bytes_per_sector').fetch('source') == 'json'
when 'volume'
  File.binwrite(extra, sector.ljust(2880 * 512, "\0"))
when 'imported'
  original = File.binread(extra)
  abort 'import changed BPB' unless sector.byteslice(3, 59) == original.byteslice(3, 59)
  report = JSON.parse(File.read(path + '.json'))
  abort 'missing import provenance' unless report.fetch('bpb').fetch('bytes_per_sector').fetch('source') == 'imported'
else
  abort 'unknown mode'
end
