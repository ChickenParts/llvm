#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-server-syscalls.rb --source-root DIR --kernel-root DIR --manifest FILE [--objects-json FILE --nm FILE]'
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--kernel-root DIR') { |value| options[:kernel_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--hostname') { options[:hostname] = true }
  parser.on('--extended') { options[:extended] = true }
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

abort 'choose one syscall profile' if options[:extended] && options[:hostname]

roots = {}
{ source_root: 'source', kernel_root: 'kernel' }.each do |option, name|
  path = File.realpath(options.fetch(option))
  abort "#{option} is not a directory: #{path}" unless File.directory?(path)

  roots[name] = path
end
manifest_path = File.realpath(options.fetch(:manifest))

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
field_counts = {
  'makefile' => 4,
  'selection' => 5,
  'recipe' => 5,
  'source' => 6,
  'header' => 4
}
File.foreach(manifest_path).with_index(1) do |line, line_number|
  stripped = line.strip
  next if stripped.empty? || stripped.start_with?('#')

  fields = stripped.split('|', -1)
  kind = fields.first
  unless field_counts.key?(kind) && fields.length == field_counts.fetch(kind)
    abort "malformed server syscall manifest row #{line_number}: #{stripped}"
  end
  root_name = fields.fetch(1)
  abort "unsupported server syscall root on row #{line_number}: #{root_name}" unless
    roots.key?(root_name)

  case kind
  when 'makefile', 'header'
    relative_path, digest = fields.values_at(2, 3)
    safe_relative_path(relative_path, kind)
    abort "malformed SHA-256 in server syscall manifest row #{line_number}" unless
      digest.match?(/\A[0-9a-f]{64}\z/)
    records << { kind: kind, root: root_name, path: relative_path, sha256: digest }
  when 'selection'
    relative_path, variable, member = fields.values_at(2, 3, 4)
    safe_relative_path(relative_path, 'selection Makefile')
    unless variable.match?(/\A[A-Z][A-Z0-9_]*\z/) &&
           member.match?(/\A[A-Za-z0-9_.\/-]+\z/)
      abort "malformed Makefile selection on row #{line_number}"
    end
    records << {
      kind: kind, root: root_name, path: relative_path,
      variable: variable, member: member
    }
  when 'recipe'
    relative_path, variable, expected = fields.values_at(2, 3, 4)
    safe_relative_path(relative_path, 'recipe Makefile')
    unless variable.match?(/\A[A-Z][A-Z0-9_]*\z/) && !expected.empty?
      abort "malformed recipe pin on row #{line_number}"
    end
    records << {
      kind: kind, root: root_name, path: relative_path,
      variable: variable, expected: expected.split
    }
  when 'source'
    relative_path, group, makefile, digest = fields.values_at(2, 3, 4, 5)
    safe_relative_path(relative_path, 'source')
    safe_relative_path(makefile, 'source Makefile')
    unless group == 'SFILES' && File.dirname(relative_path) == File.dirname(makefile) &&
           File.basename(relative_path).end_with?('.s') &&
           digest.match?(/\A[0-9a-f]{64}\z/)
      abort "malformed server syscall source on row #{line_number}"
    end
    records << {
      kind: kind, root: root_name, path: relative_path,
      group: group, makefile: makefile, sha256: digest
    }
  end
end

expected_makefiles = [
  'libc-34.1/Makefile',
  'libc-34.1/libc/Makefile',
  'libc-34.1/libc/next/Makefile',
  'libc-34.1/libc/next/sys/Makefile'
]
makefiles = records.select { |record| record[:kind] == 'makefile' }
unless makefiles.map { |record| [record[:root], record[:path]] } ==
       expected_makefiles.map { |path| ['source', path] }
  abort 'server syscall manifest must pin the original top, libc, next, and next/sys Makefiles in order'
end

expected_selections = [
  ['libc-34.1/Makefile', 'SUBDIRS', 'libc'],
  ['libc-34.1/libc/Makefile', 'SUBDIR', 'next/sys'],
  ['libc-34.1/libc/next/Makefile', 'ALL', 'sys']
]
selections = records.select { |record| record[:kind] == 'selection' }
actual_selections = selections.map do |record|
  [record[:root], record[:path], record[:variable], record[:member]]
end
expected_selection_rows = expected_selections.map do |path, variable, member|
  ['source', path, variable, member]
end
unless actual_selections == expected_selection_rows
  abort 'server syscall manifest must pin the original libc directory selection chain'
end

expected_sources = %w[
  libc-34.1/libc/next/sys/chdir.s
  libc-34.1/libc/next/sys/chmod.s
  libc-34.1/libc/next/sys/creat.s
  libc-34.1/libc/next/sys/dup.s
  libc-34.1/libc/next/sys/dup2.s
  libc-34.1/libc/next/sys/getgroups.s
  libc-34.1/libc/next/sys/getpagesize.s
  libc-34.1/libc/next/sys/mmap.s
  libc-34.1/libc/next/sys/setgroups.s
  libc-34.1/libc/next/sys/setrlimit.s
  libc-34.1/libc/next/sys/umask.s
  libc-34.1/libc/next/sys/pipe.s
]
if options[:extended]
  expected_sources = %w[chdir chmod creat dup dup2 execve getgroups getpagesize mmap setgroups setregid setreuid setrlimit umask execv pipe].map { |stem| "libc-34.1/libc/next/sys/#{stem}.s" }
end
expected_sources = ['libc-34.1/libc/next/sys/gethostname.s'] if options[:hostname]
provider_count = options[:hostname] ? 'one' : options[:extended] ? 'sixteen' : 'twelve'
sources = records.select { |record| record[:kind] == 'source' }
unless sources.map { |record| [record[:root], record[:path], record[:group], record[:makefile]] } ==
       expected_sources.map do |path|
         ['source', path, 'SFILES', 'libc-34.1/libc/next/sys/Makefile']
       end
  abort "server syscall manifest must contain exactly the #{provider_count} unchanged next/sys veneers in filtered SFILES order"
end

expected_recipes = [
  ['source', 'libc-34.1/libc/next/sys/Makefile', 'CFLAGS', ['-I../../../../usr.include']]
]
recipes = records.select { |record| record[:kind] == 'recipe' }
unless recipes.map { |record| [record[:root], record[:path], record[:variable], record[:expected]] } ==
       expected_recipes
  abort 'server syscall manifest must pin the original next/sys include recipe'
end

expected_headers = [
  ['source', 'libc-34.1/libc/next/sys/SYS.h'],
  ['source', 'libc-34.1/libc/next/sys/syscall.h'],
  ['source', 'libc-34.1/libc/next/sys/cframe.h'],
  ['kernel', 'next/syscall_sw.h']
]
headers = records.select { |record| record[:kind] == 'header' }
unless headers.map { |record| [record[:root], record[:path]] } == expected_headers
  abort 'server syscall manifest must pin the original SYS.h dependency closure and matching kernel header'
end

hash_records = records.select { |record| %w[makefile source header].include?(record[:kind]) }
unique_paths = hash_records.map { |record| [record[:root], record[:path]] }
abort 'server syscall manifest contains duplicate input paths' unless
  unique_paths.uniq.length == unique_paths.length
hash_records.each do |record|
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

  current = lines.fetch(index).sub(/\A#{Regexp.escape(variable)}\s*=\s*/, '')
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

selections.each do |record|
  makefile = rooted_file(roots, record[:root], record[:path], 'selection Makefile')
  members = make_variable(makefile, record[:variable])
  unless members.include?(record[:member])
    abort "original Makefile #{record[:path]} #{record[:variable]} is missing required member #{record[:member]}"
  end
end

source_root = roots.fetch('source')
sys_makefile_record = makefiles.last
sys_makefile = rooted_file(roots, 'source', sys_makefile_record.fetch(:path), 'next/sys Makefile')
recipe_names = make_variable(sys_makefile, 'SFILES')
selected_names = expected_sources.map { |path| File.basename(path) }
filtered_names = recipe_names.select { |name| selected_names.include?(name) }
unless filtered_names == selected_names
  abort "original next/sys SFILES selected source order mismatch: expected=#{selected_names.inspect} actual=#{filtered_names.inspect}"
end
recipes.each do |record|
  makefile = rooted_file(roots, record[:root], record[:path], 'recipe Makefile')
  actual = make_variable(makefile, record[:variable])
  unless actual == record[:expected]
    abort "original Makefile #{record[:path]} #{record[:variable]} recipe mismatch: expected=#{record[:expected].inspect} actual=#{actual.inspect}"
  end
end

puts "Verified #{provider_count} original next/sys syscall providers, Makefile selection/order, source paths, recipe, and pinned headers"
exit 0 unless options.key?(:objects_json)

object_json_path = File.expand_path(options.fetch(:objects_json))
abort "object-path JSON does not exist: #{object_json_path}" unless File.file?(object_json_path)
nm = File.expand_path(options.fetch(:nm))
abort "llvm-nm does not exist: #{nm}" unless File.file?(nm) && !File.directory?(nm)
begin
  object_data = JSON.parse(File.read(object_json_path))
rescue JSON::ParserError => error
  abort "invalid original server syscall object JSON: #{error.message}"
end
abort 'original server syscall object JSON must be an object' unless object_data.is_a?(Hash)
object_paths = object_data['object_paths']
abort 'original server syscall object JSON must contain object_paths' unless object_paths.is_a?(Array)
abort "original server syscall object JSON must contain exactly #{provider_count} object paths" unless
  object_paths.length == expected_sources.length
unless object_paths.all? { |path| path.is_a?(String) && !path.empty? }
  abort 'original server syscall object paths must be nonempty strings'
end
expected_stems = expected_sources.map { |path| File.basename(path, '.s') }
object_stems = object_paths.map { |path| File.basename(path).sub(/\.(?:o|obj)\z/, '') }
unless object_stems == expected_stems
  abort "original server syscall object path membership mismatch: expected=#{expected_stems.inspect} actual=#{object_stems.inspect}"
end
abort 'original server syscall object paths contain duplicate paths' unless
  object_paths.map { |path| File.expand_path(path) }.uniq.length == object_paths.length
real_objects = object_paths.map do |path|
  abort "missing original server syscall object: #{path}" unless File.file?(path)

  File.realpath(path)
end
abort 'original server syscall object paths contain duplicates' unless
  real_objects.uniq.length == real_objects.length

def nm_symbols(nm, object, kind)
  stdout, stderr, status = Open3.capture3(nm, '-g', "--#{kind}-only", object)
  unless status.success?
    warn(stderr)
    abort "llvm-nm failed for original server syscall object #{object}: #{status}"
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

expected_symbols = expected_stems.to_h { |stem| [stem, "_#{stem}"] }
all_defined = []
all_undefined = []
object_paths.zip(real_objects).each do |path, object|
  stem = File.basename(path).sub(/\.(?:o|obj)\z/, '')
  defined = nm_symbols(nm, object, 'defined')
  expected = expected_symbols.fetch(stem)
  unless defined == [expected]
    abort "original server syscall object definition mismatch for #{stem}: expected=#{[expected].inspect} actual=#{defined.sort.inspect}"
  end
  all_defined.concat(defined)
  undefined = nm_symbols(nm, object, 'undefined')
  expected_undefined = stem == 'execv' ? %w[_environ _execve] : ['cerror']
  abort "original server syscall undefined mismatch for #{stem}: #{undefined.inspect}" unless undefined.sort == expected_undefined.sort
  all_undefined.concat(undefined)
end
abort 'original server syscall objects define duplicate providers' unless
  all_defined.uniq.length == expected_symbols.length
unresolved = (all_undefined.uniq - all_defined).sort
expected_unresolved = options[:extended] ? %w[_environ cerror] : ['cerror']
unless unresolved == expected_unresolved
  abort "original server syscall unresolved-symbol contract mismatch: expected=#{expected_unresolved.inspect} actual=#{unresolved.inspect}"
end

if options[:hostname]
  puts "Validated one original RPC hostname syscall object, 1 definition, and 1 unresolved symbol: #{unresolved.join(', ')}"
elsif options[:extended]
  puts "Validated sixteen original server syscall objects, 16 definitions, and 2 unresolved symbols: #{unresolved.join(', ')}"
else
  puts "Validated twelve original server syscall objects, 12 definitions, and 1 unresolved symbol: #{unresolved.join(', ')}"
end
