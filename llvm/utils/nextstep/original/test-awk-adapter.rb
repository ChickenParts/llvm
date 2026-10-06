#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'rbconfig'
require 'tmpdir'

EXPECTED_CFILES = %w[
  b.c lib.c main.c parse.c freeze.c run.c token.c tran.c
].freeze
INPUTS = %w[
  Makefile awk.g.y awk.lx.l awk.def b.c lib.c main.c parse.c freeze.c run.c tran.c proc.c token.c tokenscript
].freeze

def assert(condition, message)
  abort "FAIL: #{message}" unless condition
end

def run_helper(helper, source_dir, work_dir, tools)
  command = [RbConfig.ruby, helper,
    '--source-dir', source_dir,
    '--work-dir', work_dir,
    '--cc', tools.fetch('cc'),
    '--bison', tools.fetch('bison'),
    '--flex', tools.fetch('flex'),
    '--ex', tools.fetch('ex')]
  Open3.capture2e(*command)
end

options = {}
OptionParser.new do |parser|
  parser.on('--source-dir DIR') { |value| options['source-dir'] = value }
  parser.on('--work-dir DIR') { |value| options['work-dir'] = value }
  parser.on('--cc FILE') { |value| options['cc'] = value }
  parser.on('--bison FILE') { |value| options['bison'] = value }
  parser.on('--flex FILE') { |value| options['flex'] = value }
  parser.on('--ex FILE') { |value| options['ex'] = value }
  parser.on('--helper FILE') { |value| options['helper'] = value }
end.parse!
abort 'source-dir, work-dir, cc, bison, flex, ex and helper are required' unless
  %w[source-dir work-dir cc bison flex ex].all? { |key| options.key?(key) }
abort 'unexpected arguments' unless ARGV.empty?

options['helper'] ||= File.join(__dir__, 'prepare-awk.rb')
source_dir = File.realpath(options.fetch('source-dir'))
helper_arg = File.expand_path(options.fetch('helper'))
abort "missing prepare-awk.rb: #{helper_arg}" unless File.file?(helper_arg)
helper = File.realpath(helper_arg)
makefile_path = File.join(source_dir, 'Makefile')
makefile = File.binread(makefile_path)
cfiles_match = makefile.match(/^CFILES=\s*(.*(?:\\\n.*)*)$/)
assert(cfiles_match, 'historical Makefile has no CFILES assignment')
cfiles = cfiles_match[1].gsub(/\\\s*\n/, ' ').split
assert(cfiles == EXPECTED_CFILES, "CFILES differ from original recipe: #{cfiles.inspect}")
assert(makefile.include?("YFILES=\tawk.g.y\n"), 'Makefile grammar input changed')
assert(makefile.include?("LFILES=\tawk.lx.l\n"), 'Makefile lexer input changed')
assert(makefile.include?("CDEFS=\t-DNeXT_MOD -D__STRICT_BSD__\n"),
       'Makefile target definitions changed')
assert(makefile.include?("LIBS= -lsys_s -lm\n"), 'Makefile link libraries changed')

before = INPUTS.to_h do |name|
  path = File.join(source_dir, name)
  assert(File.file?(path), "missing AWK recipe input: #{name}")
  [name, Digest::SHA256.file(path).hexdigest]
end
FileUtils.mkdir_p(options.fetch('work-dir'))
work_root = File.realpath(options.fetch('work-dir'))
Dir.mktmpdir('awk-adapter-test-', work_root) do |work_dir|
  output_dir = File.join(work_dir, 'generated')
  FileUtils.mkdir_p(output_dir)
  assert(Dir.children(output_dir).empty?,
         'precreated host-stage directory is not empty')
  output, status = run_helper(helper, source_dir, output_dir, options)
  assert(status.success?, "host-stage helper failed: #{output}")
  warn output unless output.empty?
  assert(output.include?('LLVM-NEXTSTEP-AWK-HOST-STAGES-PASS'),
         "helper omitted its completion receipt: #{output}")

  required = %w[
    awk.h awk.lx.c b.c lib.c proctab.c token.c y.tab.c y.tab.h
    .prepare-awk-fingerprint inputs.json
  ]
  missing = required.reject { |name| File.file?(File.join(output_dir, name)) }
  assert(missing.empty?, "missing generated host stages: #{missing.inspect}")

  awk_header = File.read(File.join(output_dir, 'awk.h'))
  assert(awk_header.include?('# define FIRSTTOKEN 258'),
         'awk.h does not expose the generated Bison token base')
  assert(awk_header.include?('# define LASTTOKEN 334'),
         'generated token range differs from the Bison parser interface')
  {
    'void recbld(void);' => 'recbld',
    'void follow(struct nd *);' => 'follow',
    'void foll_free(int);' => 'foll_free'
  }.each do |declaration, name|
    assert(awk_header.include?(declaration),
           "generated interface does not declare #{name} as side-effect-only")
  end
  assert(File.read(File.join(output_dir, 'lib.c')).include?("void recbld()\n"),
         'staged lib.c does not preserve recbld as a void function')
  staged_b = File.read(File.join(output_dir, 'b.c'))
  %w[follow foll_free].each do |name|
    assert(staged_b.include?("void #{name}("),
           "staged b.c does not preserve #{name} as a void function")
  end
  staged_parse = File.read(File.join(output_dir, 'parse.c'))
  assert(staged_parse.include?('x = node0((int)a);'),
         'cell pointer must explicitly enter the historical 32-bit node slot')
  assert(File.read(File.join(output_dir, 'run.c')).include?('void tempfree(a) obj a;'),
         'tempfree must retain its side-effect-only contract')
  assert(File.read(File.join(output_dir, 'tran.c')).include?('void freesymtab(ap)'),
         'freesymtab must retain its side-effect-only contract')
  assert(File.read(File.join(output_dir, 'awk.def')).include?('#include <math.h>'),
         'AWK math declarations must use the original SDK interface')
  lexer = File.read(File.join(output_dir, 'awk.lx.c'))
  assert(lexer.include?('switch (YY_START)'),
         'scanner entry must retain the pending closing-brace state')
  assert(lexer.include?('awk_lex_input()') && !lexer.include?('yysptr > yysbuf'),
         'scanner input must use the modern generator buffer contract')
  token_source = File.read(File.join(output_dir, 'token.c'))
  assert(token_source.include?('if (n<FIRSTTOKEN || n >= LASTTOKEN)'),
         'token-name lookup does not account for Bison reserved token 257')
  assert(token_source.include?('return(tok[n-FIRSTTOKEN].tnm);'),
         'token-name lookup is not based on the generated token base')
  proctab = File.read(File.join(output_dir, 'proctab.c'))
  assert(proctab.include?('obj (*proctab[76])()'),
         'host proc generator did not emit the 76-slot function table')
  assert(proctab.include?('char *printname[76]'),
         'host proc generator did not emit the print-name table')
  assert(proctab.include?('obj (*proctab[76])() = {'),
         'generated proctab has no initialized function table')
  inputs = File.read(File.join(output_dir, 'inputs.json'))
  receipt = JSON.parse(inputs)
  assert(receipt.fetch('cfiles') == EXPECTED_CFILES,
         'staged input receipt does not record the exact CFILES list')
  adapter = receipt.fetch('adapter')
  assert(adapter.fetch('path') == helper &&
         adapter.fetch('sha256') == Digest::SHA256.file(helper).hexdigest,
         'staged input receipt does not fingerprint the adapter implementation')

  second_output, second_status = run_helper(helper, source_dir, output_dir, options)
  assert(second_status.success?, "repeat staging failed: #{second_output}")
  warn second_output unless second_output.empty?
  assert(second_output.include?('LLVM-NEXTSTEP-AWK-HOST-STAGES-PASS'),
         'repeat staging omitted its completion receipt')

  bad_source = File.join(work_dir, 'bad-source')
  FileUtils.mkdir_p(bad_source)
  INPUTS.each do |name|
    FileUtils.copy_file(File.join(source_dir, name), File.join(bad_source, name))
  end
  bad_makefile = File.read(File.join(bad_source, 'Makefile'))
  changed_makefile = bad_makefile.sub(/^CFILES= b\.c lib\.c/m, 'CFILES= lib.c b.c')
  assert(changed_makefile != bad_makefile, 'negative-test CFILES anchor missing')
  File.chmod(0o644, File.join(bad_source, 'Makefile'))
  File.write(File.join(bad_source, 'Makefile'), changed_makefile)
  bad_output_dir = File.join(work_dir, 'bad-generated')
  bad_output, bad_status = run_helper(helper, bad_source, bad_output_dir, options)
  assert(!bad_status.success? && bad_output.include?('unexpected historical AWK CFILES'),
         "helper accepted an unrecognized CFILES recipe: #{bad_output}")
  assert(!File.exist?(bad_output_dir),
         'rejected AWK recipe created an output directory')
end

after = INPUTS.to_h do |name|
  [name, Digest::SHA256.file(File.join(source_dir, name)).hexdigest]
end
assert(before == after, 'AWK source or historical recipe changed during staging')

overlap_output, overlap_status = run_helper(
  helper, source_dir, source_dir, options)
assert(!overlap_status.success? &&
       (overlap_output.include?('overlap') || overlap_output.include?('must be below')),
       'helper accepted an output directory inside or outside its source boundary')

puts 'LLVM-NEXTSTEP-AWK-ADAPTER-TEST-PASS cfiles=8 host-generators=bison,flex,ex,cc'
