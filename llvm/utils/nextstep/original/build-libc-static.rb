#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Rebuild the historical libc-34.1 STD archive in an output-only directory.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'tmpdir'

HISTORICAL_GROUP_ORDER = %w[
  ansi des gen inet net ns stdio next/gen next/compat-4.1 next/net
  next/stdio next/sys next/ansi compat-4.1 compat-sys5 gnu rpc yp
  netinfo mach threads internat
].freeze

SOURCE_TOOL_PATHS = %w[
  sgcmds-18/usr.bin/lorder/lorder.sh
  sgcmds-18/usr.bin/tsort/tsort.c
  cc-31.1/misc/indr.c
  sgcmds-18/usr.bin/vers_string/vers_string.csh
].freeze

# Port the symbol-table part of the archived indr.c for 32-bit big-endian
# Mach-O objects. llvm-objcopy's --redefine-syms also changes local and STAB
# names; the original utility only translates N_EXT entries.
class MachOIndr
  MH_MAGIC = 0xfeedface
  MH_OBJECT = 1
  CPU_TYPE_MC680X0 = 6
  CPU_SUBTYPE_MC68030 = 1
  LC_SEGMENT = 1
  LC_SYMTAB = 2
  LC_SYMSEG = 3
  N_UNDF = 0x00
  N_INDR = 0x0a
  N_EXT = 0x01
  N_STAB = 0xe0
  NLIST_SIZE = 12

  Parsed = Struct.new(:cpu_type, :cpu_subtype, :file_type, :ncmds,
                      :sizeofcmds, :flags, :symtab_offset, :symoff, :nsyms,
                      :stroff, :strsize, :symbols, :segoff, :segsize,
                      :symseg_offset,
                      keyword_init: true)
  Symbol = Struct.new(:strx, :type, :section, :description, :value, :name,
                      keyword_init: true)

  class Failure < StandardError; end

  def self.translate(bytes, aliases)
    bytes = bytes.b
    parsed = parse(bytes)
    return bytes if parsed.symtab_offset.nil?
    translate_parsed(bytes, parsed, aliases)
  end

  def self.translate_parsed(bytes, parsed, aliases)
    bytes = bytes.b
    unless aliases.all? { |from, to| from.is_a?(String) && to.is_a?(String) }
      raise Failure, 'indr alias map must contain string names'
    end
    aliases = aliases.to_h { |from, to| [from.b, to.b] }
    alias_conflicts = aliases.keys & aliases.values
    raise Failure, "indr alias list contains a target/source conflict: #{alias_conflicts.inspect}" unless
      alias_conflicts.empty?
    target_names = aliases.values.to_h { |name| [name, true] }
    string_table = "\0".b * 4
    symbol_table = String.new(encoding: Encoding::BINARY)

    parsed.symbols.each do |symbol|
      name = symbol.name
      if (symbol.type & N_EXT) != 0 && target_names.key?(name)
        raise Failure, "external symbol #{name.inspect} conflicts with an indr target"
      end
      translated_name = (symbol.type & N_EXT) != 0 ? aliases.fetch(name, name) : name
      if symbol.strx.zero?
        new_strx = 0
      else
        new_strx = string_table.bytesize
        string_table << translated_name << "\0"
      end
      symbol_table << [new_strx, symbol.type, symbol.section,
                       symbol.description, symbol.value].pack('NCCnN')
    end

    string_table << "\0" * ((4 - (string_table.bytesize % 4)) % 4)
    raise Failure, 'indr string table exceeds the Mach-O 32-bit format' if
      string_table.bytesize > 0xffff_ffff
    string_table[0, 4] = [string_table.bytesize].pack('N')

    output = String.new(encoding: Encoding::BINARY)
    output << bytes.byteslice(0, parsed.symoff)
    output << symbol_table
    output << string_table
    output << bytes.byteslice(parsed.segoff, parsed.segsize) if parsed.segsize.positive?
    new_stroff = parsed.symoff + symbol_table.bytesize
    write_u32(output, parsed.symtab_offset + 16, new_stroff)
    write_u32(output, parsed.symtab_offset + 20, string_table.bytesize)
    if parsed.symseg_offset
      write_u32(output, parsed.symseg_offset + 8,
                new_stroff + string_table.bytesize)
    end
    output
  end

  # Serialize the header, `mach` fields, and string-table order defined by
  # cc-31.1/misc/indr.c. Its object has one LC_SYMTAB, no sections, and writes
  # N_INDR before its target N_UNDF entry. llvm-mc's .set representation has
  # extra sections/load commands and a different symbol order.
  def self.alias_object(alias_name, target_name)
    [alias_name, target_name].each do |name|
      fail!('indr alias names must be nonempty NUL-free strings') unless
        name.is_a?(String) && !name.empty? && !name.include?("\0")
    end

    strings = "\0".b * 4
    target_strx = strings.bytesize
    strings << target_name.b << "\0"
    alias_strx = strings.bytesize
    strings << alias_name.b << "\0"
    strings << "\0" * ((4 - (strings.bytesize % 4)) % 4)
    strings[0, 4] = [strings.bytesize].pack('N')

    header_size = 28
    symtab_size = 24
    symoff = header_size + symtab_size
    stroff = symoff + 2 * NLIST_SIZE
    header = [MH_MAGIC, CPU_TYPE_MC680X0, CPU_SUBTYPE_MC68030,
              MH_OBJECT, 1, symtab_size, 0].pack('N7')
    symtab = [LC_SYMTAB, symtab_size, symoff, 2, stroff,
              strings.bytesize].pack('N6')
    indirect = [alias_strx, N_INDR | N_EXT, 0, 0, target_strx].pack('NCCnN')
    target = [target_strx, N_UNDF | N_EXT, 0, 0, 0].pack('NCCnN')
    header + symtab + indirect + target + strings
  end

  def self.parse(bytes)
    bytes = bytes.b
    fail!('truncated Mach-O header') if bytes.bytesize < 28
    fail!('indr requires a 32-bit big-endian Mach-O object') unless
      read_u32(bytes, 0) == MH_MAGIC
    cpu_type = read_u32(bytes, 4)
    cpu_subtype = read_u32(bytes, 8)
    file_type = read_u32(bytes, 12)
    ncmds = read_u32(bytes, 16)
    fail!('indr requires an M68k MH_OBJECT') unless
      cpu_type == CPU_TYPE_MC680X0 && file_type == MH_OBJECT
    sizeofcmds = read_u32(bytes, 20)
    flags = read_u32(bytes, 24)
    commands_end = 28 + sizeofcmds
    fail!('Mach-O load commands extend past the object') if commands_end > bytes.bytesize

    cursor = 28
    symtab_offset = nil
    symseg_offset = nil
    symtab = nil
    symseg = nil
    ncmds.times do |index|
      fail!("truncated Mach-O load command #{index}") if cursor + 8 > commands_end
      command = read_u32(bytes, cursor)
      command_size = read_u32(bytes, cursor + 4)
      fail!("invalid Mach-O load command #{index} size") if
        command_size < 8 || (command_size % 4) != 0 || cursor + command_size > commands_end
      if command == LC_SYMTAB
        fail!('Mach-O has duplicate or malformed LC_SYMTAB') if
          symtab || command_size != 24
        symtab_offset = cursor
        symtab = {
          symoff: read_u32(bytes, cursor + 8),
          nsyms: read_u32(bytes, cursor + 12),
          stroff: read_u32(bytes, cursor + 16),
          strsize: read_u32(bytes, cursor + 20)
        }
      elsif command == LC_SYMSEG
        fail!('Mach-O has duplicate or malformed LC_SYMSEG') if
          symseg || command_size != 16
        symseg_offset = cursor
        symseg = { offset: read_u32(bytes, cursor + 8),
                   size: read_u32(bytes, cursor + 12) }
      end
      cursor += command_size
    end
    fail!('Mach-O load command sizes do not match sizeofcmds') unless cursor == commands_end
    if symtab.nil?
      fail!('Mach-O object has LC_SYMSEG without LC_SYMTAB') if symseg
      return Parsed.new(cpu_type: cpu_type, cpu_subtype: cpu_subtype,
                        file_type: file_type, ncmds: ncmds,
                        sizeofcmds: sizeofcmds, flags: flags,
                        symtab_offset: nil, symoff: nil, nsyms: 0,
                        stroff: nil, strsize: 0, symbols: [],
                        segoff: bytes.bytesize, segsize: 0,
                        symseg_offset: nil)
    end

    symoff = symtab.fetch(:symoff)
    nsyms = symtab.fetch(:nsyms)
    stroff = symtab.fetch(:stroff)
    strsize = symtab.fetch(:strsize)
    symbols_end = symoff + nsyms * NLIST_SIZE
    fail!('Mach-O symbol table extends past the object') if symbols_end > bytes.bytesize
    fail!('Mach-O symbol table does not precede its string table') if symbols_end > stroff
    fail!('Mach-O string table extends past the object') if stroff + strsize > bytes.bytesize
    segoff = symseg ? symseg.fetch(:offset) : stroff + strsize
    segsize = symseg ? symseg.fetch(:size) : 0
    fail!('Mach-O symbol segment overlaps the string table') if segoff < stroff + strsize
    fail!('Mach-O symbol segment extends past the object') if segoff + segsize > bytes.bytesize
    string_bytes = bytes.byteslice(stroff, strsize)
    symbols = nsyms.times.map do |index|
      offset = symoff + index * NLIST_SIZE
      strx = read_u32(bytes, offset)
      type = bytes.getbyte(offset + 4)
      section = bytes.getbyte(offset + 5)
      description = bytes.byteslice(offset + 6, 2).unpack1('n')
      value = read_u32(bytes, offset + 8)
      name = nil
      unless strx.zero?
        fail!("bad Mach-O string-table index in symbol #{index}") if strx >= strsize
        terminator = string_bytes.index("\0", strx)
        fail!("unterminated Mach-O symbol name in symbol #{index}") unless terminator
        name = string_bytes.byteslice(strx, terminator - strx)
      end
      Symbol.new(strx: strx, type: type, section: section,
                 description: description, value: value, name: name)
    end
    Parsed.new(cpu_type: cpu_type, cpu_subtype: cpu_subtype,
               file_type: file_type, ncmds: ncmds,
               sizeofcmds: sizeofcmds, flags: flags,
               symtab_offset: symtab_offset, symoff: symoff, nsyms: nsyms,
               stroff: stroff, strsize: strsize, symbols: symbols,
               segoff: segoff, segsize: segsize,
               symseg_offset: symseg_offset)
  end

  def self.self_test!(readobj_path = nil)
    bytes = self_test_object
    before = parse(bytes)
    output = translate(bytes, '_rename_me' => '__rename_me')
    after = parse(output)
    before_names = before.symbols.map(&:name)
    names = after.symbols.map(&:name)
    raise "indr fixture names mismatch: #{before_names.inspect}" unless
      before_names == %w[_rename_me _rename_me _rename_me _keep_me].map(&:b)
    raise "indr external/local/STAB test failed: #{names.inspect}" unless
      names == %w[__rename_me _rename_me _rename_me _keep_me].map(&:b)
    raise 'indr fixture does not cover external, local, STAB, and undefined symbols' unless
      (before.symbols[0].type & N_EXT) != 0 &&
      (before.symbols[1].type & N_EXT).zero? &&
      (before.symbols[2].type & N_STAB) != 0 &&
      (before.symbols[3].type & N_EXT) != 0
    raise 'indr changed nlist attributes or symbol order' unless
      before.symbols.map { |s| [s.type, s.section, s.description, s.value] } ==
        after.symbols.map { |s| [s.type, s.section, s.description, s.value] }

    # The two synthetic relocation records reference nlist entries 0 and 3.
    # Translation changes entry 0's name while both referent indices and the
    # complete relocation bytes remain unchanged.
    relocation_offset = 184
    relocation_bytes = 16
    before_relocations = bytes.byteslice(relocation_offset, relocation_bytes)
    after_relocations = output.byteslice(relocation_offset, relocation_bytes)
    raise 'indr changed relocation records' unless before_relocations == after_relocations
    referents = 2.times.map do |index|
      word = after_relocations.byteslice(index * 8 + 4, 4).unpack1('N')
      (word >> 8) & 0x00ff_ffff
    end
    raise "indr changed relocation referents: #{referents.inspect}" unless referents == [0, 3]
    raise 'indr relocation aliases do not resolve through the unchanged nlist indices' unless
      referents.map { |index| [before.symbols[index].name, after.symbols[index].name] } ==
        [['_rename_me'.b, '__rename_me'.b], ['_keep_me'.b, '_keep_me'.b]]
    raise 'indr did not update the Mach-O string-table size' unless after.strsize == 48
    begin
      translate(bytes, '_rename_me' => '_keep_me')
      raise 'indr accepted an external symbol that conflicts with an indirect target'
    rescue Failure
      # The historical indr table rejects a target spelling already present
      # as an external symbol, including an undefined reference.
    end
    symbol_less = self_test_symbol_less_object
    raise 'indr did not preserve a symbol-less object byte-for-byte' unless
      translate(symbol_less, '_rename_me' => '__rename_me') == symbol_less

    alias_bytes = alias_object('_example', '__example')
    alias_parsed = parse(alias_bytes)
    alias_symbols = alias_parsed.symbols
    raise 'historical indr object header or command layout mismatch' unless
      alias_parsed.cpu_type == CPU_TYPE_MC680X0 &&
      alias_parsed.cpu_subtype == CPU_SUBTYPE_MC68030 &&
      alias_parsed.file_type == MH_OBJECT && alias_parsed.ncmds == 1 &&
      alias_parsed.sizeofcmds == 24 && alias_parsed.flags.zero? &&
      alias_parsed.symtab_offset == 28 && alias_parsed.symoff == 52 &&
      alias_parsed.nsyms == 2 && alias_parsed.stroff == 76 &&
      alias_parsed.strsize == 24 && alias_bytes.bytesize == 100
    raise 'historical indr N_INDR/N_UNDF order or attributes mismatch' unless
      alias_symbols.map(&:name) == %w[_example __example].map(&:b) &&
      alias_symbols.map(&:strx) == [14, 4] &&
      alias_symbols.map { |symbol| [symbol.type, symbol.section,
                                    symbol.description] } ==
        [[N_INDR | N_EXT, 0, 0], [N_UNDF | N_EXT, 0, 0]] &&
      alias_symbols[0].value == alias_symbols[1].strx &&
      alias_symbols[1].value.zero?
    if readobj_path
      raise "missing llvm-readobj executable: #{readobj_path}" unless
        File.file?(readobj_path) && File.executable?(readobj_path)
      Dir.mktmpdir('next-libc-indr-readobj-') do |directory|
        input_path = File.join(directory, 'indr-input.o')
        output_path = File.join(directory, 'indr-output.o')
        alias_path = File.join(directory, 'indr-alias.o')
        File.binwrite(input_path, bytes)
        File.binwrite(output_path, output)
        File.binwrite(alias_path, alias_bytes)
        stdout, stderr, status = Open3.capture3(readobj_path, '--file-headers',
                                                '--symbols', '--relocations',
                                                input_path, output_path, alias_path)
        raise "llvm-readobj rejected the indr object fixture: #{stderr}#{stdout}" unless
          status.success?
        translated_output = stdout.split("File: #{output_path}\n", 2).last
        raise 'llvm-readobj omitted the translated indr fixture' unless translated_output
        raise 'llvm-readobj did not report preserved local and STAB spellings' unless
          translated_output.scan('Name: _rename_me').length == 2 &&
          translated_output.include?('Type: SymDebugTable')
        raise 'llvm-readobj did not report the renamed external relocation referent' unless
          translated_output.include?('GENERIC_RELOC_VANILLA 0 __rename_me')
        raise 'llvm-readobj changed the other external relocation referent' unless
          translated_output.include?('GENERIC_RELOC_VANILLA 0 _keep_me')
        alias_output = stdout.split("File: #{alias_path}\n", 2).last
        raise 'llvm-readobj omitted the historical indr alias object' unless alias_output
        raise 'llvm-readobj reported an unexpected historical indr alias layout' unless
          alias_output.include?('CPU_SUBTYPE_MC68030 (0x1)') &&
          alias_output.include?('Name: _example') &&
          alias_output.include?('Name: __example') &&
          alias_output.include?('Type: Indirect (0xA)')
      end
    end
    puts 'original indr external-symbol translation self-test passed'
  end

  def self.self_test_object
    # One __TEXT section, two relocation records, and four nlist entries. The
    # local and STAB entries deliberately share the external symbol spelling.
    section_data_offset = 176
    relocation_offset = 184
    symoff = 200
    names = "\0_rename_me\0_keep_me\0".b
    symbol_records = [
      [1, 0x0f, 1, 0, 0], # N_SECT | N_EXT _rename_me
      [1, 0x0e, 1, 0, 4], # local N_SECT with the same spelling
      [1, 0x24, 0, 0, 0], # N_FUN STAB with the same spelling
      [12, 0x01, 0, 0, 0] # N_UNDF | N_EXT _keep_me
    ].map { |record| record.pack('NCCnN') }.join.b
    strsize = names.bytesize
    stroff = symoff + symbol_records.bytesize
    segment = [LC_SEGMENT, 124].pack('N2') + "__TEXT\0".b.ljust(16, "\0") +
              [0, 8, section_data_offset, 8, 7, 7, 1, 0].pack('N8')
    section = "__text\0".b.ljust(16, "\0") + "__TEXT\0".b.ljust(16, "\0") +
              [0, 8, section_data_offset, 2, relocation_offset, 2,
               0, 0, 0].pack('N9')
    symtab_command = [LC_SYMTAB, 24, symoff, 4, stroff, strsize].pack('N6')
    header = [MH_MAGIC, CPU_TYPE_MC680X0, 2, MH_OBJECT,
              2, 148, 0].pack('N7')
    section_data = "\0".b * 8
    relocation_records = [
      [0, (0 << 8) | (2 << 5) | (1 << 4)],
      [4, (3 << 8) | (2 << 5) | (1 << 4)]
    ].map { |record| record.pack('N2') }.join.b
    object = header + segment + section + symtab_command + section_data +
             relocation_records + symbol_records + names
    raise 'indr synthetic object layout error' unless
    object.bytesize == stroff + strsize && object.byteslice(0, 4).unpack1('N') == MH_MAGIC
    object
  end

  def self.self_test_symbol_less_object
    segment = [LC_SEGMENT, 56].pack('N2') + "__TEXT\0".b.ljust(16, "\0") +
              [0, 0, 0, 0, 7, 7, 0, 0].pack('N8')
    [MH_MAGIC, CPU_TYPE_MC680X0, 2, MH_OBJECT, 1, segment.bytesize, 0].pack('N7') +
      segment
  end

  def self.read_u32(bytes, offset)
    fail!("truncated Mach-O word at offset #{offset}") if offset < 0 || offset + 4 > bytes.bytesize
    bytes.byteslice(offset, 4).unpack1('N')
  end
  private_class_method :read_u32

  def self.write_u32(bytes, offset, value)
    fail!("Mach-O word write out of bounds at offset #{offset}") if offset < 0 || offset + 4 > bytes.bytesize
    bytes[offset, 4] = [value].pack('N')
  end
  private_class_method :write_u32

  def self.fail!(message)
    raise Failure, message
  end
  private_class_method :fail!
end

class StaticLibcBuild
  class Failure < StandardError; end

  def self.ansi_test_references(source)
    code = source.gsub(%r{/\*.*?\*/}m, '').gsub(%r{//[^\n]*}, '')
    code.scan(/\(([A-Za-z_][A-Za-z0-9_]*)\)\s*\(/).flatten
        .map { |name| "_#{name}" }.uniq.sort
  end

  def self.missing_ansi_test_references(expected, observed)
    expected.uniq - observed.uniq
  end

  def self.compare_ind_lists(derived, checked_in)
    derived_names = derived.uniq.sort
    checked_names = checked_in.uniq.sort
    {
      'derived_names' => derived_names,
      'checked_in_names' => checked_names,
      'checked_in_only' => checked_names - derived_names,
      'derived_only' => derived_names - checked_names
    }
  end

  def self.symmetric_difference(left, right)
    left_unique = left.uniq
    right_unique = right.uniq
    ((left_unique - right_unique) + (right_unique - left_unique)).uniq.sort
  end

  def self.apply_std_archive_exclusions(group, kind, members, rules)
    matching = rules.select do |rule|
      rule.fetch('profile') == 'STD' && rule.fetch('group') == group &&
        rule.fetch('archive_member') != '-'
    end
    return [members.dup, []] if matching.empty?
    raise Failure, "STD archive exclusions for libc/#{group} require a C archive" unless
      kind == 'c'

    excluded = matching.map { |rule| rule.fetch('archive_member') }
    raise Failure, "duplicate STD archive exclusion for libc/#{group}" unless
      excluded.uniq == excluded
    missing = excluded - members
    raise Failure, "STD archive exclusion members missing from libc/#{group}: #{missing.join(', ')}" unless
      missing.empty?
    [members.reject { |member| excluded.include?(member) }, excluded]
  end

  def self.archive_recipe(makefile, target)
    escaped_target = Regexp.escape(target)
    matches = File.binread(makefile).scan(/^#{escaped_target}:[^\n]*\n(?:\t[^\n]*\n)*/)
    raise Failure, "expected one #{target} archive recipe in #{makefile}" unless
      matches.length == 1
    matches.fetch(0)
  end

  def self.tool_path(path)
    invoked_path = File.expand_path(path)
    raise Failure, "missing executable tool: #{invoked_path}" unless
      File.file?(invoked_path) && File.executable?(invoked_path)
    invoked_path
  end

  def self.verify_manifest(source_root, libc_root, manifest_path)
    builder = allocate
    builder.instance_variable_set(:@source_root, File.realpath(source_root))
    builder.instance_variable_set(:@libc_root, File.realpath(libc_root))
    builder.instance_variable_set(:@manifest_path, File.realpath(manifest_path))
    manifest = builder.send(:load_manifest)
    builder.send(:validate_makefile_manifest, manifest)
    puts "Verified original libc Makefile manifest: #{HISTORICAL_GROUP_ORDER.length} groups"
  end

  def initialize(options)
    @options = options
    @source_root = File.realpath(options.fetch(:source_root))
    @libc_root = File.realpath(options.fetch(:libc_root))
    @manifest_path = File.realpath(options.fetch(:manifest))
    @output_dir = File.expand_path(options.fetch(:output_dir))
    @archive_path = File.expand_path(
      options.fetch(:archive_path) { File.join(@output_dir, 'libc_static.a') })
    @optimization_level = options.fetch(:optimization_level)
    fail "unsupported optimization level #{@optimization_level.inspect}" unless
      @optimization_level.match?(/\A(?:0|1|2|3|s|z)\z/)
    @tools = %i[ar ranlib nm mc linker compiler].to_h do |key|
      path = self.class.tool_path(options.fetch(key))
      [key, path]
    end
    @group_archives = parse_group_archives(options.fetch(:group_archives))
    @version_object = File.realpath(options.fetch(:version_object))
    @version_receipt_path = File.realpath(options.fetch(:version_receipt))
    @version_receipt = JSON.parse(File.read(@version_receipt_path))
    @ansi_object = File.realpath(options.fetch(:ansi_object))
    @crt0_object = File.realpath(options.fetch(:crt0_object))
    @manifest = load_manifest
    validate_inputs
  end

  def fail(message)
    raise Failure, message
  end

  def run!
    FileUtils.mkdir_p(@output_dir)
    FileUtils.mkdir_p(File.dirname(@archive_path))
    Dir.mktmpdir('next-libc-static-', @output_dir) do |temporary|
      objects_dir = File.join(temporary, 'objects')
      FileUtils.mkdir_p(objects_dir)
      provenance = stage_objects(objects_dir)
      object_names = Dir.children(objects_dir).grep(/\.o\z/).sort
      fail 'original libc extraction produced no objects' if object_names.empty?
      object_paths = object_names.map { |name| File.join(objects_dir, name) }

      symbols = read_nm(object_paths)
      lorder_input = lorder_pairs(object_names, symbols)
      order = bsd_tsort(lorder_input)
      order_path = File.join(temporary, 'lorder-order.txt')
      File.write(order_path, order.join("\n") + "\n")
      edges_path = File.join(temporary, 'lorder-input.txt')
      File.write(edges_path, lorder_input.map { |a, b| "#{a} #{b}" }.join("\n") + "\n")

      base_archive = File.join(temporary, 'libc.a.tmp')
      archive_objects(base_archive, objects_dir, order)
      run_tool([@tools.fetch(:ranlib), base_archive], 'index original lorder archive')

      aliases = calculate_indirections(base_archive, temporary)
      checked_in_ind_list = checked_in_ind_list_diagnostic(aliases)
      translated_archive = File.join(temporary, 'libc.a.translated')
      translated_dir = File.join(temporary, 'translated')
      FileUtils.mkdir_p(translated_dir)
      run_tool([@tools.fetch(:ar), 'x', base_archive],
               'extract original lorder archive for historical indr', chdir: translated_dir)
      extracted_names = Dir.children(translated_dir).sort
      fail 'extracted lorder archive member list differs from its order' unless
        extracted_names == order.sort
      alias_map = aliases.to_h { |name| [name, "_#{name}"] }
      symbol_less_members = []
      order.each do |member|
        object_path = File.join(translated_dir, member)
        object_bytes = File.binread(object_path)
        parsed_object = MachOIndr.parse(object_bytes)
        if parsed_object.symtab_offset.nil?
          symbol_less_members << member
          translated_bytes = object_bytes
        else
          translated_bytes = MachOIndr.translate_parsed(object_bytes, parsed_object, alias_map)
        end
        temporary_path = "#{object_path}.indr"
        File.binwrite(temporary_path, translated_bytes)
        File.rename(temporary_path, object_path)
      end
      run_tool([@tools.fetch(:ar), 'cr', translated_archive, *order],
               'archive original members after historical indr translation',
               chdir: translated_dir)
      translated_names = archive_members(translated_archive)
      fail 'indr changed the lorder archive member list' unless translated_names == order

      alias_objects = build_alias_objects(aliases, temporary)
      final_archive = @archive_path
      FileUtils.rm_f(final_archive)
      final_inputs = alias_objects + order.map { |name| File.join(translated_dir, name) }
      run_tool([@tools.fetch(:ar), 'cr', final_archive, *final_inputs],
               'create original libc_static.a')
      run_tool([@tools.fetch(:ranlib), final_archive], 'index original libc_static.a')

      expected_members = alias_objects.map { |path| File.basename(path) } + order
      actual_members = archive_members(final_archive)
      fail 'combined archive does not preserve alias-first and lorder member order' unless
        actual_members == expected_members
      verify_alias_objects(aliases, alias_objects)
      alias_probe = verify_indirection_link(aliases, symbols, final_archive, temporary)

      output = {
        'format' => 'NeXT Mach-O static libc archive receipt v1',
        'historical_group_order' => HISTORICAL_GROUP_ORDER,
        'source_root' => @source_root,
        'libc_root' => @libc_root,
        'archived_recipe_sources' => @manifest.fetch('tool_sources'),
        'root_makefile_sha256' => @manifest.fetch('root_sha256'),
        'group_makefiles' => @manifest.fetch('groups').to_h do |group, record|
          [group, { 'sha256' => record.fetch(:sha256),
                    'cfiles' => record.fetch(:cfiles),
                    'sfiles' => record.fetch(:sfiles) }]
        end,
        'group_archives' => provenance.fetch(:archives),
        'generated_objects' => provenance.fetch(:generated_objects),
        'version_source' => @version_receipt,
        'extraction_collisions' => provenance.fetch(:collisions),
        'optional_libcsave' => provenance.fetch(:libcsave),
        'gen_archive_rules' => @manifest.fetch('archive_rules'),
        'std_archive_exclusions' => provenance.fetch(:archive_exclusions),
        'object_count' => order.length,
        'tsort_cycle_breaks' => @tsort_cycle_breaks,
        'lorder_input_sha256' => Digest::SHA256.file(edges_path).hexdigest,
        'lorder_input_path' => File.join(@output_dir, 'lorder-input.txt'),
        'lorder_order_sha256' => Digest::SHA256.file(order_path).hexdigest,
        'lorder_order_path' => File.join(@output_dir, 'lorder-order.txt'),
        'base_archive_sha256' => Digest::SHA256.file(base_archive).hexdigest,
        'ansi_test_object_sha256' => Digest::SHA256.file(@ansi_object).hexdigest,
        'ansi_test_reference_validation' => @ansi_reference_validation,
        'crt0_object_sha256' => Digest::SHA256.file(@crt0_object).hexdigest,
        'ind_list' => aliases,
        'ind_list_sha256' => Digest::SHA256.hexdigest(aliases.join("\n") +
                                                       (aliases.empty? ? '' : "\n")),
        'checked_in_ind_list_diagnostic' => checked_in_ind_list,
        'indr_semantics' => 'rename only matching N_EXT names _name to __name; preserve local and STAB names and nlist indices; prepend N_INDR _name -> __name members in sorted IND_LIST order',
        'indr_symbol_less_members' => symbol_less_members,
        'indr_translated_archive_sha256' => Digest::SHA256.file(translated_archive).hexdigest,
        'indr_symbol_less_member_policy' =>
          'modern LLVM compatibility: valid MH_OBJECT members without LC_SYMTAB are copied byte-for-byte; archived cc-31.1 indr.c rejects them',
        'alias_objects' => alias_objects.map do |path|
          { 'member' => File.basename(path),
            'sha256' => Digest::SHA256.file(path).hexdigest }
        end,
        'tools' => @tools.to_h do |name, path|
          [name.to_s, tool_record(path)]
        end,
        'archive' => File.realpath(final_archive),
        'archive_sha256' => Digest::SHA256.file(final_archive).hexdigest,
        'archive_members' => actual_members,
        'linker_command' => @partial_link_command,
        'linker_output_sha256' => @partial_link_sha256,
        'archive_link_probe' => alias_probe,
        'compile_configuration' => {
          'target' => 'm68k-next-nextstep', 'cpu' => 'M68040',
          'optimization_level' => @optimization_level,
          'float_abi' => 'soft-float',
          'ansi_test_optimization_level' => '0',
          'ansi_test_emit_all_decls' => true,
          'source_scoped_fpu_flags' => {
            'gnu/fixdfsi.c' => '-m68881',
            'gnu/fixunsdfsi.c' => '-m68881'
          },
          'version_object_flags' => ['-fkeep-static-consts']
        },
        'archive_manifest_sha256' => Digest::SHA256.file(@manifest_path).hexdigest,
        'build_helper_sha256' => Digest::SHA256.file(__FILE__).hexdigest,
        'tool_locale' => 'C'
      }
      receipt_path = File.join(@output_dir, 'receipt.json')
      File.write(receipt_path, JSON.pretty_generate(output) + "\n")
      FileUtils.cp(edges_path, File.join(@output_dir, 'lorder-input.txt'))
      FileUtils.cp(order_path, File.join(@output_dir, 'lorder-order.txt'))
      puts "Built original libc_static.a: objects=#{order.length} aliases=#{aliases.length} sha256=#{output.fetch('archive_sha256')}"
      puts "Receipt: #{receipt_path}"
    end
  end

  private

  def parse_group_archives(values)
    entries = {}
    values.each do |value|
      group, kind, path = value.split('|', 3)
      fail "invalid --group-archive value: #{value.inspect}" unless
        group && kind && path && %w[c s mixed].include?(kind)
      fail "unexpected libc group in archive map: #{group}" unless
        HISTORICAL_GROUP_ORDER.include?(group)
      fail "duplicate #{kind} archive for #{group}" if
        (entries[group] ||= {}).key?(kind)
      archive = File.realpath(path)
      fail "missing group archive: #{archive}" unless File.file?(archive)
      entries.fetch(group)[kind] = archive
    end
    entries
  end

  def load_manifest
    lines = File.readlines(@manifest_path, chomp: true)
    root_line = lines.find { |line| line.start_with?('root|') }
    fail 'archive manifest has no pinned libc root Makefile' unless root_line
    _root, root_sha, groups, empty = root_line.split('|', -1)
    fail 'invalid archive manifest root record' unless
      root_sha&.match?(/\A[0-9a-f]{64}\z/) && empty == ''
    order = groups.split
    fail 'archive manifest group order differs from original SUBDIR order' unless
      order == HISTORICAL_GROUP_ORDER

    records = {}
    tool_sources = {}
    archive_rules = []
    lines.each do |line|
      next if line.empty? || line.start_with?('#', 'root|')
      if line.start_with?('tool|')
        _tool, relative, sha, extra = line.split('|', -1)
        fail "invalid static libc tool-source manifest entry: #{line.inspect}" unless
          SOURCE_TOOL_PATHS.include?(relative) && sha&.match?(/\A[0-9a-f]{64}\z/) && extra.nil?
        fail "duplicate static libc tool-source record: #{relative}" if tool_sources.key?(relative)
        tool_sources[relative] = sha
        next
      end
      if line.start_with?('archive-rule|')
        _rule, group, profile, target, source_member, archive_member, sha, extra =
          line.split('|', -1)
        fail "invalid static libc archive-rule manifest entry: #{line.inspect}" unless
          group && profile && target && source_member && archive_member &&
          sha&.match?(/\A[0-9a-f]{64}\z/) && extra.nil?
        fail "duplicate static libc archive-rule profile: #{profile}" if
          archive_rules.any? { |rule| rule.fetch('profile') == profile }
        archive_rules << {
          'group' => group, 'profile' => profile, 'target' => target,
          'source_member' => source_member, 'archive_member' => archive_member,
          'recipe_sha256' => sha
        }
        next
      end
      group, sha, cfiles, sfiles, extra = line.split('|', -1)
      fail "invalid static libc group manifest entry: #{line.inspect}" unless
        group && sha&.match?(/\A[0-9a-f]{64}\z/) && cfiles && sfiles && extra.nil?
      fail "duplicate static libc group record: #{group}" if records.key?(group)
      c = cfiles.split
      s = sfiles.split
      fail "invalid CFILES in archive manifest for #{group}" unless
        c.all? { |name| name.match?(/\A[A-Za-z0-9_]+\.c\z/) }
      fail "invalid SFILES in archive manifest for #{group}" unless
        s.all? { |name| name.match?(/\A[A-Za-z0-9_]+\.s\z/) }
      records[group] = { sha256: sha, cfiles: c, sfiles: s }
    end
    fail 'archive manifest group set differs from original SUBDIR' unless
      records.keys == HISTORICAL_GROUP_ORDER
    fail 'archive manifest tool-source set differs from original recipe inputs' unless
      tool_sources.keys.sort == SOURCE_TOOL_PATHS.sort
    expected_archive_rules = [
      %w[gen STD genlib debug_malloc.o debug_malloc.c.obj],
      %w[gen PROF genlib_p debug_malloc.o debug_malloc.c.obj],
      %w[gen SHLIB genlib_s - -]
    ]
    actual_archive_rules = archive_rules.map do |rule|
      %w[group profile target source_member archive_member].map do |key|
        rule.fetch(key)
      end
    end
    fail 'gen archive-rule manifest differs from original STD/PROF/SHLIB recipes' unless
      actual_archive_rules == expected_archive_rules
    { 'root_sha256' => root_sha, 'groups' => records,
      'tool_sources' => tool_sources, 'archive_rules' => archive_rules }
  end

  def validate_inputs
    validate_makefile_manifest(@manifest)

    fail 'archive map must describe every original libc group' unless
      @group_archives.keys.sort == HISTORICAL_GROUP_ORDER.sort
    @manifest.fetch('groups').each do |group, record|
      expected_kinds = if group == 'threads'
                         %w[mixed]
                       else
                         kinds = []
                         kinds << 'c' unless record.fetch(:cfiles).empty?
                         kinds << 's' unless record.fetch(:sfiles).empty?
                         kinds
                       end
      actual_kinds = @group_archives.fetch(group).keys.sort
      fail "libc/#{group} archive kinds differ (expected #{expected_kinds.sort}, got #{actual_kinds})" unless
        actual_kinds == expected_kinds.sort
    end
    [@version_object, @version_receipt_path, @ansi_object, @crt0_object].each do |path|
      fail "missing static libc link input: #{path}" unless File.file?(path)
    end
    version_source = File.realpath(@version_receipt.fetch('source_path'))
    fail 'libc version source receipt does not match the generated source' unless
      Digest::SHA256.file(version_source).hexdigest == @version_receipt.fetch('source_sha256')
    expected_version_script_sha = manifest_tool_source_sha(
      'sgcmds-18/usr.bin/vers_string/vers_string.csh')
    fail 'libc version source receipt does not match the pinned vers_string script' unless
      @version_receipt.fetch('script_sha256') == expected_version_script_sha
  end

  def manifest_tool_source_sha(relative)
    @manifest.fetch('tool_sources').fetch(relative)
  end

  def validate_makefile_manifest(manifest)
    fail "missing original source root: #{@source_root}" unless File.directory?(@source_root)
    manifest.fetch('tool_sources').each do |relative, expected_sha|
      path = File.join(@source_root, relative)
      fail "missing archived libc recipe source: #{path}" unless File.file?(path)
      actual_sha = Digest::SHA256.file(path).hexdigest
      fail "archived recipe source SHA-256 differs from pinned manifest: #{relative}" unless
        actual_sha == expected_sha
    end

    root_makefile = File.join(@libc_root, 'Makefile')
    fail "missing original root Makefile: #{root_makefile}" unless File.file?(root_makefile)
    actual_root_sha = Digest::SHA256.file(root_makefile).hexdigest
    fail "libc root Makefile SHA-256 differs from pinned recipe: #{actual_root_sha}" unless
      actual_root_sha == manifest.fetch('root_sha256')

    manifest.fetch('groups').each do |group, record|
      makefile = File.join(@libc_root, group, 'Makefile')
      fail "missing original libc/#{group} Makefile" unless File.file?(makefile)
      actual_sha = Digest::SHA256.file(makefile).hexdigest
      fail "libc/#{group} Makefile SHA-256 differs from pinned recipe: #{actual_sha}" unless
        actual_sha == record.fetch(:sha256)
      assignments = make_assignments(makefile)
      %w[CFILES SFILES].each do |name|
        fail "#{makefile} must have exactly one #{name} assignment" unless
          File.binread(makefile).scan(/^\s*#{name}\s*=/).length == 1
      end
      actual_cfiles = expand_make_variables(assignments.fetch('CFILES'), assignments).split
      actual_sfiles = expand_make_variables(assignments.fetch('SFILES'), assignments).split
      fail "libc/#{group} expanded CFILES differ from pinned recipe" unless
        actual_cfiles == record.fetch(:cfiles)
      fail "libc/#{group} expanded SFILES differ from pinned recipe" unless
        actual_sfiles == record.fetch(:sfiles)
    end
    validate_archive_rules(manifest.fetch('archive_rules'))
  end

  def validate_archive_rules(rules)
    makefile = File.join(@libc_root, 'gen', 'Makefile')
    rules.each do |rule|
      recipe = self.class.archive_recipe(makefile, rule.fetch('target'))
      actual_sha = Digest::SHA256.hexdigest(recipe)
      fail "libc/gen #{rule.fetch('profile')} archive recipe SHA-256 differs from pinned manifest" unless
        actual_sha == rule.fetch('recipe_sha256')

      commands = recipe.lines.drop(1).map(&:chomp)
      actual_removals = commands.select { |command| command.start_with?("\t-rm -f ") }
      expected_removals = if rule.fetch('source_member') == '-'
                            []
                          else
                            ["\t-rm -f #{rule.fetch('source_member')}"]
                          end
      fail "libc/gen #{rule.fetch('profile')} removal recipe differs" unless
        actual_removals == expected_removals
      archive_commands = commands.select do |command|
        command.match?(/\A\t\$\(AR\) cr \$@ `lorder \$\(OBJS\) \| tsort`\z/)
      end
      fail "libc/gen #{rule.fetch('profile')} archive ordering recipe differs" unless
        archive_commands.length == 1
    end
  end

  def make_assignments(path)
    lines = File.binread(path).lines
    values = {}
    index = 0
    while index < lines.length
      match = lines[index].chomp.match(/\A\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)\z/)
      unless match
        index += 1
        next
      end
      name, value = match.captures
      chunks = [value.sub(/\\\s*\z/, ' ')]
      while value.match?(/\\\s*\z/)
        index += 1
        fail "unterminated #{name} assignment in #{path}" if index >= lines.length
        value = lines[index].chomp
        chunks << value.sub(/\\\s*\z/, ' ')
      end
      values[name] = chunks.join
      index += 1
    end
    values
  end

  def expand_make_variables(value, assignments, stack = [])
    value.gsub(/\$\(([A-Za-z_][A-Za-z0-9_]*)\)/) do
      name = Regexp.last_match(1)
      fail "unresolved make variable #{name}" unless assignments.key?(name)
      fail "recursive make variable #{name}" if stack.include?(name)
      expand_make_variables(assignments.fetch(name), assignments, stack + [name])
    end
  end

  def expected_members(group, kind)
    record = @manifest.fetch('groups').fetch(group)
    sources = case kind
              when 'c' then record.fetch(:cfiles).uniq
              when 's' then record.fetch(:sfiles)
              when 'mixed' then record.fetch(:cfiles) + record.fetch(:sfiles)
              else fail "invalid archive kind #{kind}"
              end
    sources.map do |source|
      if kind == 'c'
        "#{source}.obj"
      else
        "#{File.basename(source, File.extname(source))}.o"
      end
    end
  end

  def archive_members(archive)
    stdout, stderr, status = capture_tool(@tools.fetch(:ar), 't', archive)
    fail "could not list archive #{archive}: #{stderr}#{stdout}" unless status.success?
    members = stdout.lines.map(&:strip).reject(&:empty?)
    fail "archive has duplicate member names: #{archive}" unless members.uniq == members
    members
  end

  def run_tool(command, purpose, chdir: nil)
    process_options = chdir ? { chdir: chdir } : {}
    stdout, stderr, status = capture_tool(*command, **process_options)
    return [stdout, stderr] if status.success?
    fail "#{purpose} failed (#{command.join(' ')}): #{stderr}#{stdout}"
  end

  def tool_record(path)
    version, = capture_tool(path, '--version')
    { 'path' => path, 'resolved_path' => File.realpath(path),
      'sha256' => Digest::SHA256.file(path).hexdigest,
      'version' => version.lines.first.to_s.strip }
  end

  def capture_tool(*command, **options)
    Open3.capture3({ 'LC_ALL' => 'C' }, *command, **options)
  end

  def stage_objects(objects_dir)
    archive_records = []
    archive_exclusions = []
    collisions = []
    owners = {}
    HISTORICAL_GROUP_ORDER.each do |group|
      @group_archives.fetch(group).each do |kind, archive|
        members = archive_members(archive)
        expected = expected_members(group, kind)
        fail "libc/#{group} #{kind} archive members differ from its Makefile recipe" unless
          members == expected
        retained_members, excluded_members = self.class.apply_std_archive_exclusions(
          group, kind, members, @manifest.fetch('archive_rules'))
        excluded_records = excluded_members.map do |member|
          rule = @manifest.fetch('archive_rules').find do |candidate|
            candidate.fetch('profile') == 'STD' && candidate.fetch('group') == group &&
              candidate.fetch('archive_member') == member
          end
          fail "missing fingerprinted STD exclusion rule for libc/#{group}(#{member})" unless rule
          data, stderr, status = capture_tool(@tools.fetch(:ar), 'p', archive, member)
          fail "could not inspect excluded #{archive}(#{member}): #{stderr}" unless status.success?
          record = {
            'profile' => 'STD', 'group' => group,
            'recipe_target' => rule.fetch('target'),
            'recipe_sha256' => rule.fetch('recipe_sha256'),
            'source_member' => rule.fetch('source_member'),
            'archive_member' => member, 'archive' => archive,
            'sha256' => Digest::SHA256.hexdigest(data)
          }
          archive_exclusions << record
          record
        end
        retained_members.each do |member|
          fail "unsafe archive member name #{member.inspect}" unless
            member.match?(/\A[A-Za-z0-9_.+-]+\z/)
          if kind == 'c'
            object_name = member.sub(/\.c\.obj\z/, '.o')
            fail "unexpected C archive member suffix #{member}" if object_name == member
          else
            object_name = member
          end
          data, stderr, status = capture_tool(@tools.fetch(:ar), 'p', archive, member)
          fail "could not extract #{archive}(#{member}): #{stderr}" unless status.success?
          path = File.join(objects_dir, object_name)
          if owners.key?(object_name)
            collisions << { 'member' => object_name, 'overwritten' => owners.fetch(object_name),
                            'replacement' => { 'group' => group, 'kind' => kind,
                                               'archive' => archive, 'member' => member } }
          end
          File.binwrite(path, data)
          owners[object_name] = { 'group' => group, 'kind' => kind,
                                 'archive' => archive, 'member' => member,
                                 'sha256' => Digest::SHA256.hexdigest(data) }
        end
        archive_records << {
          'group' => group, 'kind' => kind, 'path' => archive,
          'sha256' => Digest::SHA256.file(archive).hexdigest,
          'members' => members, 'retained_members' => retained_members,
          'excluded_members' => excluded_records
        }
      end
    end

    version_member = 'libc_vers.o'
    version_data = File.binread(@version_object)
    if owners.key?(version_member)
      collisions << { 'member' => version_member, 'overwritten' => owners.fetch(version_member),
                      'replacement' => { 'group' => 'generated-version',
                                         'path' => @version_object,
                                         'sha256' => Digest::SHA256.hexdigest(version_data) } }
    end
    File.binwrite(File.join(objects_dir, version_member), version_data)
    owners[version_member] = { 'group' => 'generated-version',
                               'path' => @version_object,
                               'sha256' => Digest::SHA256.hexdigest(version_data) }
    generated_objects = [{ 'member' => version_member,
                           'path' => @version_object,
                           'sha256' => Digest::SHA256.hexdigest(version_data) }]

    optional = File.expand_path('../save/gnusoftfloat.o', @libc_root)
    if File.file?(optional)
      data = File.binread(optional)
      if owners.key?('gnusoftfloat.o')
        collisions << { 'member' => 'gnusoftfloat.o',
                        'overwritten' => owners.fetch('gnusoftfloat.o'),
                        'replacement' => { 'group' => 'optional-libcsave',
                                           'path' => optional,
                                           'sha256' => Digest::SHA256.hexdigest(data) } }
      end
      File.binwrite(File.join(objects_dir, 'gnusoftfloat.o'), data)
      owners['gnusoftfloat.o'] = { 'group' => 'optional-libcsave',
                                   'path' => optional,
                                   'sha256' => Digest::SHA256.hexdigest(data) }
      libcsave = { 'path' => optional, 'present' => true,
                   'sha256' => Digest::SHA256.file(optional).hexdigest,
                   'historical_recipe' => 'copied before lorder archive creation' }
    else
      libcsave = { 'path' => optional, 'present' => false,
                   'historical_recipe' => 'optional cp failure ignored; no member copied' }
    end
    { archives: archive_records, generated_objects: generated_objects,
      collisions: collisions, owners: owners,
      libcsave: libcsave, archive_exclusions: archive_exclusions }
  end

  def read_nm(paths)
    stdout, stderr, status = capture_tool(@tools.fetch(:nm), '-g', *paths)
    fail "llvm-nm could not inspect extracted libc objects: #{stderr}#{stdout}" unless
      status.success?
    names = paths.to_h { |path| [File.basename(path), path] }
    current = names.keys.first if names.length == 1
    seen = current ? [current] : []
    records = []
    stdout.each_line do |line|
      stripped = line.strip
      next if stripped.empty? || stripped == 'no symbols'
      heading = if stripped.end_with?(':')
                  stripped.delete_suffix(':')
                elsif stripped.end_with?(': no symbols')
                  stripped.delete_suffix(': no symbols')
                end
      if heading
        member = File.basename(heading)
        fail "llvm-nm reported an unknown object heading: #{stripped}" unless names.key?(member)
        current = member
        seen << current
        next
      end
      fail "llvm-nm symbol line has no member header: #{line.inspect}" unless current
      fields = stripped.split
      next if fields.length < 2
      type = fields[-2]
      symbol = fields[-1]
      next unless type.match?(/\A[A-Za-z?]\z/)
      records << { member: current, type: type, symbol: symbol }
    end
    fail 'llvm-nm did not report every extracted object' unless seen.uniq.sort == names.keys.sort
    records
  end

  def lorder_pairs(object_names, symbols)
    definitions = []
    references = []
    object_names.each do |member|
      symbols.select { |entry| entry.fetch(:member) == member }.each do |entry|
        pair = [entry.fetch(:symbol), member]
        if %w[T D].include?(entry.fetch(:type))
          definitions << pair
        else
          references << pair
        end
      end
    end
    definitions.sort!
    references.sort!
    pairs = object_names.map { |member| [member, member] }
    defs_by_symbol = definitions.group_by(&:first)
    refs_by_symbol = references.group_by(&:first)
    (defs_by_symbol.keys & refs_by_symbol.keys).sort.each do |symbol|
      refs_by_symbol.fetch(symbol).each do |_name, reference_member|
        defs_by_symbol.fetch(symbol).each do |_name, definition_member|
          pairs << [reference_member, definition_member]
        end
      end
    end
    pairs
  end

  def bsd_tsort(pairs)
    @tsort_cycle_breaks = []
    nodes = []
    incoming = {}
    pairs.each do |before, after|
      nodes << before unless incoming.key?(before)
      incoming[before] ||= []
      nodes << after unless incoming.key?(after)
      incoming[after] ||= []
      next if before == after || incoming.fetch(after).include?(before)
      incoming.fetch(after).unshift(before)
    end
    live = nodes.to_h { |name| [name, true] }
    output = []
    until live.empty?
      available = nodes.find do |name|
        live[name] && incoming.fetch(name).none? { |predecessor| live[predecessor] }
      end
      unless available
        available = bsd_find_cycle(nodes, incoming, live)
        @tsort_cycle_breaks << available
      end
      fail 'historical tsort could not break a dependency cycle' unless available
      output << available
      live.delete(available)
    end
    output
  end

  def bsd_find_cycle(nodes, incoming, live)
    first = nodes.find { |name| live[name] }
    visited = {}
    visit = lambda do |name|
      return nil unless live[name]
      return name if visited[name]
      visited[name] = true
      incoming.fetch(name).each do |predecessor|
        found = visit.call(predecessor)
        return found if found
      end
      nil
    end
    cycle_node = visit.call(first)
    fail 'historical tsort cycle walk found no cycle' unless cycle_node
    cycle_node
  end

  def calculate_indirections(base_archive, temporary)
    ansi_source_path = File.join(@libc_root, 'ANSI_TEST.c')
    fail "missing original ANSI_TEST source: #{ansi_source_path}" unless
      File.file?(ansi_source_path)
    ansi_source = File.binread(ansi_source_path)
    expected_references = self.class.ansi_test_references(ansi_source)
    fail 'original ANSI_TEST source has no parenthesized function references' if
      expected_references.empty?
    ansi_records = read_nm([@ansi_object])
    observed_references = ansi_records.select { |entry| entry.fetch(:type) == 'U' }
                                      .map { |entry| entry.fetch(:symbol) }.uniq
    missing_references = self.class.missing_ansi_test_references(
      expected_references, observed_references)
    fail "ANSI_TEST.o is missing declaration-check references: #{missing_references.join(' ')}; " \
         'compile the archived ANSI_TEST with -femit-all-decls' unless
      missing_references.empty?
    @ansi_reference_validation = {
      'source_path' => ansi_source_path,
      'source_sha256' => Digest::SHA256.hexdigest(ansi_source),
      'designator_count' => expected_references.length,
      'undefined_symbols' => expected_references
    }
    ansi_symbols = filter_ansi_symbols(ansi_records)
    partial = File.join(temporary, 'tmp-ansi2')
    command = [@tools.fetch(:linker), '-arch', 'm68k', '-r', '-o', partial,
               @crt0_object, @ansi_object, base_archive]
    run_tool(command, 'derive original libc IND_LIST with relocatable link')
    linked_symbols = filter_ansi_symbols(read_nm([partial]))
    aliases = self.class.symmetric_difference(ansi_symbols, linked_symbols)
    invalid = aliases.reject { |name| name.match?(/\A_[A-Za-z0-9_]+\z/) }
    fail "IND_LIST contains unsupported historical symbol names: #{invalid.inspect}" unless
      invalid.empty?
    @partial_link_command = command
    @partial_link_sha256 = Digest::SHA256.file(partial).hexdigest
    aliases
  end

  def checked_in_ind_list_diagnostic(derived_names)
    path = File.join(@libc_root, 'IND_LIST')
    fail "missing checked-in original IND_LIST: #{path}" unless File.file?(path)
    bytes = File.binread(path)
    names = bytes.lines(chomp: true)
    fail 'checked-in original IND_LIST contains an invalid symbol name' unless
      names.all? { |name| name.match?(/\A_[A-Za-z0-9_]+\z/) }
    fail 'checked-in original IND_LIST is not unique and sorted' unless
      names == names.uniq.sort
    comparison = self.class.compare_ind_lists(derived_names, names)
    {
      'path' => path,
      'sha256' => Digest::SHA256.hexdigest(bytes),
      'checked_in_count' => names.length,
      'derived_count' => derived_names.length,
      'checked_in_only' => comparison.fetch('checked_in_only'),
      'derived_only' => comparison.fetch('derived_only'),
      'policy' => 'diagnostic only; archive aliases remain derived from the original partial link'
    }
  end

  def filter_ansi_symbols(records)
    records.filter_map do |entry|
      next unless %w[T U D C B].include?(entry.fetch(:type))
      symbol = entry.fetch(:symbol)
      symbol if symbol.match?(/\A_[^_][^ ]*\z/)
    end.uniq.sort
  end

  def archive_objects(archive, objects_dir, order)
    paths = order.map { |member| File.join(objects_dir, member) }
    run_tool([@tools.fetch(:ar), 'cr', archive, *paths],
             'create lorder-sorted libc.a.tmp', chdir: objects_dir)
    fail 'lorder archive member list differs from computed tsort order' unless
      archive_members(archive) == order
  end

  def build_alias_objects(aliases, temporary)
    alias_dir = File.join(temporary, 'indirect')
    FileUtils.mkdir_p(alias_dir)
    aliases.each_with_index.map do |name, index|
      member = format('INDR%05d.o', index)
      object = File.join(alias_dir, member)
      File.binwrite(object, MachOIndr.alias_object(name, "_#{name}"))
      object
    end
  end

  def verify_alias_objects(aliases, paths)
    fail 'generated indirect-object count differs from IND_LIST' unless paths.length == aliases.length
    return if aliases.empty?
    stdout, stderr, status = capture_tool(@tools.fetch(:nm), '-g', *paths)
    fail "could not verify historical indirect objects: #{stderr}#{stdout}" unless status.success?
    alias_names = stdout.lines.filter_map do |line|
      match = line.strip.match(/\AI\s+(\S+)\s+\(indirect for (\S+)\)\z/)
      match && [match[1], match[2]]
    end
    expected = aliases.map { |name| [name, "_#{name}"] }
    fail 'generated archive aliases differ from sorted IND_LIST' unless alias_names == expected
    aliases.zip(paths).each do |name, path|
      bytes = File.binread(path)
      parsed = MachOIndr.parse(bytes)
      symbols = parsed.symbols
      target = "_#{name}"
      expected_target_strx = 4
      expected_alias_strx = expected_target_strx + target.bytesize + 1
      expected_strings = [0].pack('N') + target.b + "\0" + name.b + "\0"
      expected_strings << "\0" * ((4 - (expected_strings.bytesize % 4)) % 4)
      expected_strings[0, 4] = [expected_strings.bytesize].pack('N')
      fail "generated historical indr object layout differs for #{name}" unless
        parsed.cpu_subtype == MachOIndr::CPU_SUBTYPE_MC68030 &&
        parsed.ncmds == 1 && parsed.sizeofcmds == 24 && parsed.flags.zero? &&
        parsed.symtab_offset == 28 && parsed.symoff == 52 && parsed.nsyms == 2 &&
        parsed.stroff == 76 && symbols.map(&:name) == [name.b, target.b] &&
        symbols.map(&:strx) == [expected_alias_strx, expected_target_strx] &&
        symbols.map { |symbol| [symbol.type, symbol.section,
                                symbol.description, symbol.value] } ==
          [[MachOIndr::N_INDR | MachOIndr::N_EXT, 0, 0,
            expected_target_strx],
           [MachOIndr::N_UNDF | MachOIndr::N_EXT, 0, 0, 0]] &&
        bytes.byteslice(parsed.stroff, parsed.strsize) == expected_strings &&
        bytes.bytesize == parsed.stroff + parsed.strsize
    end
  end

  def verify_indirection_link(aliases, symbols, archive, temporary)
    return { 'status' => 'no IND_LIST aliases' } if aliases.empty?
    defined_symbols = symbols.select { |entry| %w[T D].include?(entry.fetch(:type)) }
                             .map { |entry| entry.fetch(:symbol) }.uniq
    candidate = aliases.find { |name| defined_symbols.include?(name) }
    fail 'IND_LIST has no alias whose internal target is defined in the libc objects' unless candidate

    source = File.join(temporary, 'alias-link-probe.s')
    object = File.join(temporary, 'alias-link-probe.o')
    linked = File.join(temporary, 'alias-link-probe-linked.o')
    File.write(source, ".globl _libc_indr_probe\n_libc_indr_probe:\n  jsr #{candidate}\n  rts\n")
    run_tool([@tools.fetch(:mc), '--triple=m68k-next-nextstep',
              '-mcpu=M68040', '-filetype=obj', source, '-o', object],
             'assemble static libc alias link probe')
    command = [@tools.fetch(:linker), '-arch', 'm68k', '-r', '-o', linked,
               object, archive]
    run_tool(command, 'link a consumer through an original libc N_INDR alias')
    records = read_nm([linked])
    fail "libc N_INDR alias #{candidate} did not resolve through the archive" if
      records.any? { |entry| entry.fetch(:symbol) == candidate && entry.fetch(:type) == 'U' }
    { 'status' => 'passed', 'alias' => candidate,
      'target' => "_#{candidate}", 'command' => command,
      'output_sha256' => Digest::SHA256.file(linked).hexdigest }
  end
end

def self_test!(readobj_path = nil)
  MachOIndr.self_test!(readobj_path)
  builder = StaticLibcBuild.allocate
  graph = [['a.o', 'a.o'], ['b.o', 'b.o'], ['c.o', 'c.o'],
           ['a.o', 'b.o'], ['b.o', 'c.o']]
  actual = builder.send(:bsd_tsort, graph)
  raise "BSD tsort self-test mismatch: #{actual.inspect}" unless actual == %w[a.o b.o c.o]

  cycle = [['a.o', 'a.o'], ['b.o', 'b.o'], ['a.o', 'b.o'], ['b.o', 'a.o']]
  actual_cycle = builder.send(:bsd_tsort, cycle)
  raise "BSD tsort cycle self-test mismatch: #{actual_cycle.inspect}" unless
    actual_cycle == %w[a.o b.o]
  raise 'BSD tsort cycle-break node mismatch' unless
    builder.instance_variable_get(:@tsort_cycle_breaks) == ['a.o']
  raise 'historical group order self-test mismatch' unless HISTORICAL_GROUP_ORDER.length == 22

  exclusion = {
    'group' => 'gen', 'profile' => 'STD', 'target' => 'genlib',
    'source_member' => 'debug_malloc.o',
    'archive_member' => 'debug_malloc.c.obj'
  }
  exclusion_rules = [exclusion,
                     exclusion.merge('profile' => 'PROF', 'target' => 'genlib_p'),
                     exclusion.merge('profile' => 'SHLIB', 'target' => 'genlib_s',
                                     'source_member' => '-', 'archive_member' => '-')]
  retained, excluded = StaticLibcBuild.apply_std_archive_exclusions(
    'gen', 'c', %w[abort.c.obj debug_malloc.c.obj malloc.c.obj], exclusion_rules)
  raise 'STD gen archive exclusion did not omit only debug_malloc' unless
    retained == %w[abort.c.obj malloc.c.obj] &&
    excluded == ['debug_malloc.c.obj']
  retained, excluded = StaticLibcBuild.apply_std_archive_exclusions(
    'net', 'c', %w[debug_malloc.c.obj], exclusion_rules)
  raise 'STD gen exclusion was applied to an unrelated group' unless
    retained == ['debug_malloc.c.obj'] && excluded.empty?
  begin
    StaticLibcBuild.apply_std_archive_exclusions('gen', 'c', ['abort.c.obj'],
                                                exclusion_rules)
    raise 'STD gen exclusion accepted a missing Makefile member'
  rescue StaticLibcBuild::Failure => error
    raise unless error.message.include?('missing from libc/gen')
  end
  begin
    StaticLibcBuild.apply_std_archive_exclusions('gen', 's',
                                                ['debug_malloc.c.obj'], exclusion_rules)
    raise 'STD gen exclusion accepted a non-C archive'
  rescue StaticLibcBuild::Failure => error
    raise unless error.message.include?('require a C archive')
  end
  aliases = StaticLibcBuild.symmetric_difference(
    %w[_left _shared _left], %w[_shared _right _right])
  raise "IND_LIST symmetric-difference self-test mismatch: #{aliases.inspect}" unless
    aliases == %w[_left _right]

  ansi_source = <<~'C'
    static void declarations(void) {
      (atexit)(callback);
      (memcpy)(destination, source, count);
    }
    int main(void) { exit(0); }
  C
  ansi_references = StaticLibcBuild.ansi_test_references(ansi_source)
  raise "ANSI_TEST source-reference self-test mismatch: #{ansi_references.inspect}" unless
    ansi_references == %w[_atexit _memcpy]
  missing_ansi_references = StaticLibcBuild.missing_ansi_test_references(
    ansi_references, ['_atexit'])
  raise "ANSI_TEST missing-reference self-test mismatch: #{missing_ansi_references.inspect}" unless
    missing_ansi_references == ['_memcpy']

  Dir.mktmpdir('next-libc-ranlib-alias-') do |dir|
    archive_driver = File.join(dir, 'llvm-ar')
    ranlib_alias = File.join(dir, 'llvm-ranlib')
    File.write(archive_driver, "#!/bin/sh\nexit 0\n")
    File.chmod(0o755, archive_driver)
    File.symlink(File.basename(archive_driver), ranlib_alias)
    resolved = StaticLibcBuild.tool_path(ranlib_alias)
    raise 'ranlib alias self-test lost the invoked program name' unless
      resolved == ranlib_alias && File.realpath(resolved) == archive_driver
  end
  puts 'original static libc lorder/tsort/tool-alias self-test passed'
end

if $PROGRAM_NAME == __FILE__
  begin
    options = { group_archives: [] }
    OptionParser.new do |parser|
      parser.banner = 'build-libc-static.rb --libc-root DIR --manifest FILE --output-dir DIR [options]'
      parser.on('--libc-root DIR') { |value| options[:libc_root] = value }
      parser.on('--source-root DIR') { |value| options[:source_root] = value }
      parser.on('--manifest FILE') { |value| options[:manifest] = value }
      parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
      parser.on('--archive-path FILE') { |value| options[:archive_path] = value }
      parser.on('--optimization-level LEVEL') { |value| options[:optimization_level] = value }
      parser.on('--version-object FILE') { |value| options[:version_object] = value }
      parser.on('--version-receipt FILE') { |value| options[:version_receipt] = value }
      parser.on('--group-archive GROUP|KIND|FILE') do |value|
        options[:group_archives] << value
      end
      parser.on('--ansi-object FILE') { |value| options[:ansi_object] = value }
      parser.on('--crt0-object FILE') { |value| options[:crt0_object] = value }
      parser.on('--ar FILE') { |value| options[:ar] = value }
      parser.on('--ranlib FILE') { |value| options[:ranlib] = value }
      parser.on('--nm FILE') { |value| options[:nm] = value }
      parser.on('--mc FILE') { |value| options[:mc] = value }
      parser.on('--linker FILE') { |value| options[:linker] = value }
      parser.on('--compiler FILE') { |value| options[:compiler] = value }
      parser.on('--readobj FILE') { |value| options[:readobj] = value }
      parser.on('--verify-manifest') { options[:verify_manifest] = true }
      parser.on('--self-test') { options[:self_test] = true }
    end.parse!
    abort 'unexpected arguments' unless ARGV.empty?
    if options[:self_test]
      self_test!(options[:readobj])
    elsif options[:verify_manifest]
      abort 'missing required options: source_root, libc_root, manifest' unless
        options[:source_root] && options[:libc_root] && options[:manifest]
      StaticLibcBuild.verify_manifest(options.fetch(:source_root), options.fetch(:libc_root),
                                      options.fetch(:manifest))
    else
      required = %i[source_root libc_root manifest output_dir optimization_level version_object
                    version_receipt ansi_object crt0_object ar ranlib
                    nm mc linker compiler]
      missing = required.reject { |key| options.key?(key) }
      abort "missing required options: #{missing.join(', ')}" unless missing.empty?
      StaticLibcBuild.new(options).run!
    end
  rescue StandardError => error
    warn "original static libc build failed: #{error.message}"
    exit 1
  end
end
