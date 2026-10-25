#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-defaults-gen.rb --source-root DIR --kernel-root DIR --sdk-root DIR --manifest FILE [--objects-json FILE --nm FILE]'
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--kernel-root DIR') { |value| options[:kernel_root] = value }
  parser.on('--sdk-root DIR') { |value| options[:sdk_root] = value }
  parser.on('--mig-root DIR') { |value| options[:mig_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--objects-json FILE') { |value| options[:objects_json] = value }
  parser.on('--nm FILE') { |value| options[:nm] = value }
end.parse!
abort 'expected --source-root, --kernel-root, --sdk-root, --mig-root, and --manifest' unless
  %i[source_root kernel_root sdk_root mig_root manifest].all? { |key| options[key] }
abort 'unexpected arguments' unless ARGV.empty?
if options.key?(:objects_json)
  abort 'object validation requires --nm' unless options.key?(:nm)
elsif options.key?(:nm)
  abort '--nm requires --objects-json' if options.key?(:nm)
end

roots = {}
{ source_root: 'source', kernel_root: 'kernel', sdk_root: 'sdk',
  mig_root: 'mig' }.each do |option, name|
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

field_counts = {
  'makefile' => 4,
  'selection' => 5,
  'recipe' => 5,
  'source' => 6,
  'header' => 4
}
records = []
File.foreach(manifest_path).with_index(1) do |line, line_number|
  stripped = line.strip
  next if stripped.empty? || stripped.start_with?('#')

  fields = stripped.split('|', -1)
  kind = fields.first
  unless field_counts.key?(kind) && fields.length == field_counts.fetch(kind)
    abort "malformed original gen manifest row #{line_number}: #{stripped}"
  end
  root_name = fields.fetch(1)
  abort "unsupported original gen manifest root on row #{line_number}: #{root_name}" unless
    roots.key?(root_name)

  case kind
  when 'makefile', 'header'
    relative_path, digest = fields.values_at(2, 3)
    safe_relative_path(relative_path, kind)
    abort "malformed SHA-256 in original gen manifest row #{line_number}" unless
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
    unless group == 'CFILES' && File.dirname(relative_path) == File.dirname(makefile) &&
           File.basename(relative_path).end_with?('.c') &&
           digest.match?(/\A[0-9a-f]{64}\z/)
      abort "malformed original gen source on row #{line_number}"
    end
    records << {
      kind: kind, root: root_name, path: relative_path,
      group: group, makefile: makefile, sha256: digest
    }
  end
end

expected_makefiles = %w[
  libc-34.1/Makefile
  libc-34.1/libc/Makefile
  libc-34.1/libc/gen/Makefile
]
makefiles = records.select { |record| record[:kind] == 'makefile' }
unless makefiles.map { |record| [record[:root], record[:path]] } ==
       expected_makefiles.map { |path| ['source', path] }
  abort 'original gen manifest must pin the top, libc, and gen Makefiles in order'
end

expected_selections = [
  ['source', 'libc-34.1/Makefile', 'SUBDIRS', 'libc'],
  ['source', 'libc-34.1/libc/Makefile', 'SUBDIR', 'gen']
]
selections = records.select { |record| record[:kind] == 'selection' }
actual_selections = selections.map do |record|
  [record[:root], record[:path], record[:variable], record[:member]]
end
unless actual_selections == expected_selections
  abort 'original gen manifest must pin the libc/gen directory selection chain'
end

expected_sources = %w[
  libc-34.1/libc/gen/alarm.c
  libc-34.1/libc/gen/closedir.c
  libc-34.1/libc/gen/ctime.c
  libc-34.1/libc/gen/ctime_data.c
  libc-34.1/libc/gen/getenv.c
  libc-34.1/libc/gen/getwd.c
  libc-34.1/libc/gen/mkstemp.c
  libc-34.1/libc/gen/opendir.c
  libc-34.1/libc/gen/random.c
  libc-34.1/libc/gen/readdir.c
  libc-34.1/libc/gen/signal.c
  libc-34.1/libc/gen/sleep.c
  libc-34.1/libc/gen/syslog.c
  libc-34.1/libc/gen/time.c
]
sources = records.select { |record| record[:kind] == 'source' }
unless sources.map { |record| [record[:root], record[:path], record[:group], record[:makefile]] } ==
       expected_sources.map do |path|
         ['source', path, 'CFILES', 'libc-34.1/libc/gen/Makefile']
       end
  abort 'original gen source manifest must contain exactly the fourteen selected CFILES in filtered order'
end

expected_recipes = [
  ['source', 'libc-34.1/libc/gen/Makefile', 'CFLAGS', ['-I../../../usr.include']],
  ['source', 'libc-34.1/libc/gen/Makefile', 'STD_COPTS', ['-O', '-g']]
]
recipes = records.select { |record| record[:kind] == 'recipe' }
unless recipes.map { |record| [record[:root], record[:path], record[:variable], record[:expected]] } ==
       expected_recipes
  abort 'original gen manifest must pin the historical CFLAGS and STD_COPTS recipes'
end

expected_headers = [
  ['source', 'libc-34.1/usr.include/arpa/inet.h'],
  ['source', 'libc-34.1/usr.include/errno.h'],
  ['source', 'libc-34.1/usr.include/libc.h'],
  ['source', 'libc-34.1/usr.include/mach.h'],
  ['source', 'libc-34.1/usr.include/mach_extra.h'],
  ['source', 'libc-34.1/usr.include/mach_init.h'],
  ['source', 'libc-34.1/usr.include/netdb.h'],
  ['source', 'libc-34.1/usr.include/signal.h'],
  ['source', 'libc-34.1/usr.include/stdarg.h'],
  ['source', 'libc-34.1/usr.include/stddef.h'],
  ['source', 'libc-34.1/usr.include/stdio.h'],
  ['source', 'libc-34.1/usr.include/stdlib.h'],
  ['source', 'libc-34.1/usr.include/string.h'],
  ['source', 'libc-34.1/usr.include/time.h'],
  ['source', 'libc-34.1/usr.include/tzfile.h'],
  ['kernel', 'kern/assert.h'],
  ['kernel', 'kern/mach_host.h'],
  ['kernel', 'kern/mach_types.h'],
  ['kernel', 'kern/std_types.h'],
  ['kernel', 'machine/boolean.h'],
  ['kernel', 'machine/kern_return.h'],
  ['kernel', 'machine/machparam.h'],
  ['kernel', 'machine/signal.h'],
  ['kernel', 'machine/thread_status.h'],
  ['kernel', 'machine/time_stamp.h'],
  ['kernel', 'machine/vm_types.h'],
  ['kernel', 'netinet/in.h'],
  ['kernel', 'next/eventc.h'],
  ['kernel', 'next/reg.h'],
  ['kernel', 'next/vm_param.h'],
  ['kernel', 'sys/boolean.h'],
  ['kernel', 'sys/dir.h'],
  ['kernel', 'sys/errno.h'],
  ['kernel', 'sys/fcntl.h'],
  ['kernel', 'sys/features.h'],
  ['kernel', 'sys/file.h'],
  ['kernel', 'sys/host_info.h'],
  ['kernel', 'sys/ioctl.h'],
  ['kernel', 'sys/kern_return.h'],
  ['kernel', 'sys/mach_extra.h'],
  ['kernel', 'sys/machine.h'],
  ['kernel', 'sys/message.h'],
  ['kernel', 'sys/netport.h'],
  ['kernel', 'sys/param.h'],
  ['kernel', 'sys/policy.h'],
  ['kernel', 'sys/port.h'],
  ['kernel', 'sys/processor_info.h'],
  ['kernel', 'sys/resource.h'],
  ['kernel', 'sys/signal.h'],
  ['kernel', 'sys/socket.h'],
  ['kernel', 'sys/stat.h'],
  ['kernel', 'sys/syslog.h'],
  ['kernel', 'sys/task_info.h'],
  ['kernel', 'sys/task_special_ports.h'],
  ['kernel', 'sys/thread_info.h'],
  ['kernel', 'sys/thread_special_ports.h'],
  ['kernel', 'sys/thread_status.h'],
  ['kernel', 'sys/thread_switch.h'],
  ['kernel', 'sys/time.h'],
  ['kernel', 'sys/time_stamp.h'],
  ['kernel', 'sys/time_value.h'],
  ['kernel', 'sys/times.h'],
  ['kernel', 'sys/ttychars.h'],
  ['kernel', 'sys/ttydev.h'],
  ['kernel', 'sys/types.h'],
  ['kernel', 'sys/vfs.h'],
  ['kernel', 'sys/wait.h'],
  ['kernel', 'vm/memory_object.h'],
  ['kernel', 'vm/vm_inherit.h'],
  ['kernel', 'vm/vm_prot.h'],
  ['kernel', 'vm/vm_statistics.h'],
  ['mig', 'mach_host.h'],
  ['mig', 'mach_interface.h']
]
headers = records.select { |record| record[:kind] == 'header' }
unless headers.map { |record| [record[:root], record[:path]] } == expected_headers
  abort 'original gen manifest must pin the selected original public and matching mk-108 header closure in order'
end

hash_records = records.select { |record| %w[makefile source header].include?(record[:kind]) }
unique_paths = hash_records.map { |record| [record[:root], record[:path]] }
abort 'original gen manifest contains duplicate input paths' unless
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

gen_makefile = rooted_file(roots, 'source', 'libc-34.1/libc/gen/Makefile', 'gen Makefile')
recipe_names = make_variable(gen_makefile, 'CFILES')
selected_names = expected_sources.map { |path| File.basename(path) }
filtered_names = recipe_names.select { |name| selected_names.include?(name) }
unless filtered_names == selected_names
  abort "original gen Makefile CFILES filtered membership/order mismatch: expected=#{selected_names.inspect} actual=#{filtered_names.inspect}"
end
recipes.each do |record|
  makefile = rooted_file(roots, record[:root], record[:path], 'recipe Makefile')
  actual = make_variable(makefile, record[:variable])
  unless actual == record[:expected]
    abort "original Makefile #{record[:path]} #{record[:variable]} recipe mismatch: expected=#{record[:expected].inspect} actual=#{actual.inspect}"
  end
end

puts 'Verified fourteen original libc gen providers, Makefile selection/order, source paths, recipe, and pinned headers'
exit 0 unless options.key?(:objects_json)

objects_json = File.expand_path(options.fetch(:objects_json))
abort "object-path JSON does not exist: #{objects_json}" unless File.file?(objects_json)
nm = File.expand_path(options.fetch(:nm))
abort "llvm-nm does not exist: #{nm}" unless File.file?(nm) && !File.directory?(nm)

begin
  object_data = JSON.parse(File.read(objects_json))
rescue JSON::ParserError => error
  abort "invalid original gen object JSON: #{error.message}"
end
abort 'original gen object JSON must be an object' unless object_data.is_a?(Hash)
object_paths = object_data['object_paths']
abort 'original gen object JSON must contain object_paths' unless object_paths.is_a?(Array)
abort 'original gen object JSON must contain exactly fourteen object paths' unless
  object_paths.length == expected_sources.length
unless object_paths.all? { |path| path.is_a?(String) && !path.empty? }
  abort 'original gen object paths must be nonempty strings'
end
object_stems = object_paths.map do |path|
  File.basename(path).sub(/\.c\.(?:o|obj)\z/, '').sub(/\.(?:o|obj)\z/, '')
end
expected_stems = expected_sources.map { |path| File.basename(path, '.c') }
unless object_stems == expected_stems
  abort "original gen object path membership or order mismatch: expected=#{expected_stems.inspect} actual=#{object_stems.inspect}"
end
real_objects = object_paths.map do |path|
  abort "missing original gen object: #{path}" unless File.file?(path)

  File.realpath(path)
end
abort 'original gen object paths contain duplicates' unless
  real_objects.uniq.length == real_objects.length

def nm_symbols(nm, object, kind)
  stdout, stderr, status = Open3.capture3(nm, '-g', "--#{kind}-only", object)
  unless status.success?
    warn(stderr)
    abort "llvm-nm failed for original gen object #{object}: #{status}"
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

# These sets are measured from the unchanged original objects. Keep definitions
# assigned to their object stem so duplicated providers and drift are visible.
expected_symbols_by_stem = {
  'alarm' => ['_alarm'],
  'closedir' => ['_closedir'],
  'ctime' => %w[_asctime _ctime _gmtime _localtime _mktime _tzset],
  'ctime_data' => ['_tzname'],
  'getenv' => ['_getenv'],
  'getwd' => ['_getwd'],
  'mkstemp' => ['_mkstemp'],
  'opendir' => ['_opendir'],
  'random' => %w[_initstate _random _setstate _srandom],
  'readdir' => ['_readdir'],
  'signal' => ['_signal'],
  'sleep' => ['_sleep'],
  'syslog' => %w[_closelog _openlog _setlogmask _syslog _vsyslog],
  'time' => ['_time']
}
expected_unresolved = %w[
  __exit __iob _access _calloc _close _environ _errno _fcntl _fprintf _free
  _fstat _getdirentries _getpid _gettimeofday _lstat _malloc _memcpy
  _msg_receive _open _port_allocate _port_deallocate _read _sendto _setitimer
  _sigblock _sigsetmask _sigvec _socket _sprintf _stat _strcat _strchr _strcpy
  _strlen _strncpy _sys_errlist _sys_nerr _task_self_ _tztab _vfork _vsprintf
  _wait _write
]
all_defined = []
all_undefined = []
object_paths.zip(real_objects).each do |path, object|
  stem = File.basename(path).sub(/\.c\.(?:o|obj)\z/, '').sub(/\.(?:o|obj)\z/, '')
  defined = nm_symbols(nm, object, 'defined')
  expected = expected_symbols_by_stem.fetch(stem)
  unless defined.sort == expected.sort
    abort "original gen provider definition mismatch for #{stem}: expected=#{expected.sort.inspect} actual=#{defined.sort.inspect}"
  end
  all_defined.concat(defined)
  all_undefined.concat(nm_symbols(nm, object, 'undefined'))
end
unless all_defined.uniq.length == all_defined.length
  abort 'original gen provider objects define duplicate global symbols'
end

unresolved = (all_undefined.uniq - all_defined).sort
unless unresolved == expected_unresolved.sort
  abort "original gen unresolved-symbol contract mismatch: expected=#{expected_unresolved.sort.inspect} actual=#{unresolved.inspect}"
end

puts "Validated fourteen original libc gen objects, #{all_defined.length} definitions, and #{unresolved.length} unresolved symbols: #{unresolved.join(', ')}"
