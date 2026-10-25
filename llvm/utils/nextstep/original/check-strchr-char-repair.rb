#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'pathname'

APPROVED_PROFILE = {
  'profile' => 'approved-strchr-char-repair-v1',
  'repair' => {
    'name' => 'strchr-char-argument',
    'source' => 'libc-34.1/libc/next/ansi/strchr.s',
    'staged' => 'strchr.s',
    'original_sha256' =>
      'b949707da3743578508a4a1afbc452918de4f1a0cc3913c99ffea6f209875dbe',
    'result_sha256' =>
      '0c635758e9a2c121ee0f47508097bcd1beda71d6c295326f978d45f85bb98e16',
    'patch' => 'strchr-char-argument.patch',
    'patch_sha256' =>
      '346f13cbcece68b858cb17a5b881b693d9219846c554369abed7ff2f4374c23a'
  }
}.freeze

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-strchr-char-repair.rb --source-root DIR --profile FILE --patch-dir DIR --output-dir DIR (--stage|--verify)'
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--profile FILE') { |value| options[:profile] = value }
  parser.on('--patch-dir DIR') { |value| options[:patch_dir] = value }
  parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
  parser.on('--stage') { options[:mode] = :stage }
  parser.on('--verify') { options[:mode] = :verify }
end.parse!
abort 'expected --source-root, --profile, --patch-dir, --output-dir, and one mode' unless
  %i[source_root profile patch_dir output_dir mode].all? { |key| options[key] }
abort 'unexpected arguments' unless ARGV.empty?

def safe_relative_path(path, description)
  pathname = Pathname.new(path)
  if pathname.absolute? || path.split('/').any? { |part| part.empty? || part == '..' } ||
     pathname.cleanpath.to_s != path
    abort "unsafe #{description} path: #{path}"
  end
  path
end

def reject_symlink_components(path, description)
  current = File::SEPARATOR
  File.expand_path(path).split(File::SEPARATOR).reject(&:empty?).each do |part|
    current = File.join(current, part)
    next unless File.exist?(current) || File.symlink?(current)

    abort "#{description} path contains symlink: #{current}" if
      File.lstat(current).symlink?
  end
end

def regular_file(root, relative_path, description)
  safe_relative_path(relative_path, description)
  path = File.join(root, relative_path)
  reject_symlink_components(path, description)
  stat = File.lstat(path)
  unless stat.file? && stat.nlink == 1
    abort "#{description} is not a single-link regular file: #{relative_path}"
  end
  real_path = File.realpath(path)
  unless real_path.start_with?(root + File::SEPARATOR)
    abort "out-of-root #{description}: #{relative_path}"
  end
  real_path
rescue Errno::ENOENT
  abort "missing #{description}: #{relative_path}"
end

def overlapping_paths?(left, right)
  left == right || left.start_with?(right + File::SEPARATOR) ||
    right.start_with?(left + File::SEPARATOR)
end

def output_entries(output_root, mode, expected_name)
  unless File.exist?(output_root) || File.symlink?(output_root)
    return [] if mode == :stage

    abort "missing staged output directory: #{output_root}"
  end
  reject_symlink_components(output_root, 'output')
  unless File.directory?(output_root)
    abort "output path is not a directory: #{output_root}"
  end
  entries = Dir.children(output_root).sort
  allowed = mode == :stage ? [[], [expected_name]] : [[expected_name]]
  unless allowed.include?(entries)
    abort "staged output must contain only #{expected_name}: #{entries.join(', ')}"
  end
  entries
end

source_root = File.realpath(options.fetch(:source_root))
abort "source root is not a directory: #{source_root}" unless File.directory?(source_root)
reject_symlink_components(source_root, 'source root')
profile_path = File.expand_path(options.fetch(:profile))
reject_symlink_components(profile_path, 'profile')
patch_root = File.realpath(options.fetch(:patch_dir))
abort "patch directory is not a directory: #{patch_root}" unless File.directory?(patch_root)
reject_symlink_components(patch_root, 'patch directory')
output_root = File.expand_path(options.fetch(:output_dir))
reject_symlink_components(output_root, 'output')
if File.exist?(output_root) && !File.directory?(output_root)
  abort "output path is not a directory: #{output_root}"
end
if overlapping_paths?(output_root, source_root) ||
   overlapping_paths?(output_root, patch_root) ||
   overlapping_paths?(output_root, profile_path)
  abort "output directory overlaps an approved input: #{output_root}"
end

begin
  actual_profile = JSON.parse(File.binread(profile_path))
rescue Errno::ENOENT, JSON::ParserError => error
  abort "invalid approved strchr repair profile: #{error.message}"
end
unless actual_profile == APPROVED_PROFILE
  abort 'profile must match the single approved strchr repair record exactly'
end

repair = APPROVED_PROFILE.fetch('repair')
source_path = regular_file(source_root, repair.fetch('source'), 'original source')
original = File.binread(source_path)
original_sha = Digest::SHA256.hexdigest(original)
unless original_sha == repair.fetch('original_sha256')
  abort "original source SHA-256 differs from approved bytes: #{repair.fetch('source')}"
end

patch_names = Dir.children(patch_root).sort
unless patch_names == [repair.fetch('patch')]
  abort "patch directory must contain only #{repair.fetch('patch')}: #{patch_names.join(', ')}"
end
patch_path = regular_file(patch_root, repair.fetch('patch'), 'approved patch')
patch_sha = Digest::SHA256.file(patch_path).hexdigest
unless patch_sha == repair.fetch('patch_sha256')
  abort "patch SHA-256 differs from approved bytes: #{repair.fetch('patch')}"
end

marker = "\tmovl\ta_p1,d0\t\t| c\n"
unless original.scan(marker).length == 1
  abort 'approved strchr repair context must occur exactly once'
end
insertion = "\tandl\t#255,d0\t\t| convert c to char before testing for NUL\n"
result = original.sub(marker, marker + insertion)
result_sha = Digest::SHA256.hexdigest(result)
unless result_sha == repair.fetch('result_sha256')
  abort 'derived strchr source SHA-256 differs from approved bytes'
end

expected_name = repair.fetch('staged')
entries = output_entries(output_root, options.fetch(:mode), expected_name)
if options.fetch(:mode) == :stage
  FileUtils.mkdir_p(output_root) if entries.empty? && !File.directory?(output_root)
  reject_symlink_components(output_root, 'output')
  if overlapping_paths?(File.realpath(output_root), source_root) ||
     overlapping_paths?(File.realpath(output_root), patch_root) ||
     overlapping_paths?(File.realpath(output_root), profile_path)
    abort "output directory overlaps an approved input: #{output_root}"
  end
  output_path = File.join(output_root, expected_name)
  if File.exist?(output_path) || File.symlink?(output_path)
    reject_symlink_components(output_path, 'staged output')
    stat = File.lstat(output_path)
    unless stat.file? && stat.nlink == 1
      abort "staged output is not a single-link regular file: #{expected_name}"
    end
    actual_sha = Digest::SHA256.file(output_path).hexdigest
    unless actual_sha == repair.fetch('result_sha256')
      abort "staged result SHA-256 differs from approved bytes: #{expected_name}"
    end
  else
    File.binwrite(output_path, result)
  end
  puts 'Staged the single approved strchr source repair with exact pinned bytes'
else
  unless entries == [expected_name]
    abort "staged output directory must contain exactly #{expected_name}"
  end
  output_path = File.join(output_root, expected_name)
  reject_symlink_components(output_path, 'staged output')
  stat = File.lstat(output_path)
  unless stat.file? && stat.nlink == 1
    abort "staged output is not a single-link regular file: #{expected_name}"
  end
  actual_sha = Digest::SHA256.file(output_path).hexdigest
  unless actual_sha == repair.fetch('result_sha256')
    abort "staged result SHA-256 differs from approved bytes: #{expected_name}"
  end
  puts 'Verified the single approved staged strchr source repair and unchanged original'
end

exit 0
