#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Translate the four remaining pinned RELEASE040 Sun-68k assembly units.
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'pathname'
require_relative 'prepare-standalone-asm'
require_relative 'prepare-standalone-c'

module NextROMAssemblyUnits
  module_function

  INPUTS = {
    'pot/MemoryTest.s' => '998ec0382fcf88dbf10bfafef4e65601da9335854410e6d5be9472eec3e500c4',
    'pot/POTUtils.s' => 'a004a97c82d5025b341ebd0953c838deaabb816ddba52444d6615dbccafd94b8',
    'pot/fpu_utils.s' => '2e3190d10bce102b92f823b14aa30c57076afefb0e7431dfa8fe4594e3f7301c',
    'sys/locore.s' => 'b03fee4fe45771d200ae2985c5a7a71f721cf4ca1ea3f9216a6be918a0ffda1a'
  }.freeze

  EXPECTED_INVENTORY_SHA256 = {
    'pot/MemoryTest.s' => '7d96f9431cb440647359b6b151018cb1983ab8324f54bc12b1ebf9d2e3e0524d',
    'pot/POTUtils.s' => 'd75a0e832c73852c631a8db935d7b4ac0d7975c190e53788032cbe89459483b3',
    'pot/fpu_utils.s' => '77c50856b5456745b5ed587c5d4a27ca18257c82a182264bf87cedf1d39e0a6f',
    'sys/locore.s' => '55e3632ec410e8ee32df51739a833223d01f9781c31941d35b56ffa327fbfef2'
  }.freeze

  EXPECTED_INSTRUCTION_COUNTS = {
    'pot/MemoryTest.s' => 95,
    'pot/POTUtils.s' => 76,
    'pot/fpu_utils.s' => 102,
    'sys/locore.s' => 501
  }.freeze

  SUPPORTED_MNEMONICS = %w[
    addl addql addw andl asll asrl bccs beq bge ble bne bnes bpls bra bras
    bfextu bfins bset bsrs btst clrb clrl clrw cmpl dbf dbeq dbne dbra eorb
    eorl faddb faddl fadds faddw fcmpx fdivx fmoved fmovel fmovemx fmoves
    fmovex fmulx fnop frestore fsave fsne fsqrtx fsubb fsubl fsubs fsubw
    jbsr jeq jmp jra jsr lea link lsll lsrl movb movc movel moveml movew
    movl movml movsb movsl movsw movw mulu mulul moveq neg negl lsl notl nop orl
    oril orb orw pea rorb rorl rts rte roxll roxrb roxrl sne subl subql subw
    swap tstb tstl unlk
  ].freeze

  CONTROL_REGISTERS = %w[cacr dfc sfc usp vbr].freeze
  FP_REGISTER = /\Afp[0-7]\z/.freeze
  REGISTERS = /\A[da][0-7]\z/.freeze
  DATA_REGISTER = /\Ad[0-7]\z/.freeze
  BRANCHES = %w[bcc beq bge ble bne bpl bra bsr.b dbf dbeq dbne dbra].freeze
  OPCODES = {
    'addl' => 'add.l', 'addql' => 'addq.l', 'addw' => 'add.w', 'andl' => 'and.l',
    'asll' => 'asl.l', 'asrl' => 'asr.l', 'beq' => 'beq', 'bge' => 'bge',
    'ble' => 'ble', 'bne' => 'bne', 'bnes' => 'bne', 'bpls' => 'bpl',
    'bra' => 'bra', 'bras' => 'bra', 'bccs' => 'bcc', 'bsrs' => 'bsr.b',
    'bfextu' => 'bfextu', 'bfins' => 'bfins', 'bset' => 'bset', 'btst' => 'btst',
    'clrb' => 'clr.b', 'clrl' => 'clr.l', 'clrw' => 'clr.w', 'cmpl' => 'cmp.l',
    'dbf' => 'dbf', 'dbeq' => 'dbeq', 'dbne' => 'dbne', 'dbra' => 'dbra',
    'eorb' => 'eor.b', 'eorl' => 'eor.l', 'faddb' => 'fadd.b', 'faddl' => 'fadd.l',
    'fadds' => 'fadd.s', 'faddw' => 'fadd.w', 'fcmpx' => 'fcmp.x', 'fdivx' => 'fdiv.x',
    'fmoved' => 'fmove.d', 'fmovel' => 'fmove.l', 'fmovemx' => 'fmovem.x',
    'fmoves' => 'fmove.s', 'fmovex' => 'fmove.x', 'fmulx' => 'fmul.x',
    'fnop' => 'fnop', 'frestore' => 'frestore', 'fsave' => 'fsave', 'fsne' => 'fsne',
    'fsqrtx' => 'fsqrt.x', 'fsubb' => 'fsub.b', 'fsubl' => 'fsub.l',
    'fsubs' => 'fsub.s', 'fsubw' => 'fsub.w', 'jbsr' => 'bsr.b', 'jeq' => 'beq',
    'jmp' => 'jmp', 'jra' => 'bra', 'jsr' => 'jsr', 'lea' => 'lea', 'link' => 'link.w',
    'lsll' => 'lsl.l', 'lsrl' => 'lsr.l', 'movb' => 'move.b', 'movc' => 'movec',
    'movel' => 'move.l', 'moveml' => 'movem.l', 'movew' => 'move.w', 'movl' => 'move.l',
    'movml' => 'movem.l', 'movsb' => 'moves.b', 'movsl' => 'moves.l', 'movsw' => 'moves.w',
    'movw' => 'move.w', 'mulu' => 'mulu.w', 'mulul' => 'mulu.l', 'moveq' => 'moveq',
    'neg' => 'neg', 'notl' => 'not.l', 'nop' => 'nop', 'orl' => 'or.l', 'oril' => 'or.l',
    'orb' => 'or.b', 'orw' => 'or.w', 'pea' => 'pea', 'rorb' => 'ror.b', 'rorl' => 'ror.l',
    'rts' => 'rts', 'rte' => 'rte', 'roxll' => 'roxl.l', 'roxrb' => 'roxr.b',
    'roxrl' => 'roxr.l', 'sne' => 'sne', 'subl' => 'sub.l', 'subql' => 'subq.l',
    'subw' => 'sub.w', 'swap' => 'swap', 'tstb' => 'tst.b', 'tstl' => 'tst.l',
    'unlk' => 'unlk', 'negl' => 'neg.l'
  }.freeze

  ADDRESS_ARITHMETIC = {
    'add.l' => 'adda.l', 'add.w' => 'adda.w',
    'sub.l' => 'suba.l', 'sub.w' => 'suba.w', 'cmp.l' => 'cmpa.l'
  }.freeze

  UnsupportedSyntax = NextStandaloneAssembly::UnsupportedSyntax

  def require_condition(condition, message)
    raise UnsupportedSyntax, message unless condition
  end

  def strip_sun_comments(source)
    source.lines.map do |line|
      quote = nil
      escaped = false
      cutoff = line.length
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
          cutoff = index
          break
        end
      end
      line[0...cutoff]
    end.join
  end

  def statements(source)
    NextStandaloneAssembly.collect_statements(strip_sun_comments(source))
  end

  def split_globals(statements)
    statements.flat_map do |statement|
      label, body = NextStandaloneAssembly.split_label(statement)
      next [statement] unless body.match?(/\A\.globl\s+/)

      names = NextStandaloneAssembly.split_delimited(body.delete_prefix('.globl').strip, ',')
      require_condition(!names.empty? && names.all? { |name| name.match?(NextStandaloneAssembly::SYMBOL) },
                        "invalid .globl directive: #{body.inspect}")
      names.each_with_index.map do |name, index|
        index.zero? && label ? "#{label}: .globl #{name}" : ".globl #{name}"
      end
    end
  end

  def integer(expression, constants)
    expanded = NextStandaloneAssembly.expand_constants(expression.strip, constants).gsub(/\s+/, '')
    if (match = expanded.match(/\A~(0[xX][0-9a-fA-F]+|[0-9]+)\z/))
      value = match[1].match?(/\A0[xX]/) ? Integer(match[1], 16) : Integer(match[1], 10)
      return ~value
    end
    NextStandaloneAssembly.constant_expression(expanded, constants)
  end

  def normalize_mask(mask, predecrement)
    value = integer(mask, {})
    require_condition(value.between?(0, 0xffff), "register mask is out of range: #{mask.inspect}")
    return value unless predecrement

    16.times.reduce(0) do |reversed, index|
      reversed | (((value >> index) & 1) << (15 - index))
    end
  end

  def register_list(mask, constants = {})
    value = integer(mask, constants)
    require_condition(value.between?(0, 0xffff), "register mask is out of range: #{mask.inspect}")
    groups = %w[d a].flat_map do |kind|
      first_bit = kind == 'd' ? 0 : 8
      8.times.filter_map { |offset| offset if ((value >> (first_bit + offset)) & 1) != 0 }
        .chunk_while { |left, right| right == left + 1 }
        .map do |range|
          first = range.first
          last = range.last
          first == last ? "%#{kind}#{first}" : "%#{kind}#{first}-%#{kind}#{last}"
        end
    end
    require_condition(!groups.empty?, 'empty MOVEM register mask')
    groups.join('/')
  end

  def register_range(value, register_pattern, allowed_kind: nil)
    groups = value.split('/')
    require_condition(!groups.empty?, "invalid register list: #{value.inspect}")
    groups.map do |group|
      match = group.match(/\A([da][0-7])(?:-([da][0-7]))?\z/)
      if match
        first, last = match.captures
        require_condition(!allowed_kind || first.start_with?(allowed_kind),
                          "invalid register list kind: #{group.inspect}")
        require_condition(!last || last.start_with?(first[0]) && last[1].to_i >= first[1].to_i,
                          "invalid register range: #{group.inspect}")
        last ? "%#{first[0]}#{first[1]}-%#{last[0]}#{last[1]}" : "%#{first}"
      else
        match = group.match(/\A(fp[0-7])(?:-(fp[0-7]))?\z/)
        require_condition(match && register_pattern == FP_REGISTER,
                          "invalid floating-point register list: #{group.inspect}")
        first, last = match.captures
        require_condition(!last || last[2].to_i >= first[2].to_i,
                          "invalid floating-point register range: #{group.inspect}")
        last ? "%#{first}-%#{last}" : "%#{first}"
      end
    end.join('/')
  end

  def translate_indirect_or_symbol(value, constants, labels, globals, externals)
    token = value.strip.gsub(/:([bwl])(?=\s*(?:\)|,|\z))/i, '')
    if token.start_with?('#')
      expression = token.delete_prefix('#').strip
      begin
        return "##{integer(expression, constants)}"
      rescue UnsupportedSyntax
        return "##{NextStandaloneAssembly.normalize_symbol(expression, constants, labels, globals, externals)}"
      end
    end
    return "%#{token}" if FP_REGISTER.match?(token)
    return "%#{token}" if CONTROL_REGISTERS.include?(token)

    if (match = token.match(/\A(.+?)@\{([^{}]+)\}\z/))
      raw_base = match[1].strip
      base = NextStandaloneAssembly.translate_operand(raw_base, constants, labels, globals, externals)
      # Sun's address-register `@` bit-field form denotes memory indirection
      # (`a0@{...}` means `(%a0){...}`), while a data-register base stays direct.
      base = "(#{base})" if raw_base.match?(/\A(?:a[0-7]|sp)\z/)
      fields = NextStandaloneAssembly.split_delimited(match[2], ':')
      require_condition(fields.length == 2, "invalid bit-field operand: #{token.inspect}")
      offset, width = fields.each_with_index.map do |field, index|
        if DATA_REGISTER.match?(field)
          "%#{field}"
        elsif REGISTERS.match?(field)
          raise UnsupportedSyntax, "bit-field offset/width register must be a data register: #{field.inspect}"
        else
          value = integer(field, constants)
          maximum = index.zero? ? 31 : 32
          require_condition(value.between?(0, maximum), "bit-field value is out of range: #{field.inspect}")
          value.to_s
        end
      end
      return "#{base}{#{offset}:#{width}}"
    end

    begin
      return integer(token, constants).to_s
    rescue UnsupportedSyntax
      NextStandaloneAssembly.translate_operand(token, constants, labels, globals, externals)
    end
  end

  def translate_movem(operands, constants, labels, globals, externals)
    require_condition(operands.length == 2, 'MOVEM requires two operands')
    source, destination = operands.map(&:strip)
    if source.start_with?('#')
      target = translate_indirect_or_symbol(destination, constants, labels, globals, externals)
      predecrement = destination.match?(/\A(?:a[0-7]|sp)@-\z/)
      mask = normalize_mask(source.delete_prefix('#'), predecrement)
      return "movem.l #{register_list(format('0x%x', mask), {})}, #{target}"
    end
    if destination.start_with?('#')
      source_address = translate_indirect_or_symbol(source, constants, labels, globals, externals)
      mask = normalize_mask(destination.delete_prefix('#'), false)
      return "movem.l #{source_address}, #{register_list(format('0x%x', mask), {})}"
    end

    if source.match?(%r{\A[da][0-7](?:-[da][0-7])?(?:/[da][0-7](?:-[da][0-7])?)*\z})
      list = register_range(source, REGISTERS)
      memory = translate_indirect_or_symbol(destination, constants, labels, globals, externals)
      return "movem.l #{list}, #{memory}"
    end
    if destination.match?(%r{\A[da][0-7](?:-[da][0-7])?(?:/[da][0-7](?:-[da][0-7])?)*\z})
      memory = translate_indirect_or_symbol(source, constants, labels, globals, externals)
      list = register_range(destination, REGISTERS)
      return "movem.l #{memory}, #{list}"
    end
    raise UnsupportedSyntax, "unsupported MOVEM register list: #{operands.inspect}"
  end

  def translate_fmovem(operands, constants, labels, globals, externals)
    require_condition(operands.length == 2, 'FMOVEM requires two operands')
    source, destination = operands.map(&:strip)
    if source.start_with?('#')
      mask = integer(source.delete_prefix('#'), constants)
      require_condition(mask.between?(0, 0xff), "FPU register mask is out of range: #{source.inspect}")
      registers = register_range((0..7).filter_map { |index| "fp#{index}" if (mask & (1 << index)) != 0 }.join('/'), FP_REGISTER)
      memory = translate_indirect_or_symbol(destination, constants, labels, globals, externals)
      return "fmovem.x #{registers}, #{memory}"
    end
    if destination.start_with?('#')
      mask = integer(destination.delete_prefix('#'), constants)
      require_condition(mask.between?(0, 0xff), "FPU register mask is out of range: #{destination.inspect}")
      registers = register_range((0..7).filter_map { |index| "fp#{index}" if (mask & (1 << index)) != 0 }.join('/'), FP_REGISTER)
      memory = translate_indirect_or_symbol(source, constants, labels, globals, externals)
      return "fmovem.x #{memory}, #{registers}"
    end
    if source.match?(/\Afp[0-7](?:-fp[0-7])?(?:\/fp[0-7](?:-fp[0-7])?)*\z/)
      registers = register_range(source, FP_REGISTER)
      memory = translate_indirect_or_symbol(destination, constants, labels, globals, externals)
      return "fmovem.x #{registers}, #{memory}"
    end
    if destination.match?(/\Afp[0-7](?:-fp[0-7])?(?:\/fp[0-7](?:-fp[0-7])?)*\z/)
      memory = translate_indirect_or_symbol(source, constants, labels, globals, externals)
      registers = register_range(destination, FP_REGISTER)
      return "fmovem.x #{memory}, #{registers}"
    end
    raise UnsupportedSyntax, "unsupported FMOVEM register list: #{operands.inspect}"
  end

  def expand_symbols(statements, constants, labels, globals)
    identifiers = statements.flat_map { |statement| NextStandaloneAssembly.scan_identifiers(statement) }.uniq
    (identifiers - constants.keys - labels - globals).uniq
  end

  def validate_numeric_branch_target!(target, index, numeric_labels)
    match = target.match(/\A([0-9]+)([fb])\z/)
    return unless match

    definitions = numeric_labels.fetch(match[1], [])
    found = match[2] == 'b' ? definitions.any? { |definition| definition <= index } :
      definitions.any? { |definition| definition > index }
    require_condition(found, "unresolved numeric local branch target: #{target}")
  end

  def translate_directive(body, constants, labels, globals, externals)
    case body
    when '.text', '.data'
      body
    when /\A\.globl\s+(.+)\z/
      names = NextStandaloneAssembly.split_delimited(Regexp.last_match(1), ',')
      require_condition(!names.empty? && names.all? { |name| globals.include?(name) },
                        "unsupported global directive: #{body.inspect}")
      names.map { |name| ".globl #{name}" }.join("\n")
    when /\A\.long\s+(.+)\z/
      values = NextStandaloneAssembly.split_delimited(Regexp.last_match(1), ',')
      require_condition(!values.empty?, 'empty .long directive')
      ".long #{values.map { |value| NextStandaloneAssembly.normalize_symbol(value, constants, labels, globals, externals) }.join(', ')}"
    when /\A\.word\s+(.+)\z/
      values = NextStandaloneAssembly.split_delimited(Regexp.last_match(1), ',')
      require_condition(!values.empty?, 'empty .word directive')
      normalized = values.map do |value|
        numeric = integer(value, constants)
        require_condition(numeric.between?(-32_768, 65_535), "word value is out of range: #{value.inspect}")
        numeric.to_s
      end
      ".short #{normalized.join(', ')}"
    when /\A\.byte\s+(.+)\z/
      values = NextStandaloneAssembly.split_delimited(Regexp.last_match(1), ',')
      require_condition(!values.empty?, 'empty .byte directive')
      normalized = values.map do |value|
        numeric = integer(value, constants)
        require_condition(numeric.between?(-128, 255), "byte value is out of range: #{value.inspect}")
        numeric.to_s
      end
      ".byte #{normalized.join(', ')}"
    else
      raise UnsupportedSyntax, "unsupported assembler directive: #{body.inspect}"
    end
  end

  def translate_instruction(body, index, constants, labels, globals, externals, numeric_labels)
    mnemonic, raw_operands = body.split(/\s+/, 2)
    require_condition(SUPPORTED_MNEMONICS.include?(mnemonic), "unsupported ROM assembler instruction: #{body.inspect}")
    operands = raw_operands.to_s.empty? ? [] : NextStandaloneAssembly.split_delimited(raw_operands, ',')
    return translate_movem(operands, constants, labels, globals, externals) if %w[moveml movml].include?(mnemonic)
    return translate_fmovem(operands, constants, labels, globals, externals) if mnemonic == 'fmovemx'

    opcode = OPCODES.fetch(mnemonic)
    if mnemonic == 'jra' && operands.length == 1 && operands.first.strip.match?(/\A(?:a[0-7]|sp)@\z/)
      opcode = 'jmp'
    end
    translated = operands.map do |operand|
      if opcode == 'mulu.l' && operand.include?(':')
        pair = operand.strip.match(/\A(d[0-7]):(d[0-7])\z/)
        require_condition(pair, "invalid multiply result register pair: #{body.inspect}")
        require_condition(pair[1][1].to_i == pair[2][1].to_i + 1,
                          "invalid multiply result register pair: #{body.inspect}")
        "%#{pair[1]}:%#{pair[2]}"
      else
        translate_indirect_or_symbol(operand, constants, labels, globals, externals)
      end
    end
    if opcode == 'fsqrt.x' && translated.length == 1
      # Sun's unary spelling means to replace the source FP register in place.
      translated << translated.first
    end
    if opcode == 'cmp.l' && translated.length == 2 && translated.first.start_with?('#') &&
       !translated.last.match?(/\A%(?:a[0-7]|sp)\z/)
      opcode = 'cmpi.l'
    end
    if translated.length == 2 && ADDRESS_ARITHMETIC.key?(opcode) &&
       translated[1].match?(/\A%(?:a[0-7]|sp)\z/)
      opcode = ADDRESS_ARITHMETIC.fetch(opcode)
    end
    if opcode.start_with?('eor.') && translated.first&.start_with?('#')
      opcode = opcode.sub('eor.', 'eori.')
    end
    if opcode == 'movec'
      if translated.length == 2 && translated.last == '%usp' && REGISTERS.match?(translated.first.delete_prefix('%'))
        opcode = 'move.l'
      elsif translated.length == 2 && translated.first == '%usp' &&
            translated.last.match?(/\A%a[0-7]\z/)
        opcode = 'move.l'
      end
    end
    if opcode == 'movec'
      valid_control = translated.length == 2 && translated.any? { |operand| CONTROL_REGISTERS.include?(operand.delete_prefix('%')) }
      require_condition(valid_control, "unsupported MOVEC form: #{body.inspect}")
    end
    if BRANCHES.include?(opcode)
      target = translated.last
      validate_numeric_branch_target!(target, index, numeric_labels)
    end
    require_condition(!translated.empty? || %w[rts rte nop fnop].include?(opcode),
                      "missing assembler operands: #{body.inspect}")
    "#{opcode} #{translated.join(', ')}".strip
  end

  def translate_with_stats(source, source_name:, verify_inventory: true)
    require_condition(INPUTS.key?(source_name), "unsupported pinned ROM assembly unit: #{source_name.inspect}")
    original_statements = statements(source)
    layout = split_globals(original_statements)
    constants, labels, globals, = NextStandaloneAssembly.collect_layout(
      layout, 'stand/sacrt0.s', verify_expected_globals: false
    )
    numeric_labels = Hash.new { |hash, key| hash[key] = [] }
    original_statements.each_with_index do |statement, index|
      label, = NextStandaloneAssembly.split_label(statement)
      numeric_labels[label] << index if label&.match?(/\A[0-9]+\z/)
    end
    externals = expand_symbols(layout, constants, labels, globals)
    instruction_counts = Hash.new(0)
    directive_counts = Hash.new(0)
    output = []

    original_statements.each_with_index do |statement, index|
      label, body = NextStandaloneAssembly.split_label(statement)
      translated = []
      translated << "#{label}:" if label
      next output.concat(translated) if body.empty?

      if body.match?(/\A[A-Za-z_][A-Za-z0-9_]*\s*=/)
        assignment = body.match(/\A([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.+)\z/)
        translated << ".set #{assignment[1]}, #{integer(assignment[2], constants)}"
        directive_counts['.set'] += 1
      elsif body.start_with?('.')
        directive_counts[body.split(/\s+/, 2).first] += 1
        translated << translate_directive(body, constants, labels, globals, externals)
      else
        instruction_counts[body.split(/\s+/, 2).first] += 1
        translated << translate_instruction(body, index, constants, labels, globals, externals, numeric_labels)
      end
      output.concat(translated)
    end

    canonical_inventory = JSON.generate({
      instructions: instruction_counts.sort.to_h,
      directives: directive_counts.sort.to_h,
      globals: globals.sort
    })
    inventory_hash = Digest::SHA256.hexdigest(canonical_inventory)
    if verify_inventory
      require_condition(instruction_counts.values.sum == EXPECTED_INSTRUCTION_COUNTS.fetch(source_name),
                        "instruction count changed for #{source_name}")
      require_condition(inventory_hash == EXPECTED_INVENTORY_SHA256.fetch(source_name),
                        "assembly inventory changed for #{source_name}: #{inventory_hash}")
    end
    {
      translated: output.join("\n") + "\n",
      instructions: instruction_counts.sort.to_h,
      instruction_count: instruction_counts.values.sum,
      directives: directive_counts.sort.to_h,
      globals: globals.sort,
      labels: labels.sort,
      constants: constants.sort.to_h,
      inventory_sha256: inventory_hash
    }
  end

  def path_within?(path, root)
    path == root || path.start_with?(root + File::SEPARATOR)
  end

  def prepare(rom_root:, source:, preprocessed:, output:, provenance:)
    root = File.realpath(rom_root)
    original = File.realpath(source)
    require_condition(path_within?(original, root), 'ROM assembly source escapes the read-only ROM root')
    relative = Pathname.new(original).relative_path_from(Pathname.new(root)).to_s
    expected_hash = INPUTS.fetch(relative) { raise UnsupportedSyntax, "unlisted ROM assembly source: #{relative}" }
    actual_hash = Digest::SHA256.file(original).hexdigest
    require_condition(actual_hash == expected_hash, "pinned ROM assembly source changed: #{relative}")
    report = translate_with_stats(File.binread(preprocessed), source_name: relative)
    destination = NextStandaloneC.output_path(output, root, 'translated ROM assembly')
    receipt = NextStandaloneC.output_path(provenance, root, 'ROM assembly provenance')
    require_condition(destination != receipt, 'assembly output and provenance must differ')
    [destination, receipt].each { |path| FileUtils.mkdir_p(File.dirname(path)) }
    File.binwrite(destination, report.fetch(:translated))
    receipt_data = report.reject { |key, _value| key == :translated }.merge(
      source_relative: relative,
      input_sha256: actual_hash,
      preprocessed_sha256: Digest::SHA256.file(preprocessed).hexdigest,
      adapter_sha256: Digest::SHA256.file(__FILE__).hexdigest,
      output_sha256: Digest::SHA256.file(destination).hexdigest
    )
    File.write(receipt, JSON.pretty_generate(receipt_data) + "\n")
    receipt_data
  end
end

if $PROGRAM_NAME == __FILE__
  options = {}
  OptionParser.new do |parser|
    %i[rom_root source preprocessed output provenance].each do |name|
      parser.on("--#{name.to_s.tr('_', '-')} PATH") { |value| options[name] = value }
    end
  end.parse!
  begin
    NextROMAssemblyUnits.prepare(**options)
  rescue StandardError => error
    warn "prepare-rom-asm-units: #{error.message}"
    exit 1
  end
end
