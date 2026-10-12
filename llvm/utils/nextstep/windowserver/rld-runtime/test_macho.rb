#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "tmpdir"
require_relative "macho"

def fvmlib_command(name: NextstepRldRuntime::RLD_FVMLIB_PATH,
                   minor_version: NextstepRldRuntime::RLD_FVMLIB_MINOR_VERSION,
                   name_offset: NextstepRldRuntime::FVMLIB_COMMAND_SIZE,
                   terminated: true)
  name_bytes = name.b + (terminated ? "\0" : "")
  command_size = (name_offset + name_bytes.bytesize + 3) & ~3
  padding = "\0" * (command_size - name_offset - name_bytes.bytesize)
  [NextstepRldRuntime::LC_LOADFVMLIB, command_size, name_offset,
   minor_version, 0x05000000].pack("N5") + "\0" * (name_offset - 20) +
    name_bytes + padding
end

def macho_fixture(file_type:, section_flags:, fvmlib_commands: [])
  segment_name = "__TEXT\0".b.ljust(16, "\0")
  section_name = "__text\0".b.ljust(16, "\0")
  section = section_name + segment_name + [0x1000, 4, 84, 1, 0, 0,
                                            section_flags, 0, 0].pack("N9")
  segment = [NextstepRldRuntime::LC_SEGMENT, 56 + section.bytesize].pack("N2") +
            segment_name + [0x1000, 4, 84, 4, 7, 5, 1, 0].pack("N8") + section
  symtab = [NextstepRldRuntime::LC_SYMTAB, 24, 0, 0, 0, 0].pack("N6")
  dysymtab = [NextstepRldRuntime::LC_DYSYMTAB, 80].pack("N2") + "\0" * 72
  commands = segment + symtab + fvmlib_commands.join
  command_list = file_type == NextstepRldRuntime::MH_OBJECT ? commands + dysymtab : commands
  command_count = file_type == NextstepRldRuntime::MH_OBJECT ? 3 + fvmlib_commands.length : 2 + fvmlib_commands.length
  header = [NextstepRldRuntime::MH_MAGIC, NextstepRldRuntime::CPU_TYPE_M68K,
            1, file_type, command_count, command_list.bytesize, 0].pack("N7")
  header + command_list + "\0" * 4
end

Dir.mktmpdir("nextstep-rld-macho-test-") do |directory|
  path = File.join(directory, "fixture")
  File.binwrite(path, macho_fixture(file_type: NextstepRldRuntime::MH_OBJECT,
                                    section_flags: 0x80000400))
  image = NextstepRldRuntime.parse(path)
  raise "did not record object file type" unless image.file_type == NextstepRldRuntime::MH_OBJECT
  raise "did not record symbol-table presence" unless image.has_symtab
  raise "unexpected FVMLIB command in object fixture" if image.has_fvmlib
  raise "did not record the unsupported DYSYMTAB command" unless
    image.load_commands == [1, 2, 11]
  text = NextstepRldRuntime.text_section(image)
  raise "did not record section alignment" unless text.alignment_exponent == 1
  flags = NextstepRldRuntime.decode_text_flags(text.flags)
  raise "did not decode instruction attributes" unless
    flags["attributes"] == %w[PURE_INSTRUCTIONS SOME_INSTRUCTIONS]

  File.binwrite(path, macho_fixture(file_type: NextstepRldRuntime::MH_EXECUTE,
                                    section_flags: 0,
                                    fvmlib_commands: [fvmlib_command]))
  image = NextstepRldRuntime.parse(path)
  raise "did not record executable file type" unless image.file_type == NextstepRldRuntime::MH_EXECUTE
  raise "did not record executable FVMLIB command" unless image.has_fvmlib
  raise "did not record legacy executable commands" unless image.load_commands == [1, 2, 6]
  library = NextstepRldRuntime.require_pinned_rld_fvmlib(image)
  raise "did not decode the FVMLIB name" unless library.name == NextstepRldRuntime::RLD_FVMLIB_PATH
  raise "did not decode the FVMLIB minor version" unless library.minor_version == 55
  raise "did not decode the FVMLIB header address" unless library.header_address == 0x05000000
  raise "did not preserve legacy zero section flags" unless
    NextstepRldRuntime.decode_text_flags(NextstepRldRuntime.text_section(image).flags)["raw"] == "0x00000000"

  wrong_library = fvmlib_command(name: "/usr/shlib/other.B.shlib")
  File.binwrite(path, macho_fixture(file_type: NextstepRldRuntime::MH_EXECUTE,
                                    section_flags: 0,
                                    fvmlib_commands: [wrong_library]))
  begin
    NextstepRldRuntime.require_pinned_rld_fvmlib(NextstepRldRuntime.parse(path))
    raise "accepted an unrelated fixed-VM library"
  rescue NextstepRldRuntime::MachOError => error
    raise unless error.message.include?(NextstepRldRuntime::RLD_FVMLIB_PATH)
  end

  wrong_minor = fvmlib_command(minor_version: 54)
  File.binwrite(path, macho_fixture(file_type: NextstepRldRuntime::MH_EXECUTE,
                                    section_flags: 0,
                                    fvmlib_commands: [wrong_minor]))
  begin
    NextstepRldRuntime.require_pinned_rld_fvmlib(NextstepRldRuntime.parse(path))
    raise "accepted a mismatched fixed-VM library minor version"
  rescue NextstepRldRuntime::MachOError => error
    raise unless error.message.include?("minor version 55")
  end

  File.binwrite(path, macho_fixture(file_type: NextstepRldRuntime::MH_EXECUTE,
                                    section_flags: 0,
                                    fvmlib_commands: [fvmlib_command, fvmlib_command]))
  begin
    NextstepRldRuntime.require_pinned_rld_fvmlib(NextstepRldRuntime.parse(path))
    raise "accepted duplicate fixed-VM library commands"
  rescue NextstepRldRuntime::MachOError => error
    raise unless error.message.include?("expected exactly one LC_LOADFVMLIB, found 2")
  end

  malformed_commands = {
    "truncated fixed-VM command" => [6, 16, 20, 55].pack("N4"),
    "out-of-range fixed-VM name offset" => [6, 24, 24, 55, 0].pack("N5") + "\0" * 4,
    "fixed-VM name offset inside its header" => [6, 24, 8, 55, 0].pack("N5") + "\0" * 4,
    "unterminated fixed-VM name" => [6, 24, 20, 55, 0].pack("N5") + "ABCD"
  }
  malformed_diagnostics = {
    "truncated fixed-VM command" => "truncated LC_LOADFVMLIB",
    "out-of-range fixed-VM name offset" => "invalid LC_LOADFVMLIB name offset",
    "fixed-VM name offset inside its header" => "invalid LC_LOADFVMLIB name offset",
    "unterminated fixed-VM name" => "unterminated LC_LOADFVMLIB name"
  }
  malformed_commands.each do |description, command|
    File.binwrite(path, macho_fixture(file_type: NextstepRldRuntime::MH_EXECUTE,
                                      section_flags: 0,
                                      fvmlib_commands: [command]))
    begin
      NextstepRldRuntime.parse(path)
      raise "accepted #{description}"
    rescue NextstepRldRuntime::MachOError => error
      raise unless error.message.include?(malformed_diagnostics.fetch(description))
    end
  end

  File.binwrite(path, "\xfe\xed\xfa")
  begin
    NextstepRldRuntime.parse(path)
    raise "accepted a truncated Mach header"
  rescue NextstepRldRuntime::MachOError => error
    raise unless error.message.include?("truncated Mach header")
  end
end

puts "M68k Mach-O reader tests pass: file types, __text flags/alignment, fixed-VM command validation, and truncation rejection"
