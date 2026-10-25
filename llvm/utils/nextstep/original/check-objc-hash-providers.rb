#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'shellwords'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-objc-hash-providers.rb --source-root DIR --kernel-root DIR --sysroot DIR --manifest FILE [--objects-json FILE --build-root DIR --nm FILE --readobj FILE --ninja FILE --symbol-report FILE]'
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

EXPECTED_MAKEFILES = %w[objc-34/Makefile].freeze
EXPECTED_SOURCES = [
  ['objc-34/hashtable.m', 'MFUNC', 'objc-34/Makefile'],
  ['objc-34/objc-globaltext.m', 'MFUNC', 'objc-34/Makefile']
].freeze
EXPECTED_HEADER_COUNT = 62
EXPECTED_HEADER_PATHS_SHA256 =
  '053e612478507eed93e1affb517ed2c2f3e2082afa155d0200eec074132cc686'
EXPECTED_RECIPES = [
  ['source', 'objc-34/Makefile', 'COMMONFLAGS', '-Wimplicit'],
  ['source', 'objc-34/Makefile', 'OBJCFLAGS', ''],
  ['source', 'objc-34/Makefile', 'CFLAGS', '-Wimplicit'],
  ['source', 'objc-34/Makefile', 'PROFCFLAGS', '-Wimplicit -pg -O']
].freeze
EXPECTED_SELECTIONS = [
  ['source', 'objc-34/Makefile', 'MFUNC', 'hashtable.m'],
  ['source', 'objc-34/Makefile', 'MFUNC', 'objc-globaltext.m']
].freeze
EXPECTED_OBJECTS = {
  'hashtable.m.o' => {
    defined: %w[
      _NXCompareHashTables _NXCopyHashTable _NXCopyStringBuffer
      _NXCopyStringBufferFromZone _NXCountHashTable _NXCreateHashTable
      _NXCreateHashTableFromZone _NXEmptyHashTable _NXFreeHashTable
      _NXHashGet _NXHashInsert _NXHashInsertIfAbsent _NXHashMember
      _NXHashRemove _NXInitHashState _NXIsEqualHashTable _NXNextHashState
      _NXNoEffectFree _NXPtrHash _NXPtrIsEqual _NXReallyFree
      _NXResetHashTable _NXStrHash _NXStrIsEqual _NXUniqueString
      _NXUniqueStringNoCopy _NXUniqueStringWithLength _hashPtrStructKey
      _hashStrStructKey _isEqualPtrStructKey _isEqualStrStructKey
    ],
    undefined: %w[
      _NXDefaultMallocZone _NXStrPrototype _NXZoneCalloc _NXZoneFromPtr
      __iob _calloc _fprintf _free _malloc _memmove _mutex_try_lock
      _mutex_wait_lock _realloc _strcmp _strcpy _strlen _task_self_
      _vm_allocate _vm_page_size
    ]
  },
  'objc-globaltext.m.o' => {
    defined: %w[
      _NXPtrPrototype _NXStrPrototype _NXPtrStructKeyPrototype
      _NXStrStructKeyPrototype
    ],
    undefined: %w[
      _NXNoEffectFree _NXPtrHash _NXPtrIsEqual _NXReallyFree _NXStrHash
      _NXStrIsEqual _hashPtrStructKey _hashStrStructKey _isEqualPtrStructKey
      _isEqualStrStructKey
    ]
  }
}.freeze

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
  'recipe' => 5,
  'source' => 6,
  'header' => 4
}
File.foreach(manifest_path).with_index(1) do |line, line_number|
  stripped = line.chomp
  next if stripped.strip.empty? || stripped.lstrip.start_with?('#')

  fields = stripped.split('|', -1)
  kind = fields.first
  unless field_counts.key?(kind) && fields.length == field_counts.fetch(kind)
    abort "malformed Objective-C hash manifest row #{line_number}: #{stripped}"
  end
  records << { kind: kind, fields: fields }
end

makefiles = records.select { |record| record[:kind] == 'makefile' }
actual_makefiles = makefiles.map { |record| record[:fields].values_at(1, 2) }
expected_makefiles = EXPECTED_MAKEFILES.map { |path| ['source', path] }
unless actual_makefiles == expected_makefiles
  abort "Objective-C hash Makefile manifest membership/order mismatch: expected=#{expected_makefiles.inspect} actual=#{actual_makefiles.inspect}"
end

source_records = records.select { |record| record[:kind] == 'source' }
actual_sources = source_records.map { |record| record[:fields].values_at(1, 2, 3, 4) }
expected_sources = EXPECTED_SOURCES.map do |path, group, makefile|
  ['source', path, group, makefile]
end
unless actual_sources == expected_sources
  abort "Objective-C hash source manifest membership/order mismatch: expected=#{expected_sources.inspect} actual=#{actual_sources.inspect}"
end

header_records = records.select { |record| record[:kind] == 'header' }
header_paths = header_records.map { |record| record[:fields].values_at(1, 2) }.sort
header_signature = Digest::SHA256.hexdigest(
  header_paths.map { |root, path| "#{root}|#{path}" }.join("\n") + "\n")
unless header_paths.length == EXPECTED_HEADER_COUNT &&
       header_signature == EXPECTED_HEADER_PATHS_SHA256
  abort "header manifest membership mismatch: expected #{EXPECTED_HEADER_COUNT} pinned transitive headers; actual=#{header_paths.length} sha256=#{header_signature}"
end

recipes = records.select { |record| record[:kind] == 'recipe' }
actual_recipes = recipes.map { |record| record[:fields].values_at(1, 2, 3, 4) }
unless actual_recipes == EXPECTED_RECIPES
  abort "Objective-C hash recipe manifest mismatch: expected=#{EXPECTED_RECIPES.inspect} actual=#{actual_recipes.inspect}"
end

selections = records.select { |record| record[:kind] == 'selection' }
actual_selections = selections.map { |record| record[:fields].values_at(1, 2, 3, 4) }
unless actual_selections == EXPECTED_SELECTIONS
  abort "Objective-C hash Makefile selection manifest mismatch: expected=#{EXPECTED_SELECTIONS.inspect} actual=#{actual_selections.inspect}"
end

hashed_records = records.select { |record| %w[makefile source header].include?(record[:kind]) }
unique_paths = hashed_records.map { |record| record[:fields].values_at(1, 2) }
abort 'Objective-C hash manifest contains duplicate input paths' unless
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

selected_names = EXPECTED_SOURCES.map { |path, _group, _makefile| File.basename(path) }
actual_names = make_variable(
  rooted_file(roots, 'source', 'objc-34/Makefile', 'source Makefile'), 'MFUNC')
  .select { |name| selected_names.include?(name) }
unless actual_names == selected_names
  abort "original Makefile objc-34/Makefile MFUNC selected source order mismatch: expected=#{selected_names.inspect} actual=#{actual_names.inspect}"
end
selections.each do |record|
  _kind, root_name, relative_path, variable, member = record[:fields]
  makefile_path = rooted_file(roots, root_name, relative_path, 'selection Makefile')
  unless make_variable(makefile_path, variable).include?(member)
    abort "original Makefile #{relative_path} #{variable} selection mismatch: missing #{member}"
  end
end

puts 'Verified the two original Objective-C hash provider sources and 62 headers; default non-profile recipe, no full runtime claim'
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
  # Mach-O undefined-only output in LLVM's BSD mode omits the `U` type.
  # POSIX output keeps symbol, type, value, and size fields for both modes.
  output = run!(nm, '-g', '--format=posix', mode, object)
  output.lines.filter_map do |line|
    columns = line.split
    next unless columns.length >= 2 && columns[1].match?(/\A[A-Za-z?]\z/)

    { type: columns[1], name: columns[0] }
  end
end

def safe_symbol_report_path(report_path, build_root)
  expanded = File.expand_path(report_path)
  unless expanded.start_with?(build_root + File::SEPARATOR)
    abort "symbol report is outside Objective-C hash build root: #{expanded}"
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

build_root = File.realpath(options.fetch(:build_root))
object_json_path = File.realpath(options.fetch(:objects_json))
unless object_json_path.start_with?(build_root + File::SEPARATOR) && File.file?(object_json_path)
  abort "object JSON is outside the Objective-C hash build root: #{object_json_path}"
end
object_paths = JSON.parse(File.read(object_json_path)).fetch('object_paths')
abort 'Objective-C hash objects.json must contain an object_paths array' unless object_paths.is_a?(Array)
unless object_paths.length == EXPECTED_OBJECTS.length
  abort "Objective-C hash providers must expose exactly two object paths: actual=#{object_paths.length}"
end
real_paths = object_paths.map do |path|
  expanded = File.expand_path(path)
  real = File.realpath(expanded)
  unless real.start_with?(build_root + File::SEPARATOR) && File.file?(real)
    abort "Objective-C hash object is missing or outside the build root: #{path}"
  end
  real
end
abort 'Objective-C hash object paths contain duplicates' unless real_paths.uniq == real_paths
actual_object_names = real_paths.map { |path| File.basename(path) }
unless actual_object_names == EXPECTED_OBJECTS.keys
  abort "Objective-C hash object path order/membership mismatch: expected=#{EXPECTED_OBJECTS.keys.inspect} actual=#{actual_object_names.inspect}"
end
nm = File.realpath(options.fetch(:nm))
abort "missing native llvm-nm: #{nm}" unless File.file?(nm)
readobj = File.realpath(options.fetch(:readobj))
abort "missing native llvm-readobj: #{readobj}" unless File.file?(readobj)
ninja = File.realpath(options.fetch(:ninja))
abort "missing Ninja executable: #{ninja}" unless File.file?(ninja)

expected_compile_sources = EXPECTED_SOURCES.map do |relative_path, _group, _makefile|
  File.realpath(File.join(roots.fetch('source'), relative_path))
end
commands = run!(ninja, '-C', build_root, '-t', 'commands',
  'nextstep-original-objc-hash-providers').lines.map(&:strip)
compile_commands = commands.filter_map do |command|
  tokens = Shellwords.split(command)
  compile_index = tokens.index('-c')
  next unless compile_index

  source = File.expand_path(tokens.fetch(compile_index + 1))
  [source, tokens]
end
actual_command_sources = compile_commands.map(&:first)
unless actual_command_sources == expected_compile_sources
  abort "Objective-C hash compile command source order/membership mismatch: expected=#{expected_compile_sources.inspect} actual=#{actual_command_sources.inspect}"
end
expected_include_dirs = [
  File.join(roots.fetch('source'), 'libc-34.1/usr.include'),
  File.join(roots.fetch('source'), 'objc-34'),
  File.join(roots.fetch('kernel'), 'kern'),
  roots.fetch('kernel')
]
compile_commands.each do |source, tokens|
  includes = []
  index = 0
  while index < tokens.length
    token = tokens[index]
    if token == '-I'
      includes << File.expand_path(tokens.fetch(index + 1))
      index += 1
    elsif token.start_with?('-I')
      includes << File.expand_path(token.delete_prefix('-I'))
    end
    index += 1
  end
  unless includes == expected_include_dirs
    abort "Objective-C hash include order mismatch for #{File.basename(source)}: expected=#{expected_include_dirs.inspect} actual=#{includes.inspect}"
  end
  required_flags = %w[
    --target=m68k-next-nextstep -Wimplicit -mcpu=M68040 -std=gnu89
    -fcommon -fwritable-strings -fno-builtin -fno-stack-protector -fno-pic
    -fno-unwind-tables -fno-asynchronous-unwind-tables -msoft-float
  ]
  missing_flags = required_flags.reject { |flag| tokens.count(flag) == 1 }
  unless missing_flags.empty?
    abort "Objective-C hash default recipe flags mismatch for #{File.basename(source)}: missing/duplicated=#{missing_flags.inspect}"
  end
  compatibility_flags = %w[-fgnu-lvalue-casts -fnext-pointer-target-qualifier-compat]
  if compatibility_flags.any? { |flag| tokens.include?(flag) }
    abort "Objective-C hash compile command has an unneeded compatibility flag for #{File.basename(source)}"
  end
  if tokens.any? { |token| token == '-pg' || token.start_with?('-O') && !%w[-O0 -O1].include?(token) }
    abort "Objective-C hash command used an unqualified/profile optimization flag for #{File.basename(source)}"
  end
  optimizations = tokens.grep(/\A-O(?:0|1)\z/)
  standards = tokens.grep(/\A-std=/)
  unless optimizations.length == 1 && standards.last == '-std=gnu89' &&
         standards.count('-std=gnu89') == 1 && tokens.include?('-x') &&
         tokens[tokens.index('-x') + 1] == 'objective-c'
    abort "Objective-C hash command lacks one O0/O1 Objective-C compile mode for #{File.basename(source)}"
  end
  sysroot_flag = "--sysroot=#{roots.fetch('sdk')}"
  unless tokens.count(sysroot_flag) == 1
    abort "Objective-C hash command sysroot mismatch for #{File.basename(source)}"
  end
end

object_results = real_paths.map do |path|
  expected = EXPECTED_OBJECTS.fetch(File.basename(path))
  defined = nm_symbols(nm, path, '--defined-only').map { |symbol| symbol.fetch(:name) }.sort
  unless defined == expected.fetch(:defined).sort
    abort "provider definition mismatch for #{File.basename(path)}: expected=#{expected.fetch(:defined).sort.inspect} actual=#{defined.inspect}"
  end
  undefined = nm_symbols(nm, path, '--undefined-only').map { |symbol| symbol.fetch(:name) }.sort
  unless undefined == expected.fetch(:undefined).sort
    abort "provider unresolved-symbol contract mismatch for #{File.basename(path)}: expected=#{expected.fetch(:undefined).sort.inspect} actual=#{undefined.inspect}"
  end
  abi = run!(readobj, '--file-headers', path)
  unless abi.include?('Format: Mach-O 32-bit m68k') &&
         abi.include?('Arch: m68k') &&
         abi.include?('CpuSubType: CPU_SUBTYPE_MC68040') &&
         abi.include?('FileType: Relocatable')
    abort "Objective-C hash object ABI mismatch for #{File.basename(path)}"
  end
  {
    'path' => path,
    'sha256' => Digest::SHA256.file(path).hexdigest,
    'abi' => {
      'format' => 'Mach-O 32-bit m68k',
      'architecture' => 'm68k',
      'cpu_subtype' => 'CPU_SUBTYPE_MC68040',
      'file_type' => 'Relocatable'
    },
    'defined_symbols' => defined,
    'undefined_symbols' => undefined
  }
end
defined_symbols = object_results.flat_map { |object| object.fetch('defined_symbols') }.uniq.sort
direct_undefined = object_results.flat_map { |object| object.fetch('undefined_symbols') }.uniq.sort
undefined_symbols = direct_undefined - defined_symbols
expected_defined = EXPECTED_OBJECTS.values.flat_map { |entry| entry.fetch(:defined) }.uniq.sort
unless defined_symbols == expected_defined
  abort "Objective-C hash aggregate definition mismatch: #{defined_symbols.inspect}"
end
expected_undefined = EXPECTED_OBJECTS.values.flat_map do |entry|
  entry.fetch(:undefined)
end.uniq - defined_symbols
unless undefined_symbols == expected_undefined.sort
  abort "Objective-C hash aggregate unresolved-symbol contract mismatch: expected=#{expected_undefined.sort.inspect} actual=#{undefined_symbols.inspect}"
end

if options[:symbol_report]
  report_path = safe_symbol_report_path(options.fetch(:symbol_report), build_root)
  report = {
    'scope' => 'direct hashtable/globaltext objects only; not the Objective-C runtime or a combined link',
    'manifest_sha256' => Digest::SHA256.file(manifest_path).hexdigest,
    'input_hashes' => hashed_records.map do |record|
      kind, root_name, relative_path, *rest = record[:fields]
      expected_sha = kind == 'source' ? rest.fetch(2) : rest.fetch(0)
      { 'kind' => kind, 'root' => root_name, 'path' => relative_path,
        'sha256' => expected_sha }
    end,
    'objects_json_path' => object_json_path,
    'objects_json_sha256' => Digest::SHA256.file(object_json_path).hexdigest,
    'object_paths' => real_paths,
    'objects' => object_results,
    'compile_commands' => compile_commands.map do |source, tokens|
      { 'source' => source, 'command' => Shellwords.join(tokens) }
    end,
    'defined_symbols' => defined_symbols,
    'direct_undefined_symbols' => direct_undefined,
    'undefined_symbols' => undefined_symbols
  }
  File.write(report_path, JSON.pretty_generate(report) + "\n")
end

puts "Validated 2 original Objective-C Mach-O objects, #{defined_symbols.length} definitions, #{undefined_symbols.length} unresolved providers; default non-profile O0/O1 recipe, no Objective-C runtime closure claim"
