#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage the original libc/next/csu startup assembly into build-tree-only LLVM
# Motorola syntax. The archived assembly and Makefile remain unchanged.
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'

module NextCSUAssembly
  class UnsupportedSyntax < StandardError; end

  SOURCE_DIRECTORY = 'libc-34.1/libc/next/csu'.freeze
  PINNED_INPUTS = {
    'Makefile' => '5a59a3de791e9e23e522d11f85e7b3f35e00a5ce9dd09f9876955d802ad5cef4',
    'crt0.s' => '8b8fd0ae871e6b43fc32b11b3cfe32db775d99d5cf978faa45c0caa02f59dde1',
    'init_shlibs.c' => '4ca99888f1bee0204d18ad9f15494a992c1031da257499e2167ee43adb159c74'
  }.freeze
  EXPECTED_RECIPE = [
    '@rm -f x.s',
    'cc -MD -E ${DEFS} ${DFLAGS} -DCRT0 -DASSEMBLER crt0.s > x.s',
    'as -o x.o x.s',
    'ld -X -r -o crt0.o x.o init_shlibs.o',
    'rm -f x.s x.o',
    'md -d -u Makedep crt0.d'
  ].freeze
  EXPECTED_INSTRUCTIONS = {
    'movl' => 11, 'subw' => 1, 'addql' => 1, 'asll' => 1, 'addl' => 1,
    'beq' => 3, 'jbsr' => 4, 'jsr' => 2, 'tstl' => 3, 'clrl' => 1, 'nop' => 1
  }.freeze
  EXPECTED_DIRECTIVES = {
    '.text' => 4, '.data' => 1, '.even' => 4, '.stabs' => 7, '.comm' => 4,
    '.long' => 3, '.globl' => 6, '.fvmlib_init0' => 1, '.fvmlib_init1' => 1
  }.freeze
  EXPECTED_GLOBALS = %w[
    _environ _NXArgc _NXArgv start __fvmlib_init0 __fvmlib_init1
  ].freeze
  GCRT0_INSTRUCTIONS = {
    'movl' => 13, 'subw' => 1, 'addql' => 1, 'asll' => 1, 'addl' => 1,
    'beq' => 3, 'jbsr' => 9, 'jsr' => 2, 'tstl' => 3, 'clrl' => 2,
    'nop' => 1, 'addqw' => 2, 'pea' => 1, 'link' => 1
  }.freeze
  GCRT0_DIRECTIVES = EXPECTED_DIRECTIVES.merge('.text' => 5, '.globl' => 7).freeze
  GCRT0_GLOBALS = (EXPECTED_GLOBALS + ['_exit']).sort.freeze
  GCRT0_PINNED_INPUTS = {
    'gmon.h' => '8f878c6e5397f8f97d4cf736602b7387c43e496416ccb9ac55c5ca58708f8d81'
  }.freeze
  GCRT0_RECIPE = {
    'gmoncrt0.o' => [
      '@rm -f x.s',
      'cc -E ${DEFS} ${DFLAGS} -DGCRT0 -DASSEMBLER crt0.s > x.s',
      'as -o x.o x.s',
      'ld -X -r -o gmoncrt0.o x.o',
      'rm -f x.s x.o'
    ],
    'gcrt0.o' => ['ld -X -r -o gcrt0.o gmoncrt0.o init_shlibs.o']
  }.freeze
  REGISTERS = %w[d0 a0 a6 sp].freeze
  SYMBOLS = %w[
    _NXArgc _NXArgv _environ _mach_init_routine __cthread_init_routine
    __objcInit __init_shlibs _main _exit _errno __fvmlib_init0 __fvmlib_init1
  ].freeze

  module_function

  def require_condition(condition, message)
    raise UnsupportedSyntax, message unless condition
  end

  def verify_makefile!(makefile)
    lines = makefile.lines
    rule = lines.index { |line| line.match?(/\Acrt0\.o:\s*/) }
    require_condition(rule, 'original csu Makefile is missing the crt0.o rule')
    actual = lines.drop(rule + 1).take_while do |line|
      line.start_with?("\t") || line.strip.empty?
    end.map(&:strip).reject(&:empty?)
    require_condition(actual == EXPECTED_RECIPE,
                      "historical crt0.o recipe changed: #{actual.inspect}")
    require_condition(makefile.match?(/^SRCS=\s+crt0\.s mon\.c init_shlibs\.c$/),
                      'historical csu source inventory changed')
    require_condition(makefile.match?(/^OBJS=\s+crt0\.o mcrt0\.o gcrt0\.o mon\.o init_shlibs\.o pscrt0\.o$/),
                      'historical csu object inventory changed')
    true
  end

  def verify_gcrt0_recipe!(makefile)
    verify_makefile!(makefile)
    GCRT0_RECIPE.each do |target, expected|
      lines = makefile.lines
      rule = lines.index { |line| line.match?(/\A#{Regexp.escape(target)}:\s*/) }
      require_condition(rule, "original csu Makefile is missing the #{target} rule")
      actual = lines.drop(rule + 1).take_while do |line|
        line.start_with?("\t") || line.strip.empty?
      end.map(&:strip).reject(&:empty?)
      require_condition(actual == expected,
                        "historical #{target} recipe changed: #{actual.inspect}")
    end
    true
  end

  def verify_inputs!(source_root, profile: :standard)
    root = File.realpath(source_root)
    source_dir = File.join(root, SOURCE_DIRECTORY)
    expected_inputs = PINNED_INPUTS.dup
    expected_inputs.merge!(GCRT0_PINNED_INPUTS) if profile == :gcrt0
    hashes = expected_inputs.to_h do |name, expected|
      path = File.join(source_dir, name)
      require_condition(File.file?(path), "missing original csu input: #{path}")
      actual = Digest::SHA256.file(path).hexdigest
      require_condition(actual == expected,
                        "original csu input hash changed for #{name}: expected #{expected}, got #{actual}")
      [name, { 'path' => path, 'sha256' => actual }]
    end
    makefile = File.read(File.join(source_dir, 'Makefile'))
    profile == :gcrt0 ? verify_gcrt0_recipe!(makefile) : verify_makefile!(makefile)
    hashes
  end

  def increment(counts, key)
    counts[key] = counts.fetch(key, 0) + 1
  end

  def parse_instruction(line, profile: :standard)
    mnemonic, operand_text = line.split(/\s+/, 2)
    operands = operand_text ? operand_text.split(',').map(&:strip) : []
    aliases = {
      'movl' => 'move.l', 'subw' => 'suba.w', 'addql' => 'addq.l',
      'addqw' => 'addq.w', 'asll' => 'asl.l', 'addl' => 'add.l', 'tstl' => 'tst.l',
      'clrl' => 'clr.l', 'jbsr' => 'bsr.l', 'link' => 'link.w'
    }
    translated_mnemonic = aliases.fetch(mnemonic, mnemonic)
    allowed_instructions = profile == :gcrt0 ? GCRT0_INSTRUCTIONS : EXPECTED_INSTRUCTIONS
    require_condition(allowed_instructions.key?(mnemonic),
                      "unsupported original startup instruction: #{line.inspect}")
    operand_count = if mnemonic == 'nop'
                      0
                    elsif %w[beq clrl jbsr jsr pea tstl].include?(mnemonic)
                      1
                    elsif mnemonic == 'link'
                      2
                    else
                      2
                    end
    require_condition(operands.length == operand_count,
                      "unexpected operand count in original startup instruction: #{line.inspect}")

    translated_operands = operands.map { |operand| translate_operand(operand) }
    if translated_mnemonic == 'add.l' && translated_operands.last == '%a0'
      translated_mnemonic = 'adda.l'
    end
    translated = translated_operands.empty? ? translated_mnemonic :
      "#{translated_mnemonic} #{translated_operands.join(', ')}"
    validate_instruction!(translated, profile: profile)
    translated
  end

  def translate_operand(operand)
    value = operand.strip
    if (match = value.match(/\A(#{REGISTERS.join('|')})@-\z/))
      return "-(%#{match[1]})"
    end
    if (match = value.match(/\A(#{REGISTERS.join('|')})@\+\z/))
      return "(%#{match[1]})+"
    end
    if (match = value.match(/\A(#{REGISTERS.join('|')})@\(([^()]*)\)\z/))
      return "#{match[2]}(%#{match[1]})"
    end
    if (match = value.match(/\A(#{REGISTERS.join('|')})@\z/))
      return "(%#{match[1]})"
    end
    value = value.gsub(/\b(#{REGISTERS.join('|')})\b/) { "%#{Regexp.last_match(1)}" }
    require_condition(!value.include?('@'),
                      "unsupported Motorola address syntax in startup operand: #{operand.inspect}")
    value
  end

  def validate_instruction!(line, profile: :standard)
    allowed = case line
              when 'move.l %sp, %a0',
                   'move.l (%a0)+, %d0',
                   'move.l %d0, (%sp)',
                   'move.l %d0, _NXArgc',
                   'move.l %a0, 4(%sp)',
                   'move.l %a0, _NXArgv',
                   'move.l %a0, 8(%sp)',
                   'move.l %a0, _environ',
                   'move.l %d0, -(%sp)',
                   'move.l 8(%a6), -(%sp)',
                   'move.l _mach_init_routine, %a0',
                   'move.l __cthread_init_routine, %a0',
                   'move.l %d0, (%sp)'
                true
              when 'suba.w #12, %sp', 'addq.l #1, %d0', 'asl.l #2, %d0',
                   'adda.l %d0, %a0', 'beq 1f', 'beq 1b',
                   'bsr.l __init_shlibs', 'bsr.l __objcInit',
                   'bsr.l _main', 'bsr.l _exit', 'jsr (%a0)',
                   'tst.l _mach_init_routine', 'tst.l __cthread_init_routine',
                   'tst.l __objcInit', 'clr.l _errno', 'nop'
                true
              when 'addq.w #8, %sp', 'addq.w #4, %sp',
                   'bsr.l _get_etext', 'bsr.l _monstartup',
                   'bsr.l _monitor', 'bsr.l __cleanup', 'bsr.l __exit',
                   'pea eprol', 'link.w %a6, #0', 'clr.l -(%sp)'
                profile == :gcrt0
              else
                false
              end
    require_condition(allowed, "unsupported translated startup instruction: #{line.inspect}")
  end

  def translate_with_stats(contents, verify_inventory: true, profile: :standard)
    require_condition(%i[standard gcrt0].include?(profile),
                      "unsupported original startup profile: #{profile.inspect}")
    expected_instructions = profile == :gcrt0 ? GCRT0_INSTRUCTIONS : EXPECTED_INSTRUCTIONS
    expected_directives = profile == :gcrt0 ? GCRT0_DIRECTIVES : EXPECTED_DIRECTIVES
    expected_globals = profile == :gcrt0 ? GCRT0_GLOBALS : EXPECTED_GLOBALS
    instructions = Hash.new(0)
    directives = Hash.new(0)
    globals = []
    stabs_removed = 0
    output = []
    current_section = nil

    contents.each_line do |original_line|
      line = original_line.sub(/\|[^\r\n]*/, '').strip
      next if line.empty?
      if line.start_with?('#')
        require_condition(line.match?(/\A#\s*(?:\d+|line\b)/),
                          "unsupported preprocessor output in startup source: #{line.inspect}")
        next
      end

      if line.start_with?('.stabs')
        increment(directives, '.stabs')
        stabs_removed += 1
        next
      end

      if (label = line.match(/\A((?:[A-Za-z_.$][A-Za-z0-9_.$]*|[0-9]+):)\s*(.*)\z/))
        output << label[1]
        line = label[2].strip
        next if line.empty?
      end

      if line.start_with?('.')
        directive = line.split(/\s+/, 2).first
        increment(directives, directive)
        case line
        when '.text', '.data'
          current_section = line
          output << line
        when '.even'
          output << (current_section == '.data' ? '.balign 4' : '.balign 2')
        when '.fvmlib_init0', '.fvmlib_init1'
          section = line.delete_prefix('.')
          current_section = line
          output << ".section __TEXT,__#{section}"
          output << '.balign 4'
        when /\A\.globl\s+([A-Za-z_.$][A-Za-z0-9_.$]*)\z/
          name = Regexp.last_match(1)
          require_condition(expected_globals.include?(name),
                            "unexpected global in original startup source: #{name}")
          globals << name
          output << ".globl #{name}"
        when /\A\.comm\s+([A-Za-z_.$][A-Za-z0-9_.$]*),\s*([1-9][0-9]*)\z/
          output << line
        when /\A\.long\s+0\z/
          output << line
        else
          raise UnsupportedSyntax, "unsupported original startup directive: #{line.inspect}"
        end
        next
      end

      mnemonic = line.split(/\s+/, 2).first
      increment(instructions, mnemonic)
      output << parse_instruction(line, profile: profile)
    end

    if verify_inventory
      require_condition(instructions.sort.to_h == expected_instructions.sort.to_h,
                        "original startup instruction inventory changed: #{instructions.sort.to_h.inspect}")
      require_condition(directives.sort.to_h == expected_directives.sort.to_h,
                        "original startup directive inventory changed: #{directives.sort.to_h.inspect}")
      require_condition(globals.sort == expected_globals.sort,
                        "original startup global inventory changed: #{globals.sort.inspect}")
      require_condition(stabs_removed == expected_directives.fetch('.stabs'),
                        "expected to remove #{expected_directives.fetch('.stabs')} obsolete .stabs records, removed #{stabs_removed}")
    end

    {
      'translated' => output.join("\n") + "\n",
      'instructions' => instructions.sort.to_h,
      'directives' => directives.sort.to_h,
      'globals' => globals.sort,
      'stabs_removed' => stabs_removed,
      'loadable_instruction_count' => instructions.values.sum
    }
  end

  def translate_preprocessed(contents, verify_inventory: true, profile: :standard)
    translate_with_stats(contents, verify_inventory: verify_inventory,
                         profile: profile).fetch('translated')
  end

  def prepare!(source_root:, preprocessed:, translated:, receipt:, toolchain:,
               profile: :standard)
    source_hashes = verify_inputs!(source_root, profile: profile)
    output_root = File.realpath(File.dirname(translated))
    allowed_root = File.realpath('/mnt/build/llvm')
    require_condition(output_root.start_with?("#{allowed_root}/"),
                      "translated assembly must be under #{allowed_root}: #{translated}")
    require_condition(File.file?(preprocessed), "missing preprocessed crt0.s: #{preprocessed}")
    stats = translate_with_stats(File.read(preprocessed), profile: profile)
    File.write(translated, stats.fetch('translated'))
    File.write(receipt, JSON.pretty_generate({
      'source_directory' => File.join(File.realpath(source_root), SOURCE_DIRECTORY),
      'source_inputs' => source_hashes,
      'preprocessed' => {
        'path' => File.realpath(preprocessed),
        'sha256' => Digest::SHA256.file(preprocessed).hexdigest,
        'defines' => profile == :gcrt0 ? %w[GCRT0 ASSEMBLER] : %w[CRT0 ASSEMBLER]
      },
      'output' => {
        'path' => File.realpath(translated),
        'sha256' => Digest::SHA256.file(translated).hexdigest
      },
      'toolchain' => File.realpath(toolchain),
      'adapter' => {
        'profile' => profile.to_s,
        'stabs_removed' => stats.fetch('stabs_removed'),
        'loadable_instruction_count' => stats.fetch('loadable_instruction_count'),
        'instructions' => stats.fetch('instructions'),
        'directives' => stats.fetch('directives')
      }
    }) + "\n")
    puts "staged original crt0.s: #{stats.fetch('loadable_instruction_count')} instructions, stripped #{stats.fetch('stabs_removed')} .stabs records"
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    options = {}
    OptionParser.new do |parser|
      parser.banner = 'prepare-libc-csu-asm.rb --source-root DIR --preprocessed FILE --translated FILE --receipt FILE --toolchain DIR'
      parser.on('--source-root DIR') { |value| options[:source_root] = value }
      parser.on('--preprocessed FILE') { |value| options[:preprocessed] = value }
      parser.on('--translated FILE') { |value| options[:translated] = value }
      parser.on('--receipt FILE') { |value| options[:receipt] = value }
      parser.on('--toolchain DIR') { |value| options[:toolchain] = value }
      parser.on('--profile NAME', %w[standard gcrt0]) do |value|
        options[:profile] = value.to_sym
      end
    end.parse!
    %i[source_root preprocessed translated receipt toolchain].each do |key|
      raise NextCSUAssembly::UnsupportedSyntax, "missing --#{key.to_s.tr('_', '-')}" unless options[key]
    end
    NextCSUAssembly.prepare!(**options)
  rescue StandardError => error
    warn "libc/next/csu assembly staging failed: #{error.message}"
    exit 1
  end
end
