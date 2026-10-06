#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage only the exact libc/gen recipe and its source/header compatibility fixes.
require 'digest'
require 'find'
require 'fileutils'
require 'json'
require 'optparse'
require 'pathname'
require 'tempfile'

OUTPUT_ROOT = '/mnt/build/llvm'
STAMP = '.prepare-libc-gen-fingerprint'
SDK_ALIASES = {
  'mach.h' => 'mach/mach.h',
  'mach_error.h' => 'mach/mach_error.h',
  'sys/time_stamp.h' => 'mach/time_stamp.h',
  'kern/mach_types.h' => 'mach/mach_types.h',
  'sys/thread_switch.h' => 'mach/thread_switch.h',
  'mach_interface.h' => 'mach/mach_interface.h',
  'mach_host.h' => 'mach/mach_host.h',
  'mach_init.h' => 'mach/mach_init.h',
  'sys/message.h' => 'mach/message.h',
  'sys/boolean.h' => 'mach/boolean.h',
  'sys/mig_errors.h' => 'mach/mig_errors.h',
  'mig_errors.h' => 'mach/mig_errors.h',
  'msg_type.h' => 'mach/msg_type.h',
  'kern/std_types.h' => 'mach/std_types.h',
  'sys/machine.h' => 'mach/machine.h',
  'machine/boolean.h' => 'mach/machine/boolean.h',
  'machine/vm_types.h' => 'mach/machine/vm_types.h',
  'machine/kern_return.h' => 'mach/machine/kern_return.h',
  'sys/kern_return.h' => 'mach/kern_return.h',
  'sys/port.h' => 'mach/port.h',
  'sys/loader.h' => 'mach-o/loader.h'
}.freeze
VOID_HELPERS = %w[freeminuslist getnextfromyellow getfirstfromyellow addtominuslist].freeze
PUBLIC_INPUTS = %w[libc.h stdlib.h signal.h sgtty.h zone.h cthreads.h].freeze
SDK_INPUTS = %w[
  usr/include/ansi/stdlib.h
  usr/include/bsd/sys/signal.h
  usr/include/bsd/sys/syslog.h
  usr/include/bsd/sys/time.h
  usr/include/mach/cthreads.h
].freeze

def inside?(path, parent)
  path == parent || path.start_with?(parent + File::SEPARATOR)
end

def reject_symlink_components(path, label)
  current = File::SEPARATOR
  File.expand_path(path).split(File::SEPARATOR).reject(&:empty?).each do |part|
    current = File.join(current, part)
    next unless File.exist?(current) || File.symlink?(current)
    abort "#{label} path contains symlink: #{current}" if File.lstat(current).symlink?
  end
end

def makefile_cfiles(makefile)
  lines = makefile.lines
  assignments = lines.each_index.select { |index| lines[index].start_with?('CFILES=') }
  abort "original gen Makefile must have one CFILES assignment, found #{assignments.length}" unless assignments.length == 1
  index = assignments.fetch(0)
  text = +''
  loop do
    line = lines.fetch(index)
    line = line.sub(/\ACFILES=/, '') if index == assignments.fetch(0)
    continued = line.match?(/\\\s*\z/)
    text << line.sub(/\\\s*\z/, ' ')
    break unless continued
    index += 1
    abort 'unterminated original gen Makefile CFILES continuation' if index >= lines.length
  end
  text.split
end

def cmake_gen_cfiles(cmake)
  block = cmake.match(/set\(NEXT_LIBC_GEN_CFILES\b(.*?)\)/m)
  abort 'LibcTargets.cmake has no NEXT_LIBC_GEN_CFILES list' unless block
  block[1].scan(/[A-Za-z0-9_.-]+\.c/)
end

def check_stage_entries(path, cfiles, complete: false)
  return unless File.exist?(path) || File.symlink?(path)
  abort "staging directory is a symlink: #{path}" if File.lstat(path).symlink?
  abort "staging path is not a directory: #{path}" unless File.directory?(path)
  expected_direct = cfiles + %w[include inputs.json] + [STAMP]
  unexpected = Dir.children(path) - expected_direct
  missing = expected_direct - Dir.children(path)
  abort "unexpected staging entries: #{unexpected.join(', ')}" unless unexpected.empty?
  abort "missing staging entries: #{missing.join(', ')}" if complete && !missing.empty?
  alias_files = SDK_ALIASES.keys.map { |relative| File.join('include', relative) } +
    ['include/libc.h']
  expected_dirs = alias_files.flat_map do |relative|
    parts = relative.split(File::SEPARATOR)[0...-1]
    (1..parts.length).map { |count| File.join(*parts.take(count)) }
  end.uniq
  actual_dirs = []
  actual_files = []
  Find.find(path) do |entry|
    next if entry == path
    stat = File.lstat(entry)
    abort "staging entry is a symlink: #{entry}" if stat.symlink?
    relative = Pathname.new(entry).relative_path_from(Pathname.new(path)).to_s
    if stat.directory?
      actual_dirs << relative
    elsif stat.file?
      actual_files << relative
    else
      abort "staging entry is not a regular file or directory: #{entry}"
    end
  end
  expected_files = cfiles + alias_files + %w[inputs.json] + [STAMP]
  abort 'staging directory tree contains unexpected files' unless (actual_files - expected_files).empty?
  abort 'staging directory tree contains unexpected directories' unless (actual_dirs - expected_dirs).empty?
  if complete
    abort 'staging directory tree is missing expected files' unless actual_files.sort == expected_files.sort
    abort 'staging directory tree is missing expected directories' unless actual_dirs.sort == expected_dirs.sort
  end
end

def write_stage_file(path, content)
  if File.file?(path) && File.binread(path) == content && File.stat(path).nlink == 1
    return
  end

  FileUtils.mkdir_p(File.dirname(path))
  temporary = Tempfile.new([".#{File.basename(path)}.", '.tmp'], File.dirname(path))
  begin
    temporary.binmode
    temporary.write(content)
    temporary.flush
    temporary.close
    File.chmod(0o644, temporary.path)
    File.rename(temporary.path, path)
  ensure
    temporary.close!
  end
end

def replace_exactly_once(content, before, after, label)
  count = content.scan(Regexp.new(Regexp.escape(before))).length
  abort "#{label} expected exactly once, found #{count}" unless count == 1
  content.sub(before, after)
end

def replace_pattern_once(content, pattern, replacement, label)
  count = content.scan(pattern).length
  abort "#{label} expected exactly once, found #{count}" unless count == 1
  content.sub(pattern, replacement)
end

def type_static_helpers(source, names, type, label)
  names.each do |name|
    source = replace_exactly_once(source, "static #{name}();", "static #{type} #{name}();",
                                  "#{label} #{name} prototype")
    pattern = /^static\n#{Regexp.escape(name)}\(/n
    source = replace_pattern_once(source, pattern, "static #{type}\n#{name}(",
                                  "#{label} #{name} definition")
  end
  source
end

def adapt_source(name, source)
  case name
  when 'getenv.c'
    replace_exactly_once(source, "char\t*nvmatch();", "static char\t*nvmatch();",
                         'getenv private helper declaration')
  when 'getgrent.c'
    source = type_static_helpers(source, VOID_HELPERS, 'void', 'getgrent void helper')
    type_static_helpers(source, %w[onminuslist matchname matchgid gidof],
                        'int', 'getgrent integer helper')
  when 'getpass.c'
    replace_exactly_once(source, "\tint (*sig)();", "\tvoid (*sig)(int);",
                         'getpass signal handler type')
  when 'debug_malloc.c'
    replace_exactly_once(source, 'asm ("movl a6, %0":"=a" (fp));',
                         'asm ("move.l %%a6, %0":"=a" (fp));',
                         'debug_malloc M68k inline assembly dialect')
  when 'getpwent.c'
    source = replace_exactly_once(
      source,
      "# define\tEXPAND(e)\tpasswd.pw_/**/e = tp; while (*tp++ = *cp++);",
      "# define\tEXPAND(e)\tpasswd.pw_##e = tp; while (*tp++ = *cp++);",
      'getpwent standard token paste')
    source = type_static_helpers(source, VOID_HELPERS, 'void', 'getpwent void helper')
    type_static_helpers(source, %w[matchname matchuid uidof onminuslist],
                        'int', 'getpwent integer helper')
  when 'getusershell.c'
    source = replace_exactly_once(source, 'extern char **initshells();',
                                  'static char **initshells();',
                                  'getusershell private helper declaration')
    source = replace_exactly_once(source, "endusershell()\n{", "void\nendusershell()\n{",
                                  'endusershell public return type')
    replace_exactly_once(source, "setusershell()\n{", "void\nsetusershell()\n{",
                         'setusershell public return type')
  when 'malloc.c'
    replace_exactly_once(source, 'void NXNameZone(NXZone *z, char *name)',
                         'void NXNameZone(NXZone *z, const char *name)',
                         'NXNameZone selected SDK string type')
  when 'port_listen.c'
    source = replace_exactly_once(source, 'static void portSetListen ()',
                                  'static void *portSetListen (void *argument)',
                                  'cthread entry point ABI')
    replace_exactly_once(source, "static void *portSetListen (void *argument)\n{",
                         "static void *portSetListen (void *argument)\n{\n  (void) argument;",
                         'cthread entry point unused argument')
  when 'qsort.c'
    source = replace_exactly_once(source, "#define\t\tTHRESH", "#include <stdlib.h>\n\n#define\t\tTHRESH",
                                  'qsort API header')
    source = replace_exactly_once(source, "static  int\t\t(*qcmp)() = 0;",
                                  "static  int\t\t(*qcmp)(const void *, const void *) = 0;",
                                  'qsort comparator type')
    source = replace_exactly_once(
      source,
      "qsort(base, n, size, compar)\n\tchar\t*base;\n\tint\tn;\n\tint\tsize;\n\tint\t(*compar)();\n{",
      "void *\nqsort(base_arg, nmemb, size_arg, compar_arg)\n\tvoid\t*base_arg;\n\tsize_t\tnmemb;\n\tsize_t\tsize_arg;\n\tint\t(*compar_arg)(const void *, const void *);\n{\n\tchar *base = (char *)base_arg;\n\tint n = (int)nmemb;\n\tint size = (int)size_arg;",
      'qsort signature aligned to the archived public declaration')
    source = replace_exactly_once(source, "\tif (n <= 1)\n\t\treturn;",
                                  "\tif (n <= 1)\n\t\treturn (base_arg);",
                                  'qsort empty input return')
    source = replace_exactly_once(source, "\tqcmp = compar;", "\tqcmp = compar_arg;",
                                  'qsort comparator assignment')
    source = replace_exactly_once(source, "\t}\n}\n\n/*\n * qst:", "\t}\n\treturn (base_arg);\n}\n\n/*\n * qst:",
                                  'qsort original base return')
  when 'random.c'
    start = source.index("\ninitstate(") || source.index("\ninitstate (")
    abort 'random.c has no initstate definition' unless start
    finish = source.index("\n/*\n * setstate", start)
    abort 'random.c has no following setstate comment' unless finish
    function = source[start...finish]
    function = replace_exactly_once(function, 'return;', 'return (ostate);',
                                    'initstate old-state return')
    function = replace_exactly_once(
      function,
      'with which to do jack; ignored.\n" );',
      'with which to do jack; ignored.\n", n );',
      'initstate rejection diagnostic argument')
    source[0...start] + function + source[finish..]
  when 'syslog.c'
    source = replace_exactly_once(source, "static char\t*LogTag =", "static const char\t*LogTag =",
                                  'syslog tag const qualification')
    source = replace_exactly_once(source, 'static void _do_syslog(int pri, char *fmt, va_list ap);',
                                  'static void _do_syslog(int pri, const char *fmt, va_list ap);',
                                  'syslog helper prototype')
    source = replace_exactly_once(source, 'void syslog(int pri, char *fmt, ...)',
                                  'void syslog(int pri, const char *fmt, ...)',
                                  'syslog public format type')
    source = replace_exactly_once(source, 'void vsyslog(int pri, char *fmt, va_list ap)',
                                  'void vsyslog(int pri, const char *fmt, va_list ap)',
                                  'vsyslog format type')
    source = replace_exactly_once(source, 'static void _do_syslog(int pri, char *fmt, va_list ap)',
                                  'static void _do_syslog(int pri, const char *fmt, va_list ap)',
                                  'syslog implementation format type')
    source = replace_exactly_once(source, "\tchar *fmt;\n#endif\tNeXT",
                                  "\tconst char *fmt;\n#endif\tNeXT",
                                  'syslog historical format type')
    source = replace_exactly_once(source, 'register char *b, *f, *o;',
                                  "register char *b, *o;\n\tregister const char *f;",
                                  'syslog format scan pointer type')
    replace_exactly_once(source, "\tchar *ident;\n\tint logstat, logfac;",
                         "\tconst char *ident;\n\tint logstat, logfac;",
                         'openlog identifier type')
  when 'usleep.c'
    source = replace_exactly_once(source, 'static int sleepx();', 'static void sleepx();',
                                  'usleep signal handler prototype')
    source = replace_exactly_once(source, "usleep(n)\n\tunsigned n;\n{",
                                  "void\nusleep(n)\n\tunsigned n;\n{",
                                  'usleep public return type')
    replace_exactly_once(source, "static\nsleepx()\n{", "static void\nsleepx()\n{",
                         'usleep signal handler return type')
  else
    source
  end
end

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: prepare-libc-gen.rb --source-dir DIR --public-include-dir DIR --sysroot DIR --work-dir DIR --output-dir DIR --cmake-file FILE'
  parser.on('--source-dir DIR') { |value| options[:source_dir] = value }
  parser.on('--public-include-dir DIR') { |value| options[:public_include_dir] = value }
  parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
  parser.on('--work-dir DIR') { |value| options[:work_dir] = value }
  parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
  parser.on('--cmake-file FILE') { |value| options[:cmake_file] = value }
end.parse!

required = %i[source_dir public_include_dir sysroot work_dir output_dir cmake_file]
abort 'missing required option' unless required.all? { |key| options.key?(key) }
abort 'all input and output paths must be absolute' unless
  required.all? { |key| Pathname.new(options.fetch(key)).absolute? }
abort 'unexpected arguments' unless ARGV.empty?

source_arg = File.expand_path(options.fetch(:source_dir))
public_include_arg = File.expand_path(options.fetch(:public_include_dir))
sysroot_arg = File.expand_path(options.fetch(:sysroot))
work_arg = File.expand_path(options.fetch(:work_dir))
cmake_arg = File.expand_path(options.fetch(:cmake_file))
output_arg = File.expand_path(options.fetch(:output_dir))
[source_arg, public_include_arg, sysroot_arg, work_arg, cmake_arg].each do |path|
  reject_symlink_components(path, 'input')
end
reject_symlink_components(File.dirname(output_arg), 'staging parent')

abort "missing source directory: #{source_arg}" unless File.directory?(source_arg)
abort "missing public include directory: #{public_include_arg}" unless File.directory?(public_include_arg)
abort "missing SDK sysroot: #{sysroot_arg}" unless File.directory?(sysroot_arg)
abort "missing work directory: #{work_arg}" unless File.directory?(work_arg)
abort "missing CMake file: #{cmake_arg}" unless File.file?(cmake_arg)
abort "missing staging parent: #{File.dirname(output_arg)}" unless File.directory?(File.dirname(output_arg))

source_dir = File.realpath(source_arg)
public_include_dir = File.realpath(public_include_arg)
sysroot = File.realpath(sysroot_arg)
work_dir = File.realpath(work_arg)
cmake_file = File.realpath(cmake_arg)
output_dir = File.join(File.realpath(File.dirname(output_arg)), File.basename(output_arg))
output_root = File.realpath(OUTPUT_ROOT)
abort "work directory must be below #{output_root}" unless inside?(work_dir, output_root)
abort 'work directory must not be the output root' if work_dir == output_root
[source_dir, public_include_dir, sysroot, cmake_file].each do |input|
  abort "work directory overlaps input: #{input}" if inside?(work_dir, input) || inside?(input, work_dir)
end
unless output_dir.start_with?(work_dir + File::SEPARATOR)
  abort "staging output must be below the work directory: #{output_dir}"
end
[source_dir, public_include_dir, sysroot, cmake_file].each do |input|
  abort "staging output overlaps input: #{input}" if inside?(output_dir, input) || inside?(input, output_dir)
end
reject_symlink_components(output_dir, 'staging output')

makefile_path = File.join(source_dir, 'Makefile')
makefile_bytes = File.binread(makefile_path)
cmake_bytes = File.binread(cmake_file)
cfiles = makefile_cfiles(makefile_bytes)
cmake_cfiles = cmake_gen_cfiles(cmake_bytes)
abort "original libc/gen recipe must contain 71 units, found #{cfiles.length}" unless cfiles.length == 71
abort 'original libc/gen recipe contains duplicate source units' unless cfiles.uniq == cfiles
abort 'CMake libc/gen source list does not match the original Makefile recipe' unless cmake_cfiles == cfiles
check_stage_entries(output_dir, cfiles)

input_bytes = {
  'libc/gen/Makefile' => makefile_bytes,
  'LibcTargets.cmake' => cmake_bytes
}
sources = {}
cfiles.each do |name|
  path = File.join(source_dir, name)
  reject_symlink_components(path, 'archived source')
  abort "missing archived source unit: #{path}" unless File.file?(path)
  sources[name] = File.binread(path)
  input_bytes["libc/gen/#{name}"] = sources.fetch(name)
end
PUBLIC_INPUTS.each do |name|
  path = File.join(public_include_dir, name)
  reject_symlink_components(path, 'public header')
  abort "missing source public header: #{path}" unless File.file?(path)
  input_bytes["libc/usr.include/#{name}"] = File.binread(path)
end
SDK_INPUTS.each do |relative|
  path = File.join(sysroot, relative)
  reject_symlink_components(path, 'SDK header')
  abort "missing SDK header: #{path}" unless File.file?(path)
  input_bytes["sdk/#{relative}"] = File.binread(path)
end
SDK_ALIASES.each do |alias_path, sdk_path|
  path = File.join(sysroot, 'usr/include', sdk_path)
  reject_symlink_components(path, 'SDK alias input')
  abort "missing SDK header for #{alias_path}: #{path}" unless File.file?(path)
  input_bytes["sdk/usr/include/#{sdk_path}"] = File.binread(path)
end

input_hashes = input_bytes.transform_values { |content| Digest::SHA256.hexdigest(content) }
helper_path = File.realpath(__FILE__)
input_hashes['prepare-libc-gen.rb'] = Digest::SHA256.file(helper_path).hexdigest
abort 'source stdlib.h no longer declares the expected qsort API' unless
  input_bytes.fetch('libc/usr.include/stdlib.h').match?(/^extern void \*qsort\(void \*base, size_t nmemb, size_t size,/)
abort 'libc.h no longer declares the expected usleep ABI' unless
  input_bytes.fetch('libc/usr.include/libc.h').match?(/^extern void usleep \(unsigned int useconds\);$/)
abort 'libc.h no longer has the expected stale abort return qualifier' unless
  input_bytes.fetch('libc/usr.include/libc.h').scan(/^extern volatile void abort\(void\);$/).length == 1
abort 'SDK syslog.h no longer uses const-qualified public strings' unless
  input_bytes.fetch('sdk/usr/include/bsd/sys/syslog.h').include?('extern void syslog(int priority, const char *message, ...);') &&
  input_bytes.fetch('sdk/usr/include/bsd/sys/syslog.h').include?('extern void openlog(const char *ident, int logopt, int facility);')

expected_sources = sources.dup
%w[debug_malloc.c getenv.c getgrent.c getpass.c getpwent.c getusershell.c malloc.c port_listen.c qsort.c random.c syslog.c usleep.c].each do |name|
  expected_sources[name] = adapt_source(name, sources.fetch(name))
end
expected_aliases = SDK_ALIASES.transform_values do |sdk_path|
  input_bytes.fetch("sdk/usr/include/#{sdk_path}")
end
libc_header_adapter = replace_exactly_once(
  input_bytes.fetch('libc/usr.include/libc.h'),
  'extern volatile void abort(void);',
  'extern void abort(void);',
  'libc.h abort declaration aligned with stdlib.h')
expected_outputs = expected_sources.merge(
  expected_aliases.transform_keys { |relative| "include/#{relative}" },
  'include/libc.h' => libc_header_adapter)
output_hashes = expected_outputs.transform_values { |content| Digest::SHA256.hexdigest(content) }
fingerprint = Digest::SHA256.hexdigest(JSON.generate(input_hashes.sort.to_h))
receipt = {
  'schema' => 'llvm-nextstep-libc-gen-adapter-v1',
  'source_dir' => source_dir,
  'public_include_dir' => public_include_dir,
  'sysroot' => sysroot,
  'inputs' => input_hashes.sort.to_h,
  'makefile_cfiles' => cfiles,
  'outputs' => output_hashes.sort.to_h,
  'transform_counts' => {
    'getenv.c: gave nvmatch internal linkage' => 1,
    'getgrent.c: explicit void and integer helper types' => VOID_HELPERS.length + 4,
    'getpass.c: matched signal handler type' => 1,
    'debug_malloc.c: translated M68k inline assembly dialect' => 1,
    'getpwent.c: standard token paste and helper types' => 1 + VOID_HELPERS.length + 4,
    'getusershell.c: private helper and public void types' => 3,
    'libc.h: aligned abort return qualifier with stdlib.h' => 1,
    'malloc.c: aligned const-qualified NXNameZone signature' => 1,
    'port_listen.c: matched cthreads callback function type' => 2,
    'qsort.c: aligned definition with archived stdlib.h declaration' => 6,
    'random.c: returned saved state on rejected small state' => 1,
    'syslog.c: matched SDK const-qualified string declarations' => 8,
    'usleep.c: matched libc.h and sigvec callback types' => 3,
    'SDK header aliases: exact byte copies' => SDK_ALIASES.length
  }
}
receipt_bytes = JSON.pretty_generate(receipt) + "\n"

if File.directory?(output_dir)
  names_match = Dir.children(output_dir).sort ==
    (cfiles + %w[include inputs.json] + [STAMP]).sort
  content_matches = names_match &&
    File.file?(File.join(output_dir, STAMP)) && File.stat(File.join(output_dir, STAMP)).nlink == 1 &&
    File.read(File.join(output_dir, STAMP)).strip == fingerprint &&
    expected_outputs.all? do |relative, content|
      path = File.join(output_dir, relative)
      File.file?(path) && File.stat(path).nlink == 1 &&
        Digest::SHA256.file(path).hexdigest == Digest::SHA256.hexdigest(content)
    end && File.binread(File.join(output_dir, 'inputs.json')) == receipt_bytes
  exit 0 if content_matches
end

FileUtils.mkdir_p(output_dir)
reject_symlink_components(output_dir, 'staging output')
check_stage_entries(output_dir, cfiles)
expected_outputs.each do |relative, content|
  write_stage_file(File.join(output_dir, relative), content)
end
write_stage_file(File.join(output_dir, 'inputs.json'), receipt_bytes)
write_stage_file(File.join(output_dir, STAMP), "#{fingerprint}\n")
check_stage_entries(output_dir, cfiles, complete: true)
puts "Staged original libc/gen inputs in #{output_dir} (units=#{cfiles.length}, adapted=#{expected_sources.count { |name, content| content != sources.fetch(name) }}, SDK aliases=#{SDK_ALIASES.length})"
