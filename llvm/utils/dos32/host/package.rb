#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'optparse'
require 'rbconfig'
require 'tmpdir'

options = {}
OptionParser.new do |parser|
  parser.banner = <<~USAGE
    Usage: package.rb --clang PATH --lld PATH --llvm-ar PATH --resource-dir PATH --output NEW_DIR

    Build a normalized DOS 8.3 SDK package directory. The directory contains
    CLANG.EXE, CLANGXX.EXE, LLD.EXE, LLVM-AR.EXE, SDK/, HDRS/, and HDRS.OVL.
    Pass --llvm-ia16-boot PATH to include IA16BOOT.EXE.
  USAGE
  parser.on('--clang PATH', 'DOS-hosted clang.exe') { |value| options[:clang] = value }
  parser.on('--lld PATH', 'DOS-hosted lld.exe') { |value| options[:lld] = value }
  parser.on('--llvm-ar PATH', 'DOS-hosted llvm-ar.exe') { |value| options[:llvm_ar] = value }
  parser.on('--llvm-ia16-boot PATH', 'DOS-hosted llvm-ia16-boot.exe') do |value|
    options[:llvm_ia16_boot] = value
  end
  parser.on('--resource-dir PATH', 'Installed DOS32 Clang resource directory') do |value|
    options[:resource_dir] = value
  end
  parser.on('--output NEW_DIR', 'New package directory to create') { |value| options[:output] = value }
  parser.on('-h', '--help', 'Show this help') do
    puts parser
    exit
  end
  parser.parse!
  abort parser.to_s unless ARGV.empty? && %i[clang lld llvm_ar resource_dir output].all? { |key| options.key?(key) }
end

def die(message)
  abort "package.rb: #{message}"
end

def real_file(path, label)
  resolved = File.realpath(path)
  die("#{label} is not a regular file: #{path}") unless File.file?(resolved)
  resolved
rescue Errno::ENOENT, Errno::EACCES => error
  die("cannot access #{label} #{path}: #{error.message}")
end

def real_directory(path, label)
  resolved = File.realpath(path)
  die("#{label} is not a directory: #{path}") unless File.directory?(resolved)
  resolved
rescue Errno::ENOENT, Errno::EACCES => error
  die("cannot access #{label} #{path}: #{error.message}")
end

def path_within?(path, directory)
  path == directory || path.start_with?("#{directory}#{File::SEPARATOR}")
end

def canonical_path_with_missing_suffix(path)
  suffix = []
  existing = File.expand_path(path)
  until File.exist?(existing) || File.symlink?(existing)
    parent = File.dirname(existing)
    die("cannot resolve output path: #{path}") if parent == existing

    suffix.unshift(File.basename(existing))
    existing = parent
  end
  File.join(File.realpath(existing), *suffix)
rescue Errno::ENOENT, Errno::EACCES => error
  die("cannot resolve output path #{path}: #{error.message}")
end

def dos_executable(path, label)
  die("#{label} is not an MZ executable: #{path}") unless File.binread(path, 2) == 'MZ'
end

# Source installations can preserve any case on the host filesystem. Resolve
# the documented DOS names without accepting a case-folded collision.
def find_case_insensitive(directory, name)
  matches = Dir.children(directory).select { |entry| entry.casecmp?(name) }
  die("missing SDK resource #{File.join(directory, name)}") if matches.empty?
  die("ambiguous case-insensitive SDK resource #{File.join(directory, name)}") if matches.size > 1

  File.join(directory, matches.first)
end

def copy_file(source, destination)
  FileUtils.mkdir_p(File.dirname(destination))
  File.open(source, 'rb') do |input|
    File.open(destination, 'wb') do |output|
      IO.copy_stream(input, output)
    end
  end
end

def validate_dos_83_tree(root)
  valid_component = /\A[A-Z0-9_~!#$%&'()@^`{}-]{1,8}(?:\.[A-Z0-9_~!#$%&'()@^`{}-]{1,3})?\z/i
  reserved = /\A(?:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\..*)?\z/i
  folded_paths = {}
  Dir.glob(File.join(root, '**', '*'), File::FNM_DOTMATCH).sort.each do |path|
    next if %w[. ..].include?(File.basename(path))

    relative = path.delete_prefix("#{root}#{File::SEPARATOR}")
    relative.split(File::SEPARATOR).each do |component|
      die("package path is not DOS 8.3: #{relative}") unless component.match?(valid_component)
      die("package path uses a reserved DOS name: #{relative}") if component.match?(reserved)
    end
    folded = relative.upcase
    die("case-insensitive package path collision: #{folded_paths[folded]} and #{relative}") if folded_paths.key?(folded)
    folded_paths[folded] = relative
    die("unexpected symlink in package: #{relative}") if File.symlink?(path)
    die("unsupported package file type: #{relative}") unless File.file?(path) || File.directory?(path)
  end
end

def normalize_tree(root)
  fixed_time = Time.utc(1980, 1, 1)
  paths = Dir.glob(File.join(root, '**', '*'), File::FNM_DOTMATCH).reject do |path|
    %w[. ..].include?(File.basename(path))
  end
  paths.sort_by { |path| -path.count(File::SEPARATOR) }.each do |path|
    File.chmod(File.directory?(path) ? 0o755 : 0o644, path)
    File.utime(fixed_time, fixed_time, path)
  end
  File.chmod(0o755, root)
  File.utime(fixed_time, fixed_time, root)
end

%i[clang lld llvm_ar].each do |key|
  options[key] = real_file(options.fetch(key), key.to_s.tr('_', '-'))
  dos_executable(options.fetch(key), key.to_s.tr('_', '-'))
end
if options.key?(:llvm_ia16_boot)
  options[:llvm_ia16_boot] = real_file(options.fetch(:llvm_ia16_boot), 'llvm-ia16-boot')
  dos_executable(options.fetch(:llvm_ia16_boot), 'llvm-ia16-boot')
end
options[:resource_dir] = real_directory(options.fetch(:resource_dir), 'resource directory')
header_input_dirs = [
  real_directory(File.join(options.fetch(:resource_dir), 'include'), 'resource include directory'),
  real_directory(File.join(options.fetch(:resource_dir), 'lib', 'dos32', 'include'), 'DOS32 SDK include directory')
]

expanded_output = File.expand_path(options.fetch(:output))
die("output already exists: #{expanded_output}") if File.exist?(expanded_output) || File.symlink?(expanded_output)
output = canonical_path_with_missing_suffix(expanded_output)
die('output must be outside the resource directory') if path_within?(output, options.fetch(:resource_dir))
header_input_dirs.each do |input_dir|
  die("output must be outside header input directory: #{input_dir}") if path_within?(output, input_dir)
end
output_parent = File.dirname(output)
FileUtils.mkdir_p(output_parent)

input_hashes = %i[clang lld llvm_ar].map do |key|
  [key, options.fetch(key), Digest::SHA256.file(options.fetch(key)).hexdigest]
end
if options.key?(:llvm_ia16_boot)
  input_hashes << [:llvm_ia16_boot, options.fetch(:llvm_ia16_boot),
                   Digest::SHA256.file(options.fetch(:llvm_ia16_boot)).hexdigest]
end

sdk_lib_dir = File.join(options.fetch(:resource_dir), 'lib', 'dos32')
die("missing DOS32 SDK directory: #{sdk_lib_dir}") unless File.directory?(sdk_lib_dir)

staging = Dir.mktmpdir(".#{File.basename(output)}.package-", output_parent)
begin
  [
    ['CLANG.EXE', options.fetch(:clang)],
    ['LLD.EXE', options.fetch(:lld)],
    ['LLVM-AR.EXE', options.fetch(:llvm_ar)]
  ].each do |name, source|
    copy_file(source, File.join(staging, name))
  end
  if options.key?(:llvm_ia16_boot)
    copy_file(options.fetch(:llvm_ia16_boot), File.join(staging, 'IA16BOOT.EXE'))
  end
  copy_file(options.fetch(:clang), File.join(staging, 'CLANGXX.EXE'))

  # These are the short-name aliases consumed by the DOS driver. The build
  # tree may also contain longer host archive names; never copy those.
  sdk_files = [
    ['DOS32.A', 'DOS32.A'],
    ['LIBM.A', 'libm.a'],
    ['I386.A', 'I386.A'],
    ['LIBCXX.A', 'LIBCXX.A'],
    ['LIBCXXAB.A', 'LIBCXXAB.A'],
    ['UNWIND.A', 'UNWIND.A'],
    ['CRT0.O', 'crt0.o'],
    ['LOADER.O', 'loader.o'],
    ['DOS32.LD', 'dos32.ld']
  ]
  sdk_files.each do |dos_name, source_name|
    source = find_case_insensitive(sdk_lib_dir, source_name)
    die("SDK resource is not a regular file: #{source}") unless File.file?(source)
    copy_file(source, File.join(staging, 'SDK', 'LIB', 'DOS32', dos_name))
  end
  copy_file(File.expand_path('../native/archive-alias.ld', __dir__),
            File.join(staging, 'SDK', 'LIB', 'DOS32', 'LIBC.A'))

  threaded_dir = File.join(sdk_lib_dir, 'threaded')
  if File.directory?(threaded_dir)
    source = find_case_insensitive(threaded_dir, 'DOS32THREADS.A')
    die("SDK resource is not a regular file: #{source}") unless File.file?(source)
    copy_file(source, File.join(staging, 'SDK', 'LIB', 'DOS32', 'THREADED', 'THREADS.A'))
  end

  # Headers are staged under flat 8.3 names, with logical include paths in the
  # overlay, so the source include trees do not enter SDK/.
  stage_headers = File.join(__dir__, 'stage-resource-headers.rb')
  header_staging = File.join(staging, 'HDRTMP')
  command = [RbConfig.ruby, stage_headers, options.fetch(:resource_dir), 'C:\\SDK', header_staging]
  die('header staging failed') unless system(*command)
  %w[HDRS HDRS.OVL].each do |name|
    File.rename(File.join(header_staging, name), File.join(staging, name))
  end
  Dir.rmdir(header_staging)

  validate_dos_83_tree(staging)
  normalize_tree(staging)
  input_hashes.each do |key, path, hash|
    die("input changed while packaging (#{key}): #{path}") unless Digest::SHA256.file(path).hexdigest == hash
  end
  File.rename(staging, output)
ensure
  FileUtils.remove_entry(staging) if File.exist?(staging)
end

puts "Created DOS32 SDK package: #{output}"
clang_hash = input_hashes.find { |key, _path, _hash| key == :clang }.last
puts "CLANG.EXE SHA-256 #{clang_hash}"
if (boot_hash = input_hashes.find { |key, _path, _hash| key == :llvm_ia16_boot }&.last)
  puts "IA16BOOT.EXE SHA-256 #{boot_hash}"
end
