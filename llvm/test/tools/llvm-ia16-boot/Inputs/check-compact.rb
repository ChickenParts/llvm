require 'json'

sector_path = ARGV.fetch(0)
sector = File.binread(sector_path)
abort 'wrong sector size' unless sector.bytesize == 512
abort 'bad VBR signature' unless sector.byteslice(510, 2) == "\x55\xaa".b
abort 'wrong FAT12 BPB' unless sector.byteslice(11, 2).unpack1('v') == 512

report = JSON.parse(File.read(sector_path + '.json'))
code_bytes = report.fetch('code_bytes')
abort "compact code exceeds 448-byte FAT VBR budget: #{code_bytes}" unless
  code_bytes <= 448
puts "compact FAT12 C entry: #{code_bytes} code bytes / 448-byte budget"
