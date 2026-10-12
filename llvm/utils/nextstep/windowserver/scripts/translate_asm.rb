#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

# Translate only the syntax needed by the pinned NeXT DPS 45.8 assembly units
# that LLVM's MC parser cannot read directly.  This is intentionally not a
# general Motorola 68k assembler translator.

require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'tempfile'

module NextstepAssemblyTranslation
  SCRIPT_DIR = File.expand_path(__dir__).freeze
  MANIFEST_PATH = File.join(SCRIPT_DIR, '..', 'manifests', 'ps-45.8.json').freeze
  PINNED_UNITS = %w[
    bintree/piece.030.s
    mp/copyrect.030.s
    coroutine/xfersun.s
    device/blacktrap.030.s
    device/whitetrap.030.s
    fp/dpintmach.030.s
    fp/fixedmach.030.s
    pslib/maxminsun.s
    pslib/setjmpmach.s
  ].freeze
  STABS_DROP_UNITS = %w[
    device/blacktrap.030.s
    device/whitetrap.030.s
  ].freeze

  REGISTER = '(?:d[0-7]|a[0-7]|sp|pc|fp[0-7])'.freeze
  SYMBOL = '[A-Za-z_.$][A-Za-z0-9_.$]*'.freeze
  EXPRESSION_TOKEN = /\A(?:0[xX][0-9a-fA-F]+|[0-9]+|[0-9]+[fb]|[A-Za-z_.$][A-Za-z0-9_.$]*|<<|>>|[()+\-*\/%&|^~])\z/.freeze

  class UnsupportedSyntax < StandardError; end
  TranslationResult = Struct.new(
    :output, :adapter_counts, :dropped_debug_records, keyword_init: true
  )

  MNEMONIC_ALIASES = {
    'movb' => 'move.b', 'moveb' => 'move.b',
    'movw' => 'move.w', 'movew' => 'move.w',
    'movl' => 'move.l', 'movel' => 'move.l',
    'movemw' => 'movem.w', 'moveml' => 'movem.l',
    'addb' => 'add.b', 'addw' => 'add.w', 'addl' => 'add.l',
    'addqb' => 'addq.b', 'addqw' => 'addq.w', 'addql' => 'addq.l',
    'addxb' => 'addx.b', 'addxw' => 'addx.w', 'addxl' => 'addx.l',
    'subb' => 'sub.b', 'subw' => 'sub.w', 'subl' => 'sub.l',
    'subqb' => 'subq.b', 'subqw' => 'subq.w', 'subql' => 'subq.l',
    'subxb' => 'subx.b', 'subxw' => 'subx.w', 'subxl' => 'subx.l',
    'andb' => 'and.b', 'andw' => 'and.w', 'andl' => 'and.l',
    'orb' => 'or.b', 'orw' => 'or.w', 'orl' => 'or.l',
    'eorb' => 'eor.b', 'eorw' => 'eor.w', 'eorl' => 'eor.l',
    'cmpb' => 'cmp.b', 'cmpw' => 'cmp.w', 'cmpl' => 'cmp.l',
    'cmpmb' => 'cmpm.b', 'cmpmw' => 'cmpm.w', 'cmpml' => 'cmpm.l',
    'clrb' => 'clr.b', 'clrw' => 'clr.w', 'clrl' => 'clr.l',
    'tstb' => 'tst.b', 'tstw' => 'tst.w', 'tstl' => 'tst.l',
    'negb' => 'neg.b', 'negw' => 'neg.w', 'negl' => 'neg.l',
    'negxb' => 'negx.b', 'negxw' => 'negx.w', 'negxl' => 'negx.l',
    'notb' => 'not.b', 'notw' => 'not.w', 'notl' => 'not.l',
    'aslb' => 'asl.b', 'aslw' => 'asl.w', 'asll' => 'asl.l',
    'asrb' => 'asr.b', 'asrw' => 'asr.w', 'asrl' => 'asr.l',
    'lslb' => 'lsl.b', 'lslw' => 'lsl.w', 'lsll' => 'lsl.l',
    'lsrb' => 'lsr.b', 'lsrw' => 'lsr.w', 'lsrl' => 'lsr.l',
    'extw' => 'ext.w', 'extl' => 'ext.l', 'extbl' => 'extb.l',
    'mulsl' => 'muls.l', 'divsl' => 'divs.l', 'divul' => 'divu.l',
    'fmoves' => 'fmove.s', 'fmovel' => 'fmove.l', 'fmoved' => 'fmove.d',
    'fintd' => 'fint.d', 'link' => 'link.w',
    'roll' => 'rol.l', 'rorl' => 'ror.l', 'roxll' => 'roxl.l', 'roxrl' => 'roxr.l',
    'jra' => 'bra', 'jbsr' => 'bsr.w',
    'jeq' => 'beq', 'jne' => 'bne', 'jle' => 'ble', 'jlt' => 'blt',
    'jgt' => 'bgt', 'jge' => 'bge', 'jhi' => 'bhi', 'jls' => 'bls',
    'jcc' => 'bcc', 'jcs' => 'bcs', 'jpl' => 'bpl', 'jmi' => 'bmi',
    'jvc' => 'bvc', 'jvs' => 'bvs',
    'beqs' => 'beq.s', 'blts' => 'blt.s'
  }.freeze

  NATIVE_MNEMONICS = %w[
    add.b add.w add.l addq.w addq.l addx.l adda.w adda.l suba.w suba.l
    and.l and.w asl.l asr.l
    bcc bcs beq beq.s bge bgt bhi ble bls blt blt.s bmi bne bpl bvc bvs bra bsr.w
    clr.l clr.w cmp.b cmp.l cmp.w cmpa.l cmpi.b cmpi.l cmpi.w cmpm.l
    dbra divs.l divu divu.l eor.b eor.l ext.l extb.l
    eori.b eori.l eori.w fint.d fmove.d fmove.l fmove.s fmovem fmovem.l fmovem.x
    jmp jsr lea link.w lsl.l lsr.l move.b move.l move.w moveq movem.l muls.l mulu
    neg.l negx.l nop not.l or.l or.w pea rol.l ror.l roxl.l roxr.l rts
    sne sub.l sub.w subq.l subq.w subx.l swap tst.l unlk
  ].freeze

  REGISTER_NAME_MAP = {
    'fpc' => 'fpcr', 'fps' => 'fpsr', 'fpi' => 'fpiar', 'cc' => 'ccr'
  }.freeze

  module_function

  def require_condition(condition, message)
    raise UnsupportedSyntax, message unless condition
  end

  def split_top_level(text, delimiter)
    result = []
    start = 0
    depth = 0
    quote = nil
    escaped = false
    text.each_char.with_index do |character, index|
      if quote
        if escaped
          escaped = false
        elsif character == '\\'
          escaped = true
        elsif character == quote
          quote = nil
        end
        next
      end
      if character == '"' || character == "'"
        quote = character
      elsif character == '('
        depth += 1
      elsif character == ')'
        depth -= 1
        require_condition(depth >= 0, "unbalanced parentheses in #{text.inspect}")
      elsif character == delimiter && depth.zero?
        result << text[start...index].strip
        start = index + 1
      end
    end
    require_condition(quote.nil? && depth.zero?, "unbalanced delimiter in #{text.inspect}")
    result << text[start..].strip
    result
  end

  def strip_c_comments(source, counts)
    output = +''
    block_comment = false
    quote = nil
    escaped = false
    index = 0
    while index < source.length
      character = source[index]
      following = source[index + 1]
      if block_comment
        if character == '*' && following == '/'
          output << '  '
          index += 2
          block_comment = false
          next
        end
        output << (character == "\n" ? "\n" : ' ')
      elsif quote
        output << character
        if escaped
          escaped = false
        elsif character == '\\'
          escaped = true
        elsif character == quote
          quote = nil
        end
      elsif character == '"' || character == "'"
        quote = character
        output << character
      elsif character == '/' && following == '*'
        counts['block_comment_regions_removed'] += 1
        output << '  '
        index += 2
        block_comment = true
        next
      else
        output << character
      end
      index += 1
    end
    require_condition(!block_comment, 'unterminated C block comment')
    output
  end

  def strip_pipe_comment(line)
    quote = nil
    escaped = false
    line.each_char.with_index do |character, index|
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
      elsif character == '|'
        return [line[0...index], true]
      end
    end
    [line, false]
  end

  def normalize_preprocessor_line(line, counts)
    newline = line.end_with?("\n") ? "\n" : ''
    body = line.delete_suffix("\n")
    match = body.match(/\A(\s*#\s*)(else|endif)\b(.*)\z/)
    return line unless match

    prefix, directive, trailer = match.captures
    return line if trailer.strip.empty?

    counts['preprocessor_trailers_removed'] += 1
    "#{prefix}#{directive}#{newline}"
  end

  def valid_expression!(text, description)
    compact = text.gsub(/[ \t]/, '')
    require_condition(!compact.empty?, "empty #{description}")
    tokens = compact.scan(/0[xX][0-9a-fA-F]+|[0-9]+[fb]|[0-9]+|[A-Za-z_.$][A-Za-z0-9_.$]*|<<|>>|[()+\-*\/%&|^~]/)
    require_condition(tokens.join == compact, "unsupported #{description}: #{text.inspect}")
    depth = 0
    tokens.each do |token|
      depth += 1 if token == '('
      depth -= 1 if token == ')'
      require_condition(depth >= 0, "unbalanced #{description}: #{text.inspect}")
    end
    require_condition(depth.zero?, "unbalanced #{description}: #{text.inspect}")
    text.strip
  end

  def numeric_mask(text)
    value = text.strip
    require_condition(value.match?(/\A(?:0[xX][0-9a-fA-F]+|[0-9]+)\z/),
                      "unsupported MOVEM mask: #{text.inspect}")
    Integer(value, 0)
  rescue ArgumentError
    raise UnsupportedSyntax, "invalid MOVEM mask: #{text.inspect}"
  end

  def register_mask(mask, predecrement: false)
    require_condition(mask.between?(0, 0xffff), "MOVEM mask out of range: #{mask}")
    registers = (0..15).filter_map do |bit|
      next if (mask & (1 << bit)).zero?

      register_index = predecrement ? 15 - bit : bit
      register_index < 8 ? "d#{register_index}" : "a#{register_index - 8}"
    end.sort_by { |register| [register.start_with?('d') ? 0 : 1, register[1..].to_i] }
    require_condition(!registers.empty?, 'empty MOVEM mask')
    ranges = []
    registers.each do |register|
      match = register.match(/\A([da])(\d)\z/)
      prefix, number = match.captures
      if ranges.any? && ranges.last[:prefix] == prefix && ranges.last[:last] + 1 == number.to_i
        ranges.last[:last] = number.to_i
      else
        ranges << { prefix: prefix, first: number.to_i, last: number.to_i }
      end
    end
    ranges.map do |range|
      first = "%#{range[:prefix]}#{range[:first]}"
      last = "%#{range[:prefix]}#{range[:last]}"
      first == last ? first : "#{first}-#{last}"
    end.join('/')
  end

  def find_matching_paren(text, opening_index)
    depth = 0
    quote = nil
    escaped = false
    text.each_char.with_index do |character, index|
      next if index < opening_index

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
        return index if depth.zero?
      end
    end
    nil
  end

  def translate_motorola_addressing(operand, counts)
    output = +''
    cursor = 0
    pattern = /(?<![%A-Za-z0-9_.$])(sp|pc|[ad][0-7])@/i
    while (match = pattern.match(operand, cursor))
      output << operand[cursor...match.begin(0)]
      base = match[1].downcase
      following = operand[match.end(0)]
      replacement = nil
      consumed_to = match.end(0)
      if following == '-' || following == '+'
        require_condition(%w[a0 a1 a2 a3 a4 a5 a6 a7 sp].include?(base),
                          "unsupported pre/postincrement base register: #{base}")
        replacement = following == '-' ? "-(%#{base})" : "(%#{base})+"
        consumed_to += 1
      elsif following == '(' && (closing = find_matching_paren(operand, match.end(0)))
        inside = operand[(match.end(0) + 1)...closing]
        parts = split_top_level(inside, ',')
        if parts.length == 1
          index = parts[0].match(/\A([ad][0-7])(?::([wl])(?::([1248]))?)?\z/i)
          if index
            index_register, size, scale = index.captures
            replacement = "0(%#{base},%#{index_register.downcase}.#{(size || 'w').downcase}#{scale ? "*#{scale}" : ''})"
          else
            displacement = valid_expression!(parts[0], 'Motorola address displacement')
            replacement = "#{displacement}(%#{base})"
          end
        elsif parts.length == 2
          displacement = parts[0].empty? ? '0' : valid_expression!(parts[0], 'Motorola address displacement')
          index = parts[1].match(/\A([ad][0-7])(?::([wl])(?::([1248]))?)?\z/i)
          require_condition(index, "unsupported Motorola indexed operand: #{operand[match.begin(0)..closing].inspect}")
          index_register, size, scale = index.captures
          index_register = index_register.downcase
          size ||= 'w'
          replacement = "#{displacement}(%#{base},%#{index_register}.#{size.downcase}#{scale ? "*#{scale}" : ''})"
        else
          raise UnsupportedSyntax, "unsupported Motorola indirect operand: #{operand[match.begin(0)..closing].inspect}"
        end
        consumed_to = closing + 1
      else
        replacement = "(%#{base})"
      end
      output << replacement
      counts['motorola_addressing'] += 1
      cursor = consumed_to
    end
    output << operand[cursor..]
    output
  end

  def translate_registers(operand, counts)
    operand.gsub(/(?<![%A-Za-z0-9_.$])(fpc|fps|fpi|cc|d[0-7]|a[0-7]|sp|pc|fp[0-7])(?![A-Za-z0-9_.$])/i) do |match|
      original = match.downcase
      register = REGISTER_NAME_MAP.fetch(original, original)
      counts['registers_prefixed'] += 1
      "%#{register}"
    end
  end

  def translate_operand(operand, counts)
    value = translate_motorola_addressing(operand.strip, counts)
    value = value.gsub(/\\#/, '#')
    value = translate_registers(value, counts)
    require_condition(!value.include?('@') && !value.include?('\\'),
                      "unsupported Motorola operand syntax: #{operand.inspect}")
    value.gsub(/,\s*/, ', ')
  end

  def supported_macro_invocation?(statement)
    statement.match?(/\A(?:ENTRY\s*\([^()]*\)|PARAMX\s*\([^()]*\)|RET)\z/)
  end

  def translate_directive(statement, counts, dropped_debug_records, line_number, allow_drop_stabs:)
    case statement
    when /\A\.(?:globl|global)\s+(.+)\z/i
      symbols = split_top_level(Regexp.last_match(1), ',')
      require_condition(!symbols.empty? && symbols.all? { |symbol| symbol.match?(/\A#{SYMBOL}\z/) },
                        "unsupported global directive: #{statement.inspect}")
      [".globl #{symbols.join(', ')}"]
    when /\A\.(?:text|data)\z/i
      [statement.downcase]
    when /\A\.even\z/i
      counts['even_alignment_normalized'] += 1
      ['.p2align 1']
    when /\A\.(long|word|short|byte)\s+(.+)\z/i
      directive = Regexp.last_match(1).downcase
      values = split_top_level(Regexp.last_match(2), ',')
      require_condition(!values.empty?, "empty .#{directive} directive")
      values.each { |value| valid_expression!(value, ".#{directive} value") }
      [".#{directive} #{values.join(', ')}"]
    when /\A\.comm\s+([A-Za-z_.$][A-Za-z0-9_.$]*)\s*,\s*(.+)\z/i
      symbol = Regexp.last_match(1)
      size = valid_expression!(Regexp.last_match(2), '.comm size')
      [".comm #{symbol}, #{size}"]
    when /\A\.fvmlib_init([01])\z/i
      section = Regexp.last_match(1)
      counts["fvmlib_init_sections_normalized"] += 1
      [".section __TEXT,__fvmlib_init#{section}"]
    when /\A\.asciz\s+("(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*')\z/i
      [statement]
    when /\A\.stabs?\b/i
      require_condition(allow_drop_stabs,
                        "legacy STABS debug directive is unsupported without explicit --allow-drop-stabs: #{statement.inspect}")
      require_condition(statement.match?(/\A\.stabs\s+.+\z/i),
                        "unsupported STABS directive form: #{statement.inspect}")
      counts['stabs_dropped'] += 1
      dropped_debug_records << { 'line' => line_number, 'record' => statement }
      []
    else
      raise UnsupportedSyntax, "unsupported assembler directive: #{statement.inspect}"
    end
  end

  def translate_instruction(statement, counts, numeric_macros)
    match = statement.match(/\A([^\s]+)(?:\s+(.*))?\z/)
    require_condition(match, "malformed assembler statement: #{statement.inspect}")
    source_mnemonic = match[1].downcase
    raw_operands = match[2].to_s.strip
    mnemonic = MNEMONIC_ALIASES.fetch(source_mnemonic, source_mnemonic)
    counts['mnemonic_aliases'] += 1 if mnemonic != source_mnemonic

    require_condition(NATIVE_MNEMONICS.include?(mnemonic),
                      "unsupported assembler mnemonic #{source_mnemonic.inspect} in #{statement.inspect}")
    operands = raw_operands.empty? ? [] : split_top_level(raw_operands, ',')
    require_condition(operands.none?(&:empty?), "empty operand in #{statement.inspect}")

    translated = operands.map { |operand| translate_operand(operand, counts) }

    if mnemonic == 'fmovem'
      control_mask = translated.any? { |operand| operand.match?(/%(?:fpcr|fpsr|fpiar)(?:\z|\/)/) || operand.match?(/\/(?:%fpcr|%fpsr|%fpiar)(?:\z|\/)/) }
      data_mask = translated.any? { |operand| operand.match?(/%fp[0-7](?:\z|\/|-)/) }
      require_condition(control_mask ^ data_mask,
                        "cannot infer legacy FMOVEM size from operands: #{statement.inspect}")
      mnemonic = control_mask ? 'fmovem.l' : 'fmovem.x'
      counts['fmovem_sizes_inferred'] += 1
    end

    if mnemonic.start_with?('cmp.') && raw_operands.start_with?('#') && translated.length == 2
      mnemonic = mnemonic.sub(/\Acmp\./, 'cmpi.')
      counts['immediate_compare_opcodes'] += 1
    end

    if mnemonic.start_with?('eor.') && raw_operands.start_with?('#') && translated.length == 2
      mnemonic = mnemonic.sub(/\Aeor\./, 'eori.')
      counts['immediate_eor_opcodes'] += 1
    end

    if translated.length == 2 && translated[1].match?(/\A%(?:a[0-7]|sp)\z/)
      mnemonic = mnemonic.sub(/\Aadd\./, 'adda.').sub(/\Asub\./, 'suba.')
      mnemonic = mnemonic.sub(/\Acmp\./, 'cmpa.')
    end

    if mnemonic == 'movem.l' || mnemonic == 'movem.w'
      mask_index = operands.index do |operand|
        operand.match?(/\A#(?:0[xX][0-9a-fA-F]+|[0-9]+|#{SYMBOL})\z/)
      end
      if mask_index
        memory_operand = translated[1 - mask_index]
        predecrement = memory_operand&.match?(/\A-\(%(?:sp|a[0-7])\)\z/)
        postincrement = memory_operand&.match?(/\A\(%(?:sp|a[0-7])\)\+\z/)
        if predecrement
          require_condition(mask_index.zero?,
                            "MOVEM predecrement with a source mask is ambiguous: #{statement.inspect}")
        elsif postincrement
          require_condition(mask_index == 1,
                            "MOVEM postincrement with a destination mask is ambiguous: #{statement.inspect}")
        end
        mask_source = operands[mask_index].strip.delete_prefix('#')
        mask_value = if mask_source.match?(/\A(?:0[xX][0-9a-fA-F]+|[0-9]+)\z/)
                       numeric_mask(mask_source)
                     else
                       require_condition(numeric_macros.key?(mask_source),
                                         "unsupported symbolic MOVEM mask: #{mask_source.inspect}")
                       numeric_macros.fetch(mask_source)
                     end
        translated[mask_index] = register_mask(
          mask_value,
          predecrement: predecrement
        )
        counts['movem_masks_expanded'] += 1
      end
    end

    canonical = operands.empty? ? mnemonic : "#{mnemonic} #{translated.join(', ')}"
    require_condition(NATIVE_MNEMONICS.include?(mnemonic),
                      "unsupported translated assembler mnemonic #{mnemonic.inspect} in #{statement.inspect}")
    canonical
  end

  def translate_statement(statement, counts, dropped_debug_records, line_number,
                          numeric_macros, allow_drop_stabs:,
                          allow_numeric_assignment:)
    stripped = statement.strip
    return '' if stripped.empty?
    return stripped if supported_macro_invocation?(stripped)

    if (label = stripped.match(/\A((?:[A-Za-z_.$][A-Za-z0-9_.$]*|[0-9]+):)(?:\s*)(.*)\z/))
      return label[2].empty? ? label[1] : "#{label[1]} #{translate_statement(label[2], counts, dropped_debug_records, line_number, numeric_macros, allow_drop_stabs: allow_drop_stabs, allow_numeric_assignment: allow_numeric_assignment)}"
    end

    if (assignment = stripped.match(/\A(#{SYMBOL})\s*=\s*(.+)\z/))
      expression = valid_expression!(assignment[2], 'symbol assignment')
      if allow_numeric_assignment
        if expression.match?(/\A(?:0[xX][0-9a-fA-F]+|[0-9]+)\z/)
          numeric_macros[assignment[1]] = numeric_mask(expression)
        else
          numeric_macros.delete(assignment[1])
        end
      else
        numeric_macros.delete(assignment[1])
      end
      return "#{assignment[1]} = #{expression}"
    end

    if stripped.start_with?('.')
      return translate_directive(stripped, counts, dropped_debug_records, line_number,
                                 allow_drop_stabs: allow_drop_stabs).join('; ')
    end

    translate_instruction(stripped, counts, numeric_macros)
  end

  def update_preprocessor_state(line, numeric_macros, conditional_depth)
    body = line.delete_suffix("\n")
    if (definition = body.match(/\A\s*#\s*define\s+([A-Za-z_][A-Za-z0-9_]*)(.*)\z/))
      replacement = definition[2]
      numeric_value = replacement.match(/\A[ \t]+(0[xX][0-9a-fA-F]+|[0-9]+)[ \t]*\z/)
      if conditional_depth.zero? && numeric_value
        numeric_macros[definition[1]] = numeric_mask(numeric_value[1])
      else
        numeric_macros.delete(definition[1])
      end
    elsif (undefinition = body.match(/\A\s*#\s*undef\s+([A-Za-z_][A-Za-z0-9_]*)\b/))
      numeric_macros.delete(undefinition[1])
    end

    if body.match?(/\A\s*#\s*(?:if|ifdef|ifndef)\b/)
      conditional_depth += 1
    elsif body.match?(/\A\s*#\s*endif\b/)
      conditional_depth -= 1
      require_condition(conditional_depth >= 0, 'unmatched #endif')
    end
    conditional_depth
  end

  def translate_text(source, allow_drop_stabs: false)
    counts = Hash.new(0)
    dropped_debug_records = []
    numeric_macros = {}
    conditional_depth = 0
    comment_free_source = strip_c_comments(source, counts)
    output_lines = comment_free_source.each_line.with_index(1).map do |line, line_number|
      begin
        newline = line.end_with?("\n") ? "\n" : ''
        body = line.delete_suffix("\n")
        preprocessor = body.match(/\A\s*#\s*/)
        if preprocessor
          conditional_depth = update_preprocessor_state(
            body + "\n", numeric_macros, conditional_depth
          )
          normalized = normalize_preprocessor_line(body + "\n", counts)
          if body.match?(/\A\s*#\s*include\s+[\"<]DEFSmach\.h[\">]/)
            counts['legacy_parameter_macro_adaptations'] += 1
            next normalized + <<~CPP
              #undef PARAMX
              #ifdef PROF
              #define PARAMX(n) 8+n(%a6)
              #else
              #define PARAMX(n) 4+n(%sp)
              #endif
            CPP
          elsif body.match?(/\A\s*#\s*include\s+[\"<]cframe\.h[\">]/)
            counts['legacy_cframe_macro_adaptations'] += 1
            next normalized + <<~CPP
              #undef a_ra
              #undef a_p0
              #undef a_p1
              #define a_ra (%sp)
              #define a_p0 4(%sp)
              #define a_p1 8(%sp)
            CPP
          end
          next normalized.end_with?("\n") ? normalized : normalized + newline
        end

        body, pipe_comment = strip_pipe_comment(body)
        counts['pipe_comments_removed'] += 1 if pipe_comment
        indentation = body[/\A\s*/]
        code = body.strip
        next newline if code.empty?

        statements = split_top_level(code, ';')
        translated = statements.filter_map do |statement|
          result = translate_statement(statement, counts, dropped_debug_records, line_number,
                                       numeric_macros,
                                       allow_drop_stabs: allow_drop_stabs,
                                       allow_numeric_assignment: conditional_depth.zero?)
          result unless result.empty?
        end
        "#{indentation}#{translated.join('; ')}#{newline}"
      rescue UnsupportedSyntax => error
        raise UnsupportedSyntax, "line #{line_number}: #{error.message}"
      end
    end
    TranslationResult.new(
      output: output_lines.join,
      adapter_counts: counts.sort.to_h,
      dropped_debug_records: dropped_debug_records
    )
  end

  def pinned_relative_path(input_path)
    expanded = File.expand_path(input_path)
    matches = PINNED_UNITS.select do |relative|
      expanded.end_with?("#{File::SEPARATOR}#{relative}")
    end
    require_condition(matches.length == 1,
                      "input path does not identify exactly one pinned assembly unit: #{input_path.inspect}")
    matches.first
  end

  def verify_pinned_source!(input_path, source)
    relative = pinned_relative_path(input_path)
    manifest = JSON.parse(File.read(MANIFEST_PATH))
    expected = manifest.fetch('tracked_inputs').fetch(relative) do
      raise UnsupportedSyntax, "assembly source pin is missing from #{MANIFEST_PATH}: #{relative}"
    end
    actual = Digest::SHA256.hexdigest(source)
    require_condition(actual == expected,
                      "pinned source hash mismatch for #{relative}: expected #{expected}, got #{actual}")
    [relative, actual]
  rescue JSON::ParserError, KeyError => error
    raise UnsupportedSyntax, "cannot load assembly source pin: #{error.message}"
  end

  def validate_stabs_policy!(relative, result, allow_drop_stabs:)
    if allow_drop_stabs
      require_condition(STABS_DROP_UNITS.include?(relative),
                        "--allow-drop-stabs is restricted to #{STABS_DROP_UNITS.join(' and ')}")
      require_condition(result.adapter_counts.fetch('stabs_dropped', 0) == 2,
                        "expected exactly two pinned STABS records in #{relative}")
    else
      require_condition(result.adapter_counts.fetch('stabs_dropped', 0).zero?,
                        'dropping STABS requires explicit --allow-drop-stabs')
    end
  end

  def atomic_write(path, content)
    expanded = File.expand_path(path)
    directory = File.dirname(expanded)
    FileUtils.mkdir_p(directory)
    Tempfile.create([".#{File.basename(expanded)}.", '.tmp'], directory) do |temporary|
      temporary.binmode
      temporary.write(content)
      temporary.flush
      temporary.fsync
      File.chmod(0o644, temporary.path)
      File.rename(temporary.path, expanded)
    end
  end

  def run(argv)
    options = {}
    parser = OptionParser.new do |opts|
      opts.banner = 'Usage: translate_asm.rb --input PINNED.s --output staged.S --report FILE [--allow-drop-stabs]'
      opts.on('--input PATH', 'Pinned original .s source') { |value| options[:input] = value }
      opts.on('--output PATH', 'Translated build-tree .S output') { |value| options[:output] = value }
      opts.on('--report PATH', 'Write the per-input translation report as JSON') { |value| options[:report] = value }
      opts.on('--allow-drop-stabs', 'Explicitly omit pinned legacy STABS debug directives') do
        options[:allow_drop_stabs] = true
      end
      opts.on('-h', '--help', 'Show this help') do
        puts opts
        return 0
      end
    end
    parser.parse!(argv)
    require_condition(argv.empty?, "unexpected arguments: #{argv.join(' ')}")
    %i[input output report].each do |name|
      require_condition(options[name] && !options[name].empty?, "missing --#{name}")
    end
    input_path = File.expand_path(options.fetch(:input))
    output_path = File.expand_path(options.fetch(:output))
    report_path = File.expand_path(options.fetch(:report))
    require_condition(input_path != output_path && input_path != report_path && output_path != report_path,
                      'input, output, and report paths must be different')
    if File.exist?(input_path) && File.exist?(output_path)
      require_condition(!File.identical?(input_path, output_path), 'output aliases the pinned input file')
    end

    source = File.binread(input_path)
    relative, source_hash = verify_pinned_source!(input_path, source)
    require_condition(!options.fetch(:allow_drop_stabs, false) || STABS_DROP_UNITS.include?(relative),
                      "--allow-drop-stabs is restricted to #{STABS_DROP_UNITS.join(' and ')}")
    result = translate_text(source, allow_drop_stabs: options.fetch(:allow_drop_stabs, false))
    validate_stabs_policy!(relative, result,
                           allow_drop_stabs: options.fetch(:allow_drop_stabs, false))
    output_hash = Digest::SHA256.hexdigest(result.output)
    report = {
      'report_version' => 1,
      'source_relative' => relative,
      'source_sha256' => source_hash,
      'output_sha256' => output_hash,
      'source_bytes' => source.bytesize,
      'output_bytes' => result.output.bytesize,
      'adapter_counts' => result.adapter_counts,
      'dropped_debug_records' => result.dropped_debug_records,
      'debug_limit' => result.dropped_debug_records.empty? ? nil : {
        'kind' => 'legacy STABS records omitted; no equivalent DWARF records were generated',
        'count' => result.dropped_debug_records.length,
        'source_lines' => result.dropped_debug_records.map { |record| record.fetch('line') },
        'records' => result.dropped_debug_records.map { |record| record.fetch('record') }
      }
    }

    report_json = JSON.pretty_generate(report) + "\n"
    atomic_write(report_path, report_json)
    atomic_write(output_path, result.output)
    puts "translated #{relative}: #{source_hash} -> #{output_hash}; adapters=#{JSON.generate(result.adapter_counts)}"
    0
  rescue OptionParser::ParseError, UnsupportedSyntax, Errno::ENOENT, Errno::EACCES, Errno::EISDIR => error
    warn "translate_asm.rb: #{error.message}"
    warn parser if parser && error.is_a?(OptionParser::ParseError)
    1
  end
end

exit NextstepAssemblyTranslation.run(ARGV) if $PROGRAM_NAME == __FILE__
