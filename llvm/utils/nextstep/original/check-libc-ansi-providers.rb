#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-ansi-providers.rb --source-root DIR --kernel-root DIR --manifest FILE [--objects-json FILE --nm FILE]'
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--kernel-root DIR') { |value| options[:kernel_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--objects-json FILE') { |value| options[:objects_json] = value }
  parser.on('--nm FILE') { |value| options[:nm] = value }
end.parse!
abort 'expected --source-root, --kernel-root, and --manifest' unless
  %i[source_root kernel_root manifest].all? { |key| options[key] }
abort 'unexpected arguments' unless ARGV.empty?
if options.key?(:objects_json)
  abort 'object validation requires --nm' unless options.key?(:nm)
elsif options.key?(:nm)
  abort '--nm requires --objects-json' if options.key?(:nm)
end

roots = {}
%i[source_root kernel_root].each do |key|
  value = File.expand_path(options.fetch(key))
  abort "#{key} is not a directory: #{value}" unless File.directory?(value)

  roots[key == :source_root ? 'source' : 'kernel'] = File.realpath(value)
end
manifest_path = File.expand_path(options.fetch(:manifest))
abort "manifest does not exist: #{manifest_path}" unless File.file?(manifest_path)

def safe_relative_path(path, description)
  pathname = Pathname.new(path)
  if pathname.absolute? || path.split('/').any? { |part| part.empty? || part == '..' } ||
     pathname.cleanpath.to_s != path
    abort "unsafe #{description} path: #{path}"
  end
  path
end

def rooted_file(roots, root_name, relative_path, description)
  root = roots.fetch(root_name)
  path = File.realpath(File.join(root, relative_path))
  unless path.start_with?(root + File::SEPARATOR) && File.file?(path)
    abort "missing or out-of-root #{description}: #{relative_path}"
  end
  path
rescue Errno::ENOENT
  abort "missing or out-of-root #{description}: #{relative_path}"
end

records = []
File.foreach(manifest_path).with_index(1) do |line, line_number|
  stripped = line.strip
  next if stripped.empty? || stripped.start_with?('#')

  fields = stripped.split('|', -1)
  kind = fields.first
  expected_field_counts = {
    'makefile' => 4,
    'selection' => 5,
    'source' => 6,
    'excluded' => 6,
    'header' => 4
  }
  unless expected_field_counts.key?(kind) && fields.length == expected_field_counts[kind]
    abort "malformed ANSI provider manifest row #{line_number}: #{stripped}"
  end
  root_name = fields[1]
  abort "unsupported ANSI provider root in row #{line_number}: #{root_name}" unless
    roots.key?(root_name)

  if kind == 'makefile'
    relative_path, digest = fields.values_at(2, 3)
    safe_relative_path(relative_path, 'Makefile')
    abort "malformed Makefile SHA-256 in row #{line_number}" unless
      digest.match?(/\A[0-9a-f]{64}\z/)
    records << { kind: kind, root: root_name, path: relative_path, sha256: digest }
  elsif kind == 'selection'
    relative_path, variable, names = fields.values_at(2, 3, 4)
    safe_relative_path(relative_path, 'selection Makefile')
    unless variable.match?(/\A[A-Z][A-Z0-9_]*\z/) &&
           names.match?(/\A[A-Za-z0-9_.\/-]+(?:,[A-Za-z0-9_.\/-]+)*\z/)
      abort "malformed Makefile selection in row #{line_number}"
    end
    records << {
      kind: kind, root: root_name, path: relative_path,
      variable: variable, names: names.split(',')
    }
  elsif kind == 'source'
    relative_path, variable, makefile, digest = fields.values_at(2, 3, 4, 5)
    safe_relative_path(relative_path, 'source')
    safe_relative_path(makefile, 'source Makefile')
    unless %w[CFILES SFILES].include?(variable) &&
           File.dirname(relative_path) == File.dirname(makefile) &&
           digest.match?(/\A[0-9a-f]{64}\z/)
      abort "malformed ANSI provider source in row #{line_number}"
    end
    records << {
      kind: kind, root: root_name, path: relative_path,
      variable: variable, makefile: makefile, sha256: digest
    }
  elsif kind == 'excluded'
    relative_path, makefile, variable, digest = fields.values_at(2, 3, 4, 5)
    safe_relative_path(relative_path, 'excluded source')
    safe_relative_path(makefile, 'excluded source Makefile')
    unless variable == 'CFILES' && File.dirname(relative_path) == File.dirname(makefile) &&
           digest.match?(/\A[0-9a-f]{64}\z/)
      abort "malformed excluded ANSI provider source in row #{line_number}"
    end
    records << {
      kind: kind, root: root_name, path: relative_path,
      variable: variable, makefile: makefile, sha256: digest
    }
  elsif kind == 'header'
    relative_path, digest = fields.values_at(2, 3)
    safe_relative_path(relative_path, 'header')
    abort "malformed header SHA-256 in row #{line_number}" unless
      digest.match?(/\A[0-9a-f]{64}\z/)
    records << { kind: kind, root: root_name, path: relative_path, sha256: digest }
  end
end

expected_makefiles = %w[
  libc-34.1/Makefile
  libc-34.1/libc/Makefile
  libc-34.1/libc/gen/Makefile
  libc-34.1/libc/next/Makefile
  libc-34.1/libc/next/gen/Makefile
  libc-34.1/libc/next/ansi/Makefile
  libc-34.1/libc/next/sys/Makefile
  libc-34.1/libc/compat-sys5/Makefile
]
makefiles = records.select { |record| record[:kind] == 'makefile' }
unless makefiles.map { |record| [record[:root], record[:path]] } ==
       expected_makefiles.map { |path| ['source', path] }
  abort 'ANSI provider manifest must pin the original top, selected group, and compat-sys5 Makefiles in order'
end

expected_selections = [
  ['libc-34.1/Makefile', 'SUBDIRS', %w[libc]],
  ['libc-34.1/libc/Makefile', 'SUBDIR', %w[gen next/gen next/sys next/ansi compat-sys5]],
  ['libc-34.1/libc/next/Makefile', 'ALL', %w[ansi gen sys]]
]
selections = records.select { |record| record[:kind] == 'selection' }
actual_selections = selections.map do |record|
  [record[:root], record[:path], record[:variable], record[:names]]
end
expected_selection_rows = expected_selections.map do |path, variable, names|
  ['source', path, variable, names]
end
unless actual_selections == expected_selection_rows
  abort 'ANSI provider manifest does not pin the original top and group selections'
end

expected_providers = [
  ['libc-34.1/libc/gen/atoi.c', 'CFILES', 'libc-34.1/libc/gen/Makefile'],
  ['libc-34.1/libc/next/gen/strcmp.s', 'SFILES', 'libc-34.1/libc/next/gen/Makefile'],
  ['libc-34.1/libc/next/ansi/memcpy.s', 'SFILES', 'libc-34.1/libc/next/ansi/Makefile'],
  ['libc-34.1/libc/next/ansi/remove.s', 'SFILES', 'libc-34.1/libc/next/ansi/Makefile'],
  ['libc-34.1/libc/next/sys/access.s', 'SFILES', 'libc-34.1/libc/next/sys/Makefile'],
  ['libc-34.1/libc/next/sys/getrusage.s', 'SFILES', 'libc-34.1/libc/next/sys/Makefile'],
  ['libc-34.1/libc/next/sys/open.s', 'SFILES', 'libc-34.1/libc/next/sys/Makefile']
]
providers = records.select { |record| record[:kind] == 'source' }
actual_providers = providers.map do |record|
  [record[:root], record[:path], record[:variable], record[:makefile]]
end
expected_provider_rows = expected_providers.map do |path, variable, makefile|
  ['source', path, variable, makefile]
end
unless actual_providers == expected_provider_rows
  abort 'ANSI provider manifest must contain the seven selected original source paths in order'
end

excluded_source = records.select { |record| record[:kind] == 'excluded' }
unless excluded_source.map { |record| [record[:root], record[:path], record[:makefile], record[:variable]] } ==
       [['source', 'libc-34.1/libc/compat-sys5/memcpy.c',
         'libc-34.1/libc/compat-sys5/Makefile', 'CFILES']]
  abort 'ANSI provider manifest must pin the excluded compat-sys5 memcpy.c source and recipe'
end

expected_headers = [
  ['source', 'libc-34.1/libc/next/cframe.h'],
  ['source', 'libc-34.1/libc/next/sys/cframe.h'],
  ['source', 'libc-34.1/libc/next/sys/SYS.h'],
  ['source', 'libc-34.1/libc/next/sys/syscall.h'],
  ['kernel', 'next/syscall_sw.h']
]
headers = records.select { |record| record[:kind] == 'header' }
unless headers.map { |record| [record[:root], record[:path]] } == expected_headers
  abort 'ANSI provider manifest must pin the original assembly and matching kernel headers in order'
end

unique_inputs = records.filter_map do |record|
  next unless %w[makefile source excluded header].include?(record[:kind])

  [record[:root], record[:path]]
end
abort 'ANSI provider manifest contains duplicate input paths' unless
  unique_inputs.uniq.length == unique_inputs.length

records.each do |record|
  next unless %w[makefile source excluded header].include?(record[:kind])

  path = rooted_file(roots, record[:root], record[:path], record[:kind])
  actual_sha = Digest::SHA256.file(path).hexdigest
  unless actual_sha == record[:sha256]
    abort "#{record[:kind]} SHA-256 differs from pinned input: #{record[:path]}"
  end
end

def make_variable(path, variable, stack = [])
  if stack.include?(variable)
    abort "recursive variable in original Makefile #{path}: #{(stack + [variable]).join(' -> ')}"
  end
  lines = File.readlines(path, chomp: true)
  index = lines.index { |line| line.match?(/\A#{Regexp.escape(variable)}\s*=/) }
  abort "original Makefile #{path} has no #{variable} assignment" unless index

  first = lines.fetch(index).sub(/\A#{Regexp.escape(variable)}\s*=\s*/, '')
  value = +''
  current = first
  loop do
    continued = current.match?(/\\\s*\z/)
    value << current.sub(/\\\s*\z/, ' ')
    break unless continued

    index += 1
    abort "unterminated original Makefile #{variable} continuation: #{path}" if index >= lines.length
    current = lines.fetch(index)
  end
  value = value.sub(/\s+#.*\z/, '').strip
  value.gsub(/\$\(([^)]+)\)/) do
    make_variable(path, Regexp.last_match(1), stack + [variable]).join(' ')
  end.split
end

selections.each do |record|
  makefile = rooted_file(roots, record[:root], record[:path], 'selection Makefile')
  selected = make_variable(makefile, record[:variable])
  present = selected.select { |name| record[:names].include?(name) }
  unless present == record[:names]
    missing = record[:names] - selected
    abort "original Makefile #{record[:path]} #{record[:variable]} is missing required selections: #{missing.join(',')}"
  end
end

providers.each do |record|
  source = rooted_file(roots, record[:root], record[:path], 'source')
  recipe = rooted_file(roots, record[:root], record[:makefile], 'source Makefile')
  recipe_names = make_variable(recipe, record[:variable])
  basename = File.basename(record[:path])
  abort "original Makefile #{record[:makefile]} #{record[:variable]} omits selected #{basename}" unless
    recipe_names.include?(basename)

  if record[:path] == 'libc-34.1/libc/next/gen/strcmp.s'
    standard = 'libc-34.1/libc/gen/Makefile'
    standard_makefile = rooted_file(roots, 'source', standard, 'standard gen Makefile')
    if make_variable(standard_makefile, 'SFILES').include?('strcmp.s')
      abort 'original standard gen Makefile unexpectedly selects strcmp.s; the provider is the next/gen machine override'
    end
  end
end

excluded = excluded_source.first
compat_makefile = rooted_file(roots, excluded[:root], excluded[:makefile], 'compat-sys5 Makefile')
compat_sources = make_variable(compat_makefile, excluded[:variable])
if compat_sources.include?(File.basename(excluded[:path]))
  abort 'original compat-sys5 Makefile CFILES includes memcpy.c; the selected ANSI provider must remain next/ansi/memcpy.s'
end

puts 'Verified seven original libc ANSI providers, original Makefile selection, source paths, and pinned headers'
exit 0 unless options.key?(:objects_json)

objects_json = File.expand_path(options.fetch(:objects_json))
abort "object-path JSON does not exist: #{objects_json}" unless File.file?(objects_json)
nm = File.expand_path(options.fetch(:nm))
abort "llvm-nm does not exist: #{nm}" unless File.file?(nm) && !File.directory?(nm)

begin
  object_data = JSON.parse(File.read(objects_json))
rescue JSON::ParserError => error
  abort "invalid original ANSI provider object JSON: #{error.message}"
end
abort 'original ANSI provider object JSON must be an object' unless object_data.is_a?(Hash)
object_paths = object_data['object_paths']
abort 'original ANSI provider object JSON must contain object_paths' unless object_paths.is_a?(Array)
abort 'original ANSI provider object JSON must contain exactly seven object paths' unless
  object_paths.length == expected_providers.length
unless object_paths.all? { |path| path.is_a?(String) && !path.empty? }
  abort 'original ANSI provider object paths must be nonempty strings'
end
object_stems = object_paths.map do |path|
  basename = File.basename(path)
  stem = basename.sub(/\.(?:c|s)\.(?:o|obj)\z/, '').sub(/\.(?:o|obj)\z/, '')
  stem
end
expected_stems = %w[atoi strcmp memcpy remove access getrusage open]
unless object_stems == expected_stems
  abort "original ANSI provider object path membership mismatch: expected=#{expected_stems.inspect} actual=#{object_stems.inspect}"
end
real_objects = object_paths.map do |path|
  abort "missing original ANSI provider object: #{path}" unless File.file?(path)

  File.realpath(path)
end
abort 'original ANSI provider object paths contain duplicates' unless
  real_objects.uniq.length == real_objects.length

def nm_symbols(nm, object, kind)
  stdout, stderr, status = Open3.capture3(nm, '-g', "--#{kind}-only", object)
  unless status.success?
    warn(stderr)
    abort "llvm-nm failed for original ANSI provider object #{object}: #{status}"
  end
  stdout.lines.filter_map do |line|
    columns = line.split
    next if columns.empty? || (columns.length == 1 && columns.first.end_with?(':'))

    if columns.length >= 2 && columns[-2].match?(/\A[A-Za-z?]\z/)
      columns.last
    elsif kind == 'undefined' && columns.length == 1
      columns.first
    end
  end
end

expected_symbols_by_stem = {
  'atoi' => '_atoi',
  'strcmp' => '_strcmp',
  'memcpy' => '_memcpy',
  'remove' => '_remove',
  'access' => '_access',
  'getrusage' => '_getrusage',
  'open' => '_open'
}
all_defined = []
all_undefined = []
object_paths.zip(real_objects).each do |path, object|
  stem = File.basename(path).sub(/\.(?:c|s)\.(?:o|obj)\z/, '').sub(/\.(?:o|obj)\z/, '')
  defined = nm_symbols(nm, object, 'defined')
  expected_symbol = expected_symbols_by_stem.fetch(stem)
  unless defined == [expected_symbol]
    abort "original ANSI provider object definition mismatch for #{stem}: expected=#{[expected_symbol].inspect} actual=#{defined.sort.inspect}"
  end
  all_defined.concat(defined)
  all_undefined.concat(nm_symbols(nm, object, 'undefined'))
end
abort 'original ANSI provider objects define duplicate providers' unless
  all_defined.uniq.length == expected_symbols_by_stem.length

unresolved = (all_undefined.uniq - all_defined).sort
expected_unresolved = ['cerror']
unless unresolved == expected_unresolved
  abort "original ANSI provider unresolved-symbol contract mismatch: expected=#{expected_unresolved.inspect} actual=#{unresolved.inspect}"
end

puts "Validated seven original ANSI provider objects, 7 definitions, and 1 unresolved symbol: #{unresolved.join(', ')}"
