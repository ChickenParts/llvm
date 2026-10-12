#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require "digest"
require "json"
require "optparse"

def logical_lines(path)
  File.read(path).gsub(/\\\r?\n[ \t]*/, " ").lines
end

def make_variables(path)
  vars = {}
  logical_lines(path).each do |line|
    next unless line =~ /^([A-Za-z_][A-Za-z0-9_]*)\s*(?::=|=)\s*(.*)$/

    name = Regexp.last_match(1)
    value = Regexp.last_match(2).sub(/[ \t]+#.*\z/, "").strip
    vars[name] = value
  end
  vars
end

def words(value)
  value.to_s.split(/\s+/).reject(&:empty?)
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def tree_sha256(root)
  digest = Digest::SHA256.new
  Dir.glob(File.join(root, "**", "*"), File::FNM_DOTMATCH).sort.each do |path|
    next unless File.file?(path)
    relative = path.delete_prefix("#{root}/")
    digest << relative << "\0" << sha256(path) << "\n"
  end
  digest.hexdigest
end

def checked_source_path(root, relative)
  raise "absolute source manifest path is forbidden: #{relative}" if relative.start_with?("/")
  path = File.realpath(File.join(root, relative))
  unless path.start_with?("#{root}/")
    raise "source manifest input escapes NEXT_SOURCE_ROOT: #{relative} -> #{path}"
  end
  path
end

# Tokenize only enough PostScript to distinguish comments from literal strings
# and find run/Run operands in the pinned makevm.ps template. This is not a
# PostScript interpreter: active inputs must be simple /INIT or /SOURCES file
# literals, or the local registernames.ps file.
def postscript_tokens(source)
  tokens = []
  index = 0
  whitespace = /[ \t\r\n\f\x00]/

  while index < source.length
    character = source[index]
    if character.match?(whitespace)
      index += 1
    elsif character == "%"
      newline = source.index("\n", index)
      index = newline ? newline + 1 : source.length
    elsif character == "("
      start = index
      index += 1
      depth = 1
      value = +""
      while index < source.length && depth.positive?
        character = source[index]
        if character == "\\"
          value << character
          if index + 1 < source.length
            value << source[index + 1]
            index += 2
          else
            index += 1
          end
        elsif character == "("
          depth += 1
          value << character
          index += 1
        elsif character == ")"
          depth -= 1
          value << character if depth.positive?
          index += 1
        else
          value << character
          index += 1
        end
      end
      raise "unterminated PostScript string in PS.VM template at byte #{start}" unless depth.zero?

      tokens << [:string, value]
    else
      start = index
      while index < source.length &&
            !source[index].match?(whitespace) && !["%", "(", ")"].include?(source[index])
        index += 1
      end
      if index == start
        index += 1
      else
        tokens << [:word, source[start...index]]
      end
    end
  end

  tokens
end

def extract_psvm_template_inputs(template_path)
  tokens = postscript_tokens(File.read(template_path))
  inputs = []
  tokens.each_index do |index|
    command = tokens[index]
    next unless command[0] == :word && %w[run Run].include?(command[1])

    token = tokens[index - 1] if index.positive?
    unless token && token[0] == :string
      raise "unsupported or unresolved PS.VM template run operand before #{command[1]}"
    end

    reference = token[1]
    if reference == "registernames.ps"
      inputs << "product/registernames.ps"
      next
    end

    prefix, directory = if reference.start_with?("/SOURCES/")
                          ["/SOURCES/", "product"]
                        elsif reference.start_with?("/INIT/")
                          ["/INIT/", "init"]
                        end
    filename = reference.delete_prefix(prefix) if prefix
    unless prefix && filename.match?(/\A[A-Za-z0-9][A-Za-z0-9._+-]*\z/) &&
           filename != "." && filename != ".." && !filename.include?("..")
      raise "unsupported, unresolved, or escaping PS.VM template run input: #{reference.inspect}"
    end

    inputs << "#{directory}/#{filename}"
  end
  inputs.uniq
end

def build_manifest(source_root, startup_root)
  root = File.realpath(source_root)
  startup = File.realpath(startup_root)
  config_path = File.join(root, "make-config")
  config = make_variables(config_path)
  packages = words(config.fetch("PACKAGES"))
  objtag = config.fetch("OBJTAG", "$(ISP)").gsub("$(ISP)", config.fetch("ISP"))
  raise "make-config has no PACKAGES" if packages.empty?

  stage_names = %w[DEVELOP EXPORT]
  tracked_inputs = ["GNUmakefile", "Makefile", "make-config", "makefile.common",
                    "config/make-config-mc68020", "config/Makefile",
                    "product/Makefile", "product/makevm.ps",
                    "include/package_specs.h"]
  package_records = (packages + ["product"]).map do |package|
    makefile = "#{package}/Makefile"
    vars = make_variables(File.join(root, makefile))
    base_sources = words(vars["SRCS"])
    stage_sources = {}
    stage_names.each do |stage|
      stage_sources[stage] = (base_sources + words(vars["#{stage}_SRCS"])).uniq
    end
    assembly_sources = words(vars["ASRCS"])
    adobe_objects = words(vars["ADOBE_OBJS"])
    record = {
      "package" => package,
      "library" => vars.fetch("LIBRARY", package),
      "makefile" => makefile,
      "sources" => stage_sources,
      "assembly_sources" => assembly_sources,
      "adobe_objects" => adobe_objects,
      "headers" => words(vars["HDRS"]),
      "misc" => words(vars["MISC"]),
      "other_switches" => vars["OTHERSWITCHES"].to_s.sub(/[ \t]+#.*\z/, "").strip
    }

    tracked_inputs << makefile
    stage_sources.each_value { |files| tracked_inputs.concat(files.map { |file| "#{package}/#{file}" }) }
    tracked_inputs.concat(assembly_sources.map { |file| "#{package}/#{file}" })
    tracked_inputs.concat(record["headers"].map { |file| "#{package}/#{file}" })
    tracked_inputs.concat(record["misc"].map { |file| "#{package}/#{file}" })
    adobe_objects.each do |object|
      stage_names.each do |stage|
        tracked_inputs << "#{package}/#{object.sub(/\.o\z/, ".o.adobe-#{stage}-#{objtag}")}"
      end
    end

    package_names_header = File.join(root, package, "#{package}names.h")
    names_header = File.file?(package_names_header) ? [package_names_header] : []
    record["operator_generators"] = names_header.map do |header_path|
      relative_header = header_path.delete_prefix("#{root}/")
      text = File.read(header_path)
      opsets = text.scan(/^\s*OpSet\s*\(\s*([^,\s)]+)/).flatten
      outputs = opsets.map { |opset| "#{package}/#{opset}.c" }
      ps_output = relative_header.sub(/\.h\z/, ".ps")
      tracked_inputs << relative_header
      tracked_inputs << ps_output if File.file?(File.join(root, ps_output))
      tracked_inputs.concat(outputs.select { |path| File.file?(File.join(root, path)) })
      {
        "header" => relative_header,
        "postscript_output" => ps_output,
        "operator_outputs" => outputs,
        "generator_script" => "bin/update_registered_names"
      }
    end
    record
  end

  startup_makefile = File.join(startup, "Makefile")
  startup_inputs = %w[Makefile crt0.s init_shlibs.c pscrt0.o].map do |file|
    "#{startup}/#{file}"
  end
  startup_inputs.each do |path|
    raise "missing pinned startup input: #{path}" unless File.file?(path)
  end
  startup_indirection_root = File.realpath(File.join(startup, "../.."))
  startup_indirection_list = File.join(startup_indirection_root, "IND_LIST")
  raise "missing pinned startup indirection list: #{startup_indirection_list}" unless
    File.file?(startup_indirection_list)

  product_vars = make_variables(File.join(root, "product/Makefile"))
  psvm_inputs = words(product_vars.fetch("INIT_FILES")).map do |path|
    path = path.gsub("$(SOURCES)", "product").gsub("$(INIT)", "init")
    path.include?("/") ? path : "product/#{path}"
  end
  psvm_template_inputs = extract_psvm_template_inputs(File.join(root, "product/makevm.ps"))
  psvm_inputs.concat(psvm_template_inputs)
  psvm_inputs.concat(packages.filter_map do |package|
    path = "#{package}/#{package}names.ps"
    path if File.file?(File.join(root, path))
  end)
  psvm_inputs.concat(%w[product/Makefile product/makevm.ps include/copyright.h])
  psvm_inputs = psvm_inputs.uniq
  tracked_inputs.concat(psvm_inputs)
  tracked_inputs.concat(%w[
    bin/update_registered_names bin/make_register_names
    fonts/fontsnames.h fonts/fontsnames.ps fonts/ops_fontsDPS.c
    graphics/graphicsnames.h graphics/graphicsnames.ps graphics/ops_graphicsDPS.c
    language/languagenames.h language/languagenames.ps language/ops_languageDPS.c
    postscript/postscriptnames.h postscript/postscriptnames.ps postscript/ops_postscriptDPS.c
    vm/vmnames.h vm/vmnames.ps vm/ops_vmDPS.c
  ].select { |path| File.file?(File.join(root, path)) })

  tracked_inputs = tracked_inputs.uniq.sort
  missing = tracked_inputs.reject { |relative| File.file?(File.join(root, relative)) }
  raise "missing package manifest input(s): #{missing.join(", ")}" unless missing.empty?

  tracked_inputs.each { |relative| checked_source_path(root, relative) }

  {
    "manifest_version" => 1,
    "source_release" => "NeXTDPS ps-45.8",
    "source_root_name" => File.basename(root),
    "source_tree_sha256" => tree_sha256(root),
    "configured_profile" => {
      "config_file" => "make-config",
      "makefile_config" => {
        "STAGE" => config["STAGE"],
        "ISP" => config["ISP"],
        "OS" => config["OS"],
        "OBJTAG" => objtag,
        "CFLAGS_DEVELOP" => config["CFLAGS_DEVELOP"],
        "CFLAGS_EXPORT" => config["CFLAGS_EXPORT"],
        "CPP" => config["CPP"],
        "PACKAGES" => packages
      },
      "makefile_common" => {
        "include" => "-I$(ROOT)/include",
        "defines" => ["STAGE=$(STAGE)", "ISP=isp_$(ISP)", "OS=os_$(OS)",
                      "PACKAGE_SPECS=\\\"package_specs.h\\\""],
        "stage_output" => "$(ROOT)/$(STAGE)-$(OBJTAG)$(PROFILE)"
      },
      "release_configuration" => {
        "path" => "config/make-config-mc68020",
        "sha256" => sha256(File.join(root, "config/make-config-mc68020"))
      }
    },
    "packages" => package_records,
    "generated_inputs" => {
      "host_scripts" => ["bin/update_registered_names", "bin/make_register_names"],
      "existing_generated_outputs" => tracked_inputs.grep(/(?:names\.ps|ops_.*DPS\.c|registernames\.ps)$/),
      "required_generator_runtime" => "csh"
    },
    "psvm" => {
      "recipe_makefile" => "product/Makefile",
      "template" => "product/makevm.ps",
      "requires_target_executable" => "DEVELOP-$(OBJTAG)/PS",
      "runs_target_postscript" => true,
      "runtime_source_root" => startup,
      "runtime_startup_object" => "pscrt0.o",
      "template_inputs" => psvm_template_inputs,
      "inputs" => psvm_inputs
    },
    "startup_source_manifest" => {
      "root" => startup,
      "makefile" => "Makefile",
      "files" => %w[Makefile crt0.s init_shlibs.c make_initsyms.c pscrt0.o]
        .select { |file| File.file?(File.join(startup, file)) }
        .to_h { |file| [file, sha256(File.join(startup, file))] }
    },
    "startup_indirection_manifest" => {
      "root" => startup_indirection_root,
      "files" => { "IND_LIST" => sha256(startup_indirection_list) }
    },
    "tracked_inputs" => tracked_inputs.to_h do |relative|
      [relative, sha256(checked_source_path(root, relative))]
    end
  }
end

options = {}
OptionParser.new do |parser|
  parser.banner = "Usage: manifest.rb --source-root PATH --startup-root PATH [--write PATH | --verify PATH | --print]"
  parser.on("--source-root PATH") { |value| options[:source_root] = value }
  parser.on("--startup-root PATH") { |value| options[:startup_root] = value }
  parser.on("--write PATH") { |value| options[:write] = value }
  parser.on("--verify PATH") { |value| options[:verify] = value }
  parser.on("--output PATH") { |value| options[:output] = value }
  parser.on("--print") { options[:print] = true }
end.parse!

begin
  manifest = build_manifest(options.fetch(:source_root), options.fetch(:startup_root))
  if options[:verify]
    expected = JSON.parse(File.read(options[:verify]))
    unless expected == manifest
      expected_inputs = expected.fetch("tracked_inputs", {})
      actual_inputs = manifest.fetch("tracked_inputs", {})
      changed = (expected_inputs.keys | actual_inputs.keys).select do |path|
        expected_inputs[path] != actual_inputs[path]
      end
      abort "source manifest mismatch: #{changed.empty? ? "profile or package declaration changed" : changed.join(", ")}"
    end
  end
  destination = options[:write] || options[:output]
  if destination
    File.write(destination, JSON.pretty_generate(manifest) + "\n")
  elsif options[:print]
    puts JSON.pretty_generate(manifest)
  end
  puts "manifest pass: #{manifest.fetch("packages").size} groups, " \
       "#{manifest.fetch("packages").sum { |pkg| pkg.fetch("sources").fetch("DEVELOP").size }} DEVELOP C files, " \
       "#{manifest.fetch("packages").sum { |pkg| pkg.fetch("assembly_sources").size }} assembly files"
rescue KeyError, Errno::ENOENT, ArgumentError, RuntimeError => error
  abort "manifest error: #{error.message}"
end
