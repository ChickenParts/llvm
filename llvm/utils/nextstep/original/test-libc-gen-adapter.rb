#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'rbconfig'
require 'tmpdir'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: test-libc-gen-adapter.rb --source-root DIR --sysroot DIR --work-root DIR --helper FILE --cmake-file FILE'
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
  parser.on('--work-root DIR') { |value| options[:work_root] = value }
  parser.on('--helper FILE') { |value| options[:helper] = value }
  parser.on('--cmake-file FILE') { |value| options[:cmake_file] = value }
end.parse!

required = %i[source_root sysroot work_root helper cmake_file]
abort 'missing required option' unless required.all? { |key| options.key?(key) }
abort 'all paths must be absolute' unless required.all? do |key|
  Pathname.new(options.fetch(key)).absolute?
end
abort 'unexpected arguments' unless ARGV.empty?

source_root = File.expand_path(options.fetch(:source_root))
sysroot = File.expand_path(options.fetch(:sysroot))
work_root = File.expand_path(options.fetch(:work_root))
helper = File.expand_path(options.fetch(:helper))
cmake_file = File.expand_path(options.fetch(:cmake_file))
source_dir = File.join(source_root, 'libc-34.1/libc/gen')
public_include_dir = File.join(source_root, 'libc-34.1/usr.include')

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

def assert(condition, message)
  abort "FAIL: #{message}" unless condition
end

def run_helper(helper, source_dir, public_include_dir, sysroot, work_dir, output_dir, cmake_file)
  command = [RbConfig.ruby, helper,
    '--source-dir', source_dir,
    '--public-include-dir', public_include_dir,
    '--sysroot', sysroot,
    '--work-dir', work_dir,
    '--output-dir', output_dir,
    '--cmake-file', cmake_file]
  stdout, stderr, status = Open3.capture3(*command)
  [stdout + stderr, status]
end

abort "missing helper: #{helper}" unless File.file?(helper)
abort "missing source directory: #{source_dir}" unless File.directory?(source_dir)
abort "missing public include directory: #{public_include_dir}" unless File.directory?(public_include_dir)
abort "missing SDK sysroot: #{sysroot}" unless File.directory?(sysroot)
abort "missing work root: #{work_root}" unless File.directory?(work_root)
abort "missing CMake input: #{cmake_file}" unless File.file?(cmake_file)

Dir.mktmpdir('libc-gen-adapter-test-', work_root) do |scratch|
  work_dir = File.join(scratch, 'work')
  FileUtils.mkdir_p(work_dir)
  output_dir = File.join(work_dir, 'libc-34.1-gen-compat')
  stdout, status = run_helper(helper, source_dir, public_include_dir, sysroot,
                              work_dir, output_dir, cmake_file)
  assert(status.success?, "helper failed: #{stdout}")

  receipt_path = File.join(output_dir, 'inputs.json')
  receipt = JSON.parse(File.binread(receipt_path))
  cfiles = receipt.fetch('makefile_cfiles')
  assert(receipt.fetch('schema') == 'llvm-nextstep-libc-gen-adapter-v1',
         'unexpected receipt schema')
  assert(cfiles.length == 71, "expected 71 recipe units, got #{cfiles.length}")
  assert(cfiles.uniq == cfiles, 'Makefile recipe contains duplicate units')
  assert(receipt.fetch('outputs').keys.grep(/\.c\z/).sort == cfiles.sort,
         'staged translation units do not match Makefile CFILES')
  adapted_units = %w[
    debug_malloc.c getenv.c getgrent.c getpass.c getpwent.c getusershell.c malloc.c
    port_listen.c qsort.c random.c syslog.c usleep.c
  ]
  (cfiles - adapted_units).each do |name|
    assert(File.binread(File.join(output_dir, name)) ==
      File.binread(File.join(source_dir, name)), "unadapted unit changed: #{name}")
  end
  assert((Dir.children(output_dir) - cfiles - ['include', 'inputs.json', '.prepare-libc-gen-fingerprint']).empty?,
         'staging directory has unexpected entries')

  SDK_ALIASES.each do |alias_path, sdk_path|
    staged = File.join(output_dir, 'include', alias_path)
    original = File.join(sysroot, 'usr/include', sdk_path)
    assert(File.file?(staged), "missing staged SDK alias #{alias_path}")
    assert(File.binread(staged) == File.binread(original),
           "SDK alias is not byte-identical: #{alias_path} -> #{sdk_path}")
    assert(receipt.fetch('outputs').fetch("include/#{alias_path}") == Digest::SHA256.file(staged).hexdigest,
           "SDK alias hash missing from receipt: #{alias_path}")
  end
  original_libc_header = File.binread(File.join(public_include_dir, 'libc.h'))
  expected_libc_header = original_libc_header.sub(
    'extern volatile void abort(void);', 'extern void abort(void);')
  staged_libc_header = File.join(output_dir, 'include/libc.h')
  assert(File.binread(staged_libc_header) == expected_libc_header,
         'gen-only libc.h declaration repair changed unexpected header content')
  assert(receipt.fetch('outputs').fetch('include/libc.h') ==
    Digest::SHA256.file(staged_libc_header).hexdigest,
    'gen-only libc.h output hash missing from receipt')

  expected_snippets = {
    'debug_malloc.c' => ['asm ("move.l %%a6, %0":"=a" (fp));'],
    'getenv.c' => ["static char\t*nvmatch();"],
    'getgrent.c' => ["static void\ngetnextfromyellow()"],
    'getpass.c' => ['void (*sig)(int);'],
    'getpwent.c' => ['passwd.pw_##e', "static void\ngetnextfromyellow()"],
    'getusershell.c' => ['static char **initshells();', "void\nendusershell()", "void\nsetusershell()"],
    'malloc.c' => ['void NXNameZone(NXZone *z, const char *name)'],
    'port_listen.c' => ['static void *portSetListen (void *argument)', '(void) argument;'],
    'qsort.c' => ["void *\nqsort(base_arg, nmemb, size_arg, compar_arg)", 'return (base_arg);'],
    'random.c' => ['return (ostate);', 'with which to do jack; ignored.\\n", n );'],
    'syslog.c' => ['void syslog(int pri, const char *fmt, ...)', "static const char\t*LogTag"],
    'usleep.c' => ["void\nusleep(n)", 'static void sleepx()']
  }
  expected_snippets.each do |name, snippets|
    content = File.binread(File.join(output_dir, name))
    snippets.each do |snippet|
      assert(content.include?(snippet), "#{name} missing expected adaptation: #{snippet.inspect}")
    end
  end

  output_files = receipt.fetch('outputs').keys.map { |relative| File.join(output_dir, relative) }
  output_files += [receipt_path, File.join(output_dir, '.prepare-libc-gen-fingerprint')]
  inode_mtimes = output_files.to_h do |path|
    stat = File.stat(path)
    [path, [stat.ino, stat.mtime.to_r]]
  end
  stdout, status = run_helper(helper, source_dir, public_include_dir, sysroot,
                              work_dir, output_dir, cmake_file)
  assert(status.success?, "second helper run failed: #{stdout}")
  inode_mtimes.each do |path, expected|
    stat = File.stat(path)
    assert([stat.ino, stat.mtime.to_r] == expected,
           "unchanged staging output was rewritten: #{path}")
  end

  changed_cmake = File.join(scratch, 'LibcTargets-tampered.cmake')
  cmake_bytes = File.binread(cmake_file)
  assert(cmake_bytes.sub!(/\balarm\.c\b/, 'not-an-original-unit.c'),
         'could not construct changed CMake recipe')
  File.binwrite(changed_cmake, cmake_bytes)
  changed_work = File.join(scratch, 'changed-work')
  FileUtils.mkdir_p(changed_work)
  stdout, status = run_helper(helper, source_dir, public_include_dir, sysroot,
                              changed_work, File.join(changed_work, 'compat'), changed_cmake)
  assert(!status.success?, 'helper accepted a CMake recipe that differs from the Makefile')
  assert(stdout.include?('CMake') || stdout.include?('recipe'),
         "changed recipe rejected for an unrelated reason: #{stdout}")
end

puts 'libc/gen adapter tests passed (71 exact units, SDK aliases, stable rerun, recipe tamper rejected)'
