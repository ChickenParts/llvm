#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "json"
require "open3"
require "optparse"
require_relative "macho"

options = {}
OptionParser.new do |parser|
  parser.banner = "Usage: check_rld_runtime.rb --executable PATH --module PATH --map PATH --sdk-archive PATH --llvm-nm PATH --report PATH [--require-legacy-text-flags] [--require-external-helper-relocation]"
  parser.on("--executable PATH") { |value| options[:executable] = value }
  parser.on("--module PATH") { |value| options[:module] = value }
  parser.on("--map PATH") { |value| options[:map] = value }
  parser.on("--sdk-archive PATH") { |value| options[:sdk_archive] = value }
  parser.on("--llvm-nm PATH") { |value| options[:llvm_nm] = value }
  parser.on("--llvm-readobj PATH") { |value| options[:llvm_readobj] = value }
  parser.on("--report PATH") { |value| options[:report] = value }
  parser.on("--require-legacy-text-flags") { options[:require_legacy_flags] = true }
  parser.on("--require-legacy-rld-load-commands") { options[:require_legacy_commands] = true }
  parser.on("--require-external-helper-relocation") { options[:require_external_helper] = true }
end.parse!

%i[executable module map sdk_archive llvm_nm report].each do |key|
  abort "missing --#{key.to_s.tr('_', '-')}" unless options[key]
end

def defined_symbols(llvm_nm, path, archive: false)
  command = [llvm_nm]
  command << "-A" if archive
  command.concat(["--defined-only", path])
  output, status = Open3.capture2e(*command)
  raise "llvm-nm failed for #{path} (#{status.exitstatus}):\n#{output}" unless status.success?

  output.lines.filter_map do |line|
    fields = line.split
    next unless fields.length >= 3

    { "type" => fields[-2], "name" => fields[-1], "line" => line.strip }
  end
end

def undefined_symbols(llvm_nm, path)
  output, status = Open3.capture2e(llvm_nm, "--undefined-only", path)
  raise "llvm-nm failed for undefined symbols in #{path} (#{status.exitstatus}):\n#{output}" unless status.success?

  output.lines.filter_map do |line|
    fields = line.split
    next if fields.empty?

    { "name" => fields[-1], "line" => line.strip }
  end
end

def image_report(image, required_type, llvm_nm)
  unless image.file_type == required_type
    raise "#{image.path}: expected Mach-O file type #{required_type}, got #{image.file_type}"
  end
  raise "#{image.path}: missing LC_SYMTAB" unless image.has_symtab

  text = NextstepRldRuntime.text_section(image)
  unless text.alignment_exponent >= 1
    raise "#{image.path}: __TEXT,__text alignment is less than 2-byte M68k instruction alignment"
  end
  symbols = defined_symbols(llvm_nm, image.path)
  names = symbols.map { |item| item.fetch("name") }
  debug_sections = image.sections.select do |section|
    section.name.start_with?("__debug") || (section.flags & NextstepRldRuntime::S_ATTR_DEBUG) != 0
  end
  unless debug_sections.empty?
    raise "#{image.path}: runtime fixture must not contain S_ATTR_DEBUG sections"
  end
  { "path" => image.path,
    "file_type" => image.file_type,
    "cpu_type" => image.cpu_type,
    "has_fvmlib_load_command" => image.has_fvmlib,
    "fvmlib_commands" => image.fvmlibs.map do |library|
      { "command" => NextstepRldRuntime.load_command_name(library.command),
        "name" => library.name,
        "minor_version" => library.minor_version,
        "header_address" => format("0x%08x", library.header_address),
        "name_offset" => library.name_offset,
        "command_size" => library.command_size }
    end,
    "load_commands" => image.load_commands.map do |command|
      { "number" => command, "name" => NextstepRldRuntime.load_command_name(command),
        "supported_by_original_rld" => NextstepRldRuntime::LEGACY_RLD_LOAD_COMMANDS.include?(command) }
    end,
    "unsupported_rld_load_commands" => image.load_commands.reject do |command|
      NextstepRldRuntime::LEGACY_RLD_LOAD_COMMANDS.include?(command)
    end.map { |command| NextstepRldRuntime.load_command_name(command) },
    "text" => { "flags" => NextstepRldRuntime.decode_text_flags(text.flags),
                "alignment_exponent" => text.alignment_exponent,
                "alignment_bytes" => 1 << text.alignment_exponent,
                "address" => format("0x%08x", text.address),
                "size" => text.size },
    "debug_sections" => debug_sections.map(&:name),
    "defined_symbols" => symbols.select { |item| item.fetch("name").match?(/\A_(main|rld_(load|load_basefile|lookup)|rld_fixture_(value|helper))\z/) }
                       .map { |item| item.slice("name", "type") } }
end

begin
  executable = NextstepRldRuntime.parse(options.fetch(:executable))
  module_image = NextstepRldRuntime.parse(options.fetch(:module))
  sdk_rld_symbols = defined_symbols(options.fetch(:llvm_nm), options.fetch(:sdk_archive), archive: true)
    .select { |item| item.fetch("line").include?(":librld.o:") }
  sdk_rld_table = sdk_rld_symbols.to_h { |item| [item.fetch("name"), item.fetch("type")] }
  %w[_rld_load_basefile _rld_load _rld_lookup].each do |symbol|
    unless sdk_rld_table[symbol] == "A"
      raise "pinned SDK archive member librld.o does not define absolute RLD symbol #{symbol}"
    end
  end
  report = {
    "executable" => image_report(executable, NextstepRldRuntime::MH_EXECUTE,
                                 options.fetch(:llvm_nm)),
    "module" => image_report(module_image, NextstepRldRuntime::MH_OBJECT,
                             options.fetch(:llvm_nm))
  }

  executable_symbols = report.dig("executable", "defined_symbols").to_h do |item|
    [item.fetch("name"), item.fetch("type")]
  end
  raise "base executable does not define _main" unless executable_symbols.key?("_main")
  %w[_rld_load_basefile _rld_load _rld_lookup].each do |symbol|
    unless executable_symbols[symbol] == "A"
      raise "base executable does not import original SDK absolute RLD symbol #{symbol}"
    end
  end
  module_symbols = report.dig("module", "defined_symbols").map { |item| item.fetch("name") }
  raise "module does not define _rld_fixture_value" unless module_symbols.include?("_rld_fixture_value")
  NextstepRldRuntime.require_pinned_rld_fvmlib(executable)

  if options[:require_external_helper]
    unless options[:llvm_readobj]
      raise "--require-external-helper-relocation requires --llvm-readobj"
    end
    caller_helper = report.dig("executable", "defined_symbols").find do |item|
      item.fetch("name") == "_rld_fixture_helper"
    end
    unless caller_helper && caller_helper.fetch("type") == "T"
      raise "base executable does not define _rld_fixture_helper as code"
    end

    module_undefined = undefined_symbols(options.fetch(:llvm_nm), options.fetch(:module))
    unless module_undefined.any? { |item| item.fetch("name") == "_rld_fixture_helper" }
      raise "relocation module does not reference undefined _rld_fixture_helper"
    end

    relocation_output, relocation_status = Open3.capture2e(
      options.fetch(:llvm_readobj), "--relocations", "--expand-relocs", options.fetch(:module))
    unless relocation_status.success?
      raise "llvm-readobj failed for #{options.fetch(:module)} (#{relocation_status.exitstatus}):\n#{relocation_output}"
    end
    relocation_lines = relocation_output.lines.grep(/_rld_fixture_helper/)
    if relocation_lines.empty?
      raise "relocation module has no relocation naming _rld_fixture_helper:\n#{relocation_output}"
    end
    report["external_helper_relocation"] = {
      "base_definition" => caller_helper,
      "module_undefined_symbol" => module_undefined.find do |item|
        item.fetch("name") == "_rld_fixture_helper"
      end,
      "relocation_output" => relocation_lines.map(&:strip)
    }
  end

  link_map = File.read(options.fetch(:map))
  unless link_map.include?("/usr/lib/crt0.o") && link_map.include?("rld-runtime.o")
    raise "link map does not include the pinned SDK startup object and fixture caller"
  end
  report["link_map"] = options.fetch(:map)
  report["sdk_archive"] = options.fetch(:sdk_archive)
  report["original_rld_archive_member"] = {
    "name" => "librld.o",
    "rld_symbols" => sdk_rld_table.select { |name, _type| name.start_with?("_rld_") }
  }

  if options[:require_legacy_flags]
    [report.fetch("executable"), report.fetch("module")].each do |image_info|
      flags = image_info.dig("text", "flags")
      unless flags.fetch("type") == "S_REGULAR" && flags.fetch("attributes").empty? &&
             flags.fetch("raw") == "0x00000000"
        raise "#{image_info.fetch('path')}: legacy RLD requires __TEXT,__text flags 0x00000000; got #{flags.fetch('raw')} (#{flags.fetch('attributes').join(', ')})"
      end
    end
  end
  if options[:require_legacy_commands]
    [executable, module_image].zip([report.fetch("executable"), report.fetch("module")]).each do |image, image_info|
      unsupported = image_info.fetch("unsupported_rld_load_commands")
      unless unsupported.empty?
        raise "#{image.path}: original RLD does not recognize #{unsupported.join(', ')}"
      end
    end
  end

  File.write(options.fetch(:report), JSON.pretty_generate(report) + "\n")
  puts JSON.pretty_generate(report)
rescue StandardError => error
  if defined?(report) && report
    File.write(options.fetch(:report), JSON.pretty_generate(report) + "\n")
    warn JSON.pretty_generate(report)
  end
  warn "RLD runtime artifact check failed: #{error.message}"
  exit 1
end
