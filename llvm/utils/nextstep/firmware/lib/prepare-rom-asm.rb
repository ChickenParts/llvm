#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require_relative 'prepare-standalone-c'
require_relative 'prepare-standalone-asm'

module NextROMAssembly
  module_function

  SOURCE_SHA256 = 'f39cd8abbe403ba7e9c102b5d09be926c489e390c41274f9bc89fba2c494ce9a'.freeze
  HEADERS = {
    'next/cframe.h' => 'cc4065a7e3c0480cfff5a7392e2a383fbe7823b5674b2b0268c858ffe4ac3438',
    'sys/features.h' => '9352588df7ab97e4f46e6d3177f39edf401b9524e4845365f7595a193349be4f'
  }.freeze
  GLOBALS = %w[_abs _bcmp _bcopy _bzero _index _strcat _strcmp _strcpy _strlen _strncmp _strncpy].freeze
  OPCODES = {
    'addl' => 2, 'addql' => 1, 'andl' => 11, 'beq' => 12, 'bge' => 1,
    'bhi' => 1, 'ble' => 8, 'blt' => 2, 'bne' => 17, 'bpl' => 1,
    'bra' => 11, 'clrb' => 3, 'clrl' => 2, 'cmpb' => 3, 'cmpl' => 9,
    'cmpmb' => 2, 'cmpml' => 2, 'dbne' => 4, 'dbra' => 12, 'eorl' => 3,
    'extbl' => 4, 'lsrl' => 4, 'movb' => 12, 'moveq' => 7, 'movl' => 59,
    'negl' => 1, 'rts' => 17, 'subl' => 13, 'subql' => 13, 'subqw' => 1,
    'subw' => 2, 'tstb' => 5
  }.freeze

  def strip_sun_comments(source)
    source.lines.map do |line|
      quote = nil
      escaped = false
      boundary = nil
      line.each_char.with_index do |char, index|
        if quote
          if escaped
            escaped = false
          elsif char == '\\'
            escaped = true
          elsif char == quote
            quote = nil
          end
        elsif char == '"' || char == "'"
          quote = char
        elsif char == '|'
          boundary = index
          break
        end
      end
      boundary ? line[0...boundary] + "\n" : line
    end.join
  end

  def translate(source)
    assembler = NextStandaloneAssembly
    statements = assembler.collect_statements(strip_sun_comments(source))
    constants, labels, globals, numeric_labels, = assembler.collect_layout(
      statements, 'subr/libc.s', verify_expected_globals: false)
    raise ArgumentError, 'ROM libc globals changed' unless globals.sort == GLOBALS
    raise ArgumentError, 'unexpected ROM libc constants' unless constants.empty?
    instructions = Hash.new(0)
    output = statements.each_with_index.flat_map do |statement, index|
      _, body = assembler.split_label(statement)
      instructions[body.split.first] += 1 unless body.empty? || body.start_with?('.')
      assembler.translate_statement(statement, index, constants, labels, globals, [], numeric_labels)
    end
    raise ArgumentError, 'ROM libc instruction inventory changed' unless instructions == OPCODES
    {translated: output.join("\n") + "\n", instructions: instructions, globals: globals.sort}
  end

  def prepare(rom_root:, mach_root:, source:, preprocessed:, output:, provenance:)
    root = File.realpath(rom_root)
    original = File.realpath(source)
    raise ArgumentError, 'unsupported ROM assembly source' unless original == File.join(root, 'subr/libc.s')
    raise ArgumentError, 'original ROM libc changed' unless Digest::SHA256.file(original).hexdigest == SOURCE_SHA256
    mach = File.realpath(mach_root)
    HEADERS.each do |relative, expected|
      raise ArgumentError, "original ROM assembly header changed: #{relative}" unless
        Digest::SHA256.file(File.join(mach, relative)).hexdigest == expected
    end
    destination = NextStandaloneC.output_path(output, root, 'translated ROM assembly')
    receipt = NextStandaloneC.output_path(provenance, root, 'ROM assembly provenance')
    input = File.realpath(preprocessed)
    raise ArgumentError, 'assembly outputs overlap inputs or each other' unless
      [destination, receipt, input, original].uniq.size == 4
    result = translate(File.read(input))
    FileUtils.mkdir_p(File.dirname(destination))
    FileUtils.mkdir_p(File.dirname(receipt))
    File.write(destination, result.fetch(:translated))
    File.write(receipt, JSON.pretty_generate({source: original, source_sha256: SOURCE_SHA256,
      original_mach_header_sha256: HEADERS,
      preprocessed_sha256: Digest::SHA256.file(input).hexdigest,
      translated_sha256: Digest::SHA256.file(destination).hexdigest,
      instructions: result.fetch(:instructions), globals: result.fetch(:globals),
      guest_execution: 'not checked'}) + "\n")
  end
end

if $PROGRAM_NAME == __FILE__
  options = {}
  OptionParser.new do |parser|
    %i[rom_root mach_root source preprocessed output provenance].each do |name|
      parser.on("--#{name.to_s.tr('_', '-')} PATH") { |value| options[name] = value }
    end
  end.parse!
  begin
    NextROMAssembly.prepare(**options)
  rescue StandardError => error
    warn "prepare-rom-asm: #{error.message}"
    exit 1
  end
end
