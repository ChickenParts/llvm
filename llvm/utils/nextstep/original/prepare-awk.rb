#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Generate AWK's yacc/lex inputs and the historical host proc table in an
# output-only directory. The NeXTSTEP source archive is never modified.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'tmpdir'

EXPECTED_CFILES = %w[
  b.c lib.c main.c parse.c freeze.c run.c token.c tran.c
].freeze
RECIPE_INPUTS = %w[
  Makefile awk.g.y awk.lx.l awk.def proc.c token.c tokenscript
].freeze
OUTPUTS = %w[
  awk.def awk.h awk.lx.c b.c lib.c main.c parse.c freeze.c run.c tran.c proctab.c token.c y.tab.c y.tab.h
].freeze
MANIFEST = 'inputs.json'
STAMP = '.prepare-awk-fingerprint'
OUTPUT_ROOT = '/mnt/build/llvm'

def inside?(path, parent)
  path == parent || path.start_with?(parent + File::SEPARATOR)
end

def reject_symlink_components(path, label)
  current = File::SEPARATOR
  File.expand_path(path).split(File::SEPARATOR).reject(&:empty?).each do |part|
    current = File.join(current, part)
    next unless File.exist?(current) || File.symlink?(current)
    abort "#{label} path contains symlink: #{current}" if File.lstat(current).symlink?
  end
end

def parse_cfiles(makefile)
  match = makefile.match(/^CFILES=\s*(.*(?:\\\n.*)*)$/)
  abort 'historical AWK Makefile lacks its CFILES assignment' unless match
  files = match[1].gsub(/\\\s*\n/, ' ').split
  abort "unexpected historical AWK CFILES: #{files.inspect}" unless files == EXPECTED_CFILES
  files
end

def check_recipe(makefile)
  expected = {
    "YFILES=\tawk.g.y\n" => 'yacc grammar',
    "LFILES=\tawk.lx.l\n" => 'lex grammar',
    "YFLAGS=\t-d\n" => 'yacc header generation flag',
    "CDEFS=\t-DNeXT_MOD -D__STRICT_BSD__\n" => 'target definitions',
    "LIBS= -lsys_s -lm\n" => 'target link inputs'
  }
  expected.each do |line, label|
    abort "unexpected historical AWK #{label}" unless makefile.include?(line)
  end
  abort 'historical AWK Makefile no longer derives proctab.c from proc' unless
    makefile.include?("proctab.c:\tproc\n\t./proc >proctab.c\n")
  abort 'historical AWK Makefile no longer builds the host proc generator' unless
    makefile.include?("proc:\tproc.o token.o\n\tcc -o proc proc.o token.o\n")
  abort 'historical AWK Makefile no longer transforms token.c with tokenscript' unless
    makefile.include?("token.c:\tawk.h\n\trm -f temp\n\tmv token.c token.c.bak\n\tcp token.c.bak token.c\n\tex - <tokenscript\n")
end

def grammar_token_names(grammar)
  declarations = grammar.split("%%", 2).first
  declarations.lines.each_with_object([]) do |line, names|
    declaration = line.sub(%r{/\*.*?\*/}, '')
    match = declaration.match(/^\s*%(?:token|left|right|nonassoc)\s+(.*)$/)
    next unless match
    match[1].split.each do |name|
      next unless name.match?(/\A[A-Za-z_][A-Za-z_0-9]*\z/)
      names << name unless names.include?(name)
    end
  end
end

def legacy_yacc_header(bison_header, grammar)
  enum = bison_header.match(/enum yytokentype\s*\{(.*?)\n\s*\};/m)
  abort 'Bison output has no yacc token enum' unless enum
  entries = enum[1].lines.filter_map do |line|
    match = line.match(/^\s*([A-Za-z_][A-Za-z_0-9]*)\s*=\s*(-?\d+)\s*,?\s*(?:\/\*.*\*\/)?\s*$/)
    next unless match
    name, value = match[1], Integer(match[2], 10)
    next if name.start_with?('YY')
    [name, value]
  end
  names = entries.map(&:first)
  expected_names = grammar_token_names(grammar)
  abort 'Bison token names differ from the original grammar declarations' unless names == expected_names
  abort 'Bison token range lacks FIRSTTOKEN/LASTTOKEN' unless
    names.first == 'FIRSTTOKEN' && names.last == 'LASTTOKEN'
  token_values = entries.map(&:last)
  abort 'Bison token values are not consecutive' unless
    token_values.each_cons(2).all? { |left, right| right == left + 1 }
  abort 'Bison token range does not preserve the 76-slot historical table' unless
    token_values.last - token_values.first == 76

  entries.map { |name, value| "# define #{name} #{value}\n" }.join
end

def executable_tool(argument, label)
  path = File.expand_path(argument)
  abort "#{label} is not executable: #{path}" unless File.file?(path) && File.executable?(path)
  # Preserve argv[0]: alternatives-style tools such as /usr/bin/ex dispatch
  # by the requested symlink name. Hashing still follows the symlink target.
  path
end

def run_tool(tool, *arguments, chdir:, stdin_data: nil)
  stdout, stderr, status = Open3.capture3(tool, *arguments, chdir: chdir,
                                         stdin_data: stdin_data)
  unless status.success?
    warn "#{File.basename(tool)} failed (#{status.exitstatus}):\n#{stdout}#{stderr}"
    exit 1
  end
  warn stderr unless stderr.empty?
  stdout
end

def tool_record(path)
  {
    'path' => path,
    'sha256' => Digest::SHA256.file(path).hexdigest
  }
end

def replace_source_once(source, original, replacement, label)
  count = source.scan(Regexp.new(Regexp.escape(original))).length
  abort "unexpected historical AWK #{label} definition (matches=#{count})" unless count == 1
  source.sub(original, replacement)
end

def check_existing_output(path)
  return false unless File.exist?(path) || File.symlink?(path)
  abort "AWK work directory is a symlink: #{path}" if File.lstat(path).symlink?
  abort "AWK work path is not a directory: #{path}" unless File.directory?(path)
  names = Dir.children(path).sort
  # Ninja creates the parent of declared OUTPUT files before invoking this
  # command. Accept that empty directory as an unpopulated work area; any
  # nonempty directory must still be an exact, adapter-owned stage.
  return :empty if names.empty?
  expected = (OUTPUTS + [MANIFEST, STAMP]).sort
  abort "AWK work directory contains unexpected entries: #{names.inspect}" unless names == expected
  names.each do |name|
    entry = File.join(path, name)
    abort "AWK work entry is a symlink: #{entry}" if File.lstat(entry).symlink?
    abort "AWK work entry is not a regular file: #{entry}" unless File.file?(entry)
  end
  true
end

def stage_is_current?(path, input_fingerprint)
  return false unless check_existing_output(path) == true
  manifest = JSON.parse(File.read(File.join(path, MANIFEST)))
  return false unless manifest['input_fingerprint'] == input_fingerprint
  outputs = manifest.fetch('outputs')
  return false unless outputs.keys.sort == OUTPUTS.sort
  outputs.all? do |name, expected_sha|
    Digest::SHA256.file(File.join(path, name)).hexdigest == expected_sha
  end && File.read(File.join(path, STAMP)).strip ==
    Digest::SHA256.hexdigest(JSON.generate(outputs) + input_fingerprint)
rescue JSON::ParserError, KeyError
  false
end

options = {}
OptionParser.new do |parser|
  parser.on('--source-dir DIR') { |value| options['source-dir'] = value }
  parser.on('--work-dir DIR') { |value| options['work-dir'] = value }
  parser.on('--cc FILE') { |value| options['cc'] = value }
  parser.on('--bison FILE') { |value| options['bison'] = value }
  parser.on('--flex FILE') { |value| options['flex'] = value }
  parser.on('--ex FILE') { |value| options['ex'] = value }
end.parse!
abort 'source-dir, work-dir, cc, bison, flex and ex are required' unless
  %w[source-dir work-dir cc bison flex ex].all? { |key| options.key?(key) }
abort 'unexpected arguments' unless ARGV.empty?

source_arg = File.expand_path(options.fetch('source-dir'))
work_arg = File.expand_path(options.fetch('work-dir'))
abort 'work-dir must be absolute' unless Pathname.new(options.fetch('work-dir')).absolute?
reject_symlink_components(source_arg, 'source')
reject_symlink_components(work_arg, 'AWK work')
abort "missing AWK source directory: #{source_arg}" unless File.directory?(source_arg)
source_dir = File.realpath(source_arg)
parent_arg = File.dirname(work_arg)
abort "missing AWK work parent: #{parent_arg}" unless File.directory?(parent_arg)
parent = File.realpath(parent_arg)
work_dir = File.join(parent, File.basename(work_arg))
output_root = File.realpath(OUTPUT_ROOT)
abort "AWK work directory must be below #{output_root}" unless inside?(work_dir, output_root)
abort 'AWK work directory must not be the output root' if work_dir == output_root
abort 'AWK work directory overlaps the original source tree' if
  inside?(work_dir, source_dir) || inside?(source_dir, work_dir)

source_inputs = {}
RECIPE_INPUTS.each do |relative|
  path = File.join(source_dir, relative)
  reject_symlink_components(path, 'AWK source input')
  abort "missing AWK recipe input: #{path}" unless File.file?(path)
  source_inputs[relative] = File.binread(path)
end
makefile = source_inputs.fetch('Makefile')
cfiles = parse_cfiles(makefile)
check_recipe(makefile)
grammar = source_inputs.fetch('awk.g.y')

tools = %w[cc bison flex ex].to_h do |name|
  [name, executable_tool(options.fetch(name), name)]
end
source_hashes = source_inputs.to_h do |name, bytes|
  [name, Digest::SHA256.hexdigest(bytes)]
end
cfile_hashes = cfiles.to_h do |name|
  path = File.join(source_dir, name)
  hash = if File.file?(path) && !File.symlink?(path)
           Digest::SHA256.file(path).hexdigest
         else
           'missing-from-generator-excerpt'
         end
  [name, hash]
end
EXPECTED_CFILES.each do |name|
  abort "missing original AWK source required for guarded C compatibility: #{name}" unless
    cfile_hashes.fetch(name).match?(/\A[0-9a-f]{64}\z/)
end
input_receipt = {
  'schema' => 1,
  'adapter' => {
    'path' => File.realpath(__FILE__),
    'sha256' => Digest::SHA256.file(__FILE__).hexdigest
  },
  'cfiles' => cfiles,
  'recipe_inputs' => source_hashes,
  'cfile_sources' => cfile_hashes,
  'tools' => tools.transform_values { |path| tool_record(path) },
  'commands' => {
    'bison' => ['-y', '-d', '-o', 'y.tab.c', 'awk.g.y'],
    'flex' => ['-l', '-o', 'awk.lx.c', 'awk.lx.l'],
    'host_cc' => ['-std=gnu89', '-DNeXT_MOD', '-D__STRICT_BSD__', 'proc.c', 'token.c']
  }
}
input_fingerprint = Digest::SHA256.hexdigest(JSON.generate(input_receipt))
if stage_is_current?(work_dir, input_fingerprint)
  puts "LLVM-NEXTSTEP-AWK-HOST-STAGES-PASS cfiles=#{cfiles.length} fingerprint=#{input_fingerprint} cached=true"
  exit 0
end
check_existing_output(work_dir) if File.exist?(work_dir) || File.symlink?(work_dir)

Dir.mktmpdir('awk-host-stage-', parent) do |temporary_root|
  stage = File.join(temporary_root, 'stage')
  FileUtils.mkdir_p(stage)
  source_inputs.each do |name, content|
    File.binwrite(File.join(stage, name), content)
  end
  cfiles.each do |name|
    FileUtils.copy_file(File.join(source_dir, name), File.join(stage, name))
  end

  # The historical node stores cell addresses in an int slot. Make that
  # conversion explicit, and reject targets where it would lose pointer bits.
  parse_source = File.binread(File.join(stage, 'parse.c'))
  parse_source = replace_source_once(parse_source, "x = node0(a);",
    "x = node0((int)a);", 'node0 pointer slot')
  parse_source = replace_source_once(parse_source, '#include "awk.def"',
    "#include \"awk.def\"\ntypedef char awk_pointer_slot_width[sizeof(int) == sizeof(cell *) ? 1 : -1];",
    'pointer-slot width guard')
  File.binwrite(File.join(stage, 'parse.c'), parse_source)

  run_source = File.binread(File.join(stage, 'run.c'))
  run_source = replace_source_once(run_source, 'tempfree(a) obj a;',
    'void tempfree(a) obj a;', 'tempfree')
  File.binwrite(File.join(stage, 'run.c'), run_source)
  tran_source = File.binread(File.join(stage, 'tran.c'))
  tran_source = replace_source_once(tran_source, 'freesymtab(ap)',
    'void freesymtab(ap)', 'freesymtab')
  File.binwrite(File.join(stage, 'tran.c'), tran_source)

  # SDK math declarations carry the original return attributes. Reuse that
  # interface instead of conflicting unqualified, unprototyped declarations.
  definition = File.binread(File.join(stage, 'awk.def'))
  definition = replace_source_once(definition,
    "double\tlog(), sqrt(), exp(), atof();",
    "#include <math.h>\n#ifndef atof\ndouble atof();\n#endif", 'math declarations')
  definition += "\nvoid tempfree(obj);\nvoid freesymtab(cell *);\n"
  File.binwrite(File.join(stage, 'awk.def'), definition)

  run_tool(tools.fetch('bison'), '-y', '-d', '-o', 'y.tab.c', 'awk.g.y', chdir: stage)
  bison_header = File.binread(File.join(stage, 'y.tab.h'))
  macro_header = legacy_yacc_header(bison_header, grammar)
  File.binwrite(File.join(stage, 'y.tab.h'), macro_header)
  compatibility_declarations = <<~HEADER

    /* Side-effect-only legacy routines have explicit modern C declarations. */
    void recbld(void);
    struct nd;
    void follow(struct nd *);
    void foll_free(int);
  HEADER
  File.binwrite(File.join(stage, 'awk.h'), macro_header + compatibility_declarations)

  lib_source = File.binread(File.join(source_dir, 'lib.c'))
  lib_source = replace_source_once(lib_source, "recbld()\n{",
    "void recbld()\n{", 'recbld')
  File.binwrite(File.join(stage, 'lib.c'), lib_source)

  b_source = File.binread(File.join(source_dir, 'b.c'))
  b_source = replace_source_once(b_source, "follow(v)\nnode *v;",
    "void follow(v)\nnode *v;", 'follow')
  b_source = replace_source_once(b_source, "foll_free(i)\nint i;",
    "void foll_free(i)\nint i;", 'foll_free')
  File.binwrite(File.join(stage, 'b.c'), b_source)

  # Flex owns scanner pushback; supply the original file/string input through
  # YY_INPUT rather than accessing the old Lex private pushback stack. Read
  # one byte at a time, preserving the original NUL/EOF contract and rules.
  lexer = source_inputs.fetch('awk.lx.l')
  lexer = replace_source_once(lexer, '%Start A str chc sc reg comment',
    "%option noinput\n%Start A str chc sc reg comment", 'Flex input ownership')
  lexer = replace_source_once(lexer, 'switch (yybgin-yysvec-1)',
    'switch (YY_START)', 'scanner start state')
  lexer_interface = <<~C
    #undef input /* Flex owns scanner pushback. */
    static int awk_lex_input(void);
    extern char *lexprog;
    void ptoken(int);
    #define YY_INPUT(buf,result,max_size) do { \\
      int awk_c = awk_lex_input(); \\
      (result) = awk_c == 0 ? 0 : 1; \\
      if (result) (buf)[0] = awk_c; \\
    } while (0)
  C
  lexer = replace_source_once(lexer, "#undef\tinput\t/* defeat lex */\n",
    lexer_interface, 'scanner input hook')
  old_input = <<~C
    input()
    {
    \tregister c;
    \textern char *lexprog;

    \tif (yysptr > yysbuf)
    \t\tc = U(*--yysptr);
    \telse if (yyin == NULL)
    \t\tc = *lexprog++;
    \telse
    \t\tc = getc(yyin);
    \tif (c == '\\n')
    \t\tyylineno++;
    \telse if (c == EOF)
    \t\tc = 0;
    \treturn(c);
    }
  C
  new_input = <<~C
    static int awk_lex_input(void)
    {
    \tint c;
    \textern char *lexprog;
    \t/* main selects either a program string or a program file. Flex may
    \t * initialize yyin to stdin even in the program-string case. */
    \tif (lexprog != NULL)
    \t\tc = *lexprog++;
    \telse
    \t\tc = getc(yyin);
    \treturn c == EOF ? 0 : c;
    }
  C
  lexer = replace_source_once(lexer, old_input, new_input, 'legacy input function')
  lexer = replace_source_once(lexer, "ptoken(n)\n", "void ptoken(n)\n", 'ptoken')
  File.binwrite(File.join(stage, 'awk.lx.l'), lexer)
  run_tool(tools.fetch('flex'), '-l', '-o', 'awk.lx.c', 'awk.lx.l', chdir: stage)
  generated_lexer = File.binread(File.join(stage, 'awk.lx.c'))
  # Modern Flex requires ANSI allocation declarations. Restrict the NeXT SDK
  # strict-BSD opt-out to this generated header inclusion, then restore it.
  generated_lexer = replace_source_once(generated_lexer, '#include <stdlib.h>',
    "#pragma push_macro(\"__STRICT_BSD__\")\n#undef __STRICT_BSD__\n#include <stdlib.h>\n#pragma pop_macro(\"__STRICT_BSD__\")",
    'generated allocation declarations')
  generated_lexer = replace_source_once(generated_lexer,
    "if ( ! yyin )\n\t\t\tyyin = stdin;",
    "if ( ! yyin && lexprog == NULL )\n\t\t\tyyin = stdin;",
    'program-string stdin ownership')
  File.binwrite(File.join(stage, 'awk.lx.c'), generated_lexer)
  run_tool(tools.fetch('ex'), '-s', chdir: stage,
           stdin_data: source_inputs.fetch('tokenscript'))

  token_path = File.join(stage, 'token.c')
  token_source = File.binread(token_path)
  old_tokname = "if (n<=256 || n >= LASTTOKEN)\n\t\tn = 257;\n\treturn(tok[n-257].tnm);"
  new_tokname = "if (n<FIRSTTOKEN || n >= LASTTOKEN)\n\t\tn = FIRSTTOKEN;\n\treturn(tok[n-FIRSTTOKEN].tnm);"
  abort 'token.c has an unexpected historical tokname implementation' unless
    token_source.scan(Regexp.new(Regexp.escape(old_tokname))).length == 1
  File.binwrite(token_path, token_source.sub(old_tokname, new_tokname))

  compile_flags = ['-std=gnu89', '-DNeXT_MOD', '-D__STRICT_BSD__', '-I.']
  run_tool(tools.fetch('cc'), *compile_flags, '-c', 'proc.c', '-o', 'proc.o', chdir: stage)
  run_tool(tools.fetch('cc'), *compile_flags, '-c', 'token.c', '-o', 'token.o', chdir: stage)
  run_tool(tools.fetch('cc'), 'proc.o', 'token.o', '-o', 'proc', chdir: stage)
  generated_table = run_tool(File.join(stage, 'proc'), chdir: stage)
  File.binwrite(File.join(stage, 'proctab.c'), generated_table)

  proctab = File.binread(File.join(stage, 'proctab.c'))
  abort 'host proc generator emitted no 76-slot dispatch table' unless
    proctab.include?('obj (*proctab[76])() = {')
  abort 'host proc generator emitted no 76-slot print-name table' unless
    proctab.include?('char *printname[76] = {')

  output_hashes = OUTPUTS.to_h do |name|
    path = File.join(stage, name)
    abort "generator omitted required AWK output: #{name}" unless File.file?(path)
    [name, Digest::SHA256.file(path).hexdigest]
  end
  manifest = input_receipt.merge('input_fingerprint' => input_fingerprint,
                                  'outputs' => output_hashes)
  File.binwrite(File.join(stage, MANIFEST), JSON.pretty_generate(manifest) + "\n")
  stamp = Digest::SHA256.hexdigest(JSON.generate(output_hashes) + input_fingerprint)
  File.binwrite(File.join(stage, STAMP), "#{stamp}\n")

  publish = File.join(temporary_root, 'publish')
  FileUtils.mkdir_p(publish)
  (OUTPUTS + [MANIFEST, STAMP]).each do |name|
    FileUtils.copy_file(File.join(stage, name), File.join(publish, name))
  end

  backup = nil
  if File.exist?(work_dir)
    backup = File.join(parent, ".#{File.basename(work_dir)}.#{$$}.old")
    File.rename(work_dir, backup)
  end
  begin
    File.rename(publish, work_dir)
  rescue StandardError
    File.rename(backup, work_dir) if backup && File.exist?(backup)
    raise
  end
  FileUtils.remove_entry(backup) if backup && File.exist?(backup)
  puts "LLVM-NEXTSTEP-AWK-HOST-STAGES-PASS cfiles=#{cfiles.length} fingerprint=#{input_fingerprint} cached=false"
end
