#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Build a deliberately bounded, output-only subset of libc/next/sys assembly.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'

SUPPORTED_SOURCES = %w[
  accept.s syscall.s cerror.s _exit.s getpid.s close.s kill.s read.s
  mount.s select.s mmap.s
].freeze
SYSCALL_WRAPPERS = {
  'getpid' => [20, 0],
  'close' => [6, 1],
  'kill' => [37, 2],
  'read' => [3, 3],
  'mount' => [167, 4],
  'select' => [93, 5],
  'mmap' => [71, 6]
}.freeze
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
    check(statement.match?(/\A\.globl\s+#{SYMBOL}\z/),
          "unsupported assembler directive: #{statement.inspect}")
    return [statement]
  end

  mnemonic, operands = statement.split(/\s+/, 2)
  aliases = {
    'movl' => 'move.l',
    'moveml' => 'movem.l',
    'moveq' => 'moveq',
    'addql' => 'addq.l',
    'addqw' => 'addq.w',
    'jcc' => 'bcc'
  }
  mnemonic = aliases.fetch(mnemonic, mnemonic)
  allowed_mnemonics = %w[move.l movem.l moveq addq.l addq.w trap bcc jsr rts]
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
      '(%sp)+, #0x7c' => '(%sp)+, %d2-%d6'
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
  canonical = operands.empty? ? mnemonic : "#{mnemonic} #{operands}"

  validate_instruction!(canonical)
  [canonical]
end


def validate_instruction!(statement)
  valid = case statement
          when 'move.l (%sp)+, %d2'
            true
          when /\Amove\.l (?:#{REG_OPERAND}|\##{NUMBER}|\d+\(\%a[0-7]\)|\(%a[0-7]\)), (?:#{REG_OPERAND}|#{SYMBOL}|-\(\%sp\))\z/
            true
          when /\Amovem\.l %d[0-7]-%d[0-7], -\(%sp\)\z/
            true
          when /\Amovem\.l \(%sp\)\+, %d[0-7]-%d[0-7]\z/
            true
          when /\Amoveq \##{NUMBER}, %d[0-7]\z/
            true
          when /\Aaddq\.(?:l|w) \##{NUMBER}, %(?:a[0-7]|d[0-7]|sp)\z/
            true
          when /\Aadda\.l #4, %(?:a0|sp)\z/
            true
          when /\Atrap #(?:[0-7])\z/
            true
          when /\Abcc (?:[0-9]+[fb]|#{SYMBOL})\z/
            true
          when /\Ajsr #{SYMBOL}\z/
            true
          when 'rts'
            true
          else
            false
          end
  raise UnsupportedSyntax, "unsupported translated instruction: #{statement.inspect}" unless valid
end


def translate_preprocessed(contents)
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


def verify_syscall_wrapper!(name, compact, disassembly)
  syscall_number, nargs = SYSCALL_WRAPPERS.fetch(name)
  check(compact.include?("_#{name}:"), "#{name} object is missing _#{name}")
  check(compact.include?("move.l ##{syscall_number}, %d0"),
        "#{name} object changed SYS_#{name} or its D0 setup")
  check(compact.include?('move.l %sp, %a0'),
        "#{name} object is missing the stack argument base")

  argument_loads = disassembly.scan(/move\.l\s+\((\d+),\s*%a0\),\s*%d(\d+)/)
    .map { |offset, reg| [offset.to_i, reg.to_i] }
  expected_loads = (1..nargs).map { |arg| [arg * 4, arg] }
  check(argument_loads == expected_loads,
        "#{name} argument loads changed: #{argument_loads.inspect}")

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
  check(compact.scan(/\brts\b/).length == 2,
        "#{name} object did not retain both historical return paths")
  check(compact.match?(/trap #4.*bcc \$[0-9a-f]+.*jsr \$0/),
        "#{name} object is missing its trap-4 carry/error path")
  check(compact.include?(' cerror'),
        "#{name} object is missing its cerror relocation")
end

def verify_object!(name, object, objdump, output_dir)
  disassembly = run_command([objdump, '--macho', '--disassemble', '--reloc', object],
                            chdir: output_dir, label: "llvm-objdump #{name}", print_stdout: false)
  headers = run_command([objdump, '--macho', '--private-headers', object],
                        chdir: output_dir, label: "llvm-objdump headers #{name}", print_stdout: false)
  check(headers.match?(/MH_MAGIC\s+6\s+2\s+0x[0-9A-Fa-f]+\s+OBJECT/),
        "#{name} did not produce the pinned M68k/M68040 Mach-O object header")
  compact = disassembly.gsub(/\s+/, ' ')
  case name
  when 'accept'
    check(compact.include?('_accept:'), 'accept object is missing _accept')
    check(compact.include?('trap #4') && compact.include?('bcc '),
          'accept object is missing the trap-4 carry/error path')
    check(compact.match?(/jsr\s+\$0/) && compact.include?(' cerror'),
          'accept object is missing its cerror relocation')
    check(compact.include?('48 e7 30 00') && compact.include?('4c df 00 0c'),
          'accept object changed the historical D2-D3 save/restore masks')
  when 'syscall'
    check(compact.include?('_syscall:'), 'syscall object is missing _syscall')
    check(compact.include?('adda.l #4, %a0') && compact.include?('trap #4'),
          'syscall object is missing its stack code load or trap-4 instruction')
    check(compact.include?('48 e7 3e 00') && compact.include?('4c df 00 7c'),
          'syscall object changed the historical D2-D6 save/restore masks')
    check(compact.include?(' cerror'), 'syscall object is missing its cerror relocation')
  when '_exit'
    check(compact.include?('__exit:'), '_exit object is missing __exit')
    check(compact.include?('move.l #1, %d0') && compact.include?('trap #4'),
          '_exit object is missing SYS_exit or trap #4')
    check(compact.include?(' cerror'), '_exit object is missing its cerror relocation')
  when 'cerror'
    check(compact.include?('cerror:'), 'cerror object is missing cerror')
    check(compact.include?('_errno') && compact.include?('_cthread_set_errno_self'),
          'cerror object is missing errno or thread-error relocations')
    check(compact.include?('70 ff') && compact.include?('adda.l #4, %sp'),
          'cerror object is missing the sign-extended -1 return value or stack cleanup')
  when *SYSCALL_WRAPPERS.keys
    verify_syscall_wrapper!(name, compact, disassembly)
  else
    raise "no ABI checks defined for #{name}"
  end

  disassembly_path = File.join(output_dir, "#{name}.disassembly.txt")
  headers_path = File.join(output_dir, "#{name}.headers.txt")
  File.write(disassembly_path, disassembly)
  File.write(headers_path, headers)
  {
    'object' => Digest::SHA256.file(object).hexdigest,
    'disassembly' => Digest::SHA256.file(disassembly_path).hexdigest,
    'headers' => Digest::SHA256.file(headers_path).hexdigest
  }
end


def self_test!
  arities = SYSCALL_WRAPPERS.values.map(&:last).sort
  check(arities == (0..6).to_a,
        "standard wrapper table must cover SYSCALL arities 0-6: #{arities.inspect}")
  missing_sources = SYSCALL_WRAPPERS.keys.map { |name| "#{name}.s" } - SUPPORTED_SOURCES
  check(missing_sources.empty?,
        "standard wrappers missing from supported source list: #{missing_sources.inspect}")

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
    # Only the exact D2 restore emitted by save_registers_2 is allowed.
  else
    raise 'translator accepted an unsupported stack postincrement register'
  end
  puts 'translator fail-closed self-test passed'
end


def main
  options = {}
  OptionParser.new do |parser|
    parser.banner = 'prepare-libc-next-sys-asm.rb --source-root DIR --sysroot DIR --clang FILE --llvm-mc FILE --llvm-objdump FILE --manifest FILE --output-dir DIR'
    parser.on('--source-root DIR') { |value| options[:source_root] = value }
    parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
    parser.on('--clang FILE') { |value| options[:clang] = value }
    parser.on('--llvm-mc FILE') { |value| options[:llvm_mc] = value }
    parser.on('--llvm-objdump FILE') { |value| options[:llvm_objdump] = value }
    parser.on('--manifest FILE') { |value| options[:manifest] = value }
    parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
  end.parse!

  self_test!
  %i[source_root sysroot clang llvm_mc llvm_objdump manifest output_dir].each do |key|
    raise "missing --#{key.to_s.tr('_', '-')}" unless options[key]
  end
  %i[source_root sysroot].each do |key|
    raise "not a directory: #{options[key]}" unless File.directory?(options[key])
  end
  %i[clang llvm_mc llvm_objdump manifest].each do |key|
    raise "not a file: #{options[key]}" unless File.file?(options[key])
  end

  source_root = File.realpath(options[:source_root])
  source_dir = File.join(source_root, 'libc-34.1/libc/next/sys')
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
                      File.realpath(options[:manifest]), File.realpath(__FILE__)]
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
  unsupported = sfiles - SUPPORTED_SOURCES
  check(SUPPORTED_SOURCES.all? { |name| sfiles.include?(name) },
        'supported assembly subset is not present in historical SFILES')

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

  work_dir = File.join(output_dir, 'libc-34.1/libc/next/sys/STD_OBJS')
  FileUtils.mkdir_p(work_dir)
  expected_dependencies = [
    File.join(source_dir, 'SYS.h'),
    File.join(source_dir, 'syscall.h'),
    File.join(source_dir, 'cframe.h'),
    shim_path,
    File.join(sdk_root, 'usr/include/mach/m68k/syscall_sw.h')
  ]
  outputs = {}
  SUPPORTED_SOURCES.each do |source_name|
    stem = File.basename(source_name, '.s')
    source_path = File.join(source_dir, source_name)
    preprocessed = File.join(output_dir, "#{stem}.pp.s")
    depfile = File.join(output_dir, "#{stem}.d")
    translated_path = File.join(output_dir, "#{stem}.translated.s")
    object = File.join(output_dir, "#{stem}.o")
    command = [
      File.realpath(options[:clang]), '--target=m68k-next-nextstep', "--sysroot=#{sdk_root}",
      '-mcpu=M68040', '-MD', '-E', '-I../../../../usr.include', "-I#{File.dirname(File.dirname(shim_path))}",
      '-O', '-g', '-DASSEMBLER', '-MF', depfile, '-o', preprocessed, source_path
    ]
    run_command(command, chdir: work_dir, label: "preprocess #{source_name}")
    dependencies = source_name == 'cerror.s' ? [source_path] : [source_path] + expected_dependencies
    verify_dependencies!(depfile, work_dir, dependencies)
    translated = translate_preprocessed(File.read(preprocessed))
    File.write(translated_path, translated)
    mc_command = [
      File.realpath(options[:llvm_mc]), '--triple=m68k-next-nextstep', '--mcpu=M68040',
      '--filetype=obj', '-o', object, translated_path
    ]
    run_command(mc_command, chdir: output_dir, label: "assemble #{source_name}")
    outputs[stem] = verify_object!(stem, object, File.realpath(options[:llvm_objdump]), output_dir)
  end

  receipt = {
    'scope' => 'compile-only STD subset; no archive or runtime acceptance',
    'historical_recipe' => {
      'makefile_sha256' => input_paths.fetch(File.join(source_root, 'libc-34.1/libc/next/sys/Makefile')),
      'preprocess' => '$(CC) -MD -E $(CFLAGS) $(COPTS) -DASSEMBLER $< >x.s',
      'assemble' => '$(AS) x.s -o $@',
      'std_copts' => '-O -g',
      'prof_copts' => '-O -pg (not built; Clang does not define PROF for -pg)'
    },
    'source_root' => source_root,
    'sdk_root' => sdk_root,
    'sfiles' => {
      'count' => sfiles.length,
      'sha256' => Digest::SHA256.hexdigest(sfiles.join("\n") + "\n"),
      'manifest' => File.realpath(options[:manifest]),
      'compiled' => SUPPORTED_SOURCES,
      'unsupported_count' => unsupported.length,
      'unsupported' => unsupported
    },
    'shim' => {
      'path' => shim_path,
      'sha256' => Digest::SHA256.hexdigest(SHIM_CONTENT),
      'text' => SHIM_CONTENT
    },
    'inputs' => input_paths,
    'tools' => %i[clang llvm_mc llvm_objdump].to_h do |key|
      path = File.realpath(options[key])
      [key.to_s, { 'path' => path, 'sha256' => Digest::SHA256.file(path).hexdigest }]
    end,
    'objects' => outputs
  }
  receipt_path = File.join(output_dir, 'receipt.json')
  File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
  puts "libc/next/sys: compiled #{SUPPORTED_SOURCES.length}/#{sfiles.length} STD assembly units; #{unsupported.length} remain unsupported; no archive/link/runtime claim"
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
