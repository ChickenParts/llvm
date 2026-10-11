#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Build output-only LLVM MC archives for the remaining original libc assembly.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'

PINNED_MAKEFILES = {
  'next/gen' => '1a5768addd10f38e68159fbc946544f60d162708bf858318c4aeed904efa6939',
  'next/ansi' => '517da6a1cb34014b01a88f560de832d752505f5c7894828d3dc6bf18ae3bdde6',
  'next/compat-4.1' => '1340c1f07e6091f88be0348823e3123677eb025d459937e84c8e6b4dd970ac92',
  'next/net' => '475273d856df31953552d113302dc0ad986cbea946d4b279d81b5e1bab0a139b'
}.freeze

PINNED_SOURCES = {
  'next/gen/_setjmp.s' => '425e93c193d9ca5d5aa4771d86ddad8fc3baedd6731db9ca01a5d3bf9fbe2cc3',
  'next/gen/abs.s' => 'ab71b567e6b4c051f9aed2b57c272b74b118d4e61931a17d3a7343552162dca9',
  'next/gen/alloca.s' => '8f741043c1285576596069c2e2d8a291c18b4ea4708bec07c83d2100fca9a100',
  'next/gen/bcmp.s' => '6617a3e48d3d3ed82e3a0bec7e28ba3ff19a6190fddbe0a89b1bb7dbd3c19f0e',
  'next/gen/bcopy.s' => 'ddad971192ddcdb2b2421f23f00d8c4704e6349d557fbb356320b57e81c28c72',
  'next/gen/bzero.s' => '7150dc8b423e59f13dd41a060829ef3d9fffc692f5e72e301c27a5bf226da61b',
  'next/gen/ffs.s' => '80d33b7b12d1f4f051bbce9d7881b7b5b22c1b69381b0cd32855bc4d59622a71',
  'next/gen/index.s' => 'fcc3913eb2ce7697764c731fc401e60519d70a1f647c1d32e4b3d5aa033ea243',
  'next/gen/insque.s' => '985a4f23d683f9eb0c82ff37b373857e8f3edeb8fc5ab3cf1e3968b95b501803',
  'next/gen/remque.s' => '5e76c28a8c9c964401e2709ab771f978fd2925afb29266657b60a221c7757fd7',
  'next/gen/rindex.s' => 'c62ef100bd65fcbc84ff40195ee9af9fb0cbd8cc4b486ce3972c9281c1808785',
  'next/gen/setjmp.s' => 'c222f03d6d6501372b947f396a276de71646bda4dbc670cb9466338ea9a3f81e',
  'next/gen/strcat.s' => '10ee0031177047f28345f1e304bf2a9920d0e9039005528090a2c05c770b3612',
  'next/gen/strcmp.s' => '8c4bf5d989c1cb2800edc614b69fe48d71bf39700975cc92201243295b08ba90',
  'next/gen/strcpy.s' => '626a9edbc205646af93f852003d3aa0002fae69210696069d9e9b4e1f0586c57',
  'next/gen/strlen.s' => 'c6eaea43b9bea755ebc4db4368f8bd3d84881a4ade0ce531b72401c9e6b1ae63',
  'next/gen/strncat.s' => '8b67f661874a448da5a22c8fe9ff5890091d08ffeb72ecd9471771fdc0012ab5',
  'next/gen/strncmp.s' => '7a5ad9e56395ffc366bdd314b4558585883a60228cf3ad06e40b4b38c14b16ea',
  'next/gen/strncpy.s' => '7ba61f9ba241183f8c83928f1ce22d18b112cb39365930c0f224c4176dee655a',
  'next/gen/_dbltopdfp.s' => '0957927f77f7b966e1b438523270a8df94a3a0369cb97bfad8430a8ada23ce31',
  'next/gen/_pdfptodbl.s' => 'a27e8906740747568653d45d2991f97699333bb03df0d9aed78b86838502a9b4',
  'next/ansi/labs.s' => 'f39ae3cb904eaad5a9fc53b2c25fda35a7f9e5c22e60623dff9c76af6587b696',
  'next/ansi/memchr.s' => '5a304911c1c6c35eb1505ba37f4f17917d5f2366acec814e9319703c38945727',
  'next/ansi/memcmp.s' => 'e325c1f194804a1338fd2a10aac2207898703ce37661a6c4719cafc96cc4bf52',
  'next/ansi/memcpy.s' => '76e395f81ed384847ad745a1f6d0f6b4f5884a024200762cec3f1d07ea696432',
  'next/ansi/memmove.s' => '6f5b1b7ee576b709c06f63544d5c936acba1a50ea4737d9a523abc11ef05fb83',
  'next/ansi/memset.s' => '600e46c001e45a02b02bb3beb47be707ae1def7f42e44b8fc69efab41aa477d9',
  'next/ansi/remove.s' => '9f72944d2ea02b51387ddc41558f1b36b05eb6a330e60205ed67ae895fcabb41',
  'next/ansi/strchr.s' => 'b949707da3743578508a4a1afbc452918de4f1a0cc3913c99ffea6f209875dbe',
  'next/ansi/strrchr.s' => 'ac27b0edfc288e2ef5390bff65645554d143ccb2087ea37e2dbf46571be352f7',
  'next/compat-4.1/reset.s' => '16b470a9cc285af00d043d33dd9896f3237c7fff9660dd4f504b64b9ff28faa8',
  'next/net/htonl.s' => 'b36b528c9e9097f86cccf16a3e907dc24edf38a16552c2e27deada4f5e0b967d',
  'next/net/htons.s' => 'e66912cf6618e4aa9f2431c0821e5bb41cb46b1ca27871deb9a72b118484d6bd',
  'next/net/ntohl.s' => '15714cf760c6d9f3031ed07593edd40f16f246c73365544b2430c228186c2204',
  'next/net/ntohs.s' => '60320d9a72770774bb50df3073161eb956841dd6eeb864c996c4f2f52898c605'
}.freeze

REGISTER = '(?:d[0-7]|a[0-7]|sp|pc|fp[0-7])'.freeze

def check(condition, message)
  raise message unless condition
end

def manifest_entries(path)
  File.readlines(path, chomp: true).filter_map do |line|
    next if line.empty? || line.start_with?('#')

    group, source = line.split('|', 2)
    check(group && source && source.match?(/\A[A-Za-z0-9_]+\.s\z/),
          "invalid static assembly manifest line: #{line.inspect}")
    [group, source]
  end
end

def parse_sfiles(makefile)
  match = makefile.match(/^SFILES\s*=\s*(.*?)(?=^\w+\s*=|\z)/m)
  raise 'historical Makefile is missing SFILES' unless match

  match[1].gsub(/\\\s*\n\s*/, ' ').split
end

def assembly_profile_preprocessor_flags(profile, sysroot)
  profile_options = case profile
                    when 'STD' then %w[-O -g]
                    # Explicit overlay compatibility selection of archived
                    # PROF entry macros, consistent with next/sys. The
                    # archived tm-next.h CPP_SPEC does not predefine PROF.
                    when 'PROF' then %w[-O -pg -DPROF]
                    else raise "unsupported libc assembly profile #{profile.inspect}"
                    end
  ['--target=m68k-next-nextstep', "--sysroot=#{sysroot}", '-mcpu=M68040',
   '-MD', '-E', '-Wno-extra-tokens', *profile_options, '-D__GNU__', '-DASSEMBLER']
end

def expected_profile_hook_names(source_text)
  source_without_comments = source_text.gsub(%r{/\*.*?\*/}m, '')
  source_without_comments.lines.map { |line| line.sub(/\|.*\z/, '') }.join
    .scan(/\b(?:PROCENTRY|ASENTRY|PSEUDO|SYSCALL)\s*\(\s*([A-Za-z_][A-Za-z0-9_]*)/)
    .flatten
end

def eval_integer(expression)
  compact = expression.gsub(/\s+/, '')
  tokens = compact.scan(/0[xX][0-9a-fA-F]+|[0-9]+|[()+*\-]/)
  check(tokens.join == compact && !tokens.empty?,
        "unsupported numeric assembler expression: #{expression.inspect}")
  value = 0
  # Ruby's parser only sees a strictly numeric grammar after the check above.
  value = Integer(eval(compact, TOPLEVEL_BINDING, '(pinned libc assembly expression)'))
  check(value >= 0 && value <= 0xffff_ffff,
        "assembler expression is out of range: #{expression.inspect}")
  value
end

def split_operands(text)
  result = []
  start = 0
  depth = 0
  text.each_char.with_index do |character, index|
    depth += 1 if character == '('
    depth -= 1 if character == ')'
    if character == ',' && depth.zero?
      result << text[start...index].strip
      start = index + 1
    end
  end
  result << text[start..].strip
  result
end

def translate_operand(text)
  text = text.gsub('\\#', '#')
  text = text.gsub(/\b(sp|pc|[ad][0-7])@-/, '-(%\1)')
  text = text.gsub(/\b(sp|pc|[ad][0-7])@\+/, '(%\1)+')
  text = text.gsub(/\b(sp|pc|[ad][0-7])@\(([^()]*)\)/) do
    base = Regexp.last_match(1)
    expression = Regexp.last_match(2)
    if expression =~ /\A\s*([^,]+),\s*([ad][0-7])(?::([wl])(?::([1248]))?)?\s*\z/
      displacement, index_register = Regexp.last_match(1).strip, Regexp.last_match(2)
      size, scale = Regexp.last_match(3) || 'w', Regexp.last_match(4)
      index = "%#{index_register}.#{size}#{scale ? "*#{scale}" : ''}"
      "#{eval_integer(displacement)}(%#{base},#{index})"
    else
      "#{eval_integer(expression)}(%#{base})"
    end
  end
  text = text.gsub(/\b(sp|pc|[ad][0-7])@/, '(%\1)')
  text = text.gsub(/(?<![%\w])(#{REGISTER})(?![\w])/, '%\1')
  text.gsub(/,\s*/, ', ')
end

def register_mask(mask)
  registers = (0..15).filter_map do |bit|
    next if (mask & (1 << bit)).zero?

    bit < 8 ? "%d#{bit}" : "%a#{bit - 8}"
  end
  groups = []
  registers.each do |register|
    prefix = register[0, 2]
    number = register[2..].to_i
    if groups.any? && groups.last[:prefix] == prefix && groups.last[:last] + 1 == number
      groups.last[:last] = number
    else
      groups << { prefix: prefix, first: number, last: number }
    end
  end
  groups.map do |group|
    first = "#{group[:prefix]}#{group[:first]}"
    last = "#{group[:prefix]}#{group[:last]}"
    first == last ? first : "#{first}-#{last}"
  end.join('/')
end

def translate_statement(statement)
  statement = statement.sub(/\|.*\z/, '').sub(%r{//.*\z}, '').strip
  return [] if statement.empty?

  # Clang's assembler preprocessing expands the archived escaped-# token paste
  # in PROF PROCENTRY/ASENTRY macros as `\\"name"mcountvar`. The archived
  # `.lcomm name##mcountvar` and macro intent identify the actual immediate
  # counter symbol; normalize only this exact operand shape.
  statement = statement.sub(
    /\Amovl\s+\\"([A-Za-z_][A-Za-z0-9_]*)"mcountvar\s*,\s*a0\z/i,
    'movl #\\1mcountvar,a0')

  output = []
  if (match = statement.match(/\A((?:[A-Za-z_.$][A-Za-z0-9_.$]*|[0-9]+):)\s*(.*)\z/))
    output << match[1]
    statement = match[2].strip
    return output if statement.empty?
  end

  if statement.start_with?('.')
    case statement
    when /\A\.globl\s+([A-Za-z_.$][A-Za-z0-9_.$]*)\z/i
      return output + [".globl #{Regexp.last_match(1)}"]
    when /\A\.long\s+(.+)\z/i
      return output + [".long #{translate_operand(Regexp.last_match(1))}"]
    when /\A\.word\s+(.+)\z/i
      words = Regexp.last_match(1).split(',').map { |word| eval_integer(word) }
      return output + [".short #{words.join(', ')}"]
    when /\A\.byte\s+(.+)\z/i
      bytes = Regexp.last_match(1).split(',').map { |byte| eval_integer(byte) }
      check(bytes.all? { |byte| byte <= 0xff }, 'byte directive value exceeds 8 bits')
      return output + [".byte #{bytes.join(', ')}"]
    when /\A\.lcomm\s+([A-Za-z_.$][A-Za-z0-9_.$]*),\s*(.+)\z/i
      return output + [".lcomm #{Regexp.last_match(1)},#{eval_integer(Regexp.last_match(2))}"]
    when /\A\.(text|data|even)\z/i
      return output + [statement.downcase]
    else
      raise "unsupported archived libc assembly directive: #{statement.inspect}"
    end
  end

  match = statement.match(/\A([^\s]+)\s*(.*)\z/)
  raise "malformed archived libc assembly statement: #{statement.inspect}" unless match
  aliases = {
    'movl' => 'move.l', 'movb' => 'move.b', 'movw' => 'move.w', 'movel' => 'move.l',
    'moveml' => 'movem.l', 'movemw' => 'movem.w', 'movql' => 'moveq',
    'addql' => 'addq.l', 'addqw' => 'addq.w', 'subql' => 'subq.l', 'subqw' => 'subq.w',
    'addl' => 'add.l', 'addb' => 'add.b', 'addw' => 'add.w', 'subl' => 'sub.l',
    'subb' => 'sub.b', 'subw' => 'sub.w', 'andl' => 'and.l', 'andw' => 'and.w',
    'orl' => 'or.l', 'orw' => 'or.w', 'eorl' => 'eor.l', 'negl' => 'neg.l',
    'negb' => 'neg.b', 'cmpl' => 'cmp.l', 'cmpb' => 'cmp.b', 'cmpw' => 'cmp.w',
    'cmpml' => 'cmpm.l', 'cmpmw' => 'cmpm.w', 'cmpmb' => 'cmpm.b',
    'tstl' => 'tst.l', 'tstw' => 'tst.w', 'tstb' => 'tst.b', 'clrl' => 'clr.l',
    'clrw' => 'clr.w', 'clrb' => 'clr.b', 'lsll' => 'lsl.l', 'lsrl' => 'lsr.l',
    'extbl' => 'extb.l', 'extwl' => 'ext.w', 'fmoved' => 'fmove.d', 'fmovel' => 'fmove.l',
    'jra' => 'bra', 'jeq' => 'beq', 'jne' => 'bne', 'jle' => 'ble', 'jlt' => 'blt',
    'jgt' => 'bgt', 'jge' => 'bge', 'jhi' => 'bhi', 'jls' => 'bls', 'jcc' => 'bcc',
    'jcs' => 'bcs', 'jpl' => 'bpl', 'jmi' => 'bmi', 'jvc' => 'bvc', 'jvs' => 'bvs',
    'jbsr' => 'bsr.w', 'link' => 'link.w'
  }
  mnemonic = aliases.fetch(match[1].downcase, match[1].downcase)
  text = match[2].strip
  operands = text.empty? ? [] : split_operands(text).map { |item| translate_operand(item) }
  if mnemonic.start_with?('movem.')
    operands.map! do |operand|
      if operand.match?(/\A#(?:0x[0-9a-fA-F]+|[0-9]+)\z/)
        register_mask(eval_integer(operand.delete_prefix('#')))
      else
        operand
      end
    end
  end
  if operands.length == 2 && operands[1].match?(/\A%(?:a[0-7]|sp)\z/)
    mnemonic = mnemonic.sub(/\Aadd\./, 'adda.').sub(/\Asub\./, 'suba.')
    mnemonic = mnemonic.sub(/\Acmp\./, 'cmpa.')
  end
  canonical = operands.empty? ? mnemonic : "#{mnemonic} #{operands.join(', ')}"
  check(!canonical.include?('@') && !canonical.include?('\\'),
        "unsupported Motorola syntax in #{statement.inspect}")
  output << canonical
end

def translate_preprocessed(contents)
  output = []
  contents.each_line do |line|
    next if line.match?(/\A\s*#\s*(?:\d+|line\b)/)

    line.chomp.split(';').each do |statement|
      output.concat(translate_statement(statement))
    end
  end
  output.join("\n") + "\n"
end

def global_definitions(contents)
  contents.scan(/^\.globl\s+([A-Za-z_.$][A-Za-z0-9_.$]*)$/).flatten.sort
end

def parse_make_dependencies(contents)
  contents = contents.gsub(/\\\r?\n/, ' ')
  _target, dependencies = contents.split(':', 2)
  check(dependencies, 'malformed compiler dependency file')
  dependencies.scan(/(?:\\.|[^\s])+/).map do |token|
    token.gsub(/\\(.)/) { Regexp.last_match(1) }
  end
end

def make_escape(path)
  path.gsub('$', '$$').gsub(/[\\ #:]/) { |character| "\\#{character}" }
end

def tool_record(path, version_command, work_dir)
  real_path = File.realpath(path)
  {
    'path' => real_path,
    'sha256' => Digest::SHA256.file(real_path).hexdigest,
    'version' => run_command([real_path, *version_command], chdir: work_dir,
                             label: "identify #{File.basename(real_path)}").strip
  }
end

def self_test!
  std_flags = assembly_profile_preprocessor_flags('STD', '/target-sysroot')
  prof_flags = assembly_profile_preprocessor_flags('PROF', '/target-sysroot')
  check(std_flags.include?('-g') && !std_flags.include?('-pg'),
        'STD assembly preprocessor flags differ from the archived recipe')
  check(prof_flags.include?('-pg') && !prof_flags.include?('-g'),
        'PROF assembly preprocessor flags differ from PROF_COPTS')
  check(prof_flags.include?('-DPROF'),
        'PROF assembly preprocessing does not select the original profiling macros')
  check(expected_profile_hook_names("PROCENTRY(foo)\nPSEUDO(remove, unlink, 1)\nASENTRY(foo)\n") ==
        %w[foo remove foo], 'profile-sensitive assembly entry detection changed')
  cases = {
    'movl sp@(0x4),d0' => 'move.l 4(%sp), %d0',
    'moveml #0x7cfc,a0@(6*4)' => 'movem.l %d2-%d7/%a2-%a6, 24(%a0)',
    'moveml a0@(6*4),#0x7cfc' => 'movem.l 24(%a0), %d2-%d7/%a2-%a6',
    'jmp pc@(0,d1)' => 'jmp 0(%pc, %d1.w)',
    'cmpml a0@+,a1@+' => 'cmpm.l (%a0)+, (%a1)+',
    'fmoved sp@(0xc),fp0' => 'fmove.d 12(%sp), %fp0',
    'movl \\"_setjmp"mcountvar,a0' => 'move.l #_setjmpmcountvar, %a0',
    'link a6,\#0' => 'link.w %a6, #0',
    '.lcomm setsav,13*4' => '.lcomm setsav,52'
  }
  cases.each do |input, expected|
    actual = translate_statement(input).last
    check(actual == expected,
          "assembly adapter self-test #{input.inspect}: expected #{expected.inspect}, got #{actual.inspect}")
  end
  check(global_definitions(".globl __setjmp\n__setjmp:\n") == ['__setjmp'],
        'assembly adapter global-definition self-test failed')
  parsed_dependencies = parse_make_dependencies('unit.o: input.s include\\ file.h')
  check(parsed_dependencies == ['input.s', 'include file.h'],
        "dependency-file parser self-test failed: #{parsed_dependencies.inspect}")
  check(make_escape('path with space/$hash#') == 'path\\ with\\ space/$$hash\\#',
        'dependency-file escaping self-test failed')
  begin
    translate_statement('.comm unbounded,256*256*256*256')
  rescue RuntimeError
    return true
  end
  raise 'assembly translator accepted an unsupported directive'
end

def run_command(command, chdir:, label:)
  stdout, stderr, status = Open3.capture3(*command, chdir: chdir)
  raise "#{label} failed (#{status.exitstatus}): #{command.join(' ')}\n#{stderr}" unless status.success?

  stdout
end

def stage(options)
  source_root = File.realpath(options.fetch(:source_root))
  libc_root = File.join(source_root, 'libc-34.1')
  sysroot = File.realpath(options.fetch(:sysroot))
  output_dir = File.expand_path(options.fetch(:output_dir))
  entries = manifest_entries(options.fetch(:manifest))
  groups = entries.map(&:first).uniq
  expected_groups = PINNED_MAKEFILES.keys
  check(groups == expected_groups,
        "assembly manifest group order changed: #{groups.inspect}")
  check(entries.length == PINNED_SOURCES.length &&
        entries.map { |group, name| "#{group}/#{name}" }.uniq.length == entries.length,
        'assembly manifest count or uniqueness changed')

  entries_by_group = entries.group_by(&:first).transform_values { |rows| rows.map(&:last) }
  expected_inputs = entries.to_h do |group, name|
    relative = "#{group}/#{name}"
    [relative, PINNED_SOURCES.fetch(relative)]
  end
  check(expected_inputs.keys.sort == PINNED_SOURCES.keys.sort,
        'assembly manifest no longer covers the pinned source inventory')
  driver_header = File.join(source_root, 'cc-31.1/cc/config/tm-next.h')
  driver_header_sha256 = Digest::SHA256.file(driver_header).hexdigest
  check(driver_header_sha256 ==
        'd6cce4b3706b8119ac8bc02b801c0e580253b4247f2929089bccd62513d5521b',
        'archived NeXT compiler driver header changed')
  driver_header_contents = File.read(driver_header)
  cpp_spec = driver_header_contents[/^#define CPP_SPEC "([^"]*)"/, 1]
  check(cpp_spec == '%{bsd:-D__STRICT_BSD__} %{MD:-MD %b.d} %{MMD:-MMD %b.d}' &&
        !driver_header_contents.match?(/^#define CPP_PREDEFINES[^\n]*\bPROF\b/),
        'archived NeXT driver profiling predefine contract changed')

  entries_by_group.each do |group, names|
    makefile = File.join(libc_root, 'libc', group, 'Makefile')
    make_sha = Digest::SHA256.file(makefile).hexdigest
    check(make_sha == PINNED_MAKEFILES.fetch(group),
          "archived #{group}/Makefile changed: #{make_sha}")
    check(parse_sfiles(File.read(makefile)) == names,
          "#{group} manifest no longer matches its historical SFILES assignment")
  end
  expected_inputs.each do |relative, expected_sha|
    path = File.join(libc_root, 'libc', relative)
    actual_sha = Digest::SHA256.file(path).hexdigest
    check(actual_sha == expected_sha, "archived assembly source changed: #{relative}: #{actual_sha}")
  end

  tools = {
    'clang' => tool_record(options.fetch(:clang), ['--version'], output_dir),
    'llvm-mc' => tool_record(options.fetch(:llvm_mc), ['--version'], output_dir),
    'llvm-objdump' => tool_record(options.fetch(:llvm_objdump), ['--version'], output_dir),
    'llvm-nm' => tool_record(options.fetch(:llvm_nm), ['--version'], output_dir),
    'llvm-ar' => tool_record(options.fetch(:llvm_ar), ['--version'], output_dir)
  }
  options[:clang] = tools.fetch('clang').fetch('path')
  options[:llvm_mc] = tools.fetch('llvm-mc').fetch('path')
  options[:llvm_objdump] = tools.fetch('llvm-objdump').fetch('path')
  options[:llvm_nm] = tools.fetch('llvm-nm').fetch('path')
  options[:llvm_ar] = tools.fetch('llvm-ar').fetch('path')
  compatibility_include = File.join(output_dir, 'compat', 'include', 'next')
  FileUtils.mkdir_p(compatibility_include)
  syscall_shim = File.join(compatibility_include, 'syscall_sw.h')
  File.write(syscall_shim, "#include <mach/m68k/syscall_sw.h>\n")

  output_records = {}
  all_dependency_paths = []
  profiles = %w[STD PROF]
  preprocessor_flags_by_profile = profiles.to_h do |profile|
    [profile, assembly_profile_preprocessor_flags(profile, sysroot)]
  end
  assembler_flags = %w[--triple=m68k-next-nextstep --mcpu=M68040 --filetype=obj]
  include_dirs = [
    File.join(output_dir, 'compat', 'include'),
    File.join(libc_root, 'libc', 'next', 'sys'),
    File.join(libc_root, 'libc'),
    File.join(libc_root, 'usr.include'),
    File.join(sysroot, 'usr', 'include'),
    File.join(sysroot, 'usr', 'include', 'ansi'),
    File.join(sysroot, 'usr', 'include', 'bsd'),
    File.join(sysroot, 'usr', 'include', 'defaults')
  ]
  profiles.each do |profile|
    preprocessor_flags = preprocessor_flags_by_profile.fetch(profile)
    profile_dir = File.join(output_dir, 'profiles', profile)
    FileUtils.mkdir_p(profile_dir)
    groups.each do |group|
      group_dir = File.join(profile_dir, group.tr('/', '-'))
      FileUtils.mkdir_p(group_dir)
      names = entries_by_group.fetch(group)
      object_records = {}
      objects = names.map do |name|
        relative = "#{group}/#{name}"
        stem = File.basename(name, '.s')
        source = File.join(libc_root, 'libc', relative)
        source_contents = File.binread(source)
        expected_hooks = profile == 'PROF' ?
          expected_profile_hook_names(source_contents) : []
        preprocessed = File.join(group_dir, "#{stem}.pp.s")
        depfile = File.join(group_dir, "#{stem}.d")
        translated = File.join(group_dir, "#{stem}.translated.s")
        object = File.join(group_dir, "#{stem}.o")
        command = [options[:clang], *preprocessor_flags]
        include_dirs.each { |directory| command << "-I#{directory}" }
        command.concat(['-MF', depfile, '-o', preprocessed, source])
        run_command(command, chdir: group_dir, label: "preprocess #{profile} #{relative}")
        preprocessed_contents = File.binread(preprocessed)
        unless expected_hooks.empty?
          expected_hook_count = expected_hooks.length
          preprocessed_hook_count = preprocessed_contents.scan(/\b(?:jsb|jsr|jbsr)\s+mcount\b/).length
          check(preprocessed_hook_count == expected_hook_count,
                "#{profile} #{relative} expanded #{preprocessed_hook_count} mcount calls for #{expected_hook_count} archived entry hooks")
        end
        dependencies = parse_make_dependencies(File.read(depfile)).uniq.sort
        dependency_records = dependencies.map do |dependency|
          check(File.file?(dependency), "missing preprocessor input: #{dependency}")
          all_dependency_paths << dependency
          { 'path' => dependency, 'sha256' => Digest::SHA256.file(dependency).hexdigest }
        end
        translated_contents = translate_preprocessed(File.read(preprocessed))
        File.write(translated, translated_contents)
        run_command([options[:llvm_mc], '--triple=m68k-next-nextstep', '--mcpu=M68040',
                     '--filetype=obj', '-o', object, translated],
                    chdir: group_dir, label: "assemble #{profile} #{relative}")
        disassembly = run_command([options[:llvm_objdump], '--macho', '--reloc', '--disassemble', object],
                                  chdir: group_dir, label: "inspect #{profile} #{relative}")
        if expected_hooks.any?
          mcount_relocation_count = disassembly.lines.count do |line|
            line.match?(/\bmcount\s*\z/)
          end
          check(mcount_relocation_count == expected_hooks.length,
                "#{profile} #{relative} has #{mcount_relocation_count} mcount relocations for #{expected_hooks.length} archived entry hooks")
        end
        symbols = run_command([options[:llvm_nm], '--extern-only', '--format=posix', object],
                              chdir: group_dir, label: "symbols #{profile} #{relative}")
        if expected_hooks.any?
          undefined_symbols = run_command([options[:llvm_nm], '--undefined-only', '--format=posix', object],
                                          chdir: group_dir, label: "undefined symbols #{profile} #{relative}")
          undefined_names = undefined_symbols.lines.filter_map do |line|
            fields = line.split
            fields[0] if fields.length >= 2 && fields[1] == 'U'
          end
          check(undefined_names.include?('mcount') && !undefined_names.include?('_mcount'),
                "#{profile} #{relative} must reference NeXT's bare mcount symbol")
          all_symbols = run_command([options[:llvm_nm], '--format=posix', object],
                                    chdir: group_dir, label: "profile counters #{profile} #{relative}")
          defined_names = all_symbols.lines.filter_map do |line|
            fields = line.split
            fields[0] if fields.length >= 2 && fields[1].match?(/[Bb]/)
          end
          expected_counters = expected_hooks.uniq.map { |name| "#{name}mcountvar" }
          missing_counters = expected_counters - defined_names
          check(missing_counters.empty?,
                "#{profile} #{relative} is missing PROF counter symbols #{missing_counters.inspect}")
        end
        globals = global_definitions(translated_contents)
        defined = symbols.each_line.filter_map do |line|
          fields = line.split
          fields[0] if fields.length >= 2 && fields[1].match?(/[TDB]/)
        end.sort
        check(globals.sort == defined,
              "#{profile} #{relative} global definitions differ: #{globals.inspect} vs #{defined.inspect}")
        object_records[name] = {
          'source_sha256' => expected_inputs.fetch(relative),
          'expected_profile_hooks' => expected_hooks,
          'mcount_relocation_count' => expected_hooks.empty? ? 0 : mcount_relocation_count,
          'preprocessor_inputs' => dependency_records,
          'translated_sha256' => Digest::SHA256.file(translated).hexdigest,
          'object_sha256' => Digest::SHA256.file(object).hexdigest,
          'symbols' => defined, 'disassembly_sha256' => Digest::SHA256.hexdigest(disassembly)
        }
        object
      end
      archive = File.join(profile_dir, "libc-#{group.tr('/', '-')}-asm.a")
      run_command([options[:llvm_ar], 'crsD', archive, *objects.map { |object| File.basename(object) }],
                  chdir: group_dir, label: "archive #{profile} #{group}")
      members = run_command([options[:llvm_ar], 't', archive], chdir: group_dir,
                            label: "list archive #{profile} #{group}").lines.map(&:strip)
      expected_members = names.map { |name| "#{File.basename(name, '.s')}.o" }
      check(members == expected_members,
            "#{profile} #{group} archive members changed: #{members.inspect}")
      output_records["#{profile}/#{group}"] = {
        'archive' => archive, 'archive_sha256' => Digest::SHA256.file(archive).hexdigest,
        'members' => members, 'objects' => object_records,
        'preprocessor_flags' => preprocessor_flags
      }
    end
  end
  receipt = {
    'architecture' => 'm68k-next-nextstep / M68040',
    'source_root' => source_root, 'sysroot' => sysroot,
    'tools' => tools,
    'recipe' => {
      'preprocessor_flags_by_profile' => preprocessor_flags_by_profile,
      'include_directories' => include_dirs,
      'assembler_flags' => assembler_flags,
      'inspection_flags' => {
        'llvm-objdump' => %w[--macho --reloc --disassemble],
        'llvm-nm' => %w[--extern-only --format=posix],
        'llvm-ar-create' => %w[crsD], 'llvm-ar-list' => %w[t]
      }
    },
    'source_count' => expected_inputs.length, 'groups' => groups,
    'profiling_macro_selection' => {
      'define' => '-DPROF',
      'reason' => 'Overlay compatibility selection of archived PROF entry macros; archived tm-next.h CPP_SPEC does not define PROF for -pg',
      'driver_header' => driver_header, 'driver_header_sha256' => driver_header_sha256,
      'cpp_spec' => cpp_spec
    },
    'manifest_sha256' => Digest::SHA256.file(options.fetch(:manifest)).hexdigest,
    'makefiles' => PINNED_MAKEFILES, 'archives' => output_records
  }
  File.write(File.join(output_dir, 'receipt.json'), JSON.pretty_generate(receipt) + "\n")
  # The helper creates this compatibility shim itself. Keep it in each source
  # receipt, but omit it from Ninja's dependency edge to avoid an edge depending
  # on one of its own byproducts.
  ninja_dependencies = all_dependency_paths.uniq.reject do |dependency|
    dependency.start_with?(output_dir + File::SEPARATOR)
  end.sort
  depfile = File.join(output_dir, 'dependencies.d')
  depfile_contents = "#{make_escape(File.join(output_dir, 'receipt.json'))}: "
  depfile_contents << ninja_dependencies.map { |dependency| make_escape(dependency) }.join(' ')
  depfile_contents << "\n"
  File.write(depfile, depfile_contents)
  puts "Built original libc STD/PROF assembly: #{expected_inputs.length} source units in #{groups.length} groups"
end

options = {}
OptionParser.new do |parser|
  parser.on('--source-root PATH') { |value| options[:source_root] = value }
  parser.on('--sysroot PATH') { |value| options[:sysroot] = value }
  parser.on('--clang PATH') { |value| options[:clang] = value }
  parser.on('--llvm-mc PATH') { |value| options[:llvm_mc] = value }
  parser.on('--llvm-objdump PATH') { |value| options[:llvm_objdump] = value }
  parser.on('--llvm-nm PATH') { |value| options[:llvm_nm] = value }
  parser.on('--llvm-ar PATH') { |value| options[:llvm_ar] = value }
  parser.on('--manifest PATH') { |value| options[:manifest] = value }
  parser.on('--output-dir PATH') { |value| options[:output_dir] = value }
  parser.on('--self-test') { options[:self_test] = true }
end.parse!

if options[:self_test]
  self_test!
  puts 'libc extra assembly adapter self-test passed'
else
  required = %i[source_root sysroot clang llvm_mc llvm_objdump llvm_nm llvm_ar manifest output_dir]
  missing = required.reject { |name| options[name] }
  abort "missing options: #{missing.join(', ')}" unless missing.empty?
  stage(options)
end
