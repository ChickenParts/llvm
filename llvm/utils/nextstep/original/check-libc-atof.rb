#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-atof.rb --source-root DIR --kernel-root DIR --sdk-root DIR --toolchain-root DIR --manifest FILE [--objects-json FILE --build-root DIR --nm FILE [--ninja FILE]]'
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--kernel-root DIR') { |value| options[:kernel_root] = value }
  parser.on('--sdk-root DIR') { |value| options[:sdk_root] = value }
  parser.on('--toolchain-root DIR') { |value| options[:toolchain_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--objects-json FILE') { |value| options[:objects_json] = value }
  parser.on('--build-root DIR') { |value| options[:build_root] = value }
  parser.on('--nm FILE') { |value| options[:nm] = value }
  parser.on('--ninja FILE') { |value| options[:ninja] = value }
end.parse!
abort 'expected --source-root, --kernel-root, --sdk-root, --toolchain-root, and --manifest' unless
  %i[source_root kernel_root sdk_root toolchain_root manifest].all? { |key| options[key] }
abort 'unexpected arguments' unless ARGV.empty?
if options.key?(:objects_json)
  abort 'object validation requires --build-root and --nm' unless
    options.key?(:build_root) && options.key?(:nm)
elsif %i[build_root nm ninja].any? { |key| options.key?(key) }
  abort '--build-root, --nm, and --ninja require --objects-json'
end
abort '--ninja requires --build-root' if options.key?(:ninja) && !options.key?(:build_root)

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
rescue Errno::ENOENT
  abort "#{option} does not exist: #{options.fetch(option)}"
end
manifest_path = File.realpath(options.fetch(:manifest))
abort "manifest is not a regular file: #{manifest_path}" unless File.file?(manifest_path)

MAKEFILE = 'libc-34.1/libc/next/gen/Makefile'
EXPECTED_SOURCES = [
  ['libc-34.1/libc/next/gen/atof.c', 'CFILES', MAKEFILE],
  ['libc-34.1/libc/next/gen/_pdfptodbl.s', 'SFILES', MAKEFILE]
].freeze
EXPECTED_HEADERS = [
  ['source', 'libc-34.1/usr.include/ctype.h'],
  ['source', 'libc-34.1/usr.include/stddef.h'],
  ['kernel', 'sys/errno.h']
].freeze
EXPECTED_SELECTIONS = [
  ['source', MAKEFILE, 'CFILES', 'atof.c'],
  ['source', MAKEFILE, 'SFILES', '_pdfptodbl.s']
].freeze
EXPECTED_RECIPES = [
  ['source', MAKEFILE, 'CFLAGS', '-I../.. -I../../../../usr.include'],
  ['source', MAKEFILE, 'STD_COPTS', '-O -g']
].freeze
EXPECTED_DEPENDENCIES = {
  'atof' => [
    ['source', 'libc-34.1/libc/next/gen/atof.c'],
    ['source', 'libc-34.1/usr.include/ctype.h'],
    ['kernel', 'sys/errno.h'],
    ['source', 'libc-34.1/usr.include/stddef.h']
  ],
  '_pdfptodbl' => [
    ['source', 'libc-34.1/libc/next/gen/_pdfptodbl.s']
  ]
}.freeze
EXPECTED_PREPROCESSED_BASENAMES = %w[_pdfptodbl.pp.s].freeze
EXPECTED_ASSEMBLY_OBJECT_BASENAME = '_pdfptodbl.o'
EXPECTED_DEFINITIONS = {
  'atof' => ['_atof'],
  '_pdfptodbl' => ['__pdfptodbl']
}.freeze
EXPECTED_UNDEFINED = {
  'atof' => %w[__ctype_ __pdfptodbl _bzero _errno],
  '_pdfptodbl' => []
}.freeze
EXPECTED_UNRESOLVED = %w[__ctype_ _bzero _errno].freeze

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
  root = roots.fetch(root_name) { abort "unsupported #{description} root: #{root_name}" }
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
  'source' => 6,
  'selection' => 5,
  'recipe' => 5,
  'header' => 4,
  'dependency' => 4
}
File.foreach(manifest_path).with_index(1) do |line, line_number|
  stripped = line.strip
  next if stripped.empty? || stripped.start_with?('#')

  fields = stripped.split('|', -1)
  kind = fields.first
  unless field_counts.key?(kind) && fields.length == field_counts.fetch(kind)
    abort "malformed original atof manifest row #{line_number}: #{stripped}"
  end
  records << { kind: kind, fields: fields }
end

makefiles = records.select { |record| record[:kind] == 'makefile' }
actual_makefiles = makefiles.map { |record| record[:fields].values_at(1, 2) }
unless actual_makefiles == [['source', MAKEFILE]]
  abort "original atof Makefile membership/order mismatch: actual=#{actual_makefiles.inspect}"
end

sources = records.select { |record| record[:kind] == 'source' }
actual_sources = sources.map { |record| record[:fields].values_at(1, 2, 3, 4) }
expected_sources = EXPECTED_SOURCES.map do |path, group, makefile|
  ['source', path, group, makefile]
end
unless actual_sources == expected_sources
  abort "original atof source membership/order mismatch: expected=#{expected_sources.inspect} actual=#{actual_sources.inspect}"
end

selections = records.select { |record| record[:kind] == 'selection' }
actual_selections = selections.map { |record| record[:fields].values_at(1, 2, 3, 4) }
unless actual_selections == EXPECTED_SELECTIONS
  abort "original atof Makefile selection mismatch: expected=#{EXPECTED_SELECTIONS.inspect} actual=#{actual_selections.inspect}"
end

recipes = records.select { |record| record[:kind] == 'recipe' }
actual_recipes = recipes.map { |record| record[:fields].values_at(1, 2, 3, 4) }
unless actual_recipes == EXPECTED_RECIPES
  abort "original atof Makefile recipe manifest mismatch: expected=#{EXPECTED_RECIPES.inspect} actual=#{actual_recipes.inspect}"
end

headers = records.select { |record| record[:kind] == 'header' }
actual_headers = headers.map { |record| record[:fields].values_at(1, 2) }.sort
unless actual_headers == EXPECTED_HEADERS.sort
  abort "original atof header manifest membership mismatch: expected=#{EXPECTED_HEADERS.sort.inspect} actual=#{actual_headers.inspect}"
end

dependencies = records.select { |record| record[:kind] == 'dependency' }
actual_dependencies = dependencies.group_by { |record| record[:fields][1] }.transform_values do |items|
  items.map { |record| record[:fields].values_at(2, 3) }
end
unless actual_dependencies == EXPECTED_DEPENDENCIES
  abort "original atof dependency manifest mismatch: expected=#{EXPECTED_DEPENDENCIES.inspect} actual=#{actual_dependencies.inspect}"
end

hashed_records = records.select do |record|
  %w[makefile source header].include?(record[:kind])
end
unique_paths = hashed_records.map { |record| record[:fields].values_at(1, 2) }
abort 'original atof manifest contains duplicate hashed paths' unless
  unique_paths.uniq.length == unique_paths.length
hashed_records.each do |record|
  kind, root_name, relative_path, *rest = record[:fields]
  expected_sha = kind == 'source' ? rest.fetch(2) : rest.fetch(0)
  abort "malformed SHA-256 in original atof manifest: #{relative_path}" unless
    expected_sha.match?(/\A[0-9a-f]{64}\z/)
  path = rooted_file(roots, root_name, relative_path, kind)
  actual_sha = Digest::SHA256.file(path).hexdigest
  unless actual_sha == expected_sha
    abort "#{kind} SHA-256 differs from pinned input: #{relative_path}"
  end
end

makefile = rooted_file(roots, 'source', MAKEFILE, 'Makefile')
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
EXPECTED_SOURCES.group_by { |_path, group, path| [group, path] }.each do |(group, relative_path), selected|
  names = selected.map { |path, _kind, _makefile| File.basename(path) }
  actual = make_variable(makefile, group).select { |name| names.include?(name) }
  unless actual == names
    abort "original Makefile #{relative_path} #{group} filtered source order mismatch: expected=#{names.inspect} actual=#{actual.inspect}"
  end
end

expected_dependencies = EXPECTED_DEPENDENCIES.transform_values do |items|
  items.map { |root_name, path| rooted_file(roots, root_name, path, 'expected dependency') }.sort
end
puts 'Verified original atof and _pdfptodbl source identity, Makefile recipes, and pinned headers'
exit 0 unless options.key?(:objects_json)

build_root = File.realpath(options.fetch(:build_root))
abort "build root is not a directory: #{build_root}" unless File.directory?(build_root)
conflict_roots = roots.values + [File.realpath(__dir__)]
conflict_roots.each do |input_root|
  if build_root.start_with?(input_root + File::SEPARATOR) ||
     input_root.start_with?(build_root + File::SEPARATOR) || build_root == input_root
    abort "original atof build directory overlaps input #{input_root}"
  end
end

def safe_build_output(path, build_root, description, require_file: true)
  unless path.is_a?(String) && !path.empty? && Pathname.new(path).absolute? &&
         !path.split(File::SEPARATOR).include?('..')
    abort "#{description} path must be an absolute path without parent traversal: #{path.inspect}"
  end
  expanded = File.expand_path(path)
  unless expanded.start_with?(build_root + File::SEPARATOR)
    abort "#{description} path is outside its build root: #{expanded}"
  end

  relative = expanded.delete_prefix(build_root + File::SEPARATOR)
  cursor = build_root
  components = relative.split(File::SEPARATOR)
  components.each_with_index do |component, index|
    cursor = File.join(cursor, component)
    begin
      stat = File.lstat(cursor)
    rescue Errno::ENOENT
      return path unless require_file

      abort "missing original atof #{description}: #{expanded}"
    end
    abort "original atof #{description} contains a symlink component: #{cursor}" if stat.symlink?
    final = index == components.length - 1
    if final
      unless stat.file?
        abort "original atof #{description} is not a regular file: #{cursor}"
      end
      abort "original atof #{description} is hard-linked: #{cursor}" if stat.nlink > 1
    elsif !stat.directory?
      abort "original atof #{description} parent is not a directory: #{cursor}"
    end
  end
  expanded
end

objects_json = File.expand_path(options.fetch(:objects_json))
safe_build_output(objects_json, build_root, 'object inventory')
begin
  object_data = JSON.parse(File.read(objects_json))
rescue JSON::ParserError => error
  abort "invalid original atof object inventory: #{error.message}"
end
abort 'original atof object inventory must be a JSON object' unless object_data.is_a?(Hash)
object_paths = object_data['object_paths']
preprocessed_paths = object_data['preprocessed_paths']
depfile_paths = object_data['depfile_paths']
abort 'original atof inventory must contain object_paths' unless object_paths.is_a?(Array)
abort 'original atof inventory must contain preprocessed_paths' unless preprocessed_paths.is_a?(Array)
abort 'original atof inventory must contain depfile_paths' unless depfile_paths.is_a?(Array)
abort 'original atof inventory must contain exactly two object paths' unless object_paths.length == 2
abort 'original atof inventory must contain one preprocessed assembly path' unless preprocessed_paths.length == 1
abort 'original atof inventory must contain two depfile paths' unless depfile_paths.length == 2
object_basenames = object_paths.map { |path| File.basename(path.to_s) }
unless object_basenames.fetch(0).match?(/\Aatof\.c\.(?:o|obj)\z/) &&
       object_basenames.fetch(1) == EXPECTED_ASSEMBLY_OBJECT_BASENAME
  abort "original atof object membership/order mismatch: expected=atof.c.o or atof.c.obj then #{EXPECTED_ASSEMBLY_OBJECT_BASENAME.inspect} actual=#{object_basenames.inspect}"
end
unless preprocessed_paths.map { |path| File.basename(path.to_s) } == EXPECTED_PREPROCESSED_BASENAMES
  abort "original atof preprocessed assembly mismatch: expected=#{EXPECTED_PREPROCESSED_BASENAMES.inspect} actual=#{preprocessed_paths.map { |path| File.basename(path.to_s) }.inspect}"
end
depfile_basenames = depfile_paths.map { |path| File.basename(path.to_s) }
unless depfile_basenames.fetch(0).match?(/\Aatof\.c\.(?:o|obj)\.d\z/) &&
       depfile_basenames.fetch(1) == '_pdfptodbl.pp.s.d'
  abort "original atof depfile membership/order mismatch: expected=atof.c.o.d or atof.c.obj.d then _pdfptodbl.pp.s.d actual=#{depfile_basenames.inspect}"
end
object_paths = object_paths.map do |path|
  safe_build_output(path, build_root, 'object')
end
preprocessed_paths = preprocessed_paths.map do |path|
  safe_build_output(path, build_root, 'preprocessed assembly')
end
depfile_paths = depfile_paths.map do |path|
  # Ninja keeps C dependencies in .ninja_deps; the compiler's temporary .d may
  # be absent. The assembly CPP depfile remains an inspectable input.
  optional = path == object_data.fetch('depfile_paths').fetch(0) && options.key?(:ninja)
  safe_build_output(path, build_root, 'depfile', require_file: !optional)
end

nm = File.realpath(options.fetch(:nm))
toolchain_root = roots.fetch('toolchain')
unless File.file?(nm) && nm.start_with?(toolchain_root + File::SEPARATOR)
  abort "llvm-nm must be a file inside the native toolchain root: #{nm}"
end
if build_root.start_with?(nm + File::SEPARATOR) || nm.start_with?(build_root + File::SEPARATOR)
  abort "original atof build directory overlaps llvm-nm: #{nm}"
end

if options.key?(:ninja)
  ninja = File.realpath(options.fetch(:ninja))
  abort "Ninja executable does not exist: #{ninja}" unless File.file?(ninja) && File.executable?(ninja)
  if build_root.start_with?(ninja + File::SEPARATOR) || ninja.start_with?(build_root + File::SEPARATOR)
    abort "original atof build directory overlaps Ninja: #{ninja}"
  end
else
  ninja = nil
end

def parse_depfile(path)
  content = File.read(path).gsub(/\\\r?\n/, ' ')
  _target, separator, prerequisites = content.partition(':')
  abort "malformed assembly depfile with no target separator: #{path}" if separator.empty?
  prerequisites.split
end

def rooted_dependencies(paths, roots, description)
  paths.map do |dependency|
    real = File.realpath(dependency)
    unless roots.values.any? { |root| real.start_with?(root + File::SEPARATOR) }
      abort "out-of-root original atof #{description} dependency: #{dependency}"
    end
    real
  rescue Errno::ENOENT
    abort "missing original atof #{description} dependency: #{dependency}"
  end
end

if ninja
  object_paths.zip(%w[atof _pdfptodbl]).each do |object, stem|
    if stem == 'atof'
      relative_object = Pathname.new(object).relative_path_from(Pathname.new(build_root)).to_s
      stdout, stderr, status = Open3.capture3(ninja, '-C', build_root,
        '-t', 'deps', relative_object)
      unless status.success?
        warn(stderr)
        abort "Ninja could not read the original atof object dependencies: #{status}"
      end
      actual_dependencies = stdout.lines.drop(1).map(&:strip).reject(&:empty?)
    else
      depfile = depfile_paths.fetch(1)
      actual_dependencies = parse_depfile(depfile)
    end
    actual = rooted_dependencies(actual_dependencies, roots, stem).uniq.sort
    expected = expected_dependencies.fetch(stem)
    unless actual == expected
      abort "original atof dependency mismatch for #{stem}: expected=#{expected.inspect} actual=#{actual.inspect}"
    end
  end
end

def nm_symbols(nm, object, kind)
  stdout, stderr, status = Open3.capture3(nm, '-g', "--#{kind}-only", object)
  unless status.success?
    warn(stderr)
    abort "llvm-nm failed for original atof object #{object}: #{status}"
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
object_paths.zip(%w[atof _pdfptodbl]).each do |object, stem|
  defined = nm_symbols(nm, object, 'defined')
  expected_defined = EXPECTED_DEFINITIONS.fetch(stem)
  unless defined.sort == expected_defined.sort
    abort "original atof definition mismatch for #{stem}: expected=#{expected_defined.sort.inspect} actual=#{defined.sort.inspect}"
  end
  undefined = nm_symbols(nm, object, 'undefined')
  expected_undefined = EXPECTED_UNDEFINED.fetch(stem)
  unless undefined.sort == expected_undefined.sort
    abort "original atof undefined-symbol mismatch for #{stem}: expected=#{expected_undefined.sort.inspect} actual=#{undefined.sort.inspect}"
  end
  all_defined.concat(defined)
  all_undefined.concat(undefined)
end
abort 'original atof objects define duplicate global symbols' unless
  all_defined.uniq.length == all_defined.length
unresolved = (all_undefined.uniq - all_defined).sort
unless unresolved == EXPECTED_UNRESOLVED.sort
  abort "original atof unresolved-symbol contract mismatch: expected=#{EXPECTED_UNRESOLVED.sort.inspect} actual=#{unresolved.inspect}"
end

puts "Validated two original atof objects, #{all_defined.length} global definitions, and #{unresolved.length} unresolved symbols: #{unresolved.join(', ')}"
