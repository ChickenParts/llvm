require 'json'
mode, path, extra = ARGV
sector = File.binread(path)
abort 'wrong sector size' unless sector.bytesize == 512
abort 'bad boot signature' unless sector.byteslice(510, 2) == "\x55\xaa".b
abort 'wrong jump' unless sector.byteslice(0, 3) == "\xeb\x3c\x90".b
abort 'wrong BPB' unless sector.byteslice(11, 2).unpack1('v') == 512 && sector.getbyte(13) == 1 && sector.byteslice(19, 2).unpack1('v') == 2880
case mode
when 'volume'
  File.binwrite(extra, sector.ljust(2880 * 512, "\0"))
when 'fresh', 'imported'
  imported = mode == 'imported'
  if imported
    original = File.binread(extra)
    abort 'import changed BPB' unless sector.byteslice(3, 59) == original.byteslice(3, 59)
  end
  report = JSON.parse(File.read(path + '.json'))
  bpb_source = imported ? 'imported' : 'json'
  abort 'incorrect BPB provenance' unless report.fetch('bpb').fetch('bytes_per_sector').fetch('source') == bpb_source
  text_source = imported ? 'imported' : 'generated'
  extended = report.fetch('extended_bpb')
  {
    'OEM name' => [report.fetch('oem_name'), sector.byteslice(3, 8)],
    'volume label' => [extended.fetch('volume_label'), sector.byteslice(43, 11)],
    'filesystem type' => [extended.fetch('filesystem_type'), sector.byteslice(54, 8)]
  }.each do |name, (field, bytes)|
    abort "incorrect #{name} in report" unless field.fetch('value') == bytes && field.fetch('source') == text_source
  end
else
  abort 'unknown mode'
end
