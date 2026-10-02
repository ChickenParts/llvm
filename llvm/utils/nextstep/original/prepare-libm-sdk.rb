# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'pathname'
require 'tempfile'

OUTPUT_ROOT = '/mnt/build/llvm'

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

def check_adapter_entries(path, expected_tree)
  return unless File.exist?(path) || File.symlink?(path)
  abort "adapter directory is a symlink: #{path}" if File.lstat(path).symlink?
  abort "adapter path is not a directory: #{path}" unless File.directory?(path)
  expected_names = expected_tree.fetch(path) do
    abort "unexpected adapter directory: #{path}"
  end
  unexpected = Dir.children(path) - expected_names
  abort "unexpected adapter entries in #{path}: #{unexpected.join(', ')}" unless unexpected.empty?
  Dir.children(path).each do |name|
    entry = File.join(path, name)
    stat = File.lstat(entry)
    abort "adapter entry is a symlink: #{entry}" if stat.symlink?
    if expected_tree.key?(entry)
      abort "adapter entry is not a directory: #{entry}" unless stat.directory?
      check_adapter_entries(entry, expected_tree)
    elsif !stat.file?
      abort "unexpected non-file adapter entry: #{entry}"
    end
  end
end

def write_adapter_file(path, content)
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
  parser.banner = 'Usage: prepare-libm-sdk.rb --sysroot DIR --work-dir DIR --output-dir DIR'
  parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
  parser.on('--work-dir DIR') { |value| options[:work_dir] = value }
  parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
end.parse!

abort 'missing --sysroot' unless options[:sysroot]
abort 'missing --work-dir' unless options[:work_dir]
abort 'missing --output-dir' unless options[:output_dir]

abort '--work-dir must be absolute' unless Pathname.new(options[:work_dir]).absolute?
abort '--output-dir must be absolute' unless Pathname.new(options[:output_dir]).absolute?
abort 'unexpected arguments' unless ARGV.empty?

sysroot_arg = File.expand_path(options[:sysroot])
work_arg = File.expand_path(options[:work_dir])
output_arg = File.expand_path(options[:output_dir])
reject_symlink_components(sysroot_arg, 'sysroot')
reject_symlink_components(work_arg, 'work directory')
reject_symlink_components(File.dirname(output_arg), 'adapter parent')
abort "missing work directory: #{work_arg}" unless File.directory?(work_arg)
abort "missing adapter parent directory: #{File.dirname(output_arg)}" unless
  File.directory?(File.dirname(output_arg))

sysroot = File.realpath(options[:sysroot])
work_dir = File.realpath(options[:work_dir])
output_dir = File.join(File.realpath(File.dirname(output_arg)), File.basename(output_arg))
output_root = File.realpath(OUTPUT_ROOT)
abort "work directory must be below #{output_root}" unless inside?(work_dir, output_root)
abort 'work directory must not be the build-output root' if work_dir == output_root
abort 'work directory overlaps the SDK sysroot' if
  inside?(work_dir, sysroot) || inside?(sysroot, work_dir)
work_path = Pathname.new(work_dir)
output_path = Pathname.new(output_dir)
unless output_path.to_s.start_with?(work_path.to_s + File::SEPARATOR)
  abort "adapter output must be below the build directory: #{output_dir}"
end
abort 'adapter output overlaps the SDK sysroot' if
  inside?(output_dir, sysroot) || inside?(sysroot, output_dir)
expected_tree = {
  output_dir => %w[ansi inputs.json math.h],
  File.join(output_dir, 'ansi') => %w[m68k],
  File.join(output_dir, 'ansi', 'm68k') => %w[math.h]
}
reject_symlink_components(output_dir, 'adapter output')
check_adapter_entries(output_dir, expected_tree)

inputs = {
  'math.h' => 'usr/include/ansi/math.h',
  'ansi/m68k/math.h' => 'usr/include/ansi/m68k/math.h'
}
expected_counts = {'math.h' => 36, 'ansi/m68k/math.h' => 17}
transformed = {}
adapter_contents = {}

inputs.each do |relative_output, relative_input|
  input_arg = File.join(sysroot, relative_input)
  reject_symlink_components(input_arg, 'SDK input')
  input = File.realpath(input_arg)
  unless input.start_with?(sysroot + File::SEPARATOR)
    abort "SDK input resolves outside the sysroot: #{relative_input}"
  end
  source = File.binread(input)
  digest_before = Digest::SHA256.hexdigest(source)
  count = 0
  adapter = source.gsub(/\b(?:extern\s+double|static\s+inline\s+double)\s+__const__(?=\s+[A-Za-z_]\w*\s*\()/) do |match|
    count += 1
    match.sub(/\s+__const__\z/, '')
  end
  expected = expected_counts.fetch(relative_output)
  abort "unexpected __const__ return adjustment count in #{relative_input}: #{count}" unless count == expected
  adapter_contents[relative_output] = adapter

  transformed[relative_output] = {
    'input' => relative_input,
    'input_sha256' => digest_before,
    'adapter_sha256' => Digest::SHA256.hexdigest(adapter),
    'top_level_function_return_adjustments' => count
  }
end

receipt_path = File.join(output_dir, 'inputs.json')
abort "adapter receipt is a symlink: #{receipt_path}" if File.symlink?(receipt_path)
receipt = {
  'schema' => 'llvm-nextstep-libm-sdk-adapter-v1',
  'sysroot' => sysroot,
  'files' => transformed
}
receipt_bytes = JSON.pretty_generate(receipt) + "\n"

FileUtils.mkdir_p(output_dir)
check_adapter_entries(output_dir, expected_tree)
adapter_contents.each do |relative_output, adapter|
  destination = File.join(output_dir, relative_output)
  FileUtils.mkdir_p(File.dirname(destination))
  reject_symlink_components(File.dirname(destination), 'adapter output parent')
  abort "adapter destination is a symlink: #{destination}" if File.symlink?(destination)
  write_adapter_file(destination, adapter)
end
write_adapter_file(receipt_path, receipt_bytes)
check_adapter_entries(output_dir, expected_tree)
