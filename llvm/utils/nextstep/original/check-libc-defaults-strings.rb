#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'rbconfig'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-defaults-strings.rb --source-root DIR --kernel-root DIR --sysroot DIR --manifest FILE [--objects-json FILE --build-root DIR --nm FILE --symbol-report FILE] [--approved-strchr-char-repair-profile FILE --approved-strchr-char-repair-output-dir DIR]'
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--kernel-root DIR') { |value| options[:kernel_root] = value }
  parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--objects-json FILE') { |value| options[:objects_json] = value }
  parser.on('--build-root DIR') { |value| options[:build_root] = value }
  parser.on('--nm FILE') { |value| options[:nm] = value }
  parser.on('--readobj FILE') { |value| options[:readobj] = value }
  parser.on('--ninja FILE') { |value| options[:ninja] = value }
  parser.on('--symbol-report FILE') { |value| options[:symbol_report] = value }
  parser.on('--approved-strchr-char-repair-profile FILE') do |value|
    options[:approved_strchr_char_repair_profile] = value
  end
  parser.on('--approved-strchr-char-repair-output-dir DIR') do |value|
    options[:approved_strchr_char_repair_output_dir] = value
  end
end.parse!
abort 'expected --source-root, --kernel-root, --sysroot, and --manifest' unless
  %i[source_root kernel_root sysroot manifest].all? { |key| options[key] }
abort 'unexpected arguments' unless ARGV.empty?
if options.key?(:objects_json)
  abort 'object validation requires --build-root, --nm, --readobj, and --ninja' unless
    %i[build_root nm readobj ninja].all? { |key| options.key?(key) }
elsif %i[build_root nm readobj ninja symbol_report].any? { |key| options.key?(key) }
  abort '--build-root, --nm, --readobj, --ninja, and --symbol-report require --objects-json'
end
if options.key?(:symbol_report) && !options.key?(:objects_json)
  abort '--symbol-report requires --objects-json'
end
repair_profile_option = options.key?(:approved_strchr_char_repair_profile)
repair_output_option = options.key?(:approved_strchr_char_repair_output_dir)
if repair_profile_option != repair_output_option
  abort 'approved strchr repair mode requires both --approved-strchr-char-repair-profile and --approved-strchr-char-repair-output-dir'
end
if repair_profile_option && !options.key?(:objects_json)
  abort 'approved strchr repair mode requires --objects-json'
end

ROOT_OPTIONS = {
  'source' => :source_root,
  'kernel' => :kernel_root,
  'sdk' => :sysroot
}.freeze
roots = ROOT_OPTIONS.to_h do |name, option|
  path = File.realpath(options.fetch(option))
  abort "#{option} is not a directory: #{path}" unless File.directory?(path)

  [name, path]
end
manifest_path = File.realpath(options.fetch(:manifest))

EXPECTED_MAKEFILES = %w[
  libc-34.1/libc/Makefile
  libc-34.1/libc/next/gen/Makefile
  libc-34.1/libc/next/ansi/Makefile
  libc-34.1/libc/compat-sys5/Makefile
].freeze
EXPECTED_SOURCES = [
  ['libc-34.1/libc/next/gen/strcat.s', 'SFILES',
   'libc-34.1/libc/next/gen/Makefile'],
  ['libc-34.1/libc/next/gen/strncat.s', 'SFILES',
   'libc-34.1/libc/next/gen/Makefile'],
  ['libc-34.1/libc/next/ansi/strchr.s', 'SFILES',
   'libc-34.1/libc/next/ansi/Makefile'],
  ['libc-34.1/libc/compat-sys5/strrchr.c', 'CFILES',
   'libc-34.1/libc/compat-sys5/Makefile'],
  ['libc-34.1/libc/compat-sys5/strtok.c', 'CFILES',
   'libc-34.1/libc/compat-sys5/Makefile']
].freeze
EXPECTED_HEADERS = [
  ['source', 'libc-34.1/libc/next/cframe.h'],
  ['source', 'libc-34.1/usr.include/stddef.h'],
  ['source', 'libc-34.1/usr.include/string.h']
].freeze
EXPECTED_RECIPES = [
  ['source', 'libc-34.1/libc/Makefile', 'ARFLAGS', 'x'],
  ['source', 'libc-34.1/libc/next/gen/Makefile', 'CFLAGS',
   '-I../.. -I../../../../usr.include'],
  ['source', 'libc-34.1/libc/next/gen/Makefile', 'STD_COPTS', '-O -g'],
  ['source', 'libc-34.1/libc/next/ansi/Makefile', 'CFLAGS',
   '-I../.. -I../../sys -I../../../../usr.include'],
  ['source', 'libc-34.1/libc/next/ansi/Makefile', 'STD_COPTS', '-O -g'],
  ['source', 'libc-34.1/libc/compat-sys5/Makefile', 'CFLAGS',
   '-I../../../usr.include'],
  ['source', 'libc-34.1/libc/compat-sys5/Makefile', 'STD_COPTS', '-O -g']
].freeze
EXPECTED_SELECTIONS = [
  ['source', 'libc-34.1/libc/Makefile', 'SUBDIR', 'next/gen'],
  ['source', 'libc-34.1/libc/Makefile', 'SUBDIR', 'next/ansi'],
  ['source', 'libc-34.1/libc/Makefile', 'SUBDIR', 'compat-sys5'],
  ['source', 'libc-34.1/libc/next/gen/Makefile', 'SFILES', 'strcat.s'],
  ['source', 'libc-34.1/libc/next/gen/Makefile', 'SFILES', 'strncat.s'],
  ['source', 'libc-34.1/libc/next/ansi/Makefile', 'SFILES', 'strchr.s'],
  # The original assembly member is present, but the later compat-sys5 C
  # member is the selected flattened strrchr provider.
  ['source', 'libc-34.1/libc/next/ansi/Makefile', 'SFILES', 'strrchr.s'],
  ['source', 'libc-34.1/libc/compat-sys5/Makefile', 'CFILES', 'strrchr.c'],
  ['source', 'libc-34.1/libc/compat-sys5/Makefile', 'CFILES', 'strtok.c']
].freeze
EXPECTED_ORDERINGS = [
  ['source', 'libc-34.1/libc/Makefile', 'SUBDIR', 'next/gen', 'next/ansi'],
  ['source', 'libc-34.1/libc/Makefile', 'SUBDIR', 'next/ansi', 'compat-sys5']
].freeze
EXPECTED_COMPATIBILITY = [
  ['source', 'libc-34.1/libc/compat-sys5/strtok.c', 'compiler-mode',
   '-fnext-pointer-target-qualifier-compat',
   'const-only delimiter pointer target mismatch']
].freeze

def safe_relative_path(path, description)
  pathname = Pathname.new(path)
  if pathname.absolute? || path.split('/').any? { |part| part.empty? || part == '..' } ||
     pathname.cleanpath.to_s != path
    abort "unsafe #{description} path: #{path}"
  end
  path
end

def rooted_file(roots, root_name, relative_path, description)
  safe_relative_path(relative_path, description)
  root = roots.fetch(root_name) do
    abort "unsupported #{description} root: #{root_name}"
  end
  path = File.realpath(File.join(root, relative_path))
  unless path.start_with?(root + File::SEPARATOR) && File.file?(path)
    abort "missing or out-of-root #{description}: #{relative_path}"
  end
  path
rescue Errno::ENOENT
  abort "missing or out-of-root #{description}: #{relative_path}"
end

def make_variable(path, variable, stack = [])
  if stack.include?(variable)
    abort "recursive variable in original Makefile #{path}: #{(stack + [variable]).join(' -> ')}"
  end
  logical_lines = []
  current = +''
  File.foreach(path, chomp: true) do |line|
    current = line if current.empty?
    current << line unless current == line
    if current.match?(/\\\s*\z/)
      current.sub!(/\\\s*\z/, ' ')
    else
      logical_lines << current
      current = +''
    end
  end
  logical_lines << current unless current.empty?
  assignments = logical_lines.filter_map do |line|
    match = line.match(/\A\s*#{Regexp.escape(variable)}\s*=\s*(.*)\z/)
    match && match[1].sub(/\s+#.*\z/, '').strip
  end
  abort "original Makefile #{path} has no #{variable} assignment" if assignments.empty?

  value = assignments.last
  expanded = value.gsub(/\$\(([^)]+)\)|\$\{([^}]+)\}/) do
    name = Regexp.last_match(1) || Regexp.last_match(2)
    make_variable(path, name, stack + [variable]).join(' ')
  end
  expanded.split
end

records = []
field_counts = {
  'makefile' => 4,
  'selection' => 5,
  'ordering' => 6,
  'recipe' => 5,
  'compatibility' => 6,
  'source' => 6,
  'header' => 4
}
File.foreach(manifest_path).with_index(1) do |line, line_number|
  stripped = line.strip
  next if stripped.empty? || stripped.start_with?('#')

  fields = stripped.split('|', -1)
  kind = fields.first
  unless field_counts.key?(kind) && fields.length == field_counts.fetch(kind)
    abort "malformed defaults strings manifest row #{line_number}: #{stripped}"
  end
  records << { kind: kind, fields: fields }
end

makefiles = records.select { |record| record[:kind] == 'makefile' }
actual_makefiles = makefiles.map { |record| [record[:fields][1], record[:fields][2]] }
expected_makefiles = EXPECTED_MAKEFILES.map { |path| ['source', path] }
unless actual_makefiles == expected_makefiles
  abort "defaults strings Makefile manifest membership/order mismatch: expected=#{expected_makefiles.inspect} actual=#{actual_makefiles.inspect}"
end

source_records = records.select { |record| record[:kind] == 'source' }
actual_sources = source_records.map do |record|
  fields = record[:fields]
  [fields[1], fields[2], fields[3], fields[4]]
end
expected_sources = EXPECTED_SOURCES.map do |path, group, makefile|
  ['source', path, group, makefile]
end
unless actual_sources == expected_sources
  abort "defaults strings source manifest membership/order mismatch: expected=#{expected_sources.inspect} actual=#{actual_sources.inspect}"
end

header_records = records.select { |record| record[:kind] == 'header' }
actual_headers = header_records.map { |record| record[:fields].values_at(1, 2) }.sort
unless actual_headers == EXPECTED_HEADERS.sort
  abort "header manifest membership mismatch: expected=#{EXPECTED_HEADERS.sort.inspect} actual=#{actual_headers.inspect}"
end

recipes = records.select { |record| record[:kind] == 'recipe' }
actual_recipes = recipes.map { |record| record[:fields].values_at(1, 2, 3, 4) }
unless actual_recipes == EXPECTED_RECIPES
  abort "defaults strings recipe manifest mismatch: expected=#{EXPECTED_RECIPES.inspect} actual=#{actual_recipes.inspect}"
end

selections = records.select { |record| record[:kind] == 'selection' }
actual_selections = selections.map { |record| record[:fields].values_at(1, 2, 3, 4) }
unless actual_selections == EXPECTED_SELECTIONS
  abort "defaults strings Makefile selection manifest mismatch: expected=#{EXPECTED_SELECTIONS.inspect} actual=#{actual_selections.inspect}"
end

orderings = records.select { |record| record[:kind] == 'ordering' }
actual_orderings = orderings.map { |record| record[:fields].values_at(1, 2, 3, 4, 5) }
unless actual_orderings == EXPECTED_ORDERINGS
  abort "defaults strings archive-order manifest mismatch: expected=#{EXPECTED_ORDERINGS.inspect} actual=#{actual_orderings.inspect}"
end

compatibility = records.select { |record| record[:kind] == 'compatibility' }
actual_compatibility = compatibility.map do |record|
  record[:fields].values_at(1, 2, 3, 4, 5)
end
unless actual_compatibility == EXPECTED_COMPATIBILITY
  abort "scoped compiler compatibility manifest mismatch: expected=#{EXPECTED_COMPATIBILITY.inspect} actual=#{actual_compatibility.inspect}"
end

hashed_records = records.select { |record| %w[makefile source header].include?(record[:kind]) }
unique_paths = hashed_records.map { |record| record[:fields].values_at(1, 2) }
abort 'defaults strings manifest contains duplicate input paths' unless
  unique_paths.uniq.length == unique_paths.length
hashed_records.each do |record|
  kind, root_name, relative_path, *rest = record[:fields]
  expected_sha = kind == 'source' ? rest.fetch(2) : rest.fetch(0)
  path = rooted_file(roots, root_name, relative_path, kind)
  actual_sha = Digest::SHA256.file(path).hexdigest
  unless actual_sha == expected_sha
    abort "#{kind} SHA-256 differs from pinned input: #{relative_path}"
  end
end

makefiles.each do |record|
  root_name, relative_path = record[:fields].values_at(1, 2)
  rooted_file(roots, root_name, relative_path, 'Makefile')
end
EXPECTED_MAKEFILES.each do |relative_makefile|
  makefile_path = rooted_file(roots, 'source', relative_makefile, 'Makefile')
  recipes.select { |record| record[:fields][1, 2] == ['source', relative_makefile] }
         .each do |record|
    _kind, _root, _path, variable, expected_value = record[:fields]
    expected_words = expected_value.split
    actual_value = make_variable(makefile_path, variable)
    unless actual_value == expected_words
      abort "original Makefile #{relative_makefile} #{variable} recipe mismatch: expected=#{expected_words.inspect} actual=#{actual_value.inspect}"
    end
  end
end

selections.each do |record|
  _kind, root_name, relative_path, variable, member = record[:fields]
  makefile_path = rooted_file(roots, root_name, relative_path, 'selection Makefile')
  members = make_variable(makefile_path, variable)
  unless members.include?(member)
    abort "original Makefile #{relative_path} #{variable} selection mismatch: missing #{member}"
  end
end

EXPECTED_SOURCES.group_by { |_path, variable, makefile| [variable, makefile] }
                .each do |(variable, relative_makefile), sources|
  makefile_path = rooted_file(roots, 'source', relative_makefile, 'source Makefile')
  expected_names = sources.map { |path, _group, _makefile| File.basename(path) }
  actual_names = make_variable(makefile_path, variable)
    .select { |name| expected_names.include?(name) }
  unless actual_names == expected_names
    abort "original Makefile #{relative_makefile} #{variable} selected source order mismatch: expected=#{expected_names.inspect} actual=#{actual_names.inspect}"
  end
end

libc_makefile = rooted_file(roots, 'source', 'libc-34.1/libc/Makefile', 'archive Makefile')
orderings.each do |record|
  _kind, root_name, relative_path, variable, before, after = record[:fields]
  makefile_path = rooted_file(roots, root_name, relative_path, 'archive-order Makefile')
  members = make_variable(makefile_path, variable)
  before_index = members.index(before)
  after_index = members.index(after)
  unless before_index && after_index && before_index < after_index
    abort "original libc archive overwrite order mismatch: #{before} must precede #{after} in #{relative_path} #{variable}"
  end
end
unless make_variable(libc_makefile, 'ARFLAGS') == ['x']
  abort 'original libc archive overwrite order mismatch: ARFLAGS must remain x'
end

strtok_source = rooted_file(
  roots, 'source', 'libc-34.1/libc/compat-sys5/strtok.c', 'compatibility source')
strtok_header = rooted_file(
  roots, 'source', 'libc-34.1/usr.include/string.h', 'compatibility header')
unless File.read(strtok_source).match?(/char \*strtok\(register char \*s, register char \*delim\)/) &&
       File.read(strtok_header).match?(/extern char \*strtok\(char \*s1, const char \*s2\);/)
  abort 'original strtok source/header declaration mismatch differs from the pinned const-only pointer-target case'
end

puts 'Verified five original string provider sources and three headers, including the late compat-sys5 strrchr overwrite order'
exit 0 unless options.key?(:objects_json)

def run!(*command)
  stdout, stderr, status = Open3.capture3(*command)
  unless status.success?
    warn(stderr)
    abort "command failed (#{status}): #{command.join(' ')}"
  end
  stdout
end

def nm_symbols(nm, object, mode)
  output = run!(nm, '-g', mode, object)
  output.lines.filter_map do |line|
    columns = line.split
    next unless columns.length >= 2 && columns[-2].match?(/\A[A-Za-z?]\z/)

    { type: columns[-2], name: columns[-1] }
  end
end

def read_object_abi(readobj, object)
  output = run!(readobj, '--file-headers', object)
  expected = {
    'format' => 'Mach-O 32-bit m68k',
    'architecture' => 'm68k',
    'cpu_subtype' => 'CPU_SUBTYPE_MC68040 (0x2)',
    'file_type' => 'Relocatable (0x1)'
  }
  actual = {
    'format' => output[/^Format:\s*(.+)$/, 1],
    'architecture' => output[/^Arch:\s*(.+)$/, 1],
    'cpu_subtype' => output[/^\s*CpuSubType:\s*(.+)$/, 1],
    'file_type' => output[/^\s*FileType:\s*(.+)$/, 1]
  }
  unless actual == expected
    abort "object ABI mismatch for #{File.basename(object)}: expected=#{expected.inspect} actual=#{actual.inspect}"
  end
  actual
end

def safe_symbol_report_path(report_path, build_root)
  expanded = File.expand_path(report_path)
  unless expanded.start_with?(build_root + File::SEPARATOR)
    abort "symbol report is outside defaults strings build root: #{expanded}"
  end
  components = expanded.delete_prefix(build_root + File::SEPARATOR)
                      .split(File::SEPARATOR)
  cursor = build_root
  components.each_with_index do |component, index|
    cursor = File.join(cursor, component)
    final_component = index == components.length - 1
    begin
      stat = File.lstat(cursor)
    rescue Errno::ENOENT
      abort "symbol report parent component is missing: #{cursor}" unless final_component
      next
    end
    abort "symbol report contains symlink component: #{cursor}" if stat.symlink?
    if final_component
      abort "symbol report is not a regular file: #{cursor}" unless stat.file?
      abort "symbol report is hard-linked (link count #{stat.nlink}): #{cursor}" if stat.nlink > 1
    elsif !stat.directory?
      abort "symbol report parent component is not a directory: #{cursor}"
    end
  end
  expanded
end

def check_compile_commands(ninja, build_root, source_root, strchr_source: nil)
  commands = run!(ninja, '-C', build_root, '-t', 'commands',
    'nextstep-original-libc-defaults-strings').lines.map(&:strip)
  source_dir = File.join(source_root, 'libc-34.1/libc')
  compat_dir = File.join(source_dir, 'compat-sys5')
  strrchr_commands = commands.select do |command|
    command.include?("#{compat_dir}/strrchr.c") && command.include?(' -c ')
  end
  strtok_commands = commands.select do |command|
    command.include?("#{compat_dir}/strtok.c") && command.include?(' -c ')
  end
  unless strrchr_commands.length == 1
    abort "expected exactly one strrchr.c compile command, got #{strrchr_commands.length}"
  end
  unless strtok_commands.length == 1
    abort "expected exactly one strtok.c compile command, got #{strtok_commands.length}"
  end
  strrchr_command = strrchr_commands.fetch(0)
  strtok_command = strtok_commands.fetch(0)
  qualifier_flag = '-fnext-pointer-target-qualifier-compat'
  if strrchr_command.split.include?(qualifier_flag)
    abort 'qualifier compatibility flag leaked to strrchr.c'
  end
  unless strtok_command.split.count(qualifier_flag) == 1
    abort 'strtok.c compile command is missing scoped qualifier compatibility or applies it more than once'
  end
  [strrchr_command, strtok_command].each do |command|
    required = %w[--target=m68k-next-nextstep -mcpu=M68040 -std=gnu89
                  -msoft-float -fno-builtin -g]
    missing = required.reject { |flag| command.split.include?(flag) }
    abort "original C provider compile command is missing target ABI flags: #{missing.inspect}" unless missing.empty?
    abort 'default string provider compile command unexpectedly enables profiling' if
      command.split.include?('-pg')
  end
  usr_include = File.join(source_root, 'libc-34.1/usr.include')
  unless strrchr_command.include?("-I#{usr_include}") &&
         strtok_command.include?("-I#{usr_include}")
    abort 'compat-sys5 C provider compile command lost its original usr.include root'
  end

  assembly_sources = {
    'strcat.s' => [File.join(source_dir, 'next'), usr_include],
    'strncat.s' => [File.join(source_dir, 'next'), usr_include],
    'strchr.s' => [File.join(source_dir, 'next'),
                   File.join(source_dir, 'next/sys'), usr_include]
  }
  assembly_sources.each do |name, includes|
    source_path = if name == 'strchr.s' && strchr_source
                    strchr_source
                  else
                    File.join(source_dir, name == 'strchr.s' ? 'next/ansi' : 'next/gen', name)
                  end
    preprocess = commands.flat_map { |command| command.split(' && ') }.find do |command|
      command.include?(source_path) && command.split.include?('-E')
    end
    if !preprocess
      source_description = name == 'strchr.s' && strchr_source ?
        'approved repaired strchr.s' : "original #{name}"
      abort "missing #{source_description} preprocessing command"
    end
    unless preprocess.include?('--target=m68k-next-nextstep') &&
           preprocess.include?('-DASSEMBLER') &&
           preprocess.include?('-D__GNU__=1') &&
           preprocess.include?('-fgnu-escaped-hash')
      abort "original #{name} preprocessing flags differ from the qualified native assembly recipe"
    end
    include_positions = includes.map { |include| preprocess.index("-I#{include}") }
    unless include_positions.all? && include_positions == include_positions.sort &&
           include_positions.uniq.length == includes.length
      abort "original #{name} include order differs from its Makefile recipe"
    end
    if preprocess.split.include?(qualifier_flag)
      abort "qualifier compatibility flag leaked to #{name}"
    end
    stem = File.basename(name, '.s')
    assemble = commands.find do |command|
      command.include?("#{stem}.pp.s") && command.include?('-triple=m68k-next-nextstep')
    end
    unless assemble && assemble.include?('-mcpu=M68040') &&
           assemble.include?('-m68k-register-prefix-optional') &&
           assemble.include?('-filetype=obj')
      abort "original #{name} does not use the qualified native M68k MC recipe"
    end
  end
  true
end

expected_objects = {
  'strcat.o' => { defined: %w[_strcat], undefined: [] },
  'strncat.o' => { defined: %w[_strncat], undefined: [] },
  'strchr.o' => { defined: %w[_strchr], undefined: [] },
  'strrchr.c.obj' => { defined: %w[_strrchr], undefined: [] },
  'strtok.c.obj' => { defined: %w[_strtok], undefined: [] }
}.freeze
build_root = File.realpath(options.fetch(:build_root))
object_json_path = File.realpath(options.fetch(:objects_json))
unless object_json_path.start_with?(build_root + File::SEPARATOR) && File.file?(object_json_path)
  abort "object JSON is outside the defaults strings build root: #{object_json_path}"
end
object_paths = JSON.parse(File.read(object_json_path)).fetch('object_paths')
abort 'defaults strings objects.json must contain an object_paths array' unless object_paths.is_a?(Array)
unless object_paths.length == expected_objects.length
  abort "defaults strings must expose exactly five object paths: actual=#{object_paths.length}"
end
real_paths = object_paths.map do |path|
  expanded = File.expand_path(path)
  real = File.realpath(expanded)
  unless real.start_with?(build_root + File::SEPARATOR) && File.file?(real)
    abort "defaults strings object is missing or outside the build root: #{path}"
  end
  real
end
abort 'defaults strings object paths contain duplicates' unless real_paths.uniq == real_paths
actual_names = real_paths.map { |path| File.basename(path) }
unless actual_names == expected_objects.keys
  abort "defaults strings object path order/membership mismatch: expected=#{expected_objects.keys.inspect} actual=#{actual_names.inspect}"
end
nm = File.realpath(options.fetch(:nm))
abort "missing native llvm-nm: #{nm}" unless File.file?(nm)
readobj = File.realpath(options.fetch(:readobj))
abort "missing native llvm-readobj: #{readobj}" unless File.file?(readobj)
ninja = File.realpath(options.fetch(:ninja))
abort "missing Ninja executable: #{ninja}" unless File.file?(ninja)
strchr_repair_source = nil
if repair_profile_option
  expected_profile = File.realpath(
    File.join(__dir__, 'strchr-char-repair-profile.json'))
  profile_path = File.expand_path(options.fetch(:approved_strchr_char_repair_profile))
  unless profile_path == expected_profile && File.file?(profile_path) &&
         !File.symlink?(profile_path) && File.realpath(profile_path) == expected_profile
    abort "profile path must be the maintained strchr repair profile: #{expected_profile}"
  end
  expected_output_dir = File.join(build_root,
    'libc-defaults-strings/approved-strchr-char-repair')
  output_dir = File.expand_path(
    options.fetch(:approved_strchr_char_repair_output_dir))
  unless output_dir == expected_output_dir
    abort "output directory must be the managed strchr repair directory: #{expected_output_dir}"
  end
  repair_checker = File.join(__dir__, 'check-strchr-char-repair.rb')
  repair_patch_dir = File.join(__dir__, 'approved-strchr-char-repair')
  repair_stdout, repair_stderr, repair_status = Open3.capture3(
    RbConfig.ruby, repair_checker,
    '--source-root', roots.fetch('source'),
    '--profile', expected_profile,
    '--patch-dir', repair_patch_dir,
    '--output-dir', expected_output_dir,
    '--verify')
  unless repair_status.success?
    abort "approved strchr repair validation failed:\n#{repair_stdout}#{repair_stderr}"
  end
  strchr_repair_source = File.join(expected_output_dir, 'strchr.s')
end
check_compile_commands(ninja, build_root, roots.fetch('source'),
  strchr_source: strchr_repair_source)

object_results = real_paths.map do |path|
  expected = expected_objects.fetch(File.basename(path))
  abi = read_object_abi(readobj, path)
  defined = nm_symbols(nm, path, '--defined-only').map { |symbol| symbol.fetch(:name) }.sort
  unless defined == expected.fetch(:defined).sort
    abort "provider definition mismatch for #{File.basename(path)}: expected=#{expected.fetch(:defined).sort.inspect} actual=#{defined.inspect}"
  end
  undefined = nm_symbols(nm, path, '--undefined-only').map { |symbol| symbol.fetch(:name) }.sort
  unless undefined == expected.fetch(:undefined).sort
    abort "provider unresolved-symbol contract mismatch for #{File.basename(path)}: expected=#{expected.fetch(:undefined).sort.inspect} actual=#{undefined.inspect}"
  end
  {
    'path' => path,
    'sha256' => Digest::SHA256.file(path).hexdigest,
    'abi' => abi,
    'defined_symbols' => defined,
    'undefined_symbols' => undefined
  }
end
defined_symbols = object_results.flat_map { |object| object.fetch('defined_symbols') }.uniq.sort
direct_undefined = object_results.flat_map { |object| object.fetch('undefined_symbols') }.uniq.sort
undefined_symbols = direct_undefined - defined_symbols
unless defined_symbols == expected_objects.values.flat_map { |entry| entry.fetch(:defined) }.uniq.sort
  abort "defaults strings aggregate definition mismatch: #{defined_symbols.inspect}"
end
unless undefined_symbols.empty?
  abort "defaults strings aggregate unresolved-symbol contract mismatch: #{undefined_symbols.inspect}"
end

if options[:symbol_report]
  report_path = safe_symbol_report_path(options.fetch(:symbol_report), build_root)
  report = {
    'scope' => 'direct original string provider objects only; no archive or runtime closure claim',
    'scoped_qualifier_compatibility_source' => 'libc-34.1/libc/compat-sys5/strtok.c',
    'object_paths' => real_paths,
    'objects' => object_results,
    'defined_symbols' => defined_symbols,
    'direct_undefined_symbols' => direct_undefined,
    'undefined_symbols' => undefined_symbols
  }
  File.write(report_path, JSON.pretty_generate(report) + "\n")
end

puts "Validated 5 original string objects, #{defined_symbols.length} definitions, #{undefined_symbols.length} unresolved symbols; no archive or runtime closure claim"
