#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage only the historical libc/stdio adaptations used by this target.
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'pathname'
require 'tempfile'

OUTPUT_ROOT = '/mnt/build/llvm'
STAMP = '.prepare-libc-stdio-fingerprint'
TRANSFORMED_FILES = %w[exit.c fread.c fwrite.c].freeze
EXPECTED_INPUT_SHA256 = {
  'Makefile' => 'fce407ffcdd524cb568cab65dc2e6f94595b4274490447b68d9cd3569080fd6b',
  'exit.c' => '0ff9841d0d04614ac96755b26e5df4a34cb7f5c29becb33201d55c1e0f03af6f',
  'fread.c' => '8aab6f0e3c3527d7db220f5600efb05aa1c7d5ec854995144e42ca658989884d',
  'fwrite.c' => 'eb6b598355afc7954d1867d9e072c37fe2f7b50a3c7029a27b15a130a6270fbd',
  'usr.include/stdio.h' => 'ac45b2a6c9ee94d752609cc514a23f0d3ca84edb56af78b534f1a967ef401813',
  'usr.include/stdlib.h' => '983cc1e2eef0c329dadf3a9775f5cfe78e48e7637e741e2d0e381238a7175c61'
}.freeze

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
  expected = TRANSFORMED_FILES + %w[inputs.json] + [STAMP]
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

def replace_exactly_once(content, before, after, label)
  count = content.scan(Regexp.new(Regexp.escape(before))).length
  abort "#{label} expected exactly once, found #{count}" unless count == 1
  content.sub(before, after)
end

def makefile_cfiles(makefile)
  lines = makefile.lines
  start = lines.index { |line| line.start_with?('CFILES=') }
  abort 'original stdio Makefile has no CFILES assignment' unless start
  text = +''
  index = start
  loop do
    line = lines.fetch(index)
    line = line.sub(/\ACFILES=/, '') if index == start
    continued = line.match?(/\\\s*\z/)
    text << line.sub(/\\\s*\z/, ' ')
    break unless continued
    index += 1
    abort 'unterminated original stdio Makefile CFILES continuation' if index >= lines.length
  end
  text.split
end

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: prepare-libc-stdio.rb --source-dir DIR --public-include-dir DIR --work-dir DIR --output-dir DIR'
  parser.on('--source-dir DIR') { |value| options[:source_dir] = value }
  parser.on('--public-include-dir DIR') { |value| options[:public_include_dir] = value }
  parser.on('--work-dir DIR') { |value| options[:work_dir] = value }
  parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
end.parse!

required = %i[source_dir public_include_dir work_dir output_dir]
abort 'missing required option' unless required.all? { |key| options.key?(key) }
abort 'all input and output paths must be absolute' unless
  required.all? { |key| Pathname.new(options.fetch(key)).absolute? }
abort 'unexpected arguments' unless ARGV.empty?

source_arg = File.expand_path(options.fetch(:source_dir))
public_include_arg = File.expand_path(options.fetch(:public_include_dir))
work_arg = File.expand_path(options.fetch(:work_dir))
output_arg = File.expand_path(options.fetch(:output_dir))
reject_symlink_components(source_arg, 'source')
reject_symlink_components(public_include_arg, 'public include')
reject_symlink_components(work_arg, 'work directory')
reject_symlink_components(File.dirname(output_arg), 'staging parent')

abort "missing source directory: #{source_arg}" unless File.directory?(source_arg)
abort "missing public include directory: #{public_include_arg}" unless File.directory?(public_include_arg)
abort "missing work directory: #{work_arg}" unless File.directory?(work_arg)
abort "missing staging parent: #{File.dirname(output_arg)}" unless File.directory?(File.dirname(output_arg))

source_dir = File.realpath(source_arg)
public_include_dir = File.realpath(public_include_arg)
work_dir = File.realpath(work_arg)
output_dir = File.join(File.realpath(File.dirname(output_arg)), File.basename(output_arg))
output_root = File.realpath(OUTPUT_ROOT)
abort "work directory must be below #{output_root}" unless inside?(work_dir, output_root)
abort 'work directory must not be the output root' if work_dir == output_root
abort 'work directory overlaps original source' if inside?(work_dir, source_dir) || inside?(source_dir, work_dir)
abort 'work directory overlaps public include directory' if
  inside?(work_dir, public_include_dir) || inside?(public_include_dir, work_dir)
unless output_dir.start_with?(work_dir + File::SEPARATOR)
  abort "staging output must be below the work directory: #{output_dir}"
end
abort 'staging output overlaps original source' if inside?(output_dir, source_dir) || inside?(source_dir, output_dir)
abort 'staging output overlaps public include directory' if
  inside?(output_dir, public_include_dir) || inside?(public_include_dir, output_dir)
reject_symlink_components(output_dir, 'staging output')
check_stage_entries(output_dir)

input_paths = {
  'Makefile' => File.join(source_dir, 'Makefile'),
  'exit.c' => File.join(source_dir, 'exit.c'),
  'fread.c' => File.join(source_dir, 'fread.c'),
  'fwrite.c' => File.join(source_dir, 'fwrite.c'),
  'usr.include/stdio.h' => File.join(public_include_dir, 'stdio.h'),
  'usr.include/stdlib.h' => File.join(public_include_dir, 'stdlib.h')
}
input_bytes = {}
input_paths.each do |relative, path|
  reject_symlink_components(path, 'source input')
  abort "missing source input: #{path}" unless File.file?(path)
  input_bytes[relative] = File.binread(path)
end

input_hashes = input_bytes.transform_values { |content| Digest::SHA256.hexdigest(content) }
EXPECTED_INPUT_SHA256.each do |relative, expected|
  actual = input_hashes.fetch(relative)
  abort "unexpected original input SHA-256 for #{relative}: #{actual}" unless actual == expected
end
helper_path = File.realpath(__FILE__)
input_hashes['prepare-libc-stdio.rb'] = Digest::SHA256.file(helper_path).hexdigest

cfiles = makefile_cfiles(input_bytes.fetch('Makefile'))
abort "original stdio Makefile CFILES count is not 38: #{cfiles.length}" unless cfiles.length == 38
abort 'stdio Makefile does not contain each adapted source exactly once' unless
  TRANSFORMED_FILES.all? { |name| cfiles.count(name) == 1 }

stdio_header = input_bytes.fetch('usr.include/stdio.h')
stdlib_header = input_bytes.fetch('usr.include/stdlib.h')
abort 'stdio.h no longer declares the expected FILE stream functions' unless
  stdio_header.scan(/^extern size_t fwrite\(const void \*ptr, size_t size, size_t nmemb, FILE \*stream\);$/).length == 1 &&
  stdio_header.scan(/^extern size_t fread\(void \*ptr, size_t size, size_t nmemb, FILE \*stream\);$/).length == 1
abort 'stdlib.h must declare exit with its historical volatile void return type' unless
  stdlib_header.scan(/^extern volatile void exit\(int status\);$/).length == 1

exit_source = input_bytes.fetch('exit.c')
exit_adapter = replace_exactly_once(exit_source, "void\nexit(int code) {", "volatile void\nexit(int code) {", 'exit definition')

fread_source = input_bytes.fetch('fread.c')
fread_adapter = replace_exactly_once(
  fread_source,
  '((char *)ptr) += iop->_cnt;',
  'ptr = (void *)((char *)ptr + iop->_cnt);',
  'fread buffer pointer advance')
fread_adapter = replace_exactly_once(
  fread_adapter,
  '*((char *)ptr)++ = c;',
  "*(char *)ptr = c;\n\t\t\tptr = (void *)((char *)ptr + 1);",
  'fread single-byte store and pointer advance')

fwrite_source = input_bytes.fetch('fwrite.c')
fwrite_adapter = replace_exactly_once(
  fwrite_source,
  '((char *)ptr) += iop->_cnt;',
  'ptr = (const void *)((const char *)ptr + iop->_cnt);',
  'fwrite buffer pointer advance')

expected_files = {
  'exit.c' => exit_adapter,
  'fread.c' => fread_adapter,
  'fwrite.c' => fwrite_adapter
}
fingerprint = Digest::SHA256.hexdigest(JSON.generate(input_hashes.sort.to_h))
receipt = {
  'schema' => 'llvm-nextstep-libc-stdio-adapter-v1',
  'source_dir' => source_dir,
  'public_include_dir' => public_include_dir,
  'inputs' => input_hashes.sort.to_h,
  'makefile_cfiles' => cfiles,
  'outputs' => expected_files.transform_values { |content| Digest::SHA256.hexdigest(content) },
  'transform_counts' => {
    'exit.c: aligned return qualifier to original stdlib.h declaration' => 1,
    'fread.c: replaced unsupported cast-lvalue pointer updates' => 2,
    'fwrite.c: replaced unsupported cast-lvalue pointer update' => 1
  }
}
receipt_bytes = JSON.pretty_generate(receipt) + "\n"

if File.directory?(output_dir)
  expected_names = (expected_files.keys + %w[inputs.json] + [STAMP]).sort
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
puts "Staged original libc/stdio compatibility inputs in #{output_dir} (exit=1 fread=2 fwrite=1; units=38)"
