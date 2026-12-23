#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'open3'
require 'json'
require 'digest'

abort 'Usage: run.rb CLANG MC LLD LLC SIMH OUTPUT [O0 O2 Oz]' if ARGV.size < 6
clang, mc, lld, llc, simh, output = ARGV.shift(6).map { |path| File.expand_path(path) }
modes = ARGV.empty? ? %w[O0 O2 Oz] : ARGV
root = File.expand_path(__dir__)
repo = File.expand_path('../../../..', root)

# Minimal independent ELF32/RELA loading oracle, used only to qualify the
# compiler and linker ABI without depending on a particular OS loader.
class Image
  attr_reader :name, :id, :base, :tls, :symbols, :dynamic_symbols, :relocations
  attr_accessor :tls_offset
  def initialize(path, id, base, memory)
    @name, @id, @base = File.basename(path), id, base
    @elf = File.binread(path)
    raise 'Expected ELF32 little-endian VAX ET_DYN' unless @elf[0, 6] == "\x7fELF\x01\x01".b && @elf[16, 4].unpack('v2') == [3, 75]
    phoff = @elf[28, 4].unpack1('V')
    phsize, phnum = @elf[42, 4].unpack('v2')
    phnum.times do |i|
      type, off, addr, _, filesz, memsz, _, align = @elf[phoff + i * phsize, 32].unpack('V8')
      if type == 1
        memory[base + addr, memsz] = @elf[off, filesz] + "\0".b * (memsz - filesz)
      elsif type == 7
        @tls = { addr: addr, align: align, data: @elf[off, filesz], size: memsz }
      end
    end
    raise "#{name} lacks PT_TLS" unless @tls
    shoff = @elf[32, 4].unpack1('V')
    shsize, shnum = @elf[46, 4].unpack('v2')
    sections = shnum.times.map { |i| @elf[shoff + i * shsize, 40].unpack('V10') }
    @symbols = symbol_table(sections, sections.find { |s| s[1] == 2 })
    @dynamic_symbols = symbol_table(sections, sections.find { |s| s[1] == 11 })
    @relocations = sections.select { |s| s[1] == 4 && (s[2] & 2) != 0 }.flat_map do |s|
      @elf[s[4], s[5]].unpack('V*').each_slice(3).map { |off, info, addend| [off, info >> 8, info & 255, [addend].pack('V').unpack1('l<')] }
    end
  end

  def symbol_table(sections, sec)
    strings = sections.fetch(sec[6])
    names = @elf[strings[4], strings[5]]
    (sec[5] / sec[9]).times.map do |i|
      name, value, size, info, other, shndx = @elf[sec[4] + i * sec[9], 16].unpack('V3CCv')
      { name: names[name...names.index("\0", name)], value: value, size: size,
        type: info & 15, bind: info >> 4, visibility: other & 3, defined: shndx != 0 }
    end
  end

  def symbol(name)
    @symbols.find { |s| s[:name] == name && s[:defined] } || raise("Missing #{name} in #{@name}")
  end

  def address(name)
    @base + symbol(name).fetch(:value)
  end
end

modes.each do |mode|
  abort "Unsupported mode #{mode}" unless %w[O0 O2 Oz].include?(mode)
  lane = File.join(output, mode)
  FileUtils.mkdir_p(lane)
  run = lambda do |name, *args|
    log, status = Open3.capture2e(*args, chdir: lane)
    File.write(File.join(lane, "#{name}.log"), log)
    raise "#{name} failed: #{log}" unless status.success?
    log
  end
  File.write(File.join(lane, 'build.ninja'), <<~NINJA)
    rule cc
      command = #{clang} --target=vax-unknown-chickenos -ffreestanding -fno-builtin -#{mode} -g -mllvm -verify-machineinstrs $pic -c $in -o $out
    rule mc
      command = #{mc} -triple=vax-unknown-elf -filetype=obj $in -o $out
    rule ir
      command = #{llc} -mtriple=vax-unknown-elf -relocation-model=pic -filetype=obj -verify-machineinstrs $in -o $out
    rule dso
      command = #{lld} -m elf32vax -shared -z now $layout -soname $out $in -o $out
    rule exe
      command = #{lld} -m elf32vax -pie -E -z now -e _start $in -o $out
    build helper.o: mc #{root}/helper.s
    build start.o: mc #{root}/start.s
    build a.o: cc #{root}/a.c
      pic = -fPIC
    build a-ie.o: cc #{root}/a-ie.c
      pic = -fPIC
    build b.o: cc #{root}/b.c
      pic = -fPIC
    build runtime.o: cc #{root}/runtime.c
      pic = -fPIE
    build probe.o: cc #{root}/probe.c
      pic = -fPIE
    build vector.o: cc #{repo}/clang/test/CodeGen/VAX/odd-vector-load.c
      pic = -fPIE
    build tail.o: ir #{repo}/llvm/test/CodeGen/VAX/odd-vector-load.ll
    build libb.so: dso b.o
    build liba.so: dso a.o a-ie.o helper.o libb.so
      layout = --section-start=.tdata=0x3004
    build main.elf: exe start.o helper.o runtime.o probe.o vector.o tail.o liba.so libb.so
    default main.elf
  NINJA
  run.call('build', 'ninja')
  memory = "\0".b * 0x190000
  images = [['main.elf', 1, 0x10000], ['liba.so', 2, 0x20000], ['libb.so', 3, 0x30000]].map do |file, id, base|
    Image.new(File.join(lane, file), id, base, memory)
  end
  main, a, b = images
  # Variant I. The module starts at an address congruent to its PT_TLS VMA
  # modulo its alignment. This includes the executable's alignment padding.
  cursor = 0
  images.each do |image|
    tls = image.tls
    align = tls.fetch(:align)
    cursor = (cursor + align - 1) & -align
    image.tls_offset = cursor + tls.fetch(:addr) % align
    cursor = image.tls_offset + tls.fetch(:size)
  end
  raise 'Fixture requires 64-byte TLS alignment, nonzero bias and >32 KB module' unless a.tls[:align] >= 64 && a.tls[:addr] % a.tls[:align] == 4 && a.tls[:size] > 0x8000
  write = ->(addr, value) { memory[addr, 4] = [value & 0xffffffff].pack('V') }
  exports = {}
  images.each do |image|
    image.dynamic_symbols.each do |s|
      exports[s[:name]] ||= [image, s] if s[:defined] && s[:bind] != 0 && s[:visibility] == 0
    end
  end
  relocations = []
  images.each do |image|
    image.relocations.each do |off, index, type, addend|
      s = image.dynamic_symbols.fetch(index)
      owner, definition = index == 0 ? [image, s] : exports.fetch(s.fetch(:name))
      value = definition.fetch(:value)
      result = case type
               when 19 then raise 'Unexpected copy relocation'
               when 1, 20, 21 then owner.base + value + addend
               when 22 then image.base + addend
               when 25 then owner.tls_offset + value + addend
               when 28 then owner.id
               when 29 then value + addend
               else raise "Unknown dynamic relocation #{type}"
               end
      if [25, 28, 29].include?(type)
        raise 'Non-TLS symbol in TLS relocation' if index != 0 && definition[:type] != 6
        relocations << { image: image.name, type: type, symbol: s[:name], addend: addend,
                         owner: owner.name, value: result }
      end
      write.call(image.base + off, result)
    end
  end
  %w[liba.so libb.so].each do |name|
    raise "Missing dynamic TLS references to #{name}" unless relocations.any? { |r| r[:owner] == name }
  end
  [[25, true], [25, false], [28, true], [28, false], [29, false]].each do |type, local|
    raise "Missing TLS relocation #{type}, local=#{local}" unless relocations.any? { |r| r[:type] == type && r[:symbol].empty? == local }
  end
  [0x50000, 0xa0000].each_with_index do |tp, i|
    prefix = i == 0 ? 'first' : 'second'
    write.call(main.address("#{prefix}_tp"), tp)
    dtv = main.address("#{prefix}_dtv")
    images.each do |image|
      addr = tp + image.tls_offset
      tls = image.tls
      memory[addr, tls[:data].bytesize] = tls[:data]
      write.call(dtv + 4 * image.id, addr)
    end
  end
  cases = { 'positive' => 0x600dcafe, 'negative' => 1 }.map do |name, expected|
    image = memory.dup
    if name == 'negative'
      address = 0x50000 + a.tls_offset + a.symbol('a_tls').fetch(:value)
      image[address, 4] = [99].pack('V')
    end
    File.binwrite(File.join(lane, "#{name}.bin"), image)
    commands = ["load -o #{name}.bin 0", 'deposit psl 0', "break %x" % main.address('done'),
                "go %x" % main.address('_start'), 'examine r0', 'examine r6', 'examine r10', 'examine sp', 'examine pc', 'quit']
    File.write(File.join(lane, "#{name}.ini"), commands.join("\n") + "\n")
    log = run.call(name, simh, "#{name}.ini")
    regs = log.scan(/^(R0|R6|R10|SP|PC):\s+([0-9A-F]+)/).to_h.transform_values { |v| v.to_i(16) }
    raise "#{mode}/#{name} failed: #{regs}" unless log.include?('Breakpoint, PC:') && regs.values_at('R10', 'PC', 'R6', 'SP') == [expected, main.address('done'), 0x12345678, 0x180000]
    { name: name, registers: regs }
  end
  receipt = { mode: mode, cases: cases, relocations: relocations,
              tls: images.map { |i| { name: i.name, offset: i.tls_offset, vaddr: i.tls[:addr], align: i.tls[:align], size: i.tls[:size] } },
              clang_sha256: Digest::SHA256.file(clang).hexdigest }
  File.write(File.join(lane, 'results.json'), JSON.pretty_generate(receipt) + "\n")
  puts "#{mode}: two DSOs, IE/GD/LE, thread switch and odd-vector runtime PASS"
end
