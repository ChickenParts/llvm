#!/usr/bin/env ruby
# Verify the DOS MZ load geometry used by the small-model runtime fixture.
require 'optparse'

module MZRuntime
  module Header
    module_function

    def parse(path)
      bytes = File.binread(path)
      fail_check('file is shorter than the 28-byte MZ header') if bytes.bytesize < 28
      word = ->(offset) { bytes.byteslice(offset, 2).unpack1('v') }
      fail_check('missing MZ signature') unless word.call(0) == 0x5a4d

      pages = word.call(4)
      last_page_bytes = word.call(2)
      file_bytes = last_page_bytes.zero? ? pages * 512 : (pages - 1) * 512 + last_page_bytes
      header_bytes = word.call(8) * 16
      fail_check("declared MZ size #{file_bytes} exceeds file size #{bytes.bytesize}") if file_bytes > bytes.bytesize
      fail_check("header size #{header_bytes} exceeds MZ size #{file_bytes}") if header_bytes > file_bytes

      load_bytes = file_bytes - header_bytes
      load_paragraphs = (load_bytes + 15) / 16
      {
        file_bytes: file_bytes,
        header_bytes: header_bytes,
        load_bytes: load_bytes,
        load_paragraphs: load_paragraphs,
        minalloc: word.call(10),
        maxalloc: word.call(12),
        ss: word.call(14),
        sp: word.call(16),
        ip: word.call(20),
        cs: word.call(22),
      }
    end

    # Read the word at each DOS loader relocation site. The relocation entries
    # store segment:offset relative to the load image; DOS adds the image load
    # segment to the word found at that location.
    def segment_relocations(path)
      bytes = File.binread(path)
      fail_check('file is shorter than the 28-byte MZ header') if bytes.bytesize < 28
      word = ->(offset) { bytes.byteslice(offset, 2).unpack1('v') }
      fail_check('missing MZ signature') unless word.call(0) == 0x5a4d

      pages = word.call(4)
      last_page_bytes = word.call(2)
      file_bytes = last_page_bytes.zero? ? pages * 512 : (pages - 1) * 512 + last_page_bytes
      header_bytes = word.call(8) * 16
      count = word.call(6)
      table_offset = word.call(24)
      fail_check("declared MZ size #{file_bytes} exceeds file size #{bytes.bytesize}") if file_bytes > bytes.bytesize
      fail_check("header size #{header_bytes} exceeds MZ size #{file_bytes}") if header_bytes > file_bytes
      fail_check('MZ relocation table starts inside the fixed header') if table_offset < 28
      if table_offset + count * 4 > header_bytes
        fail_check('MZ relocation table exceeds the declared header')
      end

      load_bytes = file_bytes - header_bytes
      Array.new(count) do |index|
        entry_offset = table_offset + index * 4
        site_offset = word.call(entry_offset)
        site_segment = word.call(entry_offset + 2)
        image_offset = site_segment * 16 + site_offset
        if image_offset + 2 > load_bytes
          fail_check(format('MZ relocation site %d lies outside the load image', index))
        end
        file_offset = header_bytes + image_offset
        {
          site_offset: site_offset,
          site_segment: site_segment,
          image_offset: image_offset,
          value: word.call(file_offset),
        }
      end
    end

    def segment_relocation_words(path)
      segment_relocations(path).map { |relocation| relocation.fetch(:value) }
    end

    def require_segment_relocation_words(path, required_words:)
      actual = segment_relocation_words(path)
      missing = required_words.uniq.reject { |word| actual.include?(word) }
      unless missing.empty?
        fail_check(format('MZ relocation words missing %s; found %s',
                          missing.map { |word| format('0x%04x', word) }.join(', '),
                          actual.map { |word| format('0x%04x', word) }.join(', ')))
      end
      actual
    end

    def verify(path, cs:, ip:, ss:, sp:, dgroup_origin:, memory_paragraphs:)
      header = parse(path)
      resident_end = [header[:load_bytes], dgroup_origin + sp].max
      resident_paragraphs = (resident_end + 15) / 16
      required_minalloc = [resident_paragraphs - header[:load_paragraphs], 0].max
      errors = []
      {
        cs: cs,
        ip: ip,
        ss: ss,
        sp: sp,
        minalloc: required_minalloc,
      }.each do |field, expected|
        actual = header.fetch(field)
        errors << format('%s expected 0x%x, got 0x%x', field, expected, actual) unless actual == expected
      end
      allocated_paragraphs = header[:load_paragraphs] + header[:minalloc]
      if allocated_paragraphs > memory_paragraphs
        errors << format('minimum image allocation %d paragraphs exceeds available %d paragraphs',
                         allocated_paragraphs, memory_paragraphs)
      end
      unless errors.empty?
        fail_check(errors.join("\n"))
      end
      header
    end

    def verify_default_small_model(path, memory_paragraphs:)
      header = parse(path)
      resident_end = [header[:load_bytes], header[:ss] * 16 + header[:sp]].max
      resident_paragraphs = (resident_end + 15) / 16
      required_minalloc = [resident_paragraphs - header[:load_paragraphs], 0].max
      errors = []
      errors << format('CS expected 0, got 0x%x', header[:cs]) unless header[:cs].zero?
      errors << format('IP expected 0x28, got 0x%x', header[:ip]) unless header[:ip] == 0x28
      errors << format('SS must select a segment separate from CS, got 0x%x', header[:ss]) if header[:ss] == header[:cs]
      errors << format('SP must name the linker stack top, got 0x%x', header[:sp]) if header[:sp].zero? || header[:sp] == 0xfffe
      errors << format('minalloc expected 0x%x from SS:SP resident extent, got 0x%x',
                       required_minalloc, header[:minalloc]) unless header[:minalloc] == required_minalloc
      allocated_paragraphs = header[:load_paragraphs] + header[:minalloc]
      if allocated_paragraphs > memory_paragraphs
        errors << format('minimum image allocation %d paragraphs exceeds available %d paragraphs',
                         allocated_paragraphs, memory_paragraphs)
      end
      fail_check(errors.join("\n")) unless errors.empty?
      header
    end

    def fail_check(message)
      raise ArgumentError, message
    end
  end
end

if $PROGRAM_NAME == __FILE__
  options = { memory_paragraphs: 0x600 }
  parser = OptionParser.new do |opts|
    opts.banner = "Usage: #{$PROGRAM_NAME} MZ-FILE --cs N --ip N --ss N --sp N --dgroup-origin N [--memory-paragraphs N]"
    %i[cs ip ss sp dgroup_origin memory_paragraphs].each do |name|
      opts.on("--#{name.to_s.tr('_', '-')} N", Integer) { |value| options[name] = value }
    end
  end
  parser.parse!
  abort parser.to_s unless ARGV.one? && %i[cs ip ss sp dgroup_origin].all? { |name| options.key?(name) }
  begin
    header = MZRuntime::Header.verify(ARGV.fetch(0), **options)
  rescue ArgumentError => error
    warn "MZ validation failed: #{error.message}"
    exit 1
  end
  puts format('MZ PASS CS:IP=%04x:%04x SS:SP=%04x:%04x image=%d minalloc=%d paragraphs',
              header[:cs], header[:ip], header[:ss], header[:sp],
              header[:load_paragraphs], header[:minalloc])
end
