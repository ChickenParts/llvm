#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-defaults-residual.rb --source-root DIR --kernel-root DIR --sdk-root DIR --toolchain-root DIR --manifest FILE [--objects-json FILE --build-root DIR --ninja FILE --nm FILE]'
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--kernel-root DIR') { |value| options[:kernel_root] = value }
  parser.on('--sdk-root DIR') { |value| options[:sdk_root] = value }
  parser.on('--toolchain-root DIR') { |value| options[:toolchain_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--objects-json FILE') { |value| options[:objects_json] = value }
  parser.on('--build-root DIR') { |value| options[:build_root] = value }
  parser.on('--ninja FILE') { |value| options[:ninja] = value }
  parser.on('--nm FILE') { |value| options[:nm] = value }
end.parse!
abort 'expected --source-root, --kernel-root, --sdk-root, --toolchain-root, and --manifest' unless
  %i[source_root kernel_root sdk_root toolchain_root manifest].all? { |key| options[key] }
abort 'unexpected arguments' unless ARGV.empty?
if options.key?(:objects_json)
  abort 'object validation requires --nm' unless options.key?(:nm)
  abort '--build-root and --ninja must be provided together' unless
    options.key?(:build_root) == options.key?(:ninja)
elsif %i[nm build_root ninja].any? { |key| options.key?(key) }
  abort '--nm, --build-root, and --ninja require --objects-json'
end

ROOT_OPTIONS = {
  'source' => :source_root,
  'kernel' => :kernel_root,
  'sdk' => :sdk_root,
  'toolchain' => :toolchain_root
}.freeze
roots = ROOT_OPTIONS.to_h do |name, option|
  path = File.realpath(options.fetch(option))
  abort "#{option} is not a directory: #{path}" unless File.directory?(path)

  [name, path]
end
manifest_path = File.realpath(options.fetch(:manifest))

EXPECTED_MAKEFILES = %w[
  libc-34.1/Makefile
  libc-34.1/libc/Makefile
  libc-34.1/libc/gen/Makefile
  libc-34.1/libc/next/gen/Makefile
  libc-34.1/libc/next/sys/Makefile
].freeze
EXPECTED_SOURCES = [
  ['libc-34.1/libc/gen/timezone.c', 'CFILES',
   'libc-34.1/libc/gen/Makefile'],
  ['libc-34.1/libc/next/gen/index.s', 'SFILES',
   'libc-34.1/libc/next/gen/Makefile'],
  ['libc-34.1/libc/next/sys/fcntl.s', 'SFILES',
   'libc-34.1/libc/next/sys/Makefile'],
  ['libc-34.1/libc/next/sys/getdirentries.s', 'SFILES',
   'libc-34.1/libc/next/sys/Makefile'],
  ['libc-34.1/libc/next/sys/lstat.s', 'SFILES',
   'libc-34.1/libc/next/sys/Makefile'],
  ['libc-34.1/libc/next/sys/sendto.s', 'SFILES',
   'libc-34.1/libc/next/sys/Makefile'],
  ['libc-34.1/libc/next/sys/setitimer.s', 'SFILES',
   'libc-34.1/libc/next/sys/Makefile'],
  ['libc-34.1/libc/next/sys/socket.s', 'SFILES',
   'libc-34.1/libc/next/sys/Makefile'],
  ['libc-34.1/libc/next/sys/wait.s', 'SFILES',
   'libc-34.1/libc/next/sys/Makefile'],
  ['libc-34.1/libc/next/sys/fork.s', 'SFILES',
   'libc-34.1/libc/next/sys/Makefile']
].freeze
EXPECTED_HEADERS = [
  ['kernel', 'next/syscall_sw.h'],
  ['kernel', 'sys/time.h'],
  ['kernel', 'sys/types.h'],
  ['source', 'libc-34.1/libc/next/cframe.h'],
  ['source', 'libc-34.1/libc/next/sys/SYS.h'],
  ['source', 'libc-34.1/libc/next/sys/cframe.h'],
  ['source', 'libc-34.1/libc/next/sys/syscall.h'],
  ['source', 'libc-34.1/usr.include/stdarg.h'],
  ['source', 'libc-34.1/usr.include/stddef.h'],
  ['source', 'libc-34.1/usr.include/stdio.h'],
  ['source', 'libc-34.1/usr.include/string.h'],
  ['source', 'libc-34.1/usr.include/time.h'],
  ['source', 'libc-34.1/usr.include/tzfile.h']
].freeze
EXPECTED_SELECTIONS = [
  ['source', 'libc-34.1/Makefile', 'SUBDIRS', 'libc'],
  ['source', 'libc-34.1/libc/Makefile', 'SUBDIR', 'gen'],
  ['source', 'libc-34.1/libc/Makefile', 'SUBDIR', 'next/gen'],
  ['source', 'libc-34.1/libc/Makefile', 'SUBDIR', 'next/sys'],
  ['source', 'libc-34.1/libc/gen/Makefile', 'CFILES', 'timezone.c'],
  ['source', 'libc-34.1/libc/next/gen/Makefile', 'SFILES', 'index.s'],
  ['source', 'libc-34.1/libc/next/sys/Makefile', 'SFILES', 'fcntl.s'],
  ['source', 'libc-34.1/libc/next/sys/Makefile', 'SFILES', 'getdirentries.s'],
  ['source', 'libc-34.1/libc/next/sys/Makefile', 'SFILES', 'lstat.s'],
  ['source', 'libc-34.1/libc/next/sys/Makefile', 'SFILES', 'sendto.s'],
  ['source', 'libc-34.1/libc/next/sys/Makefile', 'SFILES', 'setitimer.s'],
  ['source', 'libc-34.1/libc/next/sys/Makefile', 'SFILES', 'socket.s'],
  ['source', 'libc-34.1/libc/next/sys/Makefile', 'SFILES', 'wait.s'],
  ['source', 'libc-34.1/libc/next/sys/Makefile', 'SFILES', 'fork.s']
].freeze
EXPECTED_ORDERINGS = [
  ['source', 'libc-34.1/libc/Makefile', 'SUBDIR', 'gen', 'next/gen'],
  ['source', 'libc-34.1/libc/Makefile', 'SUBDIR', 'next/gen', 'next/sys']
].freeze
EXPECTED_RECIPES = [
  ['source', 'libc-34.1/libc/gen/Makefile', 'CFLAGS',
   '-I../../../usr.include'],
  ['source', 'libc-34.1/libc/gen/Makefile', 'STD_COPTS', '-O -g'],
  ['source', 'libc-34.1/libc/next/gen/Makefile', 'CFLAGS',
   '-I../.. -I../../../../usr.include'],
  ['source', 'libc-34.1/libc/next/gen/Makefile', 'STD_COPTS', '-O -g'],
  ['source', 'libc-34.1/libc/next/sys/Makefile', 'CFLAGS',
   '-I../../../../usr.include'],
  ['source', 'libc-34.1/libc/next/sys/Makefile', 'STD_COPTS', '-O -g']
].freeze

EXPECTED_OBJECT_STEMS = %w[
  timezone index fcntl getdirentries lstat sendto setitimer socket wait fork
].freeze
EXPECTED_ASSEMBLY_STEMS = EXPECTED_OBJECT_STEMS.drop(1).freeze
EXPECTED_DEPFILE_STEMS = EXPECTED_OBJECT_STEMS.freeze
EXPECTED_DEPENDENCIES = {
  'timezone' => [
    ['kernel', 'sys/time.h'],
    ['kernel', 'sys/types.h'],
    ['source', 'libc-34.1/libc/gen/timezone.c'],
    ['source', 'libc-34.1/usr.include/stdarg.h'],
    ['source', 'libc-34.1/usr.include/stddef.h'],
    ['source', 'libc-34.1/usr.include/stdio.h'],
    ['source', 'libc-34.1/usr.include/string.h'],
    ['source', 'libc-34.1/usr.include/time.h'],
    ['source', 'libc-34.1/usr.include/tzfile.h']
  ],
  'index' => [
    ['source', 'libc-34.1/libc/next/cframe.h'],
    ['source', 'libc-34.1/libc/next/gen/index.s']
  ],
  'fcntl' => [
    ['source', 'libc-34.1/libc/next/sys/SYS.h'],
    ['source', 'libc-34.1/libc/next/sys/cframe.h'],
    ['source', 'libc-34.1/libc/next/sys/fcntl.s'],
    ['source', 'libc-34.1/libc/next/sys/syscall.h'],
    ['kernel', 'next/syscall_sw.h']
  ],
  'getdirentries' => [
    ['source', 'libc-34.1/libc/next/sys/SYS.h'],
    ['source', 'libc-34.1/libc/next/sys/cframe.h'],
    ['source', 'libc-34.1/libc/next/sys/getdirentries.s'],
    ['source', 'libc-34.1/libc/next/sys/syscall.h'],
    ['kernel', 'next/syscall_sw.h']
  ],
  'lstat' => [
    ['source', 'libc-34.1/libc/next/sys/SYS.h'],
    ['source', 'libc-34.1/libc/next/sys/cframe.h'],
    ['source', 'libc-34.1/libc/next/sys/lstat.s'],
    ['source', 'libc-34.1/libc/next/sys/syscall.h'],
    ['kernel', 'next/syscall_sw.h']
  ],
  'sendto' => [
    ['source', 'libc-34.1/libc/next/sys/SYS.h'],
    ['source', 'libc-34.1/libc/next/sys/cframe.h'],
    ['source', 'libc-34.1/libc/next/sys/sendto.s'],
    ['source', 'libc-34.1/libc/next/sys/syscall.h'],
    ['kernel', 'next/syscall_sw.h']
  ],
  'setitimer' => [
    ['source', 'libc-34.1/libc/next/sys/SYS.h'],
    ['source', 'libc-34.1/libc/next/sys/cframe.h'],
    ['source', 'libc-34.1/libc/next/sys/setitimer.s'],
    ['source', 'libc-34.1/libc/next/sys/syscall.h'],
    ['kernel', 'next/syscall_sw.h']
  ],
  'socket' => [
    ['source', 'libc-34.1/libc/next/sys/SYS.h'],
    ['source', 'libc-34.1/libc/next/sys/cframe.h'],
    ['source', 'libc-34.1/libc/next/sys/socket.s'],
    ['source', 'libc-34.1/libc/next/sys/syscall.h'],
    ['kernel', 'next/syscall_sw.h']
  ],
  'wait' => [
    ['source', 'libc-34.1/libc/next/sys/SYS.h'],
    ['source', 'libc-34.1/libc/next/sys/cframe.h'],
    ['source', 'libc-34.1/libc/next/sys/syscall.h'],
    ['source', 'libc-34.1/libc/next/sys/wait.s'],
    ['kernel', 'next/syscall_sw.h']
  ],
  'fork' => [
    ['source', 'libc-34.1/libc/next/sys/SYS.h'],
    ['source', 'libc-34.1/libc/next/sys/cframe.h'],
    ['source', 'libc-34.1/libc/next/sys/fork.s'],
    ['source', 'libc-34.1/libc/next/sys/syscall.h'],
    ['kernel', 'next/syscall_sw.h']
  ]
}.freeze
EXPECTED_DEFINITIONS = {
  'timezone' => %w[_timezone _tztab],
  'index' => ['_index'],
  'fcntl' => ['_fcntl'],
  'getdirentries' => ['_getdirentries'],
  'lstat' => ['_lstat'],
  'sendto' => ['_sendto'],
  'setitimer' => ['_setitimer'],
  'socket' => ['_socket'],
  'wait' => ['_wait'],
  'fork' => %w[_fork _vfork]
}.freeze
EXPECTED_UNDEFINED_BY_STEM = {
  'timezone' => %w[_getenv _sprintf _strchr _strncpy],
  'index' => [],
  'fcntl' => ['cerror'],
  'getdirentries' => ['cerror'],
  'lstat' => ['cerror'],
  'sendto' => ['cerror'],
  'setitimer' => ['cerror'],
  'socket' => ['cerror'],
  'wait' => ['cerror'],
  'fork' => %w[__cthread_fork_child __cthread_fork_parent
               __cthread_fork_prepare _fork_mach_init cerror]
}.freeze
EXPECTED_UNRESOLVED = %w[
  __cthread_fork_child __cthread_fork_parent __cthread_fork_prepare
  _fork_mach_init _getenv _sprintf _strchr _strncpy cerror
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
  lines = File.readlines(path, chomp: true)
  index = lines.index { |line| line.match?(/\A\s*#{Regexp.escape(variable)}\s*=/) }
  abort "original Makefile #{path} has no #{variable} assignment" unless index

  current = lines.fetch(index).sub(/\A\s*#{Regexp.escape(variable)}\s*=\s*/, '')
  value = +''
  loop do
    continued = current.match?(/\\\s*\z/)
    value << current.sub(/\\\s*\z/, ' ')
    break unless continued

    index += 1
    abort "unterminated original Makefile #{variable} continuation: #{path}" if index >= lines.length
    current = lines.fetch(index)
  end
  value = value.sub(/\s+#.*\z/, '').strip
  value.gsub(/\$\(([^)]+)\)|\$\{([^}]+)\}/) do
    name = Regexp.last_match(1) || Regexp.last_match(2)
    make_variable(path, name, stack + [variable]).join(' ')
  end.split
end

records = []
field_counts = {
  'makefile' => 4,
  'selection' => 5,
  'ordering' => 6,
  'recipe' => 5,
  'source' => 6,
  'header' => 4,
  'dependency' => 4
}
File.foreach(manifest_path).with_index(1) do |line, line_number|
  stripped = line.strip
  next if stripped.empty? || stripped.start_with?('#')

  fields = stripped.split('|', -1)
  kind = fields.first
  unless field_counts.key?(kind) && fields.length == field_counts.fetch(kind)
    abort "malformed residual provider manifest row #{line_number}: #{stripped}"
  end
  records << { kind: kind, fields: fields }
end

makefiles = records.select { |record| record[:kind] == 'makefile' }
actual_makefiles = makefiles.map { |record| record[:fields].values_at(1, 2) }
expected_makefiles = EXPECTED_MAKEFILES.map { |path| ['source', path] }
unless actual_makefiles == expected_makefiles
  abort "residual provider Makefile manifest membership/order mismatch: expected=#{expected_makefiles.inspect} actual=#{actual_makefiles.inspect}"
end

sources = records.select { |record| record[:kind] == 'source' }
actual_sources = sources.map { |record| record[:fields].values_at(1, 2, 3, 4) }
expected_sources = EXPECTED_SOURCES.map do |path, group, makefile|
  ['source', path, group, makefile]
end
unless actual_sources == expected_sources
  abort "residual provider source manifest membership/order mismatch: expected=#{expected_sources.inspect} actual=#{actual_sources.inspect}"
end

selections = records.select { |record| record[:kind] == 'selection' }
actual_selections = selections.map { |record| record[:fields].values_at(1, 2, 3, 4) }
unless actual_selections == EXPECTED_SELECTIONS
  abort "residual provider Makefile selection manifest mismatch: expected=#{EXPECTED_SELECTIONS.inspect} actual=#{actual_selections.inspect}"
end

orderings = records.select { |record| record[:kind] == 'ordering' }
actual_orderings = orderings.map { |record| record[:fields].values_at(1, 2, 3, 4, 5) }
unless actual_orderings == EXPECTED_ORDERINGS
  abort "residual provider cross-group order manifest mismatch: expected=#{EXPECTED_ORDERINGS.inspect} actual=#{actual_orderings.inspect}"
end

recipes = records.select { |record| record[:kind] == 'recipe' }
actual_recipes = recipes.map { |record| record[:fields].values_at(1, 2, 3, 4) }
unless actual_recipes == EXPECTED_RECIPES
  abort "residual provider Makefile recipe manifest mismatch: expected=#{EXPECTED_RECIPES.inspect} actual=#{actual_recipes.inspect}"
end

headers = records.select { |record| record[:kind] == 'header' }
actual_headers = headers.map { |record| record[:fields].values_at(1, 2) }.sort
unless actual_headers == EXPECTED_HEADERS.sort
  abort "residual provider depfile header membership mismatch: expected=#{EXPECTED_HEADERS.sort.inspect} actual=#{actual_headers.inspect}"
end

dependencies = records.select { |record| record[:kind] == 'dependency' }
actual_dependencies = dependencies.group_by { |record| record[:fields][1] }.transform_values do |items|
  items.map { |record| record[:fields].values_at(2, 3) }
end
unless actual_dependencies == EXPECTED_DEPENDENCIES
  abort "residual provider depfile contract mismatch: expected=#{EXPECTED_DEPENDENCIES.inspect} actual=#{actual_dependencies.inspect}"
end

hashed_records = records.select do |record|
  %w[makefile source header].include?(record[:kind])
end
unique_paths = hashed_records.map { |record| record[:fields].values_at(1, 2) }
abort 'residual provider manifest contains duplicate hashed paths' unless
  unique_paths.uniq.length == unique_paths.length
hashed_records.each do |record|
  kind, root_name, relative_path, *rest = record[:fields]
  expected_sha = kind == 'source' ? rest.fetch(2) : rest.fetch(0)
  abort "malformed SHA-256 in residual provider manifest: #{relative_path}" unless
    expected_sha.match?(/\A[0-9a-f]{64}\z/)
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
recipes.each do |record|
  _kind, root_name, relative_path, variable, expected_value = record[:fields]
  path = rooted_file(roots, root_name, relative_path, 'recipe Makefile')
  actual = make_variable(path, variable)
  unless actual == expected_value.split
    abort "original Makefile #{relative_path} #{variable} recipe mismatch: expected=#{expected_value.split.inspect} actual=#{actual.inspect}"
  end
end
selections.each do |record|
  _kind, root_name, relative_path, variable, member = record[:fields]
  path = rooted_file(roots, root_name, relative_path, 'selection Makefile')
  unless make_variable(path, variable).include?(member)
    abort "original Makefile #{relative_path} #{variable} selection mismatch: missing #{member}"
  end
end
EXPECTED_SOURCES.group_by { |_path, group, makefile| [group, makefile] }
                .each do |(group, relative_makefile), selected_sources|
  makefile = rooted_file(roots, 'source', relative_makefile, 'source Makefile')
  expected_names = selected_sources.map { |path, _kind, _makefile| File.basename(path) }
  actual_names = make_variable(makefile, group).select do |name|
    expected_names.include?(name)
  end
  unless actual_names == expected_names
    abort "original Makefile #{relative_makefile} #{group} filtered source order mismatch: expected=#{expected_names.inspect} actual=#{actual_names.inspect}"
  end
end
libc_makefile = rooted_file(roots, 'source', 'libc-34.1/libc/Makefile',
  'cross-group order Makefile')
orderings.each do |record|
  _kind, root_name, relative_path, variable, before, after = record[:fields]
  makefile = rooted_file(roots, root_name, relative_path, 'cross-group Makefile')
  members = make_variable(makefile, variable)
  before_index = members.index(before)
  after_index = members.index(after)
  unless before_index && after_index && before_index < after_index
    abort "original libc source group order mismatch: #{before} must precede #{after}"
  end
end
unless make_variable(rooted_file(roots, 'source', 'libc-34.1/Makefile',
  'top Makefile'), 'SUBDIRS').include?('libc')
  abort 'original libc-34.1 Makefile does not select libc'
end
puts 'Verified ten original residual providers, Makefile membership/order, recipes, and pinned source/header inputs'
exit 0 unless options.key?(:objects_json)

objects_json = File.expand_path(options.fetch(:objects_json))
abort "object-path JSON does not exist: #{objects_json}" unless File.file?(objects_json)
nm = File.expand_path(options.fetch(:nm))
abort "llvm-nm does not exist: #{nm}" unless File.file?(nm) && !File.directory?(nm)
begin
  object_data = JSON.parse(File.read(objects_json))
rescue JSON::ParserError => error
  abort "invalid residual provider object JSON: #{error.message}"
end
abort 'residual provider object JSON must be an object' unless object_data.is_a?(Hash)
object_paths = object_data['object_paths']
preprocessed_paths = object_data['preprocessed_paths']
depfile_paths = object_data['depfile_paths']
abort 'residual provider object JSON must contain object_paths' unless object_paths.is_a?(Array)
abort 'residual provider object JSON must contain preprocessed_paths' unless preprocessed_paths.is_a?(Array)
abort 'residual provider object JSON must contain depfile_paths' unless depfile_paths.is_a?(Array)
unless object_paths.length == EXPECTED_OBJECT_STEMS.length
  abort 'residual provider object JSON must contain exactly ten object paths'
end
unless preprocessed_paths.length == EXPECTED_ASSEMBLY_STEMS.length
  abort 'residual provider object JSON must contain exactly nine preprocessed assembly paths'
end
unless depfile_paths.length == EXPECTED_DEPFILE_STEMS.length
  abort 'residual provider object JSON must contain exactly ten depfile paths'
end
all_paths = object_paths + preprocessed_paths + depfile_paths
unless all_paths.all? { |path| path.is_a?(String) && !path.empty? && Pathname.new(path).absolute? }
  abort 'residual provider output paths must be nonempty absolute strings'
end
object_stems = object_paths.map do |path|
  File.basename(path).sub(/(?:\.c)?\.(?:o|obj)\z/, '')
end
unless object_stems == EXPECTED_OBJECT_STEMS
  abort "residual provider object membership/order mismatch: expected=#{EXPECTED_OBJECT_STEMS.inspect} actual=#{object_stems.inspect}"
end
preprocessed_stems = preprocessed_paths.map do |path|
  File.basename(path).sub(/\.pp\.s\z/, '')
end
unless preprocessed_stems == EXPECTED_ASSEMBLY_STEMS
  abort "residual provider preprocessed source order mismatch: expected=#{EXPECTED_ASSEMBLY_STEMS.inspect} actual=#{preprocessed_stems.inspect}"
end
depfile_stems = depfile_paths.map do |path|
  basename = File.basename(path)
  basename.sub(/\.pp\.s\.d\z/, '').sub(/\.c\.(?:o|obj)\.d\z/, '')
end
unless depfile_stems == EXPECTED_DEPFILE_STEMS
  abort "residual provider depfile order mismatch: expected=#{EXPECTED_DEPFILE_STEMS.inspect} actual=#{depfile_stems.inspect}"
end
real_objects = object_paths.map do |path|
  abort "missing residual provider object: #{path}" unless File.file?(path)

  File.realpath(path)
end
abort 'residual provider object paths contain duplicates' unless
  real_objects.uniq.length == real_objects.length
real_preprocessed = preprocessed_paths.map do |path|
  abort "missing residual provider preprocessed assembly: #{path}" unless File.file?(path)

  File.realpath(path)
end
abort 'residual provider preprocessed paths contain duplicates' unless
  real_preprocessed.uniq.length == real_preprocessed.length
if options.key?(:build_root)
  build_root = File.realpath(options.fetch(:build_root))
  ninja = File.realpath(options.fetch(:ninja))
  abort "Ninja executable does not exist: #{ninja}" unless File.file?(ninja)
else
  build_root = nil
  ninja = nil
end

def parse_depfile(path)
  content = File.read(path).gsub(/\\\r?\n/, ' ')
  _target, separator, prerequisites = content.partition(':')
  abort "malformed Ninja depfile with no target separator: #{path}" if separator.empty?
  prerequisites.split
end

expected_by_stem = EXPECTED_DEPENDENCIES.transform_values do |items|
  items.map do |root_name, relative_path|
    rooted_file(roots, root_name, relative_path, 'expected dependency')
  end.sort
end
depfile_paths.zip(EXPECTED_DEPFILE_STEMS).each do |path, stem|
  if stem == 'timezone' && build_root
    object = real_objects.fetch(EXPECTED_OBJECT_STEMS.index(stem))
    relative_object = Pathname.new(object).relative_path_from(Pathname.new(build_root)).to_s
    stdout, stderr, status = Open3.capture3(ninja, '-C', build_root,
      '-t', 'deps', relative_object)
    unless status.success?
      warn(stderr)
      abort "Ninja could not read the original timezone object depfile: #{status}"
    end
    actual_dependencies = stdout.lines.drop(1).map(&:strip).reject(&:empty?)
  else
    abort "missing residual provider depfile: #{path}" unless File.file?(path)
    actual_dependencies = parse_depfile(path)
  end
  actual = actual_dependencies.map do |dependency|
    real = File.realpath(dependency)
    matching_root = roots.find do |_root_name, root|
      real.start_with?(root + File::SEPARATOR)
    end
    abort "out-of-root residual provider depfile dependency: #{dependency}" unless matching_root
    real
  rescue Errno::ENOENT
    abort "missing residual provider depfile dependency: #{dependency}"
  end
  expected_dependencies = expected_by_stem.fetch(stem, [])
  unless actual.uniq.sort == expected_dependencies
    abort "residual provider depfile dependency mismatch for #{stem}: expected=#{expected_dependencies.inspect} actual=#{actual.uniq.sort.inspect}"
  end
end

def nm_symbols(nm, object, kind)
  stdout, stderr, status = Open3.capture3(nm, '-g', "--#{kind}-only", object)
  unless status.success?
    warn(stderr)
    abort "llvm-nm failed for residual provider object #{object}: #{status}"
  end
  stdout.lines.filter_map do |line|
    columns = line.split
    next if columns.empty? || (columns.length == 1 && columns.first.end_with?(':'))

    if columns.length >= 2 && columns[-2].match?(/\A[A-Za-z?]\z/)
      columns[-1]
    elsif kind == 'undefined' && columns.length == 1
      columns.first
    end
  end
end

all_defined = []
all_undefined = []
object_paths.zip(real_objects).each do |path, object|
  stem = File.basename(path).sub(/(?:\.c)?\.(?:o|obj)\z/, '')
  defined = nm_symbols(nm, object, 'defined')
  expected_defined = EXPECTED_DEFINITIONS.fetch(stem)
  unless defined.sort == expected_defined.sort
    abort "residual provider definition mismatch for #{stem}: expected=#{expected_defined.sort.inspect} actual=#{defined.sort.inspect}"
  end
  undefined = nm_symbols(nm, object, 'undefined')
  expected_undefined = EXPECTED_UNDEFINED_BY_STEM.fetch(stem, [])
  unless undefined.sort == expected_undefined.sort
    abort "residual provider undefined-symbol mismatch for #{stem}: expected=#{expected_undefined.sort.inspect} actual=#{undefined.sort.inspect}"
  end
  all_defined.concat(defined)
  all_undefined.concat(undefined)
end
abort 'residual provider objects define duplicate global symbols' unless
  all_defined.uniq.length == all_defined.length
unresolved = (all_undefined.uniq - all_defined).sort
unless unresolved == EXPECTED_UNRESOLVED.sort
  abort "residual provider unresolved-symbol contract mismatch: expected=#{EXPECTED_UNRESOLVED.sort.inspect} actual=#{unresolved.inspect}"
end

puts "Validated ten original residual objects, #{all_defined.length} definitions, and #{unresolved.length} unresolved symbols: #{unresolved.join(', ')}"
