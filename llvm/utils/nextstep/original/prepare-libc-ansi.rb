#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage only the historical libc/ansi source adaptations used by this target.
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'pathname'
require 'tempfile'

OUTPUT_ROOT = '/mnt/build/llvm'
STAMP = '.prepare-libc-ansi-fingerprint'
SOURCE_INPUTS = %w[localeconv.c strftime.c strftimeprivate.h].freeze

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

def check_stage_entries(path)
  return unless File.exist?(path) || File.symlink?(path)
  abort "staging directory is a symlink: #{path}" if File.lstat(path).symlink?
  abort "staging path is not a directory: #{path}" unless File.directory?(path)
  expected = %w[localeconv.c strftime.c inputs.json] + [STAMP]
  unexpected = Dir.children(path) - expected
  abort "unexpected staging entries: #{unexpected.join(', ')}" unless unexpected.empty?
  Dir.children(path).each do |name|
    entry = File.join(path, name)
    stat = File.lstat(entry)
    abort "staging entry is a symlink: #{entry}" if stat.symlink?
    abort "staging entry is not a regular file: #{entry}" unless stat.file?
  end
end

def write_stage_file(path, content)
  if File.file?(path) && File.binread(path) == content && File.stat(path).nlink == 1
    return
  end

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

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: prepare-libc-ansi.rb --source-dir DIR --libc-header FILE --sysroot DIR --work-dir DIR --output-dir DIR'
  parser.on('--source-dir DIR') { |value| options[:source_dir] = value }
  parser.on('--libc-header FILE') { |value| options[:libc_header] = value }
  parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
  parser.on('--work-dir DIR') { |value| options[:work_dir] = value }
  parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
end.parse!

required = %i[source_dir libc_header sysroot work_dir output_dir]
abort 'missing required option' unless required.all? { |key| options.key?(key) }
abort 'all input and output paths must be absolute' unless
  required.all? { |key| Pathname.new(options.fetch(key)).absolute? }
abort 'unexpected arguments' unless ARGV.empty?

source_arg = File.expand_path(options.fetch(:source_dir))
libc_header_arg = File.expand_path(options.fetch(:libc_header))
sysroot_arg = File.expand_path(options.fetch(:sysroot))
work_arg = File.expand_path(options.fetch(:work_dir))
output_arg = File.expand_path(options.fetch(:output_dir))
reject_symlink_components(source_arg, 'source')
reject_symlink_components(libc_header_arg, 'libc header')
reject_symlink_components(sysroot_arg, 'sysroot')
reject_symlink_components(work_arg, 'work directory')
reject_symlink_components(File.dirname(output_arg), 'staging parent')

abort "missing source directory: #{source_arg}" unless File.directory?(source_arg)
abort "missing libc header: #{libc_header_arg}" unless File.file?(libc_header_arg)
abort "missing sysroot: #{sysroot_arg}" unless File.directory?(sysroot_arg)
abort "missing work directory: #{work_arg}" unless File.directory?(work_arg)
abort "missing staging parent: #{File.dirname(output_arg)}" unless File.directory?(File.dirname(output_arg))

source_dir = File.realpath(source_arg)
libc_header = File.realpath(libc_header_arg)
sysroot = File.realpath(sysroot_arg)
work_dir = File.realpath(work_arg)
output_dir = File.join(File.realpath(File.dirname(output_arg)), File.basename(output_arg))
output_root = File.realpath(OUTPUT_ROOT)
abort "work directory must be below #{output_root}" unless inside?(work_dir, output_root)
abort 'work directory must not be the output root' if work_dir == output_root
abort 'work directory overlaps original source' if inside?(work_dir, source_dir) || inside?(source_dir, work_dir)
abort 'work directory overlaps SDK sysroot' if inside?(work_dir, sysroot) || inside?(sysroot, work_dir)
abort 'work directory overlaps public libc header' if inside?(work_dir, libc_header) || inside?(libc_header, work_dir)
unless output_dir.start_with?(work_dir + File::SEPARATOR)
  abort "staging output must be below the work directory: #{output_dir}"
end
abort 'staging output overlaps SDK sysroot' if inside?(output_dir, sysroot) || inside?(sysroot, output_dir)
abort 'staging output overlaps original source' if inside?(output_dir, source_dir) || inside?(source_dir, output_dir)
reject_symlink_components(output_dir, 'staging output')
check_stage_entries(output_dir)

source_files = {}
SOURCE_INPUTS.each do |relative|
  input_arg = File.join(source_dir, relative)
  reject_symlink_components(input_arg, 'source input')
  abort "missing source input: #{input_arg}" unless File.file?(input_arg)
  source_files[relative] = File.binread(input_arg)
end
libc_header_bytes = File.binread(libc_header)
helper_path = File.realpath(__FILE__)
helper_bytes = File.binread(helper_path)

localeconv = source_files.fetch('localeconv.c')
localeconv_include = "#include <libc.h>\n"
abort 'localeconv.c must include <libc.h> exactly once' unless localeconv.scan(localeconv_include).length == 1
abort 'libc.h must include the unavailable <sys/time_stamp.h> exactly once' unless
  libc_header_bytes.scan(/^#include <sys\/time_stamp\.h>\r?$/).length == 1
abort 'SDK unexpectedly provides sys/time_stamp.h' if File.exist?(File.join(sysroot, 'usr/include/sys/time_stamp.h'))
abort 'SDK is missing its corresponding mach/time_stamp.h' unless
  File.file?(File.join(sysroot, 'usr/include/mach/time_stamp.h'))
localeconv_adapter = localeconv.sub(localeconv_include, '')

strftime = source_files.fetch('strftime.c')
strftime_include = "#include \"strftimeprivate.h\"\n"
abort 'strftime.c must include strftimeprivate.h exactly once' unless
  strftime.scan(strftime_include).length == 1
private_header = source_files.fetch('strftimeprivate.h')
cache_declarations = {
  '_ShortDays' => 'NUM_DAYS',
  '_LongDays' => 'NUM_DAYS',
  '_ShortMonths' => 'NUM_MONTHS',
  '_LongMonths' => 'NUM_MONTHS',
  '_AmPm' => 'NUM_AM_PM',
  '_DateAndTime' => '1',
  '_Date' => '1',
  '_Time' => '1'
}
cache_declarations.each do |name, size|
  declaration = "extern const char *#{name}[#{size}];"
  abort "strftimeprivate.h is missing its expected stale declaration: #{name}" unless
    private_header.lines.count { |line| line.strip == declaration } == 1
end
strftime_adapter = strftime.sub(strftime_include, '')

input_hashes = {}
source_files.each do |relative, content|
  input_hashes[relative] = Digest::SHA256.hexdigest(content)
end
input_hashes['usr.include/libc.h'] = Digest::SHA256.hexdigest(libc_header_bytes)
input_hashes['prepare-libc-ansi.rb'] = Digest::SHA256.hexdigest(helper_bytes)
fingerprint = Digest::SHA256.hexdigest(JSON.generate(input_hashes.sort.to_h))
expected_files = {
  'localeconv.c' => localeconv_adapter,
  'strftime.c' => strftime_adapter
}
receipt = {
  'schema' => 'llvm-nextstep-libc-ansi-adapter-v1',
  'source_dir' => source_dir,
  'sysroot' => sysroot,
  'inputs' => input_hashes.sort.to_h,
  'outputs' => expected_files.transform_values { |content| Digest::SHA256.hexdigest(content) },
  'transform_counts' => {
    'localeconv.c: removed unused <libc.h> include' => 1,
    'strftime.c: removed obsolete strftimeprivate.h include' => 1,
    'strftimeprivate.h: verified stale cache declarations, unchanged' => cache_declarations.length
  }
}
receipt_bytes = JSON.pretty_generate(receipt) + "\n"

if File.directory?(output_dir)
  expected_names = (expected_files.keys + ['inputs.json', STAMP]).sort
  matches = Dir.children(output_dir).sort == expected_names &&
    File.file?(File.join(output_dir, STAMP)) && File.stat(File.join(output_dir, STAMP)).nlink == 1 &&
    File.read(File.join(output_dir, STAMP)).strip == fingerprint &&
    expected_files.all? do |relative, content|
      File.file?(File.join(output_dir, relative)) &&
        File.stat(File.join(output_dir, relative)).nlink == 1 &&
        Digest::SHA256.file(File.join(output_dir, relative)).hexdigest == Digest::SHA256.hexdigest(content)
    end &&
    File.file?(File.join(output_dir, 'inputs.json')) &&
    File.stat(File.join(output_dir, 'inputs.json')).nlink == 1 &&
    File.binread(File.join(output_dir, 'inputs.json')) == receipt_bytes
  exit 0 if matches
end

FileUtils.mkdir_p(output_dir)
reject_symlink_components(output_dir, 'staging output')
check_stage_entries(output_dir)
expected_files.each do |relative, content|
  write_stage_file(File.join(output_dir, relative), content)
end
write_stage_file(File.join(output_dir, 'inputs.json'), receipt_bytes)
write_stage_file(File.join(output_dir, STAMP), "#{fingerprint}\n")
check_stage_entries(output_dir)
puts "Staged original libc/ansi compatibility inputs in #{output_dir} (localeconv=1 strftime=1)"
