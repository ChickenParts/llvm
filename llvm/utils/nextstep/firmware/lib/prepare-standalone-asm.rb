#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage the three historical NeXTMach standalone assembly units for LLVM MC.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'

module NextStandaloneAssembly
  module_function

  OUTPUT_ROOT = '/mnt/build/llvm'.freeze
  SUPPORTED_UNITS = %w[stand/sacrt0.s stand/misc.s next/libc.s].freeze
  INPUT_HASHES = {
    'stand/Makefile' => 'a9457c7741c6f65f496c4290f7d32c6d4da4e10f253abe71f0174599e0d6234a',
    'stand/sacrt0.s' => '78a9efccf74bece3256ca5c5c9b71a69ba338201d24f478cffa4d45f16838172',
    'stand/misc.s' => '92c02562fb07fc58ee9cfc668eda0f39c34354911c65d496f127441acedba611',
    'next/libc.s' => 'd7668b5491b09b53469f43596edb20f8cb66c93fbef89c609f0b141263988ea5',
    'next/cframe.h' => 'cc4065a7e3c0480cfff5a7392e2a383fbe7823b5674b2b0268c858ffe4ac3438',
    'next/trap.h' => '26e29d81960dfa2a049c50210916d93fb8f4763a68e8de2a5eff3a3a3a35aad7',
    'sys/features.h' => '9352588df7ab97e4f46e6d3177f39edf401b9524e4845365f7595a193349be4f'
  }.freeze
  EXPECTED_GLOBALS = {
    'stand/sacrt0.s' => %w[
      _entry _realentry _setvbr _getvbr __trap __kresume _setjmp _longjmp
      _next_monstart _getsp __runit _restore_mg __monsp __monfp
    ].freeze,
    'stand/misc.s' => %w[_curipl].freeze,
    'next/libc.s' => %w[
      _abs _bcmp _memmove _bcopy _bytecopy _bzero _ffs _msb _index _strncpy
      _strcat _strcmp _strcpy _strncmp _strlen
    ].freeze
  }.freeze
  EXPECTED_INSTRUCTION_COUNTS = {
    'stand/sacrt0.s' => 66,
    'stand/misc.s' => 4,
    'next/libc.s' => 286
  }.freeze
  EXPECTED_DATA_BYTES = {
    'stand/sacrt0.s' => 15,
    'stand/misc.s' => 0,
    'next/libc.s' => 272
  }.freeze
  EXPECTED_EXTERNALS = {
    'stand/sacrt0.s' => %w[
      __DATA__end __DATA__bss__begin _sainit _kdbg _main _exit _openfirst
      _trap _client_running _client_pcb
    ].freeze,
    'stand/misc.s' => [].freeze,
    'next/libc.s' => [].freeze
  }.freeze
  EXPECTED_DEPENDENCIES = {
    'stand/sacrt0.s' => %w[
      stand/sacrt0.s next/trap.h next/cframe.h sys/features.h
    ].freeze,
    'stand/misc.s' => %w[stand/misc.s next/cframe.h sys/features.h].freeze,
    'next/libc.s' => %w[next/libc.s next/cframe.h sys/features.h].freeze
  }.freeze
  ASSEMBLER_DEFINE = {
    'stand/sacrt0.s' => false,
    'stand/misc.s' => true,
    'next/libc.s' => true
  }.freeze
  EXPECTED_OPCODE_COUNTS = {
    'stand/sacrt0.s' => {
      'movl' => 34, 'addl' => 4, 'movc' => 5, 'jsr' => 5, 'pea' => 1,
      'addql' => 2, 'rts' => 7, 'clrw' => 1, 'moveml' => 4, 'rte' => 1,
      'clrl' => 1, 'jra' => 1
    }.freeze,
    'stand/misc.s' => {'movw' => 1, 'lsrl' => 1, 'andl' => 1, 'rts' => 1}.freeze,
    'next/libc.s' => {
      'movl' => 66, 'bpl' => 1, 'negl' => 6, 'rts' => 20, 'cmpl' => 3,
      'ble' => 2, 'eorl' => 1, 'andl' => 12, 'bne' => 20, 'subl' => 8,
      'beq' => 7, 'subql' => 10, 'cmpmb' => 2, 'dbne' => 4, 'lsrl' => 6,
      'cmpml' => 2, 'bra' => 4, 'moveq' => 11, 'jle' => 2, 'jhi' => 1,
      'jeq' => 7, 'jra' => 3, 'movb' => 13, 'dbeq' => 3, 'addl' => 9,
      'jmp' => 3, 'jge' => 3, 'btst' => 6, 'movw' => 2, 'dbra' => 1,
      'clrb' => 3, 'clrl' => 8, 'clrw' => 1, 'tstw' => 1, 'swap' => 1,
      'tstb' => 9, 'lea' => 2, 'addb' => 2, 'roll' => 4, 'cmpw' => 1,
      'blt' => 3, 'addql' => 2, 'cmpb' => 3, 'subw' => 2, 'bge' => 1,
      'subqw' => 1, 'extbl' => 4
    }.freeze
  }.freeze

  class UnsupportedSyntax < StandardError; end

  class IntegerExpression
    def initialize(source)
      @tokens = source.scan(/0[xX][0-9a-fA-F]+|[0-9]+|[()+*\-]/)
      compact = source.gsub(/\s+/, '')
      raise UnsupportedSyntax, "unsupported numeric expression: #{source.inspect}" unless
        @tokens.join == compact
      @index = 0
    end

    def evaluate
      value = sum
      raise UnsupportedSyntax, 'trailing tokens in numeric expression' unless @index == @tokens.length
      value
    end

    private

    def peek
      @tokens[@index]
    end

    def take
      token = peek
      @index += 1
      token
    end

    def sum
      value = product
      while ['+', '-'].include?(peek)
        operator = take
        other = product
        value = operator == '+' ? value + other : value - other
      end
      value
    end

    def product
      value = unary
      while peek == '*'
        take
        value *= unary
      end
      value
    end

    def unary
      return unary if peek == '+' && take
      return -unary if peek == '-' && take

      atom
    end

    def atom
      token = take
      raise UnsupportedSyntax, 'incomplete numeric expression' unless token
      if token == '('
        value = sum
        raise UnsupportedSyntax, 'unclosed numeric expression' unless take == ')'
        value
      elsif token.match?(/\A0[xX]/)
        Integer(token, 16)
      elsif token.match?(/\A[0-9]+\z/)
        Integer(token, 10)
      else
        raise UnsupportedSyntax, "invalid numeric expression token: #{token.inspect}"
      end
    end
  end

  REGISTER = /\A(?:d[0-7]|a[0-7]|sp|pc|sr|usp|vbr)\z/.freeze
  ADDRESS_REGISTER = /\A(?:a[0-7]|sp)\z/.freeze
  SYMBOL = /\A[A-Za-z_.$][A-Za-z0-9_.$]*\z/.freeze
  LABEL = /\A(?:[A-Za-z_.$][A-Za-z0-9_.$]*|[0-9]+)\z/.freeze
  FULL_REGISTER_LIST = '%d0-%d7/%a0-%a7'.freeze
  OPCODE_ALIASES = {
    'movb' => 'move.b', 'movw' => 'move.w', 'movl' => 'move.l',
    'moveml' => 'movem.l', 'movc' => 'movec',
    'addb' => 'add.b', 'addl' => 'add.l', 'addql' => 'addq.l',
    'addqw' => 'addq.w', 'andl' => 'and.l', 'cmpb' => 'cmp.b',
    'cmpl' => 'cmp.l', 'cmpw' => 'cmp.w', 'cmpmb' => 'cmpm.b',
    'cmpml' => 'cmpm.l', 'clrb' => 'clr.b', 'clrl' => 'clr.l',
    'clrw' => 'clr.w', 'eorl' => 'eor.l', 'extbl' => 'extb.l',
    'lsrl' => 'lsr.l', 'negl' => 'neg.l', 'roll' => 'rol.l',
    'subl' => 'sub.l', 'subql' => 'subq.l', 'subqw' => 'subq.w',
    'subw' => 'sub.w', 'tstb' => 'tst.b', 'tstw' => 'tst.w',
    'jcc' => 'bcc', 'jra' => 'bra', 'jeq' => 'beq', 'jge' => 'bge',
    'jhi' => 'bhi', 'jle' => 'ble'
  }.freeze
  SUPPORTED_OPCODES = %w[
    move.b move.w move.l movem.l movec moveq add.b add.l addq.l addq.w
    adda.l and.l cmp.b cmp.l cmp.w cmpi.b cmpi.l cmpi.w cmpm.b cmpm.l cmpa.l clr.b clr.l clr.w
    btst dbne dbeq dbra eor.l extb.l jmp jsr lea lsr.l neg.l pea rol.l rts rte
    sub.l suba.w subq.l subq.w sub.w swap tst.b tst.w and.l bcc beq bge
    bgt bhi ble blt bne bpl bra
  ].freeze
  ADDRESS_ARITHMETIC = {
    'add.l' => 'adda.l', 'addq.l' => 'adda.l', 'addq.w' => 'adda.l',
    'sub.l' => 'suba.l', 'sub.w' => 'suba.w', 'subq.l' => 'suba.l',
    'subq.w' => 'suba.l', 'cmp.l' => 'cmpa.l', 'cmp.w' => 'cmpa.w'
  }.freeze
  EXTERNALS = EXPECTED_EXTERNALS.values.flatten.uniq.freeze

  def require_condition(condition, message)
    raise UnsupportedSyntax, message unless condition
  end

  def inside?(path, parent)
    path == parent || path.start_with?(parent + File::SEPARATOR)
  end

  def split_delimited(source, delimiter)
    values = []
    start = 0
    depth = 0
    quote = nil
    escaped = false
    source.each_char.with_index do |character, index|
      if quote
        if escaped
          escaped = false
        elsif character == '\\'
          escaped = true
        elsif character == quote
          quote = nil
        end
      elsif character == '"' || character == "'"
        quote = character
      elsif character == '('
        depth += 1
      elsif character == ')'
        depth -= 1
        require_condition(depth >= 0, "unbalanced parentheses: #{source.inspect}")
      elsif character == delimiter && depth.zero?
        values << source[start...index].strip
        start = index + 1
      end
    end
    require_condition(depth.zero? && quote.nil?, "unterminated expression or string: #{source.inspect}")
    values << source[start..].to_s.strip
    values
  end

  def strip_line_marker(line)
    return true if line.match?(/\A\s*#\s*(?:[0-9]+|line\b)/)
    require_condition(!line.match?(/\A\s*#/), "unrecognized preprocessor output line: #{line.inspect}")
    false
  end

  def collect_statements(source)
    source.lines.flat_map do |line|
      next [] if strip_line_marker(line)

      split_delimited(line.chomp, ';').reject(&:empty?)
    end
  end

  def split_label(statement)
    match = statement.match(/\A\s*((?:[A-Za-z_.$][A-Za-z0-9_.$]*|[0-9]+)):\s*(.*)\z/)
    match ? [match[1], match[2].strip] : [nil, statement.strip]
  end

  def scan_identifiers(expression)
    expression.scan(/[A-Za-z_.$][A-Za-z0-9_.$]*/)
  end

  def expand_constants(expression, constants)
    expression.gsub(/[A-Za-z_.$][A-Za-z0-9_.$]*/) do |identifier|
      constants.key?(identifier) ? constants.fetch(identifier).to_s : identifier
    end
  end

  def normalized_expression(expression, constants, known_symbols)
    expanded = expand_constants(expression.strip, constants).gsub(/\s+/, '')
    require_condition(expanded.match?(/\A[A-Za-z0-9_.$()+*\-]+\z/),
                      "unsupported assembler expression: #{expression.inspect}")
    scan_identifiers(expanded).each do |identifier|
      require_condition(known_symbols.include?(identifier),
                        "unknown assembler symbol: #{identifier}")
    end
    if scan_identifiers(expanded).empty?
      IntegerExpression.new(expanded).evaluate.to_s
    else
      expanded
    end
  end

  def constant_expression(expression, constants)
    expanded = expand_constants(expression.strip, constants).gsub(/\s+/, '')
    require_condition(expanded.match?(/\A[0-9a-fA-FxX()+*\-]+\z/),
                      "unknown or unsupported assembler constant: #{expression.inspect}")
    IntegerExpression.new(expanded).evaluate
  end

  def collect_layout(statements, source_name, verify_expected_globals:)
    constants = {}
    labels = []
    globals = []
    numeric_labels = Hash.new { |hash, key| hash[key] = [] }
    statement_locations = []

    statements.each_with_index do |original, index|
      label, body = split_label(original)
      if label
        if label.match?(/\A[0-9]+\z/)
          numeric_labels[label] << index
        else
          require_condition(!labels.include?(label), "duplicate assembler label: #{label}")
          labels << label
        end
      end
      statement_locations << [index, body]
      next if body.empty?

      if (assignment = body.match(/\A([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.+)\z/))
        name = assignment[1]
        require_condition(!constants.key?(name), "duplicate assembler constant: #{name}")
        constants[name] = constant_expression(assignment[2], constants)
      elsif body.start_with?('.globl ')
        symbol = body.delete_prefix('.globl ').strip
        require_condition(SYMBOL.match?(symbol), "invalid global symbol: #{symbol.inspect}")
        require_condition(!globals.include?(symbol), "duplicate global symbol: #{symbol}")
        globals << symbol
      end
    end

    if verify_expected_globals
      expected = EXPECTED_GLOBALS.fetch(source_name)
      require_condition(globals.sort == expected.sort,
                        "global symbol set changed for #{source_name}: #{globals.sort.inspect}")
    end
    globals.each do |symbol|
      require_condition(labels.include?(symbol), "global symbol has no label: #{symbol}")
    end
    [constants, labels, globals, numeric_labels, statement_locations]
  end

  def normalize_symbol(value, constants, labels, globals, externals)
    known = (labels + globals + externals + constants.keys).uniq
    normalized_expression(value, constants, known)
  end

  def translate_register(token)
    require_condition(REGISTER.match?(token), "unsupported 68k register: #{token.inspect}")
    "%#{token}"
  end

  def normalize_indirect_operand(value, constants, labels, globals, externals)
    if (match = value.match(/\A(a[0-7]|sp|d[0-7])@(-|\+)\z/))
      base = match[1]
      require_condition(ADDRESS_REGISTER.match?(base),
                        "unsupported pre/postincrement base register: #{base}")
      return match[2] == '-' ? "-(%#{base})" : "(%#{base})+"
    end
    if (match = value.match(/\A(a[0-7]|sp|pc)@\((.*)\)\z/))
      base = match[1]
      parts = split_delimited(match[2], ',')
      if parts.length == 2
        require_condition(base == 'pc' && parts[1].match?(/\A[ad][0-7]\z/),
                          "unsupported indexed Motorola operand: #{value.inspect}")
        displacement = constant_expression(parts[0], constants)
        return "(#{displacement}, %pc, %#{parts[1]})"
      end
      require_condition(parts.length == 1, "unsupported indirect operand: #{value.inspect}")
      displacement = constant_expression(parts[0], constants)
      return "#{displacement}(%#{base})"
    end
    if (match = value.match(/\A(a[0-7]|sp|pc)@\z/))
      return "(%#{match[1]})"
    end
    nil
  end

  def translate_operand(value, constants, labels, globals, externals)
    operand = value.strip
    return operand if operand.match?(/\A[0-9]+[fb]\z/)
    if operand.start_with?('#')
      expression = operand.delete_prefix('#').strip
      begin
        return "##{constant_expression(expression, constants)}"
      rescue UnsupportedSyntax
        return "##{normalize_symbol(expression, constants, labels, globals, externals)}"
      end
    end
    indirect = normalize_indirect_operand(operand, constants, labels, globals, externals)
    return indirect if indirect
    return translate_register(operand) if REGISTER.match?(operand)
    require_condition(!operand.include?('@'), "unsupported Motorola operand: #{operand.inspect}")
    normalize_symbol(operand, constants, labels, globals, externals)
  end

  def movem_register_list(mask_expression, constants)
    mask = constant_expression(mask_expression, constants)
    require_condition(mask == 0xffff,
                      "unsupported standalone MOVEM register mask: #{mask_expression.inspect}")
    FULL_REGISTER_LIST
  end

  def translate_movem(operands, constants, labels, globals, externals)
    require_condition(operands.length == 2, 'MOVEM requires two operands')
    first, second = operands
    if first.strip.start_with?('#')
      list = movem_register_list(first.strip.delete_prefix('#'), constants)
      destination = translate_operand(second, constants, labels, globals, externals)
      "movem.l #{list}, #{destination}"
    elsif second.strip.start_with?('#')
      list = movem_register_list(second.strip.delete_prefix('#'), constants)
      source = translate_operand(first, constants, labels, globals, externals)
      "movem.l #{source}, #{list}"
    else
      raise UnsupportedSyntax, 'standalone MOVEM requires an explicit recognized register mask'
    end
  end

  def translate_directive(body, constants, labels, globals, externals)
    case body
    when '.text', '.data'
      body
    when /\A\.globl\s+(.+)\z/
      symbol = Regexp.last_match(1).strip
      require_condition(SYMBOL.match?(symbol) && globals.include?(symbol),
                        "unsupported global directive: #{body.inspect}")
      ".globl #{symbol}"
    when /\A\.long\s+(.+)\z/
      values = split_delimited(Regexp.last_match(1), ',')
      require_condition(!values.empty?, 'empty .long directive')
      ".long #{values.map { |value| normalize_symbol(value, constants, labels, globals, externals) }.join(', ')}"
    when /\A\.byte\s+(.+)\z/
      values = split_delimited(Regexp.last_match(1), ',')
      require_condition(!values.empty?, 'empty .byte directive')
      normalized = values.map do |value|
        number = constant_expression(value, constants)
        require_condition(number.between?(-128, 255), "byte value is out of range: #{value.inspect}")
        value.strip
      end
      ".byte #{normalized.join(', ')}"
    when /\A\.asciz\s+("(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*')\z/
      body
    else
      raise UnsupportedSyntax, "unsupported assembler directive: #{body.inspect}"
    end
  end

  def validate_numeric_branch_target!(target, index, numeric_labels)
    match = target.match(/\A([0-9]+)([fb])\z/)
    return unless match

    definitions = numeric_labels.fetch(match[1], [])
    found = match[2] == 'b' ? definitions.any? { |definition| definition < index } :
      definitions.any? { |definition| definition > index }
    require_condition(found, "unresolved numeric local branch target: #{target}")
  end

  def translate_instruction(body, index, constants, labels, globals, externals, numeric_labels)
    mnemonic, raw_operands = body.split(/\s+/, 2)
    require_condition(mnemonic && SUPPORTED_OPCODES.include?(OPCODE_ALIASES.fetch(mnemonic, mnemonic)),
                      "unsupported assembler instruction: #{body.inspect}")
    source_mnemonic = mnemonic
    mnemonic = OPCODE_ALIASES.fetch(mnemonic, mnemonic)
    raw_operands ||= ''
    operands = raw_operands.empty? ? [] : split_delimited(raw_operands, ',')

    # The historical Sun assembler's JRA accepts an address indirect operand
    # as an unconditional absolute jump; LLVM's BRA accepts only a displacement.
    # Keep JRA's label form as BRA and map only the original indirect form to JMP.
    if source_mnemonic == 'jra' && operands == ['a0@']
      mnemonic = 'jmp'
    end

    if %w[cmp.b cmp.l cmp.w].include?(mnemonic) && operands.first&.start_with?('#')
      mnemonic = mnemonic.sub('cmp.', 'cmpi.')
    end

    return translate_movem(operands, constants, labels, globals, externals) if mnemonic == 'movem.l'

    translated = operands.map do |operand|
      translate_operand(operand, constants, labels, globals, externals)
    end
    if translated.length == 2 && ADDRESS_ARITHMETIC.key?(mnemonic) &&
       translated[1].match?(/\A%(?:a[0-7]|sp)\z/)
      mnemonic = ADDRESS_ARITHMETIC.fetch(mnemonic)
    end
    if mnemonic == 'movec'
      require_condition(translated.length == 2 &&
        ((translated[0] == '%vbr' && translated[1].match?(/\A%[da][0-7]\z/)) ||
         (translated[0].match?(/\A%[da][0-7]\z/) && translated[1] == '%vbr')),
        "unsupported MOVEC control-register form: #{body.inspect}")
    end
    if %w[bcc beq bge bgt bhi ble blt bne bpl bra dbne dbeq dbra].include?(mnemonic)
      target = translated.last
      validate_numeric_branch_target!(target, index, numeric_labels)
    end
    if mnemonic == 'jmp'
      require_condition(translated == ['(0, %pc, %d1)'] || translated == ['(%a0)'],
                        "unsupported computed jump form: #{body.inspect}")
    end
    require_condition(!translated.empty? || %w[rts rte].include?(mnemonic),
                      "missing assembler operands: #{body.inspect}")
    "#{mnemonic} #{translated.join(', ')}".strip
  end

  def translate_statement(original, index, constants, labels, globals, externals, numeric_labels)
    label, body = split_label(original)
    output = []
    output << "#{label}:" if label
    return output if body.empty?
    if (assignment = body.match(/\A([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.+)\z/))
      output << ".set #{assignment[1]}, #{constant_expression(assignment[2], constants)}"
      return output
    end
    if body.start_with?('.')
      output << translate_directive(body, constants, labels, globals, externals)
      return output
    end
    output << translate_instruction(body, index, constants, labels, globals, externals,
                                    numeric_labels)
    output
  end

  def translate_with_stats(source, source_name:, verify_inventory: true)
    require_condition(SUPPORTED_UNITS.include?(source_name),
                      "unsupported original standalone source unit: #{source_name.inspect}")
    statements = collect_statements(source)
    constants, labels, globals, numeric_labels, = collect_layout(
      statements, source_name, verify_expected_globals: verify_inventory
    )
    externals = EXPECTED_EXTERNALS.fetch(source_name)
    instructions = Hash.new(0)
    directive_counts = Hash.new(0)
    data_bytes = 0
    output = []

    statements.each_with_index do |statement, index|
      label, body = split_label(statement)
      if body.empty?
        output.concat(translate_statement(statement, index, constants, labels,
                                          globals, externals, numeric_labels)) if label
        next
      end
      if body.match?(/\A[A-Za-z_][A-Za-z0-9_]*\s*=/)
        directive_counts['.set'] += 1
        output.concat(translate_statement(statement, index, constants, labels,
                                          globals, externals, numeric_labels))
        next
      end
      if body.start_with?('.')
        directive = body.split(/\s+/, 2).first
        directive_counts[directive] += 1
        if directive == '.byte'
          data_bytes += split_delimited(body.delete_prefix('.byte').strip, ',').length
        elsif directive == '.long'
          data_bytes += 4 * split_delimited(body.delete_prefix('.long').strip, ',').length
        elsif directive == '.asciz'
          literal = body.delete_prefix('.asciz').strip
          data_bytes += literal[1...-1].gsub(/\\./) { |escape| escape == '\\0' ? "\0" : escape[-1] }.bytesize + 1
        end
      else
        source_mnemonic = body.split(/\s+/, 2).first
        instructions[source_mnemonic] += 1
      end
      output.concat(translate_statement(statement, index, constants, labels,
                                        globals, externals, numeric_labels))
    end
    if verify_inventory
      require_condition(instructions == EXPECTED_OPCODE_COUNTS.fetch(source_name),
                        "instruction inventory changed for #{source_name}: #{instructions.sort.to_h.inspect}")
      require_condition(instructions.values.sum == EXPECTED_INSTRUCTION_COUNTS.fetch(source_name),
                        "instruction count changed for #{source_name}")
      require_condition(data_bytes == EXPECTED_DATA_BYTES.fetch(source_name),
                        "assembly data size changed for #{source_name}: #{data_bytes}")
    end
    {
      translated: output.join("\n") + "\n",
      instructions: instructions.sort.to_h,
      instruction_count: instructions.values.sum,
      labels: labels.sort,
      globals: globals.sort,
      directive_counts: directive_counts.sort.to_h,
      data_bytes: data_bytes,
      constants: constants.sort.to_h
    }
  end

  def translate_preprocessed(source, source_name:, verify_inventory: true)
    translate_with_stats(source, source_name: source_name,
                         verify_inventory: verify_inventory).fetch(:translated)
  end

  def extract_make_recipe(makefile, rule_name)
    lines = makefile.lines
    index = lines.index { |line| line.match?(/\A#{Regexp.escape(rule_name)}:\s*/) }
    raise UnsupportedSyntax, "historical standalone Makefile is missing #{rule_name}" unless index

    lines.drop(index + 1).take_while do |line|
      line.start_with?("\t") || line.strip.empty?
    end.map(&:strip).reject(&:empty?)
  end

  def verify_historical_recipe!(makefile)
    expected = {
      'sacrt0.o' => [
        '${CC} -E ${COPTS} sacrt0.s >xx.s', '${AS} xx.s -o sacrt0.o', 'rm -f xx.s'
      ],
      'misc.o' => [
        '${CC} -E ${COPTS} -DASSEMBLER misc.s >xx.s', '${AS} xx.s -o misc.o', 'rm -f xx.s'
      ],
      'libc.o' => [
        '${CC} -E ${COPTS} -DASSEMBLER ../next/libc.s >xx.s', '${AS} xx.s -o libc.o',
        'rm -f xx.s'
      ]
    }
    expected.each do |name, recipe|
      actual = extract_make_recipe(makefile, name)
      require_condition(actual == recipe,
                        "historical #{name} recipe changed: #{actual.inspect}")
    end
    require_condition(makefile.match?(/^COPTS=\s+\$\{INCPATH\} -DSUN_NFS -DSTANDALONE -bsd -DMONITOR$/),
                      'historical standalone preprocessor defines changed')
    require_condition(makefile.match?(/^INCPATH=\s+-I\.\. -I\.\.\/mon$/),
                      'historical standalone include search paths changed')
    true
  end

  def verify_dependencies!(depfile, work_dir, expected)
    normalized = File.read(depfile).gsub(/\\\r?\n/, ' ')
    body = normalized.split(':', 2).fetch(1)
    actual = body.split.map { |path| File.expand_path(path, work_dir) }.sort
    expected_paths = expected.map { |path| File.expand_path(path) }.sort
    require_condition(actual == expected_paths,
                      "preprocessor dependencies changed: #{(actual - expected_paths) + (expected_paths - actual)}")
  end

  def run_command(command, chdir:, label:)
    stdout, stderr, status = Open3.capture3(*command, chdir: chdir)
    $stderr.write(stderr) unless stderr.empty?
    $stdout.write(stdout) unless stdout.empty?
    raise UnsupportedSyntax, "#{label} failed (#{status.exitstatus}): #{command.join(' ')}" unless status.success?

    stdout
  end

  def preprocessor_command(clang, sysroot, source_name, source_path,
                           preprocessed_path, depfile)
    flags = [
      clang, '--target=m68k-next-nextstep', "--sysroot=#{sysroot}", '-mcpu=M68040',
      '-MD', '-E', '-I..', '-I../mon', '-DSUN_NFS', '-DSTANDALONE',
      '-DMONITOR', '-MF', depfile, '-o', preprocessed_path
    ]
    flags << '-DASSEMBLER' if ASSEMBLER_DEFINE.fetch(source_name)
    relative_source = source_name == 'next/libc.s' ? '../next/libc.s' : File.basename(source_name)
    flags << relative_source
    flags
  end

  def verify_input_hashes!(mach_root, relatives: INPUT_HASHES.keys)
    relatives.uniq.to_h do |relative|
      expected = INPUT_HASHES.fetch(relative) do
        raise UnsupportedSyntax, "no source fingerprint configured for #{relative}"
      end
      path = File.join(mach_root, relative)
      require_condition(File.file?(path), "missing fingerprinted standalone input: #{path}")
      actual = Digest::SHA256.file(path).hexdigest
      require_condition(actual == expected,
                        "fingerprinted standalone input changed: #{relative} (#{actual})")
      [path, actual]
    end
  end

  def check_output_path!(path, read_only_inputs)
    requested = File.expand_path(path)
    allowed = File.realpath(OUTPUT_ROOT)
    require_condition(inside?(requested, allowed),
                      "standalone outputs must stay below #{allowed}")
    ancestor = requested
    until File.exist?(ancestor)
      require_condition(!File.symlink?(ancestor),
                        "standalone output path contains a dangling symlink: #{ancestor}")
      parent = File.dirname(ancestor)
      require_condition(parent != ancestor, 'standalone output has no existing ancestor')
      ancestor = parent
    end
    require_condition(File.directory?(ancestor),
                      "standalone output parent is not a directory: #{ancestor}")
    resolved_ancestor = File.realpath(ancestor)
    relative_suffix = Pathname.new(requested).relative_path_from(Pathname.new(ancestor)).to_s
    candidate = relative_suffix == '.' ? resolved_ancestor :
      File.expand_path(relative_suffix, resolved_ancestor)
    validate_output_candidate!(candidate, allowed, read_only_inputs)

    FileUtils.mkdir_p(requested)
    output = File.realpath(requested)
    validate_output_candidate!(output, allowed, read_only_inputs)
    output
  end

  def validate_output_candidate!(candidate, allowed, read_only_inputs)
    require_condition(inside?(candidate, allowed),
                      "resolved standalone outputs must stay below #{allowed}")
    read_only_inputs.each do |input|
      input_path = File.realpath(input)
      require_condition(candidate != input_path && !inside?(candidate, input_path) &&
                        !inside?(input_path, candidate),
                        "standalone output overlaps read-only input: #{input_path}")
    end
  end

  def parse_objdump_output(path, objdump, output_dir, label, *arguments)
    output = run_command([objdump, *arguments, path], chdir: output_dir, label: label)
    output
  end

  def check_text!(condition, message)
    require_condition(condition, message)
  end

  def verify_macho_object!(unit, object, objdump, output_dir)
    disassembly = parse_objdump_output(object, objdump, output_dir,
      "llvm-objdump #{unit}", '--macho', '--disassemble', '--reloc')
    headers = parse_objdump_output(object, objdump, output_dir,
      "llvm-objdump headers #{unit}", '--macho', '--private-headers')
    symbols = parse_objdump_output(object, objdump, output_dir,
      "llvm-objdump symbols #{unit}", '--macho', '--syms')
    check_text!(headers.match?(/MH_MAGIC\s+6\s+2\s+0x[0-9A-Fa-f]+\s+OBJECT/),
                "#{unit} is not an M68040 Mach-O object")
    EXPECTED_GLOBALS.fetch(unit).each do |symbol|
      check_text!(symbols.include?(symbol), "#{unit} object lacks global symbol #{symbol}")
    end

    compact = disassembly.gsub(/\s+/, ' ')
    case unit
    when 'stand/sacrt0.s'
      %w[_entry _realentry __trap __kresume _setjmp _longjmp _restore_mg].each do |symbol|
        check_text!(compact.include?("#{symbol}:"), "sacrt0 object lacks #{symbol}")
      end
      check_text!(compact.scan(/movec\s+/).length == 5,
                  'sacrt0 object changed the five VBR control-register moves')
      check_text!(compact.include?('4e7a 0801') && compact.include?('4e7b 0801'),
                  'sacrt0 VBR MOVEC encodings changed')
      check_text!(compact.include?('48 e7 ff ff') && compact.include?('4c df ff ff'),
                  'sacrt0 all-register save/restore masks changed')
      %w[_sainit _kdbg _main _exit _trap _client_running _client_pcb].each do |symbol|
        check_text!(disassembly.include?(symbol), "sacrt0 object lacks relocation/reference #{symbol}")
      end
      check_text!(compact.include?('rte') && compact.include?('rts'),
                  'sacrt0 exception return or routine returns changed')
    when 'stand/misc.s'
      # A 3-bit immediate shift count uses zero to encode eight. The current
      # disassembler prints the raw zero field, so verify the instruction bytes.
      check_text!(compact.include?('move.w %sr, %d0') &&
                  compact.include?('e0 88 lsr.l #0, %d0') &&
                  compact.include?('and.l #7, %d0') && compact.include?('rts'),
                  'misc curipl register/shift/mask sequence changed')
    when 'next/libc.s'
      %w[_abs _bcmp _memmove _bcopy _bytecopy _bzero _ffs _msb _index
         _strncpy _strcat _strcmp _strcpy _strncmp _strlen].each do |symbol|
        check_text!(compact.include?("#{symbol}:"), "libc object lacks function #{symbol}")
      end
      check_text!(compact.scan(/cmpm\.b/).length == 2 && compact.scan(/cmpm\.l/).length == 2,
                  'libc byte/long CMPM loops changed')
      check_text!(compact.scan(/jmp\s+\(0, %pc, %d1\)/).length == 3,
                  'libc PC-indexed jump-table dispatch count changed')
      check_text!(compact.scan(/rts/).length == 20,
                  'libc return instruction count changed')
      check_text!(disassembly.include?('fbit') && disassembly.include?('mbit'),
                  'libc lookup-table references are missing')
    end

    safe = File.basename(unit, '.s')
    disassembly_path = File.join(output_dir, "#{safe}.disassembly.txt")
    headers_path = File.join(output_dir, "#{safe}.headers.txt")
    symbols_path = File.join(output_dir, "#{safe}.symbols.txt")
    File.write(disassembly_path, disassembly)
    File.write(headers_path, headers)
    File.write(symbols_path, symbols)
    {
      'object_sha256' => Digest::SHA256.file(object).hexdigest,
      'disassembly_sha256' => Digest::SHA256.file(disassembly_path).hexdigest,
      'headers_sha256' => Digest::SHA256.file(headers_path).hexdigest,
      'symbols_sha256' => Digest::SHA256.file(symbols_path).hexdigest
    }
  end

  def stage_unit!(mach_root:, sysroot:, clang:, source_name:, output_dir:)
    require_condition(SUPPORTED_UNITS.include?(source_name),
                      "unsupported original standalone source unit: #{source_name.inspect}")
    root = File.realpath(mach_root)
    sdk = File.realpath(sysroot)
    clang_path = File.realpath(clang)
    require_condition(File.file?(File.join(root, 'stand/Makefile')),
                      'missing NeXTMach standalone Makefile')
    relative_inputs = ['stand/Makefile'] + EXPECTED_DEPENDENCIES.fetch(source_name)
    input_hashes = verify_input_hashes!(root, relatives: relative_inputs)
    makefile = File.read(File.join(root, 'stand/Makefile'))
    verify_historical_recipe!(makefile)

    output = check_output_path!(output_dir,
      [root, sdk, clang_path, File.realpath(__FILE__)])
    stem = File.basename(source_name, '.s')
    preprocessed = File.join(output, "#{stem}.pp.s")
    depfile = File.join(output, "#{stem}.d")
    translated = File.join(output, "#{stem}.translated.s")
    source_path = File.join(root, source_name)
    command = preprocessor_command(clang_path, sdk, source_name, source_path,
                                   preprocessed, depfile)
    run_command(command, chdir: File.join(root, 'stand'),
                label: "preprocess #{source_name}")
    expected_dependencies = EXPECTED_DEPENDENCIES.fetch(source_name).map do |relative|
      File.join(root, relative)
    end
    verify_dependencies!(depfile, File.join(root, 'stand'), expected_dependencies)
    result = translate_with_stats(File.read(preprocessed), source_name: source_name)
    File.write(translated, result.fetch(:translated))

    after_hashes = verify_input_hashes!(root, relatives: relative_inputs)
    require_condition(input_hashes == after_hashes,
                      'original NeXTMach source or header inputs changed during staging')

    recipe_name = "#{stem}.o"
    receipt = {
      'scope' => 'single historical standalone unit preprocessed and translated; no assembly/archive/link/boot/runtime acceptance',
      'unit' => source_name,
      'source_root' => root,
      'sysroot' => sdk,
      'historical_recipe' => {
        'makefile_sha256' => input_hashes.fetch(File.join(root, 'stand/Makefile')),
        'object_recipe' => extract_make_recipe(makefile, recipe_name),
        'assembler_define' => ASSEMBLER_DEFINE.fetch(source_name)
      },
      'inputs' => input_hashes,
      'dependencies' => expected_dependencies.sort,
      'preprocessor_command' => command,
      'tools' => {
        'clang' => {'path' => clang_path, 'sha256' => Digest::SHA256.file(clang_path).hexdigest}
      },
      'preprocessed' => {
        'path' => preprocessed,
        'sha256' => Digest::SHA256.file(preprocessed).hexdigest
      },
      'translated' => {
        'path' => translated,
        'sha256' => Digest::SHA256.file(translated).hexdigest
      },
      'inventory' => {
        'instructions' => result.fetch(:instructions),
        'instruction_count' => result.fetch(:instruction_count),
        'globals' => result.fetch(:globals),
        'labels' => result.fetch(:labels),
        'directive_counts' => result.fetch(:directive_counts),
        'data_bytes' => result.fetch(:data_bytes),
        'constants' => result.fetch(:constants)
      }
    }
    receipt_path = File.join(output, 'stage-receipt.json')
    File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
    puts "standalone assembly: staged #{source_name}; translation only, no MC or runtime acceptance"
    puts "translated: #{translated}"
    puts "receipt: #{receipt_path}"
    receipt
  end

  def build!(mach_root:, sysroot:, clang:, llvm_mc:, llvm_objdump:, output_dir:)
    root = File.realpath(mach_root)
    sdk = File.realpath(sysroot)
    clang_path = File.realpath(clang)
    mc_path = File.realpath(llvm_mc)
    objdump_path = File.realpath(llvm_objdump)
    %w[stand/Makefile stand/sacrt0.s stand/misc.s].each do |relative|
      require_condition(File.file?(File.join(root, relative)), "missing NeXTMach input: #{relative}")
    end
    require_condition(File.directory?(sdk), "missing NeXTSTEP SDK: #{sdk}")
    input_hashes = verify_input_hashes!(root)
    makefile = File.read(File.join(root, 'stand/Makefile'))
    verify_historical_recipe!(makefile)

    output = check_output_path!(output_dir,
      [root, sdk, clang_path, mc_path, objdump_path, File.realpath(__FILE__)])
    preprocessed_dir = File.join(output, 'preprocessed')
    translated_dir = File.join(output, 'translated')
    FileUtils.mkdir_p(preprocessed_dir)
    FileUtils.mkdir_p(translated_dir)
    stand_dir = File.join(root, 'stand')
    outputs = {}

    SUPPORTED_UNITS.each do |unit|
      stem = File.basename(unit, '.s')
      source_path = File.join(root, unit)
      preprocessed_path = File.join(preprocessed_dir, "#{stem}.pp.s")
      depfile = File.join(preprocessed_dir, "#{stem}.d")
      command = preprocessor_command(clang_path, sdk, unit, source_path,
                                     preprocessed_path, depfile)
      run_command(command, chdir: stand_dir, label: "preprocess #{unit}")
      expected = EXPECTED_DEPENDENCIES.fetch(unit).map { |relative| File.join(root, relative) }
      verify_dependencies!(depfile, stand_dir, expected)
      staged = translate_with_stats(File.read(preprocessed_path), source_name: unit)
      translated_path = File.join(translated_dir, "#{stem}.translated.s")
      File.write(translated_path, staged.fetch(:translated))
      object = File.join(output, "#{stem}.o")
      run_command([mc_path, '--triple=m68k-next-nextstep', '--mcpu=M68040',
                   '--filetype=obj', '-o', object, translated_path],
                  chdir: output, label: "assemble #{unit}")
      outputs[unit] = {
        'preprocessed_sha256' => Digest::SHA256.file(preprocessed_path).hexdigest,
        'translated_sha256' => Digest::SHA256.file(translated_path).hexdigest,
        'instructions' => staged.fetch(:instructions),
        'instruction_count' => staged.fetch(:instruction_count),
        'globals' => staged.fetch(:globals),
        'labels' => staged.fetch(:labels),
        'directive_counts' => staged.fetch(:directive_counts),
        'data_bytes' => staged.fetch(:data_bytes),
        'object' => verify_macho_object!(unit, object, objdump_path, output)
      }
    end

    after_hashes = verify_input_hashes!(root)
    require_condition(input_hashes == after_hashes,
                      'original NeXTMach source or header inputs changed during assembly staging')
    receipt = {
      'scope' => 'three historical standalone assembly objects; no archive/link/boot/runtime acceptance',
      'historical_recipe' => {
        'makefile_sha256' => input_hashes.fetch(File.join(root, 'stand/Makefile')),
        'preprocess' => 'CC -E ${COPTS} source; add -DASSEMBLER only for misc.s and next/libc.s',
        'assemble' => 'AS xx.s -o object (translated output-only dialect adapter)',
        'assembler_define' => ASSEMBLER_DEFINE
      },
      'source_root' => root,
      'sysroot' => sdk,
      'inputs' => input_hashes,
      'tools' => {
        'clang' => {'path' => clang_path, 'sha256' => Digest::SHA256.file(clang_path).hexdigest},
        'llvm_mc' => {'path' => mc_path, 'sha256' => Digest::SHA256.file(mc_path).hexdigest},
        'llvm_objdump' => {'path' => objdump_path, 'sha256' => Digest::SHA256.file(objdump_path).hexdigest}
      },
      'units' => outputs
    }
    receipt_path = File.join(output, 'receipt.json')
    File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
    puts "standalone assembly: translated and assembled #{SUPPORTED_UNITS.length} of #{SUPPORTED_UNITS.length} historical units; no archive/link/boot/runtime claim"
    puts "receipt: #{receipt_path}"
    receipt
  end
end

def main
  options = {}
  OptionParser.new do |parser|
    parser.banner = 'prepare-standalone-asm.rb [--translate-only --unit UNIT] --mach-root DIR --sysroot DIR --clang FILE [--llvm-mc FILE --llvm-objdump FILE] --output-dir DIR'
    parser.on('--mach-root DIR') { |value| options[:mach_root] = value }
    parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
    parser.on('--clang FILE') { |value| options[:clang] = value }
    parser.on('--llvm-mc FILE') { |value| options[:llvm_mc] = value }
    parser.on('--llvm-objdump FILE') { |value| options[:llvm_objdump] = value }
    parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
    parser.on('--unit UNIT') { |value| options[:unit] = value }
    parser.on('--translate-only') { options[:translate_only] = true }
  end.parse!

  if options[:translate_only]
    %i[mach_root sysroot clang output_dir unit].each do |key|
      raise NextStandaloneAssembly::UnsupportedSyntax, "missing --#{key.to_s.tr('_', '-')}" unless options[key]
    end
    %i[mach_root sysroot].each do |key|
      raise NextStandaloneAssembly::UnsupportedSyntax, "not a directory: #{options[key]}" unless File.directory?(options[key])
    end
    raise NextStandaloneAssembly::UnsupportedSyntax, "not a file: #{options[:clang]}" unless File.file?(options[:clang])
    return NextStandaloneAssembly.stage_unit!(
      mach_root: options[:mach_root], sysroot: options[:sysroot], clang: options[:clang],
      source_name: options[:unit], output_dir: options[:output_dir]
    )
  end

  raise NextStandaloneAssembly::UnsupportedSyntax, '--unit requires --translate-only' if options[:unit]
  %i[mach_root sysroot clang llvm_mc llvm_objdump output_dir].each do |key|
    raise NextStandaloneAssembly::UnsupportedSyntax, "missing --#{key.to_s.tr('_', '-')}" unless options[key]
  end
  %i[mach_root sysroot].each do |key|
    raise NextStandaloneAssembly::UnsupportedSyntax, "not a directory: #{options[key]}" unless File.directory?(options[key])
  end
  %i[clang llvm_mc llvm_objdump].each do |key|
    raise NextStandaloneAssembly::UnsupportedSyntax, "not a file: #{options[key]}" unless File.file?(options[key])
  end
  NextStandaloneAssembly.build!(
    mach_root: options[:mach_root], sysroot: options[:sysroot], clang: options[:clang],
    llvm_mc: options[:llvm_mc], llvm_objdump: options[:llvm_objdump],
    output_dir: options[:output_dir]
  )
end

if $PROGRAM_NAME == __FILE__
  begin
    main
  rescue StandardError => error
    warn "standalone assembly adapter failed: #{error.message}"
    exit 1
  end
end
