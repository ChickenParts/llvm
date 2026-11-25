require 'open3'

bin = '/mnt/build/llvm/powerpc/bin'
def run(*cmd)
  out, err, status = Open3.capture3(*cmd)
  raise "#{cmd.join(' ')} failed: #{err}" unless status.success?
  out
end

def text_size(bin, file)
  line = run("#{bin}/llvm-size", '-A', file).lines.find { |l| l.start_with?('.text ') }
  raise "missing text section: #{file}" unless line
  line.split[1].to_i
end

{'same.elf' => 17, 'named-both.elf' => 15, 'named-one.elf' => 12,
 'named-none.elf' => 1}.each do |file, expected|
  size = text_size(bin, file)
  raise "#{file}: expected #{expected} code bytes, got #{size}" unless size == expected
end
names = run("#{bin}/llvm-nm", 'named-none.elf')
raise 'tail retained after all users collected' if names.include?('named_tail')
raise 'standalone entry missing' unless names.include?('standalone')
relocs = run("#{bin}/llvm-readobj", '--relocations', 'a.o')
raise 'missing PC16 relocation' unless relocs.include?('R_386_PC16 tail')
mz = File.binread('split.exe')
raise 'bad MZ image' unless mz.start_with?('MZ')
header_size = mz.byteslice(8, 2).unpack1('v') * 16
raise 'unexpected near branch' unless mz.byteslice(header_size, 4).bytes == [0x90, 0xe9, 0xfc, 0xff]
raise 'tail missing from separate load region' unless mz.byteslice(header_size + 0x10000, 9).bytes == [0x8d, 0x66, 0xf8, 0x59, 0x5b, 0x5e, 0x5f, 0x5d, 0xc3]
_, err, status = Open3.capture3("#{bin}/ld.lld", '-m', 'elf_ia16', '--oformat=ne', '--gc-sections', '--no-check-sections', '-u', 'b', '-T', 'split.ld', 'a.o', 'b.o', 'tail.o', '-o', 'split.ne')
raise 'NE did not reject the cross-segment relocations' if status.success? || !err.include?('NE PC-relative relocation crosses code segments')
# A deliberately unknown relocation proves this toolchain fails closed. 127 is
# only a test value, not an allocated ABI number.
obj = File.binread("a.o")
shoff = obj.byteslice(32, 4).unpack1("V")
entsize, count, strings_index = obj.byteslice(46, 6).unpack("v3")
sections = count.times.map { |i| obj.byteslice(shoff + i * entsize, entsize).unpack("V10") }
strings = sections.fetch(strings_index)
names = obj.byteslice(strings[4], strings[5])
rel = sections.find { |section| names.byteslice(section[0]..).split(0.chr, 2).first == ".rel.text.kernel.core.a" }
raise "missing caller relocation section" unless rel && rel[5] >= 8
info_offset = rel[4] + 4
info = obj.byteslice(info_offset, 4).unpack1("V")
obj[info_offset, 4] = [(info & ~255) | 127].pack("V")
File.binwrite("unknown-reloc.o", obj)
_, unknown_err, unknown_status = Open3.capture3("#{bin}/ld.lld", "-m", "elf_ia16", "--gc-sections", "-T", "same.ld", "unknown-reloc.o", "tail.o", "-o", "unknown.elf")
raise "unknown IA16 relocation did not fail closed" if unknown_status.success? || !unknown_err.include?("unknown IA-16 relocation")
File.write('checked.stamp', "proof passed\n")
puts 'IA16 shared-tail placement and garbage-collection proof passed'
