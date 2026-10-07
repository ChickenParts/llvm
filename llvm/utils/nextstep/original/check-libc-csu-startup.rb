#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Validate the original next/csu startup object contract and its relocatable link.
require 'fileutils'
require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'shellwords'

module NextCSUStartupCheck
  class CheckFailure < StandardError; end

  REQUIRED_ASM_SYMBOL_TYPES = {
    '_environ' => 'D', '_NXArgc' => 'D', '_NXArgv' => 'D',
    '__fvmlib_init0' => 'S', '__fvmlib_init1' => 'S', 'start' => 'T',
    '_errno' => 'C', '_mach_init_routine' => 'C',
    '__cthread_init_routine' => 'C', '__objcInit' => 'C',
    '__init_shlibs' => 'U', '_main' => 'U', '_exit' => 'U'
  }.freeze
  REQUIRED_INIT_SYMBOL_TYPES = {
    '__init_shlibs' => 'T', '__fvmlib_init0' => 'U', '__fvmlib_init1' => 'U'
  }.freeze
  REQUIRED_COMBINED_SYMBOL_TYPES = REQUIRED_ASM_SYMBOL_TYPES.merge(
    '__init_shlibs' => 'T'
  ).freeze
  REQUIRED_COMMON_SYMBOLS = %w[
    _errno _mach_init_routine __cthread_init_routine __objcInit
  ].freeze

  module_function

  def require_condition(condition, message)
    raise CheckFailure, message unless condition
  end

  def parse_header(headers)
    match = headers.match(/^\s*MH_MAGIC\s+(\d+)\s+\d+\s+\S+\s+(\S+)/)
    require_condition(match, 'llvm-objdump output has no recognized MH_MAGIC header')
    { 'cputype' => match[1].to_i, 'filetype' => match[2] }
  end

  def require_m68k_object!(headers, label)
    header = parse_header(headers)
    require_condition(header.fetch('cputype') == 6,
                      "#{label} must be M68k Mach-O (cputype 6), got #{header.inspect}")
    require_condition(header.fetch('filetype') == 'OBJECT',
                      "#{label} must be MH_OBJECT, got MH_#{header.fetch('filetype')}")
    true
  end

  def parse_sections(headers)
    blocks = headers.scan(/^Section\s*\n(.*?)(?=^Section\s*\n|^Load command|\z)/m)
    blocks.to_h do |block_match|
      block = block_match.fetch(0)
      name = block[/^\s*sectname\s+(\S+)/, 1]
      segment = block[/^\s*segname\s+(\S+)/, 1]
      size = block[/^\s*size\s+0x([0-9a-fA-F]+)/, 1]
      alignment = block[/^\s*align\s+2\^(\d+)/, 1]
      require_condition(name && segment && size && alignment,
                        "could not parse a Mach-O section block: #{block.inspect}")
      [[segment, name], { 'size' => size.to_i(16), 'alignment' => 1 << alignment.to_i }]
    end
  end

  def parse_symbols(symbol_output)
    symbol_output.each_line.filter_map do |line|
      match = line.match(/\A([A-Za-z_.$][A-Za-z0-9_.$]*)\s+([A-Za-z?])\s+/)
      [match[1], match[2]] if match
    end.to_h
  end

  def require_symbols!(symbols, expected, label)
    expected.each do |name, type|
      actual = symbols[name]
      require_condition(actual == type,
                        "#{label} symbol #{name.inspect} must have nm type #{type}, got #{actual.inspect}")
    end
  end

  def validate_assembly_object!(headers, symbol_output, receipt, disassembly)
    require_m68k_object!(headers, 'crt0 assembly object')
    sections = parse_sections(headers)
    expected_sections = {
      ['__TEXT', '__text'] => [0x74, 2],
      ['__DATA', '__data'] => [0x0c, 4],
      ['__TEXT', '__fvmlib_init0'] => [0, 4],
      ['__TEXT', '__fvmlib_init1'] => [0, 4]
    }
    expected_sections.each do |section, (size, alignment)|
      actual = sections[section]
      require_condition(actual,
                        "crt0 assembly object is missing section #{section.join(',')}")
      require_condition(actual.fetch('size') == size &&
                          actual.fetch('alignment') == alignment,
                        "crt0 assembly section #{section.join(',')} must have " \
                        "size #{size} and alignment #{alignment}, got #{actual.inspect}")
    end

    adapter = receipt.fetch('adapter')
    require_condition(adapter.fetch('stabs_removed') == 7,
                      'crt0 adapter must strip exactly the seven obsolete .stabs records')
    require_condition(adapter.fetch('loadable_instruction_count') == 29,
                      'crt0 adapter must preserve the 29 original active instructions')
    require_condition(disassembly.match?(/\basl\.l\s+#2,\s+%d0\b/),
                      'crt0 object must retain the original asl.l #2, %d0 instruction')
    require_symbols!(parse_symbols(symbol_output), REQUIRED_ASM_SYMBOL_TYPES,
                     'crt0 assembly object')
    true
  end

  def validate_init_object!(headers, symbol_output)
    require_m68k_object!(headers, 'init_shlibs object')
    require_symbols!(parse_symbols(symbol_output), REQUIRED_INIT_SYMBOL_TYPES,
                     'init_shlibs object')
    true
  end

  def validate_combined_object!(headers, symbol_output)
    require_m68k_object!(headers, 'combined crt0 object')
    sections = parse_sections(headers)
    %w[__fvmlib_init0 __fvmlib_init1].each do |name|
      require_condition(sections.key?(['__TEXT', name]),
                        "combined crt0 object is missing __TEXT,#{name}")
    end
    symbols = parse_symbols(symbol_output)
    require_symbols!(symbols, REQUIRED_COMBINED_SYMBOL_TYPES,
                     'combined crt0 object')
    REQUIRED_COMMON_SYMBOLS.each do |name|
      line = symbol_output.each_line.find do |candidate|
        candidate.start_with?("#{name} ")
      end
      match = line&.match(/\A\S+\s+C\s+([0-9a-fA-F]+)\s+/)
      require_condition(match && match[1].to_i(16) == 4,
                        "combined crt0 common symbol #{name.inspect} must retain size 4 in n_value")
    end
    true
  end

  def run_tool(command, label)
    puts "Running: #{Shellwords.join(command)}"
    stdout, stderr, status = Open3.capture3(*command)
    $stdout.write(stdout) unless stdout.empty?
    $stderr.write(stderr) unless stderr.empty?
    require_condition(status.success?, "#{label} failed with status #{status.exitstatus}")
    stdout
  end

  def inspect_object(objdump:, nm:, object:, label:)
    require_condition(File.file?(object), "missing #{label}: #{object}")
    headers = run_tool([objdump, '--macho', '--private-headers', object],
                       "#{label} header inspection")
    symbols = run_tool([nm, '--format=posix', object], "#{label} symbol inspection")
    [headers, symbols]
  end

  def validate_objects!(options)
    %i[mc objdump nm].each do |tool|
      require_condition(File.file?(options.fetch(tool)),
                        "missing #{tool} executable: #{options.fetch(tool)}")
    end
    FileUtils.rm_f(options.fetch(:stamp))
    receipt = JSON.parse(File.read(options.fetch(:receipt)))
    asm_headers, asm_symbols = inspect_object(
      objdump: options.fetch(:objdump), nm: options.fetch(:nm),
      object: options.fetch(:asm_object), label: 'crt0 assembly object'
    )
    asm_disassembly = run_tool(
      [options.fetch(:objdump), '--macho', '--disassemble',
       options.fetch(:asm_object)], 'crt0 assembly disassembly'
    )
    validate_assembly_object!(asm_headers, asm_symbols, receipt, asm_disassembly)
    init_headers, init_symbols = inspect_object(
      objdump: options.fetch(:objdump), nm: options.fetch(:nm),
      object: options.fetch(:init_object), label: 'init_shlibs object'
    )
    validate_init_object!(init_headers, init_symbols)
    validated_sections = parse_sections(asm_headers).to_h do |(segment, name), data|
      ["#{segment},#{name}", data]
    end
    File.write(options.fetch(:stamp), JSON.pretty_generate({
      'crt0_assembly_object' => {
        'path' => File.realpath(options.fetch(:asm_object)),
        'sha256' => Digest::SHA256.file(options.fetch(:asm_object)).hexdigest
      },
      'init_shlibs_object' => {
        'path' => File.realpath(options.fetch(:init_object)),
        'sha256' => Digest::SHA256.file(options.fetch(:init_object)).hexdigest
      },
      'tools' => %i[mc objdump nm].to_h do |tool|
        path = options.fetch(tool)
        ["llvm_#{tool}", {
          'path' => File.realpath(path),
          'sha256' => Digest::SHA256.file(path).hexdigest
        }]
      end,
      'crt0_symbols' => parse_symbols(asm_symbols),
      'init_shlibs_symbols' => parse_symbols(init_symbols),
      'validated_sections' => validated_sections
    }) + "\n")
    puts 'validated original crt0 assembly and init_shlibs objects'
  end

  def validate_combine!(options)
    linker = options.fetch(:linker)
    output = options.fetch(:attempt_output)
    FileUtils.rm_f(options.fetch(:stamp))
    FileUtils.rm_f(output)
    final_output = "#{output}.final"
    stubs_source = "#{output}.stubs.s"
    stubs_object = "#{output}.stubs.o"
    FileUtils.rm_f(final_output)
    command = [linker, '-arch', 'm68k', '-r', '-o', output,
               options.fetch(:asm_object), options.fetch(:init_object)]
    puts "Running: #{Shellwords.join(command)}"
    stdout, stderr, status = Open3.capture3(*command)
    $stdout.write(stdout) unless stdout.empty?
    $stderr.write(stderr) unless stderr.empty?
    if !status.success?
      detail = [stdout, stderr].reject(&:empty?).join("\n").strip
      message = "ld64.lld failed the original crt0 relocatable combine " \
                "(status #{status.exitstatus}); #{detail}; see LLVM issue " \
                '#111 for M68k Mach-O -r support'
      raise CheckFailure, message
    end
    require_condition(File.file?(output),
                      "ld64.lld returned success without writing combine attempt #{output}")
    headers, symbols = inspect_object(
      objdump: options.fetch(:objdump), nm: options.fetch(:nm),
      object: output, label: 'ld64.lld -r combine attempt'
    )
    validate_combined_object!(headers, symbols)
    relocations = run_tool([options.fetch(:objdump), '--macho', '--reloc', output],
                           'combined crt0 relocation inspection')
    %w[_main _exit __init_shlibs].each do |name|
      require_condition(relocations.include?(name),
                        "combined crt0 object must retain a relocation to #{name}")
    end

    File.write(stubs_source, <<~ASM)
      .section __TEXT,__text
      .globl _main
      _main:
        moveq #0, %d0
        rts
      .globl _exit
      _exit:
        rts
    ASM
    run_tool([options.fetch(:mc), '--triple=m68k-unknown-macho',
              '-mcpu=M68040', '-filetype=obj', stubs_source, '-o', stubs_object],
             'final-link stub assembly')
    final_command = [linker, '-arch', 'm68k', '-static', '-e', 'start',
                     '-o', final_output, output, stubs_object]
    run_tool(final_command, 'final link of combined crt0 object')
    final_headers = run_tool([options.fetch(:objdump), '--macho',
                              '--private-headers', final_output],
                             'combined crt0 final executable header inspection')
    final_header = parse_header(final_headers)
    require_condition(final_header.fetch('cputype') == 6 &&
                        final_header.fetch('filetype') == 'EXECUTE',
                      "combined crt0 final link must be an M68k executable, got #{final_header.inspect}")
    final_disassembly = run_tool([options.fetch(:objdump), '--macho',
                                  '--disassemble', '--symbolize-operands',
                                  final_output],
                                 'combined crt0 final executable disassembly')
    %w[start _main _exit __init_shlibs].each do |name|
      require_condition(final_disassembly.include?(name),
                        "combined crt0 final executable is missing #{name} from disassembly")
    end
    File.write(options.fetch(:stamp), JSON.pretty_generate({
      'combined_object' => File.realpath(output),
      'combined_sha256' => Digest::SHA256.file(output).hexdigest,
      'final_executable' => File.realpath(final_output),
      'final_sha256' => Digest::SHA256.file(final_output).hexdigest,
      'linker' => File.realpath(linker),
      'arguments' => command,
      'final_link_arguments' => final_command
    }) + "\n")
    puts "validated relocatable startup object and final link: #{output}"
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    options = {}
    OptionParser.new do |parser|
      parser.banner = 'check-libc-csu-startup.rb --mode objects|combine [options]'
      parser.on('--mode MODE') { |value| options[:mode] = value }
      parser.on('--objdump FILE') { |value| options[:objdump] = value }
      parser.on('--nm FILE') { |value| options[:nm] = value }
      parser.on('--mc FILE') { |value| options[:mc] = value }
      parser.on('--linker FILE') { |value| options[:linker] = value }
      parser.on('--asm-object FILE') { |value| options[:asm_object] = value }
      parser.on('--init-object FILE') { |value| options[:init_object] = value }
      parser.on('--receipt FILE') { |value| options[:receipt] = value }
      parser.on('--attempt-output FILE') { |value| options[:attempt_output] = value }
      parser.on('--stamp FILE') { |value| options[:stamp] = value }
    end.parse!

    common = %i[objdump nm asm_object init_object stamp]
    required = case options[:mode]
              when 'objects' then common + %i[mc receipt]
              when 'combine' then common + %i[mc linker attempt_output]
              else raise NextCSUStartupCheck::CheckFailure,
                         "missing or invalid --mode: #{options[:mode].inspect}"
              end
    required.each do |key|
      raise NextCSUStartupCheck::CheckFailure,
            "missing --#{key.to_s.tr('_', '-')}" unless options[key]
    end
    FileUtils.mkdir_p(File.dirname(options.fetch(:stamp)))
    if options.fetch(:mode) == 'objects'
      NextCSUStartupCheck.validate_objects!(options)
    else
      NextCSUStartupCheck.validate_combine!(options)
    end
  rescue StandardError => error
    warn "libc/next/csu startup validation failed: #{error.message}"
    exit 1
  end
end
