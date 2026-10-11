#!/usr/bin/env ruby
# frozen_string_literal: true

# Regenerate the Windows CE ARM import-library .def inputs from the original
# Rooster extraction artifacts. See llvm/test/tools/llvm-dlltool/Inputs/wince/README.md.

require 'digest'
require 'fileutils'
require 'optparse'

COREDLL_ORDS_SHA256 = 'b696c47aee178ccbf0ed70e109e6b939fab5cc9b04c0a254cc4d2c3e6fe06f80'
NK_FLASH_SHA256 = '92c5f24d28bd8cf441c7c0af76f4063b182c398c24d88e20094e8775d6480800'
XIP_EXPORT_BASE = 0x80000000

def fail!(message)
  warn "generate-wince-import-defs.rb: #{message}"
  exit 1
end

def read_pinned(path, expected_sha256, label)
  fail!("missing #{label}: #{path}") unless File.file?(path)

  real_path = File.realpath(path)
  actual = Digest::SHA256.file(real_path).hexdigest
  fail!("#{label} SHA-256 mismatch: expected #{expected_sha256}, got #{actual}") unless actual == expected_sha256

  File.binread(real_path)
end

def parse_coredll_ordinal_table(text)
  entries = []
  seen_ordinals = {}
  seen_names = {}
  text.each_line.with_index(1) do |line, line_number|
    match = /\A(\d+)\s+(\S+)\s*\z/.match(line.chomp)
    fail!("invalid coredll_ords.txt row #{line_number}") unless match

    ordinal = Integer(match[1], 10)
    name = match[2]
    fail!("duplicate COREDLL ordinal #{ordinal}") if seen_ordinals[ordinal]
    fail!("duplicate COREDLL export name #{name}") if seen_names[name]

    seen_ordinals[ordinal] = true
    seen_names[name] = true
    entries << [ordinal, name]
  end
  fail!("expected 1,226 COREDLL exports, found #{entries.length}") unless entries.length == 1226

  entries.sort_by(&:first)
end

class XipImage
  def initialize(bytes)
    @bytes = bytes
  end

  def u16(offset)
    bytes = @bytes.byteslice(offset, 2)
    raise "16-bit value outside XIP image at 0x#{offset.to_s(16)}" unless bytes && bytes.bytesize == 2

    bytes.unpack1('v')
  end

  def u32(offset)
    bytes = @bytes.byteslice(offset, 4)
    raise "32-bit value outside XIP image at 0x#{offset.to_s(16)}" unless bytes && bytes.bytesize == 4

    bytes.unpack1('V')
  end

  def c_string(offset)
    raise "string outside XIP image at 0x#{offset.to_s(16)}" if offset.negative? || offset >= @bytes.bytesize

    remaining = @bytes.byteslice(offset..)
    length = remaining.index("\0")
    raise "unterminated string at 0x#{offset.to_s(16)}" unless length

    remaining.byteslice(0, length).force_encoding(Encoding::Windows_1252).encode(Encoding::UTF_8)
  end

  def modules
    found = {}
    regions = []
    offset = 0
    while (tag = @bytes.index('ECEC'.b, offset))
      rom_pointer = u32(tag + 4)
      rom_header = rom_pointer - XIP_EXPORT_BASE
      if rom_pointer >= XIP_EXPORT_BASE && rom_pointer < 0x82000000 &&
         rom_header >= 0 && rom_header + 0x54 <= @bytes.bytesize
        count = u32(rom_header + 16)
        toc = rom_header + 0x54
        if count.positive? && count <= 4096 && toc + count * 32 <= @bytes.bytesize
          regions << tag
          count.times do |index|
            record = @bytes.byteslice(toc + 32 * index, 32).unpack('V8')
            _attr, _ft1, _ft2, _size, name_va, e32_va, o32_va, _load = record
            name = c_string(name_va - XIP_EXPORT_BASE).downcase
            e32 = e32_va - XIP_EXPORT_BASE
            o32 = o32_va - XIP_EXPORT_BASE
            section_count = u16(e32)
            vbase = u32(e32 + 8)
            units = 9.times.map do |unit|
              [u32(e32 + 0x20 + 8 * unit), u32(e32 + 0x24 + 8 * unit)]
            end
            sections = section_count.times.map do |section|
              @bytes.byteslice(o32 + 24 * section, 24).unpack('V6')
            end
            value = { vbase: vbase, units: units, sections: sections }
            if found.key?(name) && found[name] != value
              raise "conflicting XIP entries for #{name}"
            end
            found[name] = value
          end
        end
      end
      offset = tag + 4
    end
    raise "expected seven ECEC XIP regions, found #{regions.uniq.length}" unless regions.uniq.length == 7

    found
  end

  def va_to_file(module_record, va)
    module_record.fetch(:sections).each do |vsize, _rva, psize, data_pointer, real_address, _flags|
      real_address -= 0x2000000 if real_address >= 0x2000000 && real_address < 0x4000000
      next unless va >= real_address && va < real_address + [vsize, psize].max

      file_offset = data_pointer - XIP_EXPORT_BASE + va - real_address
      raise "mapped XIP VA outside image: 0x#{va.to_s(16)} -> 0x#{file_offset.to_s(16)}" if file_offset.negative? || file_offset >= @bytes.bytesize

      return file_offset
    end
    nil
  end

  def named_exports(module_name)
    module_record = modules.fetch(module_name.downcase) { raise "#{module_name} is absent from XIP image" }
    export_rva, = module_record.fetch(:units).fetch(0)
    export_offset = va_to_file(module_record, module_record.fetch(:vbase) + export_rva)
    raise "cannot map #{module_name} export directory" unless export_offset

    ordinal_base = u32(export_offset + 16)
    function_count = u32(export_offset + 20)
    name_count = u32(export_offset + 24)
    function_table_rva = u32(export_offset + 28)
    name_table_rva = u32(export_offset + 32)
    ordinal_table_rva = u32(export_offset + 36)
    function_table = va_to_file(module_record, module_record.fetch(:vbase) + function_table_rva)
    name_table = va_to_file(module_record, module_record.fetch(:vbase) + name_table_rva)
    ordinal_table = va_to_file(module_record, module_record.fetch(:vbase) + ordinal_table_rva)
    raise "cannot map #{module_name} export arrays" unless function_table && name_table && ordinal_table

    exports = {}
    function_count.times do |index|
      function_rva = u32(function_table + 4 * index)
      exports[ordinal_base + index] = nil unless function_rva.zero?
    end
    name_count.times do |index|
      name_rva = u32(name_table + 4 * index)
      function_index = u16(ordinal_table + 2 * index)
      ordinal = ordinal_base + function_index
      raise "#{module_name} name table refers to missing ordinal #{ordinal}" unless exports.key?(ordinal)

      export_name_offset = va_to_file(module_record, module_record.fetch(:vbase) + name_rva)
      raise "cannot map #{module_name} export name at ordinal #{ordinal}" unless export_name_offset
      raise "duplicate #{module_name} export name #{c_string(export_name_offset)}" if exports.value?(c_string(export_name_offset))

      exports[ordinal] = c_string(export_name_offset)
    end

    named = exports.filter_map { |ordinal, name| [ordinal, name] if name }.sort_by(&:first)
    [ordinal_base, function_count, name_count, named]
  end
end

def make_def(library, entries, mode, source_sha256)
  lines = [
    '; Generated by llvm/utils/llvm-dlltool/generate-wince-import-defs.rb.',
    "; Source SHA-256: #{source_sha256}",
    "LIBRARY #{library}",
    'EXPORTS'
  ]
  entries.each do |ordinal, name|
    suffix = mode == :ordinal ? ' NONAME' : ''
    lines << "  #{name} @ #{ordinal}#{suffix}"
  end
  lines.join("\n") + "\n"
end

options = {}
parser = OptionParser.new do |opts|
  opts.banner = 'Usage: ruby generate-wince-import-defs.rb --coredll-ords FILE --rom-flash FILE --output-dir DIR (--write | --check)'
  opts.on('--coredll-ords FILE', 'Pinned Rooster eVC3 COREDLL ordinal/name table') { |value| options[:coredll_ords] = value }
  opts.on('--rom-flash FILE', 'Pinned NK ROM flash image with XIP export table') { |value| options[:rom_flash] = value }
  opts.on('--output-dir DIR', 'Directory containing coredll.def and winsock.def') { |value| options[:output_dir] = value }
  opts.on('--write', 'Write the generated .def files') { options[:write] = true }
  opts.on('--check', 'Verify the checked-in .def files against the source artifacts') { options[:check] = true }
  opts.on('-h', '--help', 'Show this help') { puts opts; exit 0 }
end
parser.parse!
%i[coredll_ords rom_flash output_dir].each do |key|
  fail!("missing --#{key.to_s.tr('_', '-')}") unless options[key]
end
fail!('choose exactly one of --write and --check') unless [options[:write], options[:check]].count(true) == 1
options[:mode] = options[:write] ? :write : :check

coredll_text = read_pinned(options[:coredll_ords], COREDLL_ORDS_SHA256, 'coredll_ords.txt')
rom_bytes = read_pinned(options[:rom_flash], NK_FLASH_SHA256, 'NK ROM flash image')
coredll_entries = parse_coredll_ordinal_table(coredll_text)
begin
  xip = XipImage.new(rom_bytes)
  winsock_base, winsock_function_count, winsock_name_count, winsock_entries = xip.named_exports('winsock.dll')
rescue StandardError => error
  fail!(error.message)
end
fail!("expected WINSOCK ordinal base 1, found #{winsock_base}") unless winsock_base == 1
fail!("expected 33 WINSOCK exports, found #{winsock_entries.length}") unless winsock_function_count == 33 && winsock_name_count == 33 && winsock_entries.length == 33

outputs = {
  'coredll.def' => make_def('COREDLL.dll', coredll_entries, :ordinal, COREDLL_ORDS_SHA256),
  'winsock.def' => make_def('WINSOCK.dll', winsock_entries, :name, NK_FLASH_SHA256)
}
FileUtils.mkdir_p(options[:output_dir]) if options[:mode] == :write
outputs.each do |name, content|
  path = File.join(options[:output_dir], name)
  if options[:mode] == :write
    File.binwrite(path, content)
    puts "wrote #{path} (#{content.bytesize} bytes)"
  else
    fail!("missing checked-in output #{path}") unless File.file?(path)
    fail!("generated output differs from #{path}") unless File.binread(path) == content

    puts "verified #{path}"
  end
end

puts "COREDLL exports=#{coredll_entries.length}; WINSOCK base=#{winsock_base} named_exports=#{winsock_entries.length}"
