#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage pinned shell inputs, guarded output-only adaptations and version metadata.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'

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
EXPECTED_COMPILE_OPTIONS = %w[-O -g -fwritable-strings].freeze
GUARDED_LOCAL_LINKAGE = {
  'cmd.c' => %w[inout chkword chksym term makelist list syncase item skipnl prsym synbad],
  'main.c' => %w[exfile],
  'service.c' => %w[gsort],
  'expand.c' => %w[addg],
  'hashserv.c' => %w[argpath],
  'defs.h' => %w[execs staknam]
}.freeze
GUARDED_HEADER_REWRITE = {
  'service.c' => [
    ["#include\t\"/usr/include/sys/wait.h\"", "#include\t<bsd/sys/wait.h>", 'absolute_wait_header_include'],
    ["#include\t\"/usr/include/sys/time.h\"", "#include\t<bsd/sys/time.h>", 'absolute_time_header_include'],
    ["#include\t\"/usr/include/sys/resource.h\"", "#include\t<bsd/sys/resource.h>", 'absolute_resource_header_include']
  ]
}.freeze
BUILD_NUMBER = '18'.freeze

def fail_with(message)
  abort "shell adapter: #{message}"
end

def assignment_value(makefile, name)
  lines = makefile.lines
  assignments = lines.each_index.select do |index|
    lines[index].match?(/\A#{Regexp.escape(name)}\s*=/)
  end
  fail_with("expected one #{name} assignment, found #{assignments.length}") unless
    assignments.length == 1

  index = assignments.first
  chunks = [lines[index].sub(/\A#{Regexp.escape(name)}\s*=\s*/, '')]
  while chunks.last.rstrip.end_with?('\\')
    chunks[-1] = chunks.last.sub(/\\\s*\z/, '')
    index += 1
    fail_with("unterminated #{name} continuation") unless index < lines.length

    chunks << lines[index]
  end
  chunks.join(' ').split
end

def original_recipe(makefile)
  cfiles = assignment_value(makefile, 'CFILES')
  hfiles = assignment_value(makefile, 'HFILES')
  definitions = assignment_value(makefile, 'CDEFS').map do |definition|
    fail_with("unexpected CDEFS item #{definition.inspect}") unless definition.start_with?('-D')

    definition.delete_prefix('-D')
  end
  cflags = assignment_value(makefile, 'CFLAGS')
  libraries = assignment_value(makefile, 'LIBS')
  expected_link_recipe = /^\s*\$\(LD\)\s+-lcrt0\.o\s+-o\s+\$@\s+\$\(OBJS\)\s+vers\.o\s+\$\(LIBS\)\s*$/
  fail_with('original link command no longer starts with -lcrt0.o, then OBJS and vers.o') unless
    makefile.lines.any? { |line| expected_link_recipe.match?(line) }

  fail_with('original CFILES no longer match sgcmds-18/bin/sh') unless cfiles == EXPECTED_CFILES
  fail_with('original HFILES no longer match sgcmds-18/bin/sh') unless hfiles == EXPECTED_HFILES
  fail_with('original CDEFS no longer match the shell recipe') unless
    definitions == EXPECTED_DEFINITIONS
  fail_with('original CFLAGS no longer match the shell recipe') unless
    cflags == EXPECTED_COMPILE_OPTIONS + ['$(CDEFS)']
  fail_with('shell must link only against -lc_static') unless libraries == ['-lc_static']

  {
    'cfiles' => cfiles,
    'hfiles' => hfiles,
    'definitions' => definitions,
    'compile_options' => EXPECTED_COMPILE_OPTIONS,
    'link_start_objects' => ['-lcrt0.o'],
    'libraries' => libraries
  }
end

def cmake_list(cmake_file, variable)
  match = File.binread(cmake_file).match(/set\(#{Regexp.escape(variable)}\s+(.*?)\)/m)
  fail_with("CMake file has no #{variable} list") unless match

  match[1].split
end

def version_source(overlay_git_hash)
  <<~C
    /* Output-only replacement for `vers_string -c sh`. */
    const char SGS_VERS[160] = "@(#)PROGRAM:sh  PROJECT:sgcmds-18  BUILT:maintained-llvm\\n";
    const char VERS_NUM[10] = "18";
    const char NEXT_SHELL_OVERLAY_GIT_HASH[41] = "#{overlay_git_hash}";
  C
end

def compiler_provenance(compiler)
  compiler_path = File.realpath(compiler)
  fail_with("compiler is not an executable file: #{compiler_path}") unless
    File.file?(compiler_path) && File.executable?(compiler_path)

  stdout, stderr, status = Open3.capture3(compiler_path, '--version')
  fail_with("compiler --version failed: #{stderr.strip}") unless status.success?

  {
    'path' => compiler_path,
    'sha256' => Digest::SHA256.file(compiler_path).hexdigest,
    'version' => (stdout + stderr).strip
  }
end

def adapt_source(relative, original_bytes)
  adapted_bytes = original_bytes.dup
  edits = []
  GUARDED_LOCAL_LINKAGE.fetch(relative, []).each do |symbol|
    if relative == 'defs.h'
      pattern = /^[ \t]*extern[ \t]+char[ \t]+\*#{Regexp.escape(symbol)}\(\);[ \t]*\n/
      matches = adapted_bytes.scan(pattern)
      fail_with("expected one pinned extern #{symbol} declaration in #{relative}, found #{matches.length}") unless
        matches.length == 1

      adapted_bytes.sub!(pattern, '')
    else
      pattern = /^([ \t]*)(?:extern[ \t]+)?([^;\r\n]*\S[ \t]+#{Regexp.escape(symbol)}\s*\(\s*\)\s*;[ \t]*)$/
      matches = adapted_bytes.scan(pattern)
      fail_with("expected one pinned extern #{symbol} prototype in #{relative}, found #{matches.length}") unless
        matches.length == 1

      adapted_bytes.sub!(pattern) { "#{$1}static #{$2}" }
    end
    edits << { 'file' => relative, 'symbol' => symbol }
  end
  if relative == 'cmd.c'
    anchor = 'r = makefork(0, p);'
    fail_with("expected one pinned parenthesized-command makefork argument, found #{adapted_bytes.scan(anchor).length}") unless
      adapted_bytes.scan(anchor).length == 1

    adapted_bytes.sub!(anchor, 'r = makefork(0, (struct trenod *)p);')
    edits << { 'file' => relative, 'symbol' => 'makefork_parnod_argument' }
  end
  if relative == 'service.c'
    anchor = "#define ARGMK\t01"
    fail_with("expected one pinned service.c declaration insertion point, found #{adapted_bytes.scan(anchor).length}") unless
      adapted_bytes.scan(anchor).length == 1

    adapted_bytes.sub!(anchor, "static char *execs();\n\n#{anchor}")
    edits << { 'file' => relative, 'symbol' => 'local_execs_prototype' }
  end
  GUARDED_HEADER_REWRITE.fetch(relative, []).each do |original_include, adapted_include, edit_name|
    fail_with("expected one pinned absolute wait-header include, found #{adapted_bytes.scan(original_include).length}") unless
      adapted_bytes.scan(original_include).length == 1

    adapted_bytes.sub!(original_include, adapted_include)
    edits << { 'file' => relative, 'symbol' => edit_name }
  end
  [adapted_bytes, edits]
end

def stage(options)
  source_dir = File.realpath(options.fetch(:source_dir))
  sdk_headers = {
    '/usr/include/bsd/sys/wait.h' => options.fetch(:wait_header),
    '/usr/include/bsd/sys/time.h' => options.fetch(:time_header),
    '/usr/include/bsd/sys/resource.h' => options.fetch(:resource_header)
  }.to_h do |logical_path, path|
    real_path = File.realpath(path)
    fail_with("unexpected NeXT SDK header path #{real_path}") unless real_path.end_with?(logical_path)

    [logical_path, Digest::SHA256.file(real_path).hexdigest]
  end
  makefile_path = File.join(source_dir, 'Makefile')
  fail_with("missing archived Makefile #{makefile_path}") unless File.file?(makefile_path)

  overlay_git_hash = options.fetch(:overlay_git_hash)
  fail_with('overlay git hash must be a full lowercase 40-character SHA-1') unless
    overlay_git_hash.match?(/\A[0-9a-f]{40}\z/)

  makefile_bytes = File.binread(makefile_path)
  recipe = original_recipe(makefile_bytes)
  cmake_file = File.realpath(options.fetch(:cmake_file))
  fail_with('CMake shell source list differs from archived Makefile CFILES') unless
    cmake_list(cmake_file, 'NEXT_SHELL_CFILES') == recipe.fetch('cfiles')
  fail_with('CMake shell header list differs from archived Makefile HFILES') unless
    cmake_list(cmake_file, 'NEXT_SHELL_HFILES') == recipe.fetch('hfiles')

  output_dir = options.fetch(:output_dir)
  FileUtils.mkdir_p(output_dir)
  archived_input_hashes = { 'Makefile' => Digest::SHA256.hexdigest(makefile_bytes) }
  staged_file_hashes = {}
  adapter_edits = []
  (recipe.fetch('cfiles') + recipe.fetch('hfiles')).each do |relative|
    original_path = File.join(source_dir, relative)
    fail_with("missing archived shell input #{original_path}") unless File.file?(original_path)

    original_bytes = File.binread(original_path)
    staged_bytes, edits = adapt_source(relative, original_bytes)
    staged_path = File.join(output_dir, relative)
    FileUtils.mkdir_p(File.dirname(staged_path))
    File.binwrite(staged_path, staged_bytes)
    archived_input_hashes[relative] = Digest::SHA256.hexdigest(original_bytes)
    staged_file_hashes[relative] = Digest::SHA256.hexdigest(staged_bytes)
    adapter_edits.concat(edits)
  end

  generated_version = version_source(overlay_git_hash)
  version_path = File.join(output_dir, 'vers.c')
  File.binwrite(version_path, generated_version)
  compiler = compiler_provenance(options.fetch(:compiler))
  optimization_level = options.fetch(:optimization_level)
  fail_with("unsupported optimization level #{optimization_level}") unless
    optimization_level.match?(/\A(?:0|1|2|3|s|z)\z/)

  manifest = {
    'product' => 'sh',
    'original_project' => 'sgcmds-18',
    'original_build_number' => BUILD_NUMBER,
    'overlay_git_hash' => overlay_git_hash,
    'compiler' => compiler,
    'build_profile' => {
      'target' => 'm68k-next-nextstep',
      'cpu' => 'M68040',
      'optimization_level' => optimization_level
    },
    'sdk_inputs' => sdk_headers,
    'version_source_sha256' => Digest::SHA256.hexdigest(generated_version),
    'recipe' => recipe,
    'adapter_edits' => adapter_edits,
    'archived_input_sha256' => archived_input_hashes,
    'staged_file_sha256' => staged_file_hashes
  }
  manifest_bytes = JSON.pretty_generate(manifest) + "\n"
  File.binwrite(File.join(output_dir, 'inputs.json'), manifest_bytes)
  fingerprint = Digest::SHA256.hexdigest(JSON.generate(manifest)) + "\n"
  File.binwrite(File.join(output_dir, '.prepare-shell-fingerprint'), fingerprint)
  puts "Staged original sgcmds-18 shell inputs (#{recipe.fetch('cfiles').length} C files, build #{BUILD_NUMBER}, #{adapter_edits.length} guarded source adaptations)"
end

options = {}
OptionParser.new do |parser|
  parser.on('--source-dir PATH') { |value| options[:source_dir] = value }
  parser.on('--output-dir PATH') { |value| options[:output_dir] = value }
  parser.on('--cmake-file PATH') { |value| options[:cmake_file] = value }
  parser.on('--overlay-git-hash HASH') { |value| options[:overlay_git_hash] = value }
  parser.on('--wait-header PATH') { |value| options[:wait_header] = value }
  parser.on('--time-header PATH') { |value| options[:time_header] = value }
  parser.on('--resource-header PATH') { |value| options[:resource_header] = value }
  parser.on('--compiler PATH') { |value| options[:compiler] = value }
  parser.on('--optimization-level LEVEL') { |value| options[:optimization_level] = value }
end.parse!

required = %i[source_dir output_dir cmake_file overlay_git_hash wait_header time_header resource_header compiler optimization_level]
fail_with('usage: prepare-shell.rb --source-dir PATH --output-dir PATH --cmake-file PATH --overlay-git-hash HASH --wait-header PATH --time-header PATH --resource-header PATH --compiler PATH --optimization-level LEVEL') unless
  required.all? { |key| options[key] }

stage(options)
