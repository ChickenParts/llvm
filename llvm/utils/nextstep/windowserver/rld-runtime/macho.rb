# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

module NextstepRldRuntime
  class MachOError < StandardError; end

  Section = Struct.new(:segment, :name, :address, :size, :file_offset,
                       :alignment_exponent, :flags, keyword_init: true)
  Fvmlib = Struct.new(:command, :name, :minor_version, :header_address,
                      :name_offset, :command_size, keyword_init: true)
  Image = Struct.new(:path, :cpu_type, :file_type, :sections, :has_symtab,
                     :has_fvmlib, :fvmlibs, :load_commands,
                     keyword_init: true)

  module_function

  MH_MAGIC = 0xfeedface
  CPU_TYPE_M68K = 6
  MH_OBJECT = 1
  MH_EXECUTE = 2
  LC_SEGMENT = 1
  LC_SYMTAB = 2
  LC_SYMSEG = 3
  LC_THREAD = 4
  LC_UNIXTHREAD = 5
  LC_LOADFVMLIB = 6
  LC_IDFVMLIB = 7
  LC_IDENT = 8
  LC_DYSYMTAB = 11
  FVMLIB_COMMAND_SIZE = 20
  RLD_FVMLIB_PATH = "/usr/shlib/libsys_s.B.shlib"
  RLD_FVMLIB_MINOR_VERSION = 55
  LEGACY_RLD_LOAD_COMMANDS = [LC_SEGMENT, LC_SYMTAB, LC_SYMSEG, LC_THREAD,
                              LC_UNIXTHREAD, LC_LOADFVMLIB, LC_IDFVMLIB,
                              LC_IDENT].freeze
  SECTION_TYPE_MASK = 0x000000ff
  S_REGULAR = 0
  S_ATTR_DEBUG = 0x02000000
  S_ATTR_PURE_INSTRUCTIONS = 0x80000000
  S_ATTR_SOME_INSTRUCTIONS = 0x00000400

  def read_u32(bytes, offset, description)
    value = bytes.byteslice(offset, 4)
    raise MachOError, "truncated #{description}" unless value && value.bytesize == 4

    value.unpack1("N")
  end

  def fixed_string(bytes)
    bytes.to_s.split("\0", 2).first.to_s
  end

  def parse(path)
    bytes = File.binread(path)
    raise MachOError, "#{path}: truncated Mach header" if bytes.bytesize < 28

    magic, cpu_type, _cpu_subtype, file_type, command_count, command_bytes, =
      bytes.byteslice(0, 28).unpack("N7")
    raise MachOError, "#{path}: expected big-endian 32-bit Mach-O magic" unless magic == MH_MAGIC
    raise MachOError, "#{path}: expected M68k CPU type, got #{cpu_type}" unless cpu_type == CPU_TYPE_M68K

    commands_end = 28 + command_bytes
    raise MachOError, "#{path}: load-command area exceeds file size" if commands_end > bytes.bytesize

    sections = []
    fvmlibs = []
    load_commands = []
    has_symtab = false
    has_fvmlib = false
    cursor = 28
    command_count.times do |index|
      raise MachOError, "#{path}: load command #{index} exceeds command area" if cursor + 8 > commands_end
      command = read_u32(bytes, cursor, "load command")
      size = read_u32(bytes, cursor + 4, "load command size")
      if size < 8 || cursor + size > commands_end
        raise MachOError, "#{path}: invalid load command #{index} size #{size}"
      end
      load_commands << command

      case command
      when LC_SEGMENT
        raise MachOError, "#{path}: truncated LC_SEGMENT" if size < 56
        segment_name = fixed_string(bytes.byteslice(cursor + 8, 16))
        section_count = read_u32(bytes, cursor + 48, "section count")
        required_size = 56 + section_count * 68
        raise MachOError, "#{path}: LC_SEGMENT section table is truncated" if required_size > size

        section_count.times do |section_index|
          section_offset = cursor + 56 + section_index * 68
          section_name = fixed_string(bytes.byteslice(section_offset, 16))
          section_segment = fixed_string(bytes.byteslice(section_offset + 16, 16))
          section_address = read_u32(bytes, section_offset + 32, "section address")
          section_size = read_u32(bytes, section_offset + 36, "section size")
          file_offset = read_u32(bytes, section_offset + 40, "section file offset")
          alignment = read_u32(bytes, section_offset + 44, "section alignment")
          flags = read_u32(bytes, section_offset + 56, "section flags")
          if alignment > 31
            raise MachOError, "#{path}: unreasonable section alignment exponent #{alignment}"
          end
          sections << Section.new(segment: section_segment.empty? ? segment_name : section_segment,
                                  name: section_name, address: section_address,
                                  size: section_size, file_offset: file_offset,
                                  alignment_exponent: alignment, flags: flags)
        end
      when LC_SYMTAB
        has_symtab = true
      when LC_LOADFVMLIB
        has_fvmlib = true
        fvmlibs << parse_fvmlib(bytes, cursor, size, command, path)
      when LC_IDFVMLIB
        fvmlibs << parse_fvmlib(bytes, cursor, size, command, path)
      end
      cursor += size
    end
    raise MachOError, "#{path}: load commands do not fill their declared area" unless cursor == commands_end

    Image.new(path: path, cpu_type: cpu_type, file_type: file_type,
              sections: sections, has_symtab: has_symtab,
              has_fvmlib: has_fvmlib, fvmlibs: fvmlibs,
              load_commands: load_commands)
  rescue Errno::ENOENT => error
    raise MachOError, error.message
  end

  def parse_fvmlib(bytes, cursor, command_size, command, path)
    if command_size < FVMLIB_COMMAND_SIZE
      raise MachOError, "#{path}: truncated #{load_command_name(command)}"
    end

    name_offset = read_u32(bytes, cursor + 8, "fixed-VM library name offset")
    minor_version = read_u32(bytes, cursor + 12, "fixed-VM library minor version")
    header_address = read_u32(bytes, cursor + 16, "fixed-VM library header address")
    if name_offset < FVMLIB_COMMAND_SIZE || name_offset >= command_size
      raise MachOError, "#{path}: invalid #{load_command_name(command)} name offset #{name_offset}"
    end

    name_start = cursor + name_offset
    command_end = cursor + command_size
    terminator = bytes.index("\0", name_start)
    if !terminator || terminator >= command_end
      raise MachOError, "#{path}: unterminated #{load_command_name(command)} name"
    end

    Fvmlib.new(command: command, name: bytes.byteslice(name_start, terminator - name_start),
               minor_version: minor_version, header_address: header_address,
               name_offset: name_offset, command_size: command_size)
  end

  def require_pinned_rld_fvmlib(image)
    loads = image.fvmlibs.select { |library| library.command == LC_LOADFVMLIB }
    unless loads.length == 1
      raise MachOError, "#{image.path}: expected exactly one LC_LOADFVMLIB, found #{loads.length}"
    end

    library = loads.first
    unless library.name == RLD_FVMLIB_PATH
      raise MachOError, "#{image.path}: expected LC_LOADFVMLIB #{RLD_FVMLIB_PATH}, got #{library.name}"
    end
    unless library.minor_version == RLD_FVMLIB_MINOR_VERSION
      raise MachOError, "#{image.path}: expected #{RLD_FVMLIB_PATH} minor version #{RLD_FVMLIB_MINOR_VERSION}, got #{library.minor_version}"
    end

    library
  end

  def text_section(image)
    matches = image.sections.select { |section| section.segment == "__TEXT" && section.name == "__text" }
    raise MachOError, "#{image.path}: expected exactly one __TEXT,__text section, found #{matches.length}" unless matches.length == 1

    matches.first
  end

  def decode_text_flags(flags)
    attributes = []
    attributes << "PURE_INSTRUCTIONS" unless (flags & S_ATTR_PURE_INSTRUCTIONS).zero?
    attributes << "SOME_INSTRUCTIONS" unless (flags & S_ATTR_SOME_INSTRUCTIONS).zero?
    attributes << format("UNKNOWN_0x%08x", flags & ~(SECTION_TYPE_MASK | S_ATTR_PURE_INSTRUCTIONS | S_ATTR_SOME_INSTRUCTIONS)) unless
      (flags & ~(SECTION_TYPE_MASK | S_ATTR_PURE_INSTRUCTIONS | S_ATTR_SOME_INSTRUCTIONS)).zero?
    type = flags & SECTION_TYPE_MASK
    type_name = type == S_REGULAR ? "S_REGULAR" : format("TYPE_0x%02x", type)
    { "raw" => format("0x%08x", flags), "type" => type_name, "attributes" => attributes }
  end

  def load_command_name(command)
    {
      LC_SEGMENT => "LC_SEGMENT",
      LC_SYMTAB => "LC_SYMTAB",
      LC_SYMSEG => "LC_SYMSEG",
      LC_THREAD => "LC_THREAD",
      LC_UNIXTHREAD => "LC_UNIXTHREAD",
      LC_LOADFVMLIB => "LC_LOADFVMLIB",
      LC_IDFVMLIB => "LC_IDFVMLIB",
      LC_IDENT => "LC_IDENT",
      LC_DYSYMTAB => "LC_DYSYMTAB"
    }.fetch(command) { format("UNKNOWN_0x%08x", command) }
  end
end
