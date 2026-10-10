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
  setbrk.c blok.c stak.c cmd.c fault.c main.c word.c string.c name.c args.c
  xec.c service.c error.c io.c print.c macro.c expand.c ctype.c msg.c test.c
  defs.c hash.c hashserv.c pwd.c func.c jobs.c homedir.c echo.c ulimit.c
  malloc.c calloc.c
].freeze
EXPECTED_HFILES = %w[
  brkincr.h defs.h mac.h name.h sym.h ctype.h hash.h mode.h stak.h timeout.h
].freeze
EXPECTED_DEFINITIONS = %w[
  NeXT_MOD __STRICT_BSD__ NICE NICEVAL=4 JOBS BERKELEY BRL TILDE_SUB MACH
].freeze
EXPECTED_ADAPTER_SYMBOLS = {
  'cmd.c' => %w[inout chkword chksym term makelist list syncase item skipnl prsym synbad],
  'main.c' => %w[exfile],
  'service.c' => %w[gsort local_execs_prototype absolute_wait_header_include absolute_time_header_include absolute_resource_header_include],
  'expand.c' => %w[addg],
  'hashserv.c' => %w[argpath],
  'defs.h' => %w[execs staknam]
}.freeze
EXPECTED_LOCAL_ONLY_REFERENCES = {
  'execs' => ['service.c'],
  'staknam' => ['name.c']
}.freeze

options = {}
OptionParser.new do |parser|
  parser.on('--helper PATH') { |value| options[:helper] = value }
  parser.on('--source-dir PATH') { |value| options[:source_dir] = value }
  parser.on('--cmake-file PATH') { |value| options[:cmake_file] = value }
  parser.on('--overlay-git-hash HASH') { |value| options[:overlay_git_hash] = value }
  parser.on('--wait-header PATH') { |value| options[:wait_header] = value }
  parser.on('--time-header PATH') { |value| options[:time_header] = value }
  parser.on('--resource-header PATH') { |value| options[:resource_header] = value }
  parser.on('--compiler PATH') { |value| options[:compiler] = value }
  parser.on('--optimization-level LEVEL') { |value| options[:optimization_level] = value }
end.parse!

required = %i[helper source_dir cmake_file overlay_git_hash wait_header time_header resource_header compiler optimization_level]
abort 'missing required shell adapter test argument' unless required.all? { |key| options[key] }

def assert(condition, message)
  abort "shell adapter test failed: #{message}" unless condition
end

def invoke_helper(options, output_dir, source_dir = options[:source_dir])
  Open3.capture3(
    RbConfig.ruby, options[:helper],
    '--source-dir', source_dir,
    '--output-dir', output_dir,
    '--cmake-file', options[:cmake_file],
    '--overlay-git-hash', options[:overlay_git_hash],
    '--wait-header', options[:wait_header],
    '--time-header', options[:time_header],
    '--resource-header', options[:resource_header],
    '--compiler', options[:compiler],
    '--optimization-level', options[:optimization_level]
  )
end

def expected_adapter_bytes(relative, original)
  bytes = original.dup
  EXPECTED_ADAPTER_SYMBOLS.fetch(relative, []).each do |symbol|
    if relative == 'service.c' && symbol.start_with?('absolute_')
      includes = {
        'absolute_wait_header_include' => ["#include\t\"/usr/include/sys/wait.h\"", "#include\t<bsd/sys/wait.h>"],
        'absolute_time_header_include' => ["#include\t\"/usr/include/sys/time.h\"", "#include\t<bsd/sys/time.h>"],
        'absolute_resource_header_include' => ["#include\t\"/usr/include/sys/resource.h\"", "#include\t<bsd/sys/resource.h>"]
      }
      from, to = includes.fetch(symbol)
      assert(bytes.scan(from).length == 1,
             "test fixture lacks the pinned #{symbol} include")
      bytes.sub!(from, to)
    elsif relative == 'service.c' && symbol == 'local_execs_prototype'
      anchor = "#define ARGMK\t01"
      assert(bytes.scan(anchor).length == 1,
             'test fixture lacks the service.c local execs prototype insertion point')
      bytes.sub!(anchor, "static char *execs();\n\n#{anchor}")
    elsif relative == 'defs.h'
      pattern = /^[ \t]*extern[ \t]+char[ \t]+\*#{Regexp.escape(symbol)}\(\);[ \t]*\n/
      assert(bytes.scan(pattern).length == 1,
             "test fixture lacks the exact extern #{symbol} header declaration")
      bytes.sub!(pattern, '')
    else
      pattern = /^([ \t]*)(?:extern[ \t]+)?([^;\r\n]*\S[ \t]+#{Regexp.escape(symbol)}\s*\(\s*\)\s*;[ \t]*)$/
      assert(bytes.scan(pattern).length == 1,
             "test fixture lacks the exact #{symbol} prototype")
      bytes.sub!(pattern) { "#{$1}static #{$2}" }
    end
  end
  if relative == 'cmd.c'
    anchor = "r = makefork(0, p);"
    assert(bytes.scan(anchor).length == 1,
           'test fixture lacks the pinned parenthesized-command makefork argument')
    bytes.sub!(anchor, 'r = makefork(0, (struct trenod *)p);')
  end
  bytes
end

Dir.mktmpdir('next-shell-adapter-test-') do |temporary_root|
  output_dir = File.join(temporary_root, 'staged')
  stdout, stderr, status = invoke_helper(options, output_dir)
  abort "shell staging helper failed: #{stdout}#{stderr}" unless status.success?

  manifest_path = File.join(output_dir, 'inputs.json')
  assert(File.file?(manifest_path), 'helper did not write inputs.json')
  manifest = JSON.parse(File.read(manifest_path))
  assert(manifest.fetch('original_build_number') == '18',
         'original shell build number is not 18')
  assert(manifest.fetch('original_project') == 'sgcmds-18',
         'original project name was not retained')
  assert(manifest.fetch('overlay_git_hash') == options[:overlay_git_hash],
         'overlay Git hash changed')
  profile = manifest.fetch('build_profile')
  assert(profile.fetch('target') == 'm68k-next-nextstep' && profile.fetch('cpu') == 'M68040',
         'shell object target profile differs')
  assert(profile.fetch('optimization_level') == options[:optimization_level],
         'shell object optimization level differs')
  compiler = manifest.fetch('compiler')
  assert(compiler.fetch('path') == File.realpath(options[:compiler]),
         'compiler provenance path differs')
  assert(compiler.fetch('sha256') == Digest::SHA256.file(options[:compiler]).hexdigest,
         'compiler provenance hash differs')
  assert(!compiler.fetch('version').empty?,
         'compiler version text is missing')
  sdk_inputs = manifest.fetch('sdk_inputs')
  {
    '/usr/include/bsd/sys/wait.h' => options[:wait_header],
    '/usr/include/bsd/sys/time.h' => options[:time_header],
    '/usr/include/bsd/sys/resource.h' => options[:resource_header]
  }.each do |logical, path|
    assert(sdk_inputs.fetch(logical) == Digest::SHA256.file(path).hexdigest,
           "NeXT SDK header provenance hash differs: #{logical}")
  end

  recipe = manifest.fetch('recipe')
  assert(recipe.fetch('cfiles') == EXPECTED_CFILES,
         'ordered CFILES do not match sgcmds-18/bin/sh/Makefile')
  assert(recipe.fetch('hfiles') == EXPECTED_HFILES,
         'HFILES do not match sgcmds-18/bin/sh/Makefile')
  assert(recipe.fetch('definitions') == EXPECTED_DEFINITIONS,
         'CDEFS do not match the original shell Makefile')
  assert(recipe.fetch('compile_options') == %w[-O -g -fwritable-strings],
         'CFLAGS do not preserve the original writable-string contract')
  assert(recipe.fetch('libraries') == ['-lc_static'],
         'shell recipe must use only the static original libc')
  assert(recipe.fetch('link_start_objects') == ['-lcrt0.o'],
         'shell recipe must use the original crt0 object')

  archived_hashes = manifest.fetch('archived_input_sha256')
  staged_hashes = manifest.fetch('staged_file_sha256')
  edits = manifest.fetch('adapter_edits')
  expected_edits = EXPECTED_ADAPTER_SYMBOLS.flat_map do |relative, symbols|
    symbols.map { |symbol| { 'file' => relative, 'symbol' => symbol } }
  end
  expected_edits.insert(EXPECTED_ADAPTER_SYMBOLS.fetch('cmd.c').length,
                        { 'file' => 'cmd.c', 'symbol' => 'makefork_parnod_argument' })
  assert(edits == expected_edits,
         'source adapter edits differ from the guarded source adaptations')
  EXPECTED_LOCAL_ONLY_REFERENCES.each do |symbol, expected_files|
    referencing_files = EXPECTED_CFILES.select do |relative|
      File.binread(File.join(options[:source_dir], relative)).match?(/\b#{Regexp.escape(symbol)}\s*\(/)
    end
    assert(referencing_files == expected_files,
           "removed header prototype #{symbol} is not confined to its local source")
  end
  assert(archived_hashes.keys == ['Makefile'] + EXPECTED_CFILES + EXPECTED_HFILES,
         'archived input hash list/order differs from the recipe')
  (EXPECTED_CFILES + EXPECTED_HFILES).each do |relative|
    original = File.join(options[:source_dir], relative)
    staged = File.join(output_dir, relative)
    assert(File.file?(original) && File.file?(staged),
           "missing original or staged input #{relative}")
    original_hash = Digest::SHA256.file(original).hexdigest
    staged_hash = Digest::SHA256.file(staged).hexdigest
    expected_bytes = expected_adapter_bytes(relative, File.binread(original))
    assert(archived_hashes.fetch(relative) == original_hash,
           "archived input provenance hash differs for #{relative}")
    assert(staged_hashes.fetch(relative) == staged_hash,
           "staged file hash differs for #{relative}")
    assert(File.binread(staged) == expected_bytes,
           "staged source contains an unexpected or missing adaptation: #{relative}")
  end
  assert(archived_hashes.fetch('Makefile') ==
         Digest::SHA256.file(File.join(options[:source_dir], 'Makefile')).hexdigest,
         'archived Makefile provenance hash differs')

  version_source = File.read(File.join(output_dir, 'vers.c'))
  assert(version_source.include?('const char VERS_NUM[10] = "18";'),
         'version source does not preserve the historical build number')
  assert(version_source.include?(options[:overlay_git_hash]),
         'version source does not include the overlay Git hash')
  assert(!version_source.include?('SOURCE_GIT_HASH') &&
         !manifest.key?('source_git_hash'),
         'adapter invents a Git revision for the archived original source')

  bad_source_dir = File.join(temporary_root, 'bad-source')
  FileUtils.mkdir_p(bad_source_dir)
  bad_makefile = File.binread(File.join(options[:source_dir], 'Makefile'))
  changed_makefile = bad_makefile.sub('CFILES= setbrk.c', 'CFILES= calloc.c')
  assert(changed_makefile != bad_makefile, 'negative test did not find CFILES anchor')
  File.binwrite(File.join(bad_source_dir, 'Makefile'), changed_makefile)
  _, _, rejected = invoke_helper(options, File.join(temporary_root, 'rejected'), bad_source_dir)
  assert(!rejected.success?, 'adapter accepted a changed archived CFILES recipe')
end

puts 'shell adapter checks passed: 31 ordered sources, recipe flags, archived hashes, version provenance'
