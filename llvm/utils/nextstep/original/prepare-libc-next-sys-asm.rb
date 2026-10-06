#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Build a deliberately bounded, output-only subset of libc/next/sys assembly.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'

SPECIAL_ABI_SOURCES = %w[
  cerror.s execle.s execl.s execv.s fork.s ptrace.s sigtramp.s syscall.s
].freeze
SYSCALL_SAVE_RESTORE = {
  0 => [],
  1 => [],
  2 => { 'move.l %d2, -(%sp)' => 1, 'move.l (%sp)+, %d2' => 2 },
  3 => { '48 e7 30 00' => 1, '4c df 00 0c' => 2 },
  4 => { '48 e7 38 00' => 1, '4c df 00 1c' => 2 },
  5 => { '48 e7 3c 00' => 1, '4c df 00 3c' => 2 },
  6 => { '48 e7 3e 00' => 1, '4c df 00 7c' => 2 }
}.freeze
SHIM_CONTENT = "#include <mach/m68k/syscall_sw.h>\n".freeze
PINNED_INPUTS = {
  'libc/next/sys/Makefile' => '183fd055d24a3cd459053d910780f6d02225a2776af44e79f5b00fcf8f5ff32a',
  'libc/next/sys/SYS.h' => '190e331b751b1e27a517dd7d93c8bd9e757cf896eb8fbebc5bada7428fb42ecf',
  'libc/next/sys/syscall.h' => 'f21b4f651ac2564d1eb4d625e7b7604e7993d7f96237beeb923c4d151783eaa7',
  'libc/next/sys/cframe.h' => '26fb074f251d979ea631ef2922134f696df736c96e04e4e1dbad7643abdbe0d0',
  'libc/next/sys/accept.s' => 'c2aca0dd10283112f80ac1191fbb529a05ef4c2ef04adcf8c4aad8e4580326c1',
  'libc/next/sys/syscall.s' => '193c72fbc0b82d5b882fc4525ce7231cbe74f12e9df06d5d75d6a0a592af7ed0',
  'libc/next/sys/cerror.s' => 'c1f4b46986f49d55a91cc08efc0de24e2200d1c7a7ef735f1fd9ef6e8cf58ebc',
  'libc/next/sys/_exit.s' => 'a4afe66bff2fa77ce5e95bb4b4770fdaf890d97711e38c1e5a984496f4c2e7e7',
  'libc/next/sys/getpid.s' => '76e8cb20ceb887014d2049ca2f35992a8812f3234a06480312f666dfd64bef61',
  'libc/next/sys/close.s' => '987ae2ce2a6029457bc8dc21d1b67737638cd25bf2f68429c1549296304a979b',
  'libc/next/sys/kill.s' => '6d87b6b3009dae93d9f9e1fbb144eec517d65fb99c011eeb0223c0be5a936a0d',
  'libc/next/sys/read.s' => '32c132a59d891b4eb8b7b5a0236beb8499e8837eff0a6c115fbab5a46d6e3c08',
  'libc/next/sys/mount.s' => 'be14432a5a920dccef8e6eb89700bc0637b726a93c2aae7fff31f36efff1851a',
  'libc/next/sys/select.s' => '2bb11c3367075a076decae00a7d318cb0ba04fceed734feb77a20d61363df007',
  'libc/next/sys/mmap.s' => '77ad573980abf311834a888b759687f40ad9f3083c0d8806f56f9d0df20ad6d2',
  'SDK:usr/include/mach/m68k/syscall_sw.h' => 'd9cf24ab22a6a4eb5176a7064c8cdf256c88a97d37acd484533fa09d27c877af'
}.freeze

REGISTER = '(?:d[0-7]|a[0-7]|sp|pc|fp[0-7])'.freeze
REG_OPERAND = "%#{REGISTER}".freeze
NUMBER = '(?:-?(?:0x[0-9a-fA-F]+|[0-9]+))'.freeze
SYMBOL = '[A-Za-z_.$][A-Za-z0-9_.$]*'.freeze

class UnsupportedSyntax < StandardError; end


def check(condition, message)
  raise message unless condition
end


def make_assignment(makefile, name)
  line = makefile.each_line.find do |candidate|
    candidate.match?(/\A#{Regexp.escape(name)}\s*=/)
  end
  raise "historical Makefile is missing #{name}" unless line

  line.split('=', 2).fetch(1).strip
end


def parse_sfiles(makefile)
  match = makefile.match(/^SFILES\s*=\s*(.*?)(?=^\w+\s*=|\z)/m)
  raise 'historical Makefile is missing SFILES' unless match

  match[1].gsub(/\\\s*\n\s*/, ' ').split
end


def verify_makefile!(makefile, manifest_path, source_dir)
  expected_assignments = {
    'BUILDS' => 'STD PROF',
    'CDEFS' => '',
    'CFLAGS' => '$(CDEFS) -I../../../../usr.include',
    'STD_COPTS' => '-O -g',
    'PROF_COPTS' => '-O -pg'
  }
  expected_assignments.each do |name, expected|
    actual = make_assignment(makefile, name)
    check(actual == expected,
          "historical Makefile #{name} changed: expected #{expected.inspect}, got #{actual.inspect}")
  end

  recipe_start = makefile.lines.index { |line| line.match?(/^\.s\.o:\s*$/) }
  check(recipe_start, 'historical Makefile is missing the .s.o recipe')
  recipe = makefile.lines.drop(recipe_start + 1).take_while do |line|
    line.start_with?("\t") || line.strip.empty?
  end.map(&:strip).reject(&:empty?).reject { |line| line.start_with?('@rm ') }
  expected_recipe = [
    '$(CC) -MD -E $(CFLAGS) $(COPTS) -DASSEMBLER $< >x.s',
    '$(AS) x.s -o $@'
  ]
  check(recipe == expected_recipe,
        "historical .s.o recipe changed: #{recipe.inspect}")

  actual_sfiles = parse_sfiles(makefile)
  check(actual_sfiles.length == 127,
        "historical SFILES count changed: expected 127, got #{actual_sfiles.length}")
  check(actual_sfiles.uniq == actual_sfiles, 'historical SFILES contains duplicates')
  manifest = File.readlines(manifest_path, chomp: true).reject(&:empty?)
  check(actual_sfiles == manifest,
        'historical SFILES no longer matches libc-next-sys-sfiles.txt')
  missing = actual_sfiles.reject { |name| File.file?(File.join(source_dir, name)) }
  check(missing.empty?, "historical SFILES entries are missing: #{missing.join(', ')}")
  actual_sfiles
end


def parse_syscall_declarations(source)
  source.each_line.filter_map do |line|
    match = line.match(/^\s*(SYSCALL|SYSCALL_NONAME|PSEUDO)\s*\(([^)]*)\)/)
    next unless match

    kind = match[1]
    fields = match[2].split(',').map(&:strip)
    if kind == 'PSEUDO'
      raise "malformed PSEUDO declaration: #{line.strip}" unless fields.length == 3

      exported, syscall, arity = fields
    else
      raise "malformed #{kind} declaration: #{line.strip}" unless fields.length == 2

      exported = syscall = fields[0]
      arity = fields[1]
    end
    raise "invalid syscall name in #{line.strip}" unless exported.match?(/\A[A-Za-z_][A-Za-z0-9_]*\z/) &&
                                                       syscall.match?(/\A[A-Za-z_][A-Za-z0-9_]*\z/)
    raise "invalid syscall arity in #{line.strip}" unless arity.match?(/\A[0-6]\z/)

    {
      'kind' => kind,
      'exported_name' => exported,
      'syscall_name' => syscall,
      'arity' => arity.to_i
    }
  end
end


def parse_syscall_contracts(sfiles, source_dir, syscall_header)
  numbers_from = lambda do |contents|
    contents.scan(/^\s*#\s*define\s+SYS_(\w+)\s+([0-9]+)\b/)
      .to_h { |name, value| [name, value.to_i] }
  end
  header_numbers = numbers_from.call(syscall_header)

  sfiles.to_h do |source_name|
    source = File.read(File.join(source_dir, source_name))
    local_numbers = numbers_from.call(source)
    declarations = parse_syscall_declarations(source).map do |declaration|
      syscall = declaration.fetch('syscall_name')
      number = local_numbers[syscall] || header_numbers[syscall]
      check(!number.nil?, "#{source_name} refers to missing SYS_#{syscall}")
      declaration.merge(
        'symbol' => "_#{declaration.fetch('exported_name')}",
        'number' => number
      )
    end
    [source_name, declarations]
  end
end


def verify_source_inventory!(sfiles, contracts)
  generic = contracts.filter_map do |source_name, declarations|
    next unless declarations.length == 1

    declaration = declarations.first
    source_name if %w[SYSCALL PSEUDO].include?(declaration.fetch('kind'))
  end
  check(generic.length == 119,
        "expected 119 ordinary SYSCALL/PSEUDO units, got #{generic.length}")
  special = sfiles - generic
  check(special.sort == SPECIAL_ABI_SOURCES.sort,
        "nonstandard syscall ABI inventory changed: #{special.sort.inspect}")
  contracts.each do |source_name, declarations|
    next if generic.include?(source_name)

    check(declarations.all? { |declaration| declaration.fetch('kind') == 'SYSCALL_NONAME' } ||
          declarations.empty?,
          "#{source_name} has an unreviewed mixed syscall macro contract")
  end
  generic
end


def expected_profile_counters(sfiles, source_dir, contracts)
  sfiles.to_h do |source_name|
    declarations = contracts.fetch(source_name)
    names = if declarations.length == 1 &&
               %w[SYSCALL PSEUDO].include?(declarations.first.fetch('kind'))
              [declarations.first.fetch('exported_name')]
            else
              File.read(File.join(source_dir, source_name))
                .scan(/^\s*PROCENTRY\(\s*([A-Za-z_][A-Za-z0-9_]*)\s*\)/)
                .flatten
            end
    [source_name, names.map { |name| "#{name}mcountvar" }]
  end
end


def translate_instruction(statement)
  statement = statement.sub(/\|.*\z/, '').strip
  return [] if statement.empty?

  statement = statement.gsub(/\\#/, '#')
  statement = statement.gsub(/(?<![\w])_(?:[ \t]+)(?=[A-Za-z_])/, '_')

  if (label = statement.match(/\A((?:[A-Za-z_.$][A-Za-z0-9_.$]*|[0-9]+):)\s*(.*)\z/))
    result = [label[1]]
    result.concat(translate_instruction(label[2])) unless label[2].empty?
    return result
  end

  if statement.start_with?('.')
    return [statement] if statement.match?(/\A\.globl\s+#{SYMBOL}\z/)
    return [statement] if statement.match?(/\A\.long\s+#{NUMBER}\z/)
    return [statement] if statement.match?(/\A\.lcomm\s+#{SYMBOL},\s*[1-9][0-9]*\z/)

    raise UnsupportedSyntax,
          "unsupported assembler directive: #{statement.inspect}"
  end

  mnemonic, operands = statement.split(/\s+/, 2)
  aliases = {
    'movl' => 'move.l',
    'moveml' => 'movem.l',
    'moveq' => 'moveq',
    'addql' => 'addq.l',
    'addqw' => 'addq.w',
    'addl' => 'add.l',
    'tstl' => 'tst.l',
    'clrl' => 'clr.l',
    'bras' => 'bra',
    'jcc' => 'bcc',
    'jbsr' => 'bsr.w'
  }
  mnemonic = aliases.fetch(mnemonic, mnemonic)
  mnemonic = 'link.w' if mnemonic == 'link'
  allowed_mnemonics = %w[move.l movem.l moveq addq.l addq.w add.l adda.l tst.l clr.l lea pea trap bcc beq bne bra bsr bsr.w jsr jmp link.w unlk rts]
  raise UnsupportedSyntax, "unsupported assembler mnemonic: #{statement.inspect}" unless allowed_mnemonics.include?(mnemonic)
  operands ||= ''
  operands = operands.gsub(/\b(#{REGISTER})@-/) do
    base = Regexp.last_match(1)
    "-(%#{base})"
  end
  operands = operands.gsub(/\b(#{REGISTER})@\+/) do
    base = Regexp.last_match(1)
    "(%#{base})+"
  end
  # Indexed with explicit zero displacement only (sigtramp); the omitted-
  # displacement spelling crashes the compiler, so it stays unsupported.
  operands = operands.gsub(/\b(a[0-7])@\(0,([ad][0-7]):l:4\)/) do
    "0(%#{Regexp.last_match(1)},%#{Regexp.last_match(2)}.l*4)"
  end
  operands = operands.gsub(/\b(#{REGISTER})@\(([^()]*)\)/) do
    base = Regexp.last_match(1)
    index = Regexp.last_match(2)
    "#{index}(%#{base})"
  end
  operands = operands.gsub(/\b(#{REGISTER})@/) do
    base = Regexp.last_match(1)
    "(%#{base})"
  end
  operands = operands.gsub(/(?<![%\w])(#{REGISTER})(?![\w])/) { "%#{Regexp.last_match(1)}" }
  check(!operands.include?('@') && !operands.bytes.include?(92),
        "unsupported Motorola operand syntax: #{statement.inspect}")
  operands = operands.gsub(/,\s*/, ', ')
  if mnemonic == 'movem.l'
    # Exact syscall_sw.h masks; predecrement encodings reverse the register bits.
    masks = {
      '#0x3000, -(%sp)' => '%d2-%d3, -(%sp)',
      '(%sp)+, #0xc' => '(%sp)+, %d2-%d3',
      '#0x3800, -(%sp)' => '%d2-%d4, -(%sp)',
      '(%sp)+, #0x1c' => '(%sp)+, %d2-%d4',
      '#0x3c00, -(%sp)' => '%d2-%d5, -(%sp)',
      '(%sp)+, #0x3c' => '(%sp)+, %d2-%d5',
      '#0x3e00, -(%sp)' => '%d2-%d6, -(%sp)',
      '(%sp)+, #0x7c' => '(%sp)+, %d2-%d6',
      '#0xc0c0, -(%sp)' => '%d0-%d1/%a0-%a1, -(%sp)',
      '(%sp)+, #0x0303' => '(%sp)+, %d0-%d1/%a0-%a1'
    }
    operands = masks.fetch(operands, operands)
  end

  # LLVM MC rejects ADDQ on address registers. Motorola documents that ADDQ
  # uses the full An and leaves condition codes unchanged there; ADDA.L has
  # the same effect for these two exact +4 operations.
  if (mnemonic == 'addq.l' && operands == '#4, %a0') ||
     (mnemonic == 'addq.w' && operands == '#4, %sp')
    mnemonic = 'adda.l'
  end
  mnemonic = 'adda.l' if mnemonic == 'add.l' && operands == '#12, %sp'
  canonical = operands.empty? ? mnemonic : "#{mnemonic} #{operands}"

  validate_instruction!(canonical)
  [canonical]
end


def validate_instruction!(statement)
  valid = case statement
          when 'move.l (%sp)+, %d2'
            true
          when 'move.l (%sp)+, %d0'
            true
          when 'move.l _environ, -(%sp)'
            true
          when /\Amove\.l 0\(%a0,\s*%d0\.l\*4\), %a0\z/
            true
          when /\Amove\.l (?:#{REG_OPERAND}|\##{NUMBER}|\##{SYMBOL}|\d+\(\%a[0-7]\)|\(%a[0-7]\)), (?:#{REG_OPERAND}|#{SYMBOL}|-\(\%sp\))\z/
            true
          when /\Amove\.l (?:0x[0-9a-fA-F]+|\d+)\(%sp\), (?:#{REG_OPERAND}|-\(%sp\))\z/
            true
          when /\Amove\.l \d+(?:\s*\+\s*\d+)+\(%sp\), -\(%sp\)\z/
            true
          when /\Amove\.l %d[0-7], \(%a[0-7]\)\z/
            true
          when /\Amove\.l %d[0-7], \(%a[0-7]\)\+\z/
            true
          when /\Amovem\.l %d[0-7]-%d[0-7], -\(%sp\)\z/
            true
          when /\Amovem\.l \(%sp\)\+, %d[0-7]-%d[0-7]\z/
            true
          when /\Amovem\.l %d[0-7]-%d[0-7]\/%a[0-7]-%a[0-7], -\(%sp\)\z/
            true
          when /\Amovem\.l \(%sp\)\+, %d[0-7]-%d[0-7]\/%a[0-7]-%a[0-7]\z/
            true
          when /\Amoveq \##{NUMBER}, %d[0-7]\z/
            true
          when /\Aaddq\.(?:l|w) \##{NUMBER}, %(?:a[0-7]|d[0-7]|sp)\z/
            true
          when /\Aadda\.l #4, %(?:a0|sp)\z/
            true
          when /\Aadda\.l #12, %sp\z/
            true
          when /\Atst\.l (?:%d[0-7]|(?:0x[0-9a-fA-F]+|\d+)\(%sp\)|\(%a[0-7]\)\+)\z/
            true
          when /\Aclr\.l (?:%d[0-7]|_errno)\z/
            true
          when /\Alea (?:(?:0x[0-9a-fA-F]+|\d+)\(%sp\)), %(?:a[0-7]|sp)\z/
            true
          when 'lea _sigcatch, %a0'
            true
          when /\Apea (?:0x[0-9a-fA-F]+|\d+)\(%sp\)\z/
            true
          when /\Atrap #(?:[0-7])\z/
            true
          when /\Abcc (?:[0-9]+[fb]|#{SYMBOL})\z/
            true
          when /\A(?:beq|bne) [0-9]+[fb]\z/
            true
          when /\Abra #{SYMBOL}\z/
            true
          when /\Ajsr #{SYMBOL}\z/
            true
          when /\Ajsr \(%a[0-7]\)\z/
            true
          when /\Absr\.w #{SYMBOL}\z/
            true
          when 'link.w %a6, #0'
            true
          when 'unlk %a6'
            true
          when /\Ajmp #{SYMBOL}\z/
            true
          when 'rts'
            true
          else
            false
          end
  raise UnsupportedSyntax, "unsupported translated instruction: #{statement.inspect}" unless valid
end


def translate_preprocessed(contents)
  # cframe.h escapes its assembler immediate marker as \#name##mcountvar.
  # Clang's standard preprocessor stringifies #name, leaving a quoted
  # name token joined to mcountvar. Restore that symbol only when the same
  # expansion declares its matching local common counter.
  counter_reference = /\\?"([A-Za-z_][A-Za-z0-9_.$]*)"mcountvar/
  references = contents.scan(counter_reference).flatten.sort
  counters = contents.scan(/\.lcomm\s+([A-Za-z_][A-Za-z0-9_.$]*)mcountvar,\s*4\b/)
    .flatten.sort
  check(references == counters,
        "PROF counter references do not match local declarations: #{references.inspect} vs #{counters.inspect}")
  contents = contents.gsub(counter_reference) { "##{Regexp.last_match(1)}mcountvar" }

  output = []
  contents.each_line do |line|
    next if line.match?(/\A\s*#\s*(?:\d+|line\b)/)

    line.chomp.split(';').each do |statement|
      output.concat(translate_instruction(statement))
    end
  end
  output.join("\n") + "\n"
end


def run_command(command, chdir:, label:, print_stdout: true)
  stdout, stderr, status = Open3.capture3(*command, chdir: chdir)
  $stderr.write(stderr) unless stderr.empty?
  $stdout.write(stdout) if print_stdout && !stdout.empty?
  raise "#{label} failed (#{status.exitstatus}): #{command.join(' ')}" unless status.success?

  stdout
end


def verify_dependencies!(depfile, work_dir, expected)
  normalized = File.read(depfile).gsub(/\\\r?\n/, ' ')
  body = normalized.split(':', 2).fetch(1)
  actual = body.split.map { |path| File.expand_path(path, work_dir) }.sort
  expected_paths = expected.map { |path| File.expand_path(path) }.sort
  check(actual == expected_paths,
        "preprocessor dependency set changed: #{(actual - expected_paths) + (expected_paths - actual)}")
end


def verify_syscall_wrapper!(source_name, contract, compact, disassembly)
  name = source_name.delete_suffix('.s')
  syscall_number = contract.fetch('number')
  nargs = contract.fetch('arity')
  symbol = contract.fetch('symbol')
  check(compact.include?("#{symbol}:"), "#{name} object is missing #{symbol}")
  check(compact.include?("move.l ##{syscall_number}, %d0"),
        "#{name} object changed SYS_#{contract.fetch('syscall_name')} or its D0 setup")
  check(compact.include?('move.l %sp, %a0'),
        "#{name} object is missing the stack argument base")

  argument_loads = disassembly.scan(/move\.l\s+\((\d+),\s*%a0\),\s*%d(\d+)/)
    .map { |offset, reg| [offset.to_i, reg.to_i] }
  expected_loads = (1..nargs).map { |arg| [arg * 4, arg] }
  check(argument_loads == expected_loads,
        "#{name} argument loads changed: expected #{expected_loads.inspect}, got #{argument_loads.inspect}")

  save_restore = SYSCALL_SAVE_RESTORE.fetch(nargs)
  save_restore.each do |expected, expected_count|
    count = compact.scan(Regexp.new(Regexp.escape(expected))).length
    check(count == expected_count,
          "#{name} object expected #{expected_count} arity-#{nargs} save/restore forms #{expected.inspect}, got #{count}")
  end
  if nargs == 2
    check(!compact.include?('movem.l') &&
          compact.scan(/move\.l %d[0-7], -\(%sp\)/).length == 1 &&
          compact.scan(/move\.l \(%sp\)\+, %d[0-7]/).length == 2,
          "#{name} object changed its single D2 save/restore")
  elsif nargs >= 3
    check(compact.scan(/movem\.l/).length == 3 &&
          !compact.match?(/move\.l %d[0-7], -\(%sp\)/) &&
          !compact.match?(/move\.l \(%sp\)\+, %d[0-7]/),
          "#{name} object has an extra or missing register save/restore")
  else
    check(!compact.include?('movem.l') && !compact.include?('-(%sp)') &&
          !compact.include?('(%sp)+'),
          "#{name} unexpectedly saves a register")
  end
  check(compact.scan(/\brts\b/).length >= 1,
        "#{name} object has no return on its error path")
  check(compact.match?(/trap #4.*bcc \$[0-9a-f]+.*jsr \$0/),
        "#{name} object is missing its trap-4 carry/error path")
  check(compact.include?(' cerror'),
        "#{name} object is missing its cerror relocation")
end

SPECIAL_EXPORTS = {
  'cerror.s' => %w[cerror],
  'execle.s' => %w[_execle],
  'execl.s' => %w[_execl],
  'execv.s' => %w[_execv],
  'fork.s' => %w[_fork _vfork],
  'ptrace.s' => %w[_ptrace],
  'sigtramp.s' => %w[__sigtramp],
  'syscall.s' => %w[_syscall]
}.freeze


def verify_defined_exports!(source_name, symbols, expected)
  symbol_lines = symbols.lines.select { |line| line.match?(/^\S+\s+g\s+F\s+/) }
  defined = symbol_lines.map { |line| line.split.last }
  missing = expected - defined
  check(missing.empty?,
        "#{source_name} object is missing defined exported function symbols: #{missing.inspect}")
end


def verify_vfork_branch!(disassembly, symbols)
  address_for = lambda do |symbol|
    line = symbols.lines.find do |candidate|
      candidate.match?(/^([0-9a-fA-F]+)\s+g\s+F\s+\S+\s+#{Regexp.escape(symbol)}$/)
    end
    check(line, "fork object is missing symbol address for #{symbol}")
    Integer(line.match(/^([0-9a-fA-F]+)/)[1], 16)
  end
  fork_address = address_for.call('_fork')
  vfork_address = address_for.call('_vfork')
  branches = disassembly.lines.filter_map do |line|
    match = line.match(/^\s*([0-9a-fA-F]+):\s+60\s+([0-9a-fA-F]{2})\s+bra\b/)
    [Integer(match[1], 16), Integer(match[2], 16)] if match
  end
  check(branches.length == 1,
        "fork object has an unexpected _vfork branch encoding: #{branches.inspect}")
  branch_address, displacement_byte = branches.fetch(0)
  displacement = displacement_byte >= 0x80 ? displacement_byte - 0x100 : displacement_byte
  target = branch_address + 2 + displacement
  check(branch_address == vfork_address && target == fork_address,
        "_vfork branch reaches 0x#{target.to_s(16)}, expected _fork at 0x#{fork_address.to_s(16)}")
end


def verify_profile_expansion!(source_name, profile, counters, disassembly, symbols)
  instrumented = !counters.empty?
  has_mcount = disassembly.include?('mcount') || symbols.include?('mcount')
  if profile == 'STD'
    check(!has_mcount, "#{source_name} STD object unexpectedly contains profiling instrumentation")
    return
  end

  if instrumented
    link_count = disassembly.scan(/link\.w\s+%a6,\s*#0/).length
    move_immediates = disassembly.scan(/move\.l\s+#([0-9]+),\s*%a0/).flatten.map(&:to_i)
    bsr_count = disassembly.scan(/\bbsr(?:\.w|\.l)?\s+\$[0-9a-f]+/).length
    unlk_count = disassembly.scan(/unlk\s+%a6/).length
    mcount_relocations = disassembly.lines.count { |line| line.rstrip.end_with?(' mcount') }
    check(link_count == counters.length && bsr_count == counters.length &&
          mcount_relocations == counters.length && unlk_count == counters.length,
          "#{source_name} PROF prologue counts changed: link=#{link_count}, bsr=#{bsr_count}, mcount relocations=#{mcount_relocations}, unlk=#{unlk_count}, expected=#{counters.length}")
    counter_addresses = counters.map do |counter|
      line = symbols.lines.find do |candidate|
        candidate.match?(/^([0-9a-fA-F]+)\s+l\s+O\s+__DATA,__bss\s+#{Regexp.escape(counter)}$/)
      end
      check(line, "#{source_name} PROF object is missing local BSS counter #{counter}")
      Integer(line.match(/^([0-9a-fA-F]+)/)[1], 16)
    end
    check(move_immediates.sort == counter_addresses.sort,
          "#{source_name} PROF mcountvar address operands #{move_immediates.inspect} do not name counters #{counter_addresses.inspect}")
  else
    check(!has_mcount, "#{source_name} PROF object has unexpected profiling instrumentation")
  end
end


def verify_object!(source_name, declarations, object, objdump, output_dir, profile,
                   profile_counters, syscall_numbers)
  name = source_name.delete_suffix('.s')
  disassembly = run_command([objdump, '--macho', '--disassemble', '--reloc', object],
                            chdir: output_dir, label: "llvm-objdump #{name}", print_stdout: false)
  headers = run_command([objdump, '--macho', '--private-headers', object],
                        chdir: output_dir, label: "llvm-objdump headers #{name}", print_stdout: false)
  symbols = run_command([objdump, '--macho', '--syms', object],
                        chdir: output_dir, label: "llvm-objdump symbols #{name}", print_stdout: false)
  full_contents = if name == 'sigtramp'
                    run_command([objdump, '--macho', '--full-contents', object],
                                chdir: output_dir, label: 'llvm-objdump sigtramp bytes',
                                print_stdout: false)
                  else
                    ''
                  end
  check(headers.match?(/MH_MAGIC\s+6\s+2\s+0x[0-9A-Fa-f]+\s+OBJECT/),
        "#{name} did not produce the pinned M68k/M68040 Mach-O object header")
  compact = disassembly.gsub(/\s+/, ' ')
  byte_dump = full_contents.lines.filter_map do |line|
    line.match(/^\s*[0-9a-fA-F]{4}\s+([0-9a-fA-F ]+?)\s{2,}/)&.captures&.first
  end.join.delete(' ')
  generic = declarations.length == 1 &&
            %w[SYSCALL PSEUDO].include?(declarations.first.fetch('kind'))
  expected_exports = generic ? [declarations.first.fetch('symbol')] : SPECIAL_EXPORTS.fetch(source_name)
  verify_defined_exports!(source_name, symbols, expected_exports)
  verify_profile_expansion!(source_name, profile, profile_counters, disassembly, symbols)

  if generic
    verify_syscall_wrapper!(source_name, declarations.first, compact, disassembly)
  else
    case name
    when 'syscall'
    check(compact.include?('_syscall:'), 'syscall object is missing _syscall')
    check(compact.include?('adda.l #4, %a0') &&
          compact.include?('move.l (%a0), %d0') && compact.include?('trap #4'),
          'syscall object is missing its stack code load or trap-4 instruction')
    argument_loads = disassembly.scan(/move\.l\s+\((\d+),\s*%a0\),\s*%d(\d+)/)
      .map { |offset, reg| [offset.to_i, reg.to_i] }
    expected_loads = (1..6).map { |arg| [arg * 4, arg] }
    check(argument_loads == expected_loads,
          "syscall indirect argument loads changed: #{argument_loads.inspect}")
    check(compact.include?('48 e7 3e 00') && compact.include?('4c df 00 7c'),
          'syscall object changed the historical D2-D6 save/restore masks')
    check(compact.include?(' cerror'), 'syscall object is missing its cerror relocation')
    when 'cerror'
    check(compact.include?('cerror:'), 'cerror object is missing cerror')
    check(compact.include?('_errno') && compact.include?('_cthread_set_errno_self'),
          'cerror object is missing errno or thread-error relocations')
    check(compact.include?('70 ff') && compact.include?('adda.l #4, %sp'),
          'cerror object is missing the sign-extended -1 return value or stack cleanup')
    when 'ptrace'
      contract = declarations.fetch(0)
      check(compact.include?("move.l ##{contract.fetch('number')}, %d0") &&
            compact.match?(/clr\.l \$0/) && disassembly.include?('_errno'),
            'ptrace changed its SYS_ptrace number or initial errno clear')
      verify_syscall_wrapper!(source_name, contract, compact, disassembly)
    when 'fork'
      contract = declarations.fetch(0)
            check(compact.include?("move.l ##{contract.fetch('number')}, %d0") &&
                  compact.include?('jsr $0') && compact.include?('__cthread_fork_prepare') &&
                  compact.include?('_fork_mach_init') && compact.include?('__cthread_fork_child') &&
            compact.include?('__cthread_fork_parent') &&
            compact.include?('move.l %sp, %a0') && compact.include?('trap #4') &&
            compact.match?(/bcc \$[0-9a-f]+/) && compact.include?(' cerror'),
            'fork changed its trap number or parent/child thread hooks')
      verify_vfork_branch!(disassembly, symbols)
    when 'execl'
      check(compact.include?('_execl:') && compact.include?('jsr $0') &&
            compact.include?('_execv') && compact.include?('addq.l #8, %sp'),
            'execl changed its argument vector call or stack cleanup')
    when 'execle'
      check(compact.include?('_execle:') && compact.include?('jsr $0') &&
            compact.include?('_execve') && compact.match?(/lea \(12,%sp\), %sp/),
            'execle changed its env/argv call or stack cleanup')
    when 'execv'
      check(compact.include?('_execv:') && compact.include?('_environ') &&
            compact.include?('_execve') && compact.match?(/lea \(12,%sp\), %sp/),
            'execv changed its environment, argv call, or stack cleanup')
    when 'sigtramp'
      check(compact.include?('__sigtramp:') && compact.include?('48 e7 c0 c0') &&
            compact.include?('4c df 03 03') &&
            compact.include?("move.l ##{syscall_numbers.fetch('sigreturn')}, %d0") &&
            compact.include?('trap #4') && compact.include?('_sigcatch') &&
            compact.include?('_abort'),
            'sigtramp changed its saved registers, handler lookup, sigreturn, or abort path')
      check(byte_dump.downcase.include?('f227e003') && byte_dump.downcase.include?('f227bc00') &&
            byte_dump.downcase.include?('f21f9c00') && byte_dump.downcase.include?('f21fd0c0'),
            'sigtramp changed the GNU floating-point save/restore instructions')
    else
      raise "no ABI checks defined for #{source_name}"
    end
  end

  disassembly_path = File.join(output_dir, "#{name}.disassembly.txt")
  headers_path = File.join(output_dir, "#{name}.headers.txt")
  symbols_path = File.join(output_dir, "#{name}.symbols.txt")
  full_contents_path = File.join(output_dir, "#{name}.contents.txt")
  File.write(disassembly_path, disassembly)
  File.write(headers_path, headers)
  File.write(symbols_path, symbols)
  File.write(full_contents_path, full_contents) unless full_contents.empty?
  {
    'object' => Digest::SHA256.file(object).hexdigest,
    'disassembly' => Digest::SHA256.file(disassembly_path).hexdigest,
    'headers' => Digest::SHA256.file(headers_path).hexdigest,
    'symbols' => Digest::SHA256.file(symbols_path).hexdigest,
    'full_contents' => full_contents.empty? ? nil : Digest::SHA256.file(full_contents_path).hexdigest
  }
end


def self_test!
  declarations = parse_syscall_declarations(<<~ASM)
    SYSCALL(read, 3); rts
    SYSCALL(write, 4); rts
    SYSCALL(open, 5); rts
    SYSCALL(close, 6); rts
    SYSCALL(sync, 0); rts
    SYSCALL(kill, 1); rts
    SYSCALL(dup, 2); rts
    PSEUDO(geteuid, getuid, 0)
  ASM
  arities = declarations.take(7).map { |declaration| declaration.fetch('arity') }.sort
  check(arities == (0..6).to_a,
        "syscall contract parser must preserve arities 0-6: #{arities.inspect}")
  check(declarations.last == {
          'kind' => 'PSEUDO', 'exported_name' => 'geteuid',
          'syscall_name' => 'getuid', 'arity' => 0
        },
        "syscall contract parser changed PSEUDO symbol semantics: #{declarations.last.inspect}")
  check(SPECIAL_ABI_SOURCES.length == 8 &&
        SPECIAL_ABI_SOURCES.uniq == SPECIAL_ABI_SOURCES,
        'special ABI source inventory must remain explicit and unique')

  sample = <<~ASM
    .globl _ accept
    _ accept:
    movl sp,a0; movl d2,sp@-; movl sp@+,d2; moveml \\#0x3000,sp@-; moveml sp@+,\\#0xc; moveml \\#0x3800,sp@-; moveml sp@+,\\#0x1c; moveml \\#0x3c00,sp@-; moveml sp@+,\\#0x3c; addql \#4,a0; addqw \#4,sp; trap \\#4; jcc 1f; jsr cerror
    1: moveml sp@+,\\#0xc; rts
  ASM
  translated = translate_preprocessed(sample)
  check(translated.include?(".globl _accept\n_accept:"),
        "translator did not join exact old `_ name` form: #{translated.inspect}")
  expected_translations = [
    'move.l %sp, %a0',
    'move.l %d2, -(%sp)',
    'move.l (%sp)+, %d2',
    'movem.l %d2-%d4, -(%sp)',
    '(%sp)+, %d2-%d4',
    'movem.l %d2-%d5, -(%sp)',
    '(%sp)+, %d2-%d5',
    'adda.l #4, %a0',
    'adda.l #4, %sp',
    'bcc 1f'
  ]
  missing_translations = expected_translations.reject do |expected|
    translated.include?(expected)
  end
  check(missing_translations.empty?,
        "translator missed Motorola forms: #{missing_translations.inspect}")
  prof_sample = <<~'ASM'
    movl \"accept"mcountvar,a0
    .lcomm acceptmcountvar,4
  ASM
  prof_translation = translate_preprocessed(prof_sample)
  check(prof_translation.include?('move.l #acceptmcountvar, %a0') &&
        prof_translation.include?('.lcomm acceptmcountvar,4'),
        'translator did not restore the profiled counter symbol from its local declaration')
  begin
    translate_preprocessed("fmovem fp0/fp1,sp@-\n")
  rescue UnsupportedSyntax
    # Expected: the adapter must reject unrelated FPU syntax.
  else
    raise 'translator accepted an unsupported FPU instruction'
  end

  begin
    translate_preprocessed("movl sp@+,d3\n")
  rescue UnsupportedSyntax
    # Only the exact D2/D0 restores observed in the STD sources are allowed.
  else
    raise 'translator accepted an unsupported stack postincrement register'
  end
  {
    ".long 0xf227e003\n" => ".long 0xf227e003\n",
    "link a6,#0\n" => 'link.w %a6, #0',
    "movl #readmcountvar,a0\n" => 'move.l #readmcountvar, %a0',
    "jbsr mcount\n" => 'bsr.w mcount',
    "unlk a6\n" => 'unlk %a6',
    "movl sp@(0x4),a0\n" => 'move.l 0x4(%sp), %a0',
    "movl sp@(0xc),sp@-\n" => 'move.l 0xc(%sp), -(%sp)',
    "movl _environ,sp@-\n" => 'move.l _environ, -(%sp)',
    "pea sp@(0x8)\n" => 'pea 0x8(%sp)',
    "lea sp@(0x8),a1\n" => 'lea 0x8(%sp), %a1',
    "lea sp@(12),sp\n" => 'lea 12(%sp), %sp',
    "lea _sigcatch,a0\n" => 'lea _sigcatch, %a0',
    "tstl sp@(0x4)\n" => 'tst.l 0x4(%sp)',
    "tstl d1\n" => 'tst.l %d1',
    "tstl a1@+\n" => 'tst.l (%a1)+',
    "beq 1f\n" => 'beq 1f',
    "bne 1b\n" => 'bne 1b',
    "clrl d0\n" => 'clr.l %d0',
    "clrl _errno\n" => 'clr.l _errno',
    "addl #12,sp\n" => 'adda.l #12, %sp',
    "bras _fork\n" => 'bra _fork',
    "movl d0,a0@+\n" => 'move.l %d0, (%a0)+',
    "movl d1,a0@\n" => 'move.l %d1, (%a0)',
    "movl sp@+,d0\n" => 'move.l (%sp)+, %d0',
    "movl sp@(16),d0\n" => 'move.l 16(%sp), %d0',
    "jsr a0@\n" => 'jsr (%a0)',
    "jmp _abort\n" => 'jmp _abort',
    "movl a0@(0,d0:l:4),a0\n" => 'move.l 0(%a0, %d0.l*4), %a0',
    "movl sp@(8+0+16 +36),sp@-\n" => 'move.l 8+0+16 +36(%sp), -(%sp)',
    "moveml #0xc0c0,sp@-\n" => 'movem.l %d0-%d1/%a0-%a1, -(%sp)',
    "moveml sp@+,#0x0303\n" => 'movem.l (%sp)+, %d0-%d1/%a0-%a1'
  }.each do |input, expected|
    actual = translate_preprocessed(input)
    check(actual.include?(expected),
          "translator missed Motorola form #{input.inspect}: #{actual.inspect}")
  end
  [
    ".long _sigcatch\n",
    "fmovem sp@+,fpc/fps/fpi\n",
    "movl a0@(d0:l:4),a0\n",
    "moveml #0xffff,sp@-\n",
    "pea _sigcatch\n",
    "jmp a0\n"
  ].each do |input|
    begin
      translate_preprocessed(input)
    rescue UnsupportedSyntax
      # Expected: fail closed on FPU, omitted-displacement indexed,
      # unknown movem mask, absolute pea, and register jmp spellings.
    else
      raise "translator accepted unsupported syntax: #{input.inspect}"
    end
  end
  puts 'translator fail-closed self-test passed'
end


def main
  options = {}
  OptionParser.new do |parser|
    parser.banner = 'prepare-libc-next-sys-asm.rb --source-root DIR --sysroot DIR --clang FILE --llvm-mc FILE --llvm-objdump FILE --llvm-ar FILE --manifest FILE --output-dir DIR'
    parser.on('--source-root DIR') { |value| options[:source_root] = value }
    parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
    parser.on('--clang FILE') { |value| options[:clang] = value }
    parser.on('--llvm-mc FILE') { |value| options[:llvm_mc] = value }
    parser.on('--llvm-objdump FILE') { |value| options[:llvm_objdump] = value }
    parser.on('--llvm-ar FILE') { |value| options[:llvm_ar] = value }
    parser.on('--manifest FILE') { |value| options[:manifest] = value }
    parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
  end.parse!

  self_test!
  %i[source_root sysroot clang llvm_mc llvm_objdump llvm_ar manifest output_dir].each do |key|
    raise "missing --#{key.to_s.tr('_', '-')}" unless options[key]
  end
  %i[source_root sysroot].each do |key|
    raise "not a directory: #{options[key]}" unless File.directory?(options[key])
  end
  %i[clang llvm_mc llvm_objdump llvm_ar manifest].each do |key|
    raise "not a file: #{options[key]}" unless File.file?(options[key])
  end

  source_root = File.realpath(options[:source_root])
  source_dir = File.join(source_root, 'libc-34.1/libc/next/sys')
  source_hash_manifest = File.join(File.dirname(__FILE__), 'libc-next-sys-source-sha256.txt')
  check(File.file?(source_hash_manifest), "missing source hash manifest: #{source_hash_manifest}")
  sdk_root = File.realpath(options[:sysroot])
  allowed_output_root = File.realpath('/mnt/build/llvm')
  requested_output_dir = File.expand_path(options[:output_dir])
  check(requested_output_dir.start_with?("#{allowed_output_root}/"),
        'assembly outputs must stay below /mnt/build/llvm')
  FileUtils.mkdir_p(requested_output_dir)
  output_dir = File.realpath(requested_output_dir)
  check(output_dir.start_with?("#{allowed_output_root}/"),
        'resolved assembly outputs must stay below /mnt/build/llvm')
  read_only_inputs = [source_root, sdk_root, File.realpath(options[:clang]),
                      File.realpath(options[:llvm_mc]),
                      File.realpath(options[:llvm_objdump]),
                      File.realpath(options[:llvm_ar]),
                      File.realpath(options[:manifest]), File.realpath(source_hash_manifest),
                      File.realpath(__FILE__)]
  read_only_inputs.each do |input|
    overlaps = output_dir == input || output_dir.start_with?("#{input}/") ||
               input.start_with?("#{output_dir}/")
    check(!overlaps, "assembly output overlaps read-only input: #{input}")
  end

  input_paths = PINNED_INPUTS.to_h do |relative, expected_hash|
    if relative.start_with?('SDK:')
      path = File.join(sdk_root, relative.delete_prefix('SDK:'))
    else
      path = File.join(File.join(source_root, 'libc-34.1'), relative)
    end
    check(File.file?(path), "missing fingerprinted input: #{path}")
    actual_hash = Digest::SHA256.file(path).hexdigest
    check(actual_hash == expected_hash,
          "fingerprinted input changed: #{path} (#{actual_hash})")
    [path, actual_hash]
  end

  makefile = File.read(File.join(source_dir, 'Makefile'))
  sfiles = verify_makefile!(makefile, options[:manifest], source_dir)
  source_hashes = {}
  File.readlines(source_hash_manifest, chomp: true).each do |line|
    next if line.empty?

    match = line.match(/\A([0-9a-f]{64})  ([A-Za-z0-9_]+\.s)\z/)
    check(match, "malformed source hash entry: #{line.inspect}")
    hash, source_name = match.captures
    check(!source_hashes.key?(source_name), "duplicate source hash entry: #{source_name}")
    source_hashes[source_name] = hash
  end
  check(source_hashes.keys == sfiles,
        'source hash manifest no longer matches the ordered historical SFILES list')
  source_hashes.each do |source_name, expected_hash|
    path = File.join(source_dir, source_name)
    actual_hash = Digest::SHA256.file(path).hexdigest
    check(actual_hash == expected_hash,
          "historical assembly source changed: #{source_name} (#{actual_hash})")
    input_paths[path] = actual_hash
  end
  syscall_header = File.read(File.join(source_dir, 'syscall.h'))
  contracts = parse_syscall_contracts(sfiles, source_dir, syscall_header)
  ordinary_sources = verify_source_inventory!(sfiles, contracts)
  syscall_numbers = syscall_header.scan(/^\s*#\s*define\s+SYS_(\w+)\s+([0-9]+)\b/)
    .to_h { |name, value| [name, value.to_i] }
  check(syscall_numbers.key?('sigreturn'), 'syscall.h is missing SYS_sigreturn')
  profile_counters = expected_profile_counters(sfiles, source_dir, contracts)

  shim_dir = File.join(output_dir, 'compat/include/next')
  shim_path = File.join(shim_dir, 'syscall_sw.h')
  FileUtils.mkdir_p(shim_dir)
  if File.exist?(shim_path) || File.symlink?(shim_path)
    check(!File.symlink?(shim_path) && File.file?(shim_path) &&
          File.read(shim_path) == SHIM_CONTENT,
          "unexpected output syscall header shim: #{shim_path}")
  else
    File.write(shim_path, SHIM_CONTENT)
  end

  workspace_libc = File.join(output_dir, 'libc-34.1')
  include_link = File.join(workspace_libc, 'usr.include')
  FileUtils.mkdir_p(workspace_libc)
  if File.symlink?(include_link)
    check(File.realpath(include_link) == File.realpath(File.join(source_root, 'libc-34.1/usr.include')),
          "unexpected output include link: #{include_link}")
  else
    check(!File.exist?(include_link), "refusing to replace output path: #{include_link}")
    File.symlink(File.join(source_root, 'libc-34.1/usr.include'), include_link)
  end

  expected_dependencies = [
    File.join(source_dir, 'SYS.h'),
    File.join(source_dir, 'syscall.h'),
    File.join(source_dir, 'cframe.h'),
    shim_path,
    File.join(sdk_root, 'usr/include/mach/m68k/syscall_sw.h')
  ]
  profile_receipts = {}
  %w[STD PROF].each do |profile|
    profile_dir = File.join(output_dir, 'profiles', profile)
    work_dir = File.join(output_dir, "libc-34.1/libc/next/sys/#{profile}_OBJS")
    FileUtils.mkdir_p(profile_dir)
    FileUtils.mkdir_p(work_dir)
    outputs = {}

    sfiles.each do |source_name|
      stem = File.basename(source_name, '.s')
      source_path = File.join(source_dir, source_name)
      preprocessed = File.join(profile_dir, "#{stem}.pp.s")
      depfile = File.join(profile_dir, "#{stem}.d")
      translated_path = File.join(profile_dir, "#{stem}.translated.s")
      object = File.join(profile_dir, "#{stem}.o")
      profile_flags = if profile == 'STD'
                        %w[-O -g]
                      else
                        %w[-O -pg -DPROF]
                      end
      command = [
        File.realpath(options[:clang]), '--target=m68k-next-nextstep', "--sysroot=#{sdk_root}",
        '-mcpu=M68040', '-MD', '-E', '-Wno-extra-tokens',
        '-I../../../../usr.include', "-I#{File.dirname(File.dirname(shim_path))}",
        *profile_flags, '-D__GNU__', '-DASSEMBLER', '-MF', depfile, '-o', preprocessed, source_path
      ]
      run_command(command, chdir: work_dir, label: "preprocess #{profile} #{source_name}")
      dependencies = source_name == 'cerror.s' ? [source_path] : [source_path] + expected_dependencies
      verify_dependencies!(depfile, work_dir, dependencies)
      translated = translate_preprocessed(File.read(preprocessed))
      File.write(translated_path, translated)
      mc_command = [
        File.realpath(options[:llvm_mc]), '--triple=m68k-next-nextstep', '--mcpu=M68040',
        '--filetype=obj', '-o', object, translated_path
      ]
      run_command(mc_command, chdir: profile_dir, label: "assemble #{profile} #{source_name}")
      outputs[stem] = verify_object!(source_name, contracts.fetch(source_name), object,
                                     File.realpath(options[:llvm_objdump]), profile_dir,
                                     profile, profile_counters.fetch(source_name), syscall_numbers)
    end

    archive = File.join(profile_dir, 'libc-next-sys-asm.a')
    object_names = sfiles.map { |source_name| "#{File.basename(source_name, '.s')}.o" }
    run_command([File.realpath(options[:llvm_ar]), 'crsD', archive, *object_names],
                chdir: profile_dir, label: "archive #{profile} libc/next/sys assembly")
    archive_members = run_command([File.realpath(options[:llvm_ar]), 't', archive],
                                  chdir: profile_dir,
                                  label: "list #{profile} libc/next/sys assembly archive",
                                  print_stdout: false).lines.map(&:strip)
    check(archive_members == object_names,
          "#{profile} archive members no longer match ordered SFILES")
    profile_receipts[profile] = {
      'historical_copts' => profile == 'STD' ? '-O -g' : '-O -pg',
      'preprocessor_flags' => profile == 'STD' ?
        %w[-O -g -D__GNU__ -DASSEMBLER -Wno-extra-tokens] :
        %w[-O -pg -DPROF -D__GNU__ -DASSEMBLER -Wno-extra-tokens],
      'PROF_macro' => profile == 'PROF' ?
        'explicit compatibility definition; the historical -pg flag does not define PROF during preprocessing' : nil,
      'compiled' => outputs.length,
      'objects' => outputs,
      'archive' => {
        'path' => archive,
        'sha256' => Digest::SHA256.file(archive).hexdigest,
        'member_order' => 'historical SFILES manifest order; llvm-ar creates the symbol index',
        'members' => archive_members
      }
    }
  end

  receipt = {
    'scope' => 'complete 127-unit STD and PROF syscall-assembly archives; no complete libc C archive or guest runtime claim',
    'historical_recipe' => {
      'makefile_sha256' => input_paths.fetch(File.join(source_root, 'libc-34.1/libc/next/sys/Makefile')),
      'preprocess' => '$(CC) -MD -E $(CFLAGS) $(COPTS) -DASSEMBLER $< >x.s',
      'assemble' => '$(AS) x.s -o $@',
      'std_copts' => '-O -g',
      'prof_copts' => '-O -pg',
      'compatibility_definitions' => {
        '__GNU__' => 'selects the archived GNU assembly macro branch under Clang',
        'PROF' => 'explicitly selects archived profiling PROCENTRY/ASENTRY macros; not implied by -pg'
      },
      'archive_note' => 'Reproducibility archive uses the exact SFILES order and llvm-ar symbol index; the archived lorder|tsort ordering is not claimed.'
    },
    'source_root' => source_root,
    'sdk_root' => sdk_root,
    'sfiles' => {
      'count' => sfiles.length,
      'sha256' => Digest::SHA256.hexdigest(sfiles.join("\n") + "\n"),
      'manifest' => File.realpath(options[:manifest]),
      'source_hash_manifest' => {
        'path' => File.realpath(source_hash_manifest),
        'sha256' => Digest::SHA256.file(source_hash_manifest).hexdigest
      },
      'compiled' => sfiles
    },
    'syscall_contracts' => contracts,
    'shim' => {
      'path' => shim_path,
      'sha256' => Digest::SHA256.hexdigest(SHIM_CONTENT),
      'text' => SHIM_CONTENT
    },
    'inputs' => input_paths,
    'tools' => %i[clang llvm_mc llvm_objdump llvm_ar].to_h do |key|
      path = File.realpath(options[key])
      [key.to_s, { 'path' => path, 'sha256' => Digest::SHA256.file(path).hexdigest }]
    end,
    'profiles' => profile_receipts
  }
  receipt_path = File.join(output_dir, 'receipt.json')
  File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
  puts "libc/next/sys: archived #{profile_receipts.fetch('STD').fetch('compiled')}/#{sfiles.length} STD and #{profile_receipts.fetch('PROF').fetch('compiled')}/#{sfiles.length} PROF assembly units"
  puts "receipt: #{receipt_path}"
end

if ARGV == ['--self-test']
  self_test!
else
  begin
    main
  rescue StandardError => error
    warn "libc/next/sys assembly check failed: #{error.message}"
    exit 1
  end
end
