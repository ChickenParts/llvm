#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'pathname'

APPROVED_PROFILE = {
  'profile' => 'approved-libc-source-repairs-v1',
  'repairs' => [
    {
      'name' => 'atexit-return-zero',
      'source' => 'libc-34.1/libc/ansi/atexit.c',
      'staged' => 'atexit.c',
      'original_sha256' => '854f22e79e22e96d291b66e042483cfa36e0e9a492e6fba1af61f91f359a4287',
      'result_sha256' => '2135bbd7154dc1906c2890bc0c8dde1ecd234c8d07e1820f93280038d7c55502',
      'patch' => 'atexit-return.patch',
      'patch_sha256' => 'db931d2c32bbae35202d0dc075e18abdcbd588eb4439ef45d12b532619f7c5b5'
    },
    {
      'name' => 'strcmp-unsigned',
      'source' => 'libc-34.1/libc/next/gen/strcmp.s',
      'staged' => 'strcmp.s',
      'original_sha256' => '8c4bf5d989c1cb2800edc614b69fe48d71bf39700975cc92201243295b08ba90',
      'result_sha256' => 'e8bc177893360a9983b422575462bda7281faf0bc30c7fee67d1fb64a7e49553',
      'patch' => 'strcmp-unsigned.patch',
      'patch_sha256' => '946781f95c3d9f067e3a13c2f136fb72dcfc2c45dba3491ebb69902e367843c5'
    }
  ]
}.freeze

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-source-repairs.rb --source-root DIR --profile FILE --patch-dir DIR --output-dir DIR (--stage|--verify)'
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

def rooted_regular_file(root, relative_path, description)
  safe_relative_path(relative_path, description)
  path = File.realpath(File.join(root, relative_path))
  unless path.start_with?(root + File::SEPARATOR) && File.file?(path)
    abort "missing or out-of-root #{description}: #{relative_path}"
  end
  path
rescue Errno::ENOENT
  abort "missing or out-of-root #{description}: #{relative_path}"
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

def overlapping_paths?(left, right)
  left == right || left.start_with?(right + File::SEPARATOR) ||
    right.start_with?(left + File::SEPARATOR)
end

def reject_unexpected_output_entries(output_root, expected_names)
  return unless File.directory?(output_root)

  unexpected = Dir.children(output_root).sort - expected_names.sort
  unless unexpected.empty?
    abort "unexpected staged output: #{unexpected.join(', ')}"
  end
end

source_root = File.realpath(options.fetch(:source_root))
abort "source root is not a directory: #{source_root}" unless File.directory?(source_root)
profile_path = File.realpath(options.fetch(:profile))
patch_root = File.realpath(options.fetch(:patch_dir))
abort "patch directory is not a directory: #{patch_root}" unless File.directory?(patch_root)
output_root = File.expand_path(options.fetch(:output_dir))
reject_symlink_components(output_root, 'output')
if overlapping_paths?(output_root, source_root)
  abort "output directory overlaps original source root: #{output_root}"
end
if File.exist?(output_root) && !File.directory?(output_root)
  abort "output path is not a directory: #{output_root}"
end

begin
  actual_profile = JSON.parse(File.read(profile_path))
rescue JSON::ParserError => error
  abort "invalid approved repair profile: #{error.message}"
end
unless actual_profile == APPROVED_PROFILE
  abort 'profile must match the two approved repair records exactly'
end

derived = APPROVED_PROFILE.fetch('repairs').map do |repair|
  source_path = rooted_regular_file(source_root, repair.fetch('source'), 'original source')
  original = File.binread(source_path)
  original_sha = Digest::SHA256.hexdigest(original)
  unless original_sha == repair.fetch('original_sha256')
    abort "original source SHA-256 differs from approved bytes: #{repair.fetch('source')}"
  end

  patch_path = rooted_regular_file(patch_root, repair.fetch('patch'), 'approved patch')
  patch_sha = Digest::SHA256.file(patch_path).hexdigest
  unless patch_sha == repair.fetch('patch_sha256')
    abort "patch SHA-256 differs from approved bytes: #{repair.fetch('patch')}"
  end

  result = case repair.fetch('name')
           when 'atexit-return-zero'
             marker = "\tatexit_list = first;\n"
             unless original.scan(marker).length == 1
               abort 'approved atexit repair context must occur exactly once'
             end
             original.sub(marker, marker + "\treturn 0;\n")
           when 'strcmp-unsigned'
             result = original.dup
             { "\textbl\td0\n" => "\tandl\t#255,d0\n",
               "\textbl\td1\n" => "\tandl\t#255,d1\n" }.each do |before, after|
               unless result.scan(before).length == 1
                 abort 'approved strcmp repair context must occur exactly once'
               end
               result = result.sub(before, after)
             end
             result
           else
             abort "unsupported approved repair name: #{repair.fetch('name')}"
           end
  result_sha = Digest::SHA256.hexdigest(result)
  unless result_sha == repair.fetch('result_sha256')
    abort "derived result SHA-256 differs from approved bytes: #{repair.fetch('name')}"
  end
  [repair, result]
end

if options.fetch(:mode) == :stage
  expected_names = derived.map { |repair, _result| repair.fetch('staged') }
  reject_unexpected_output_entries(output_root, expected_names)
  FileUtils.mkdir_p(output_root)
  reject_symlink_components(output_root, 'output')
  if overlapping_paths?(File.realpath(output_root), source_root)
    abort "output directory overlaps original source root: #{output_root}"
  end
  derived.each do |repair, result|
    output_path = File.join(output_root, repair.fetch('staged'))
    abort "refusing staged output symlink: #{output_path}" if File.symlink?(output_path)
    if File.exist?(output_path)
      actual_sha = Digest::SHA256.file(output_path).hexdigest
      unless actual_sha == repair.fetch('result_sha256')
        abort "staged result SHA-256 differs from approved bytes: #{repair.fetch('staged')}"
      end
    else
      File.binwrite(output_path, result)
    end
  end
  puts 'Staged two approved libc source repairs with exact pinned bytes'
else
  expected_names = derived.map { |repair, _result| repair.fetch('staged') }
  unless File.directory?(output_root)
    abort "missing staged output directory: #{output_root}"
  end
  reject_unexpected_output_entries(output_root, expected_names)
  unless Dir.children(output_root).sort == expected_names.sort
    abort 'staged output directory must contain exactly the two approved results'
  end
  derived.each do |repair, _result|
    output_path = File.join(output_root, repair.fetch('staged'))
    unless File.file?(output_path) && !File.symlink?(output_path)
      abort "missing staged result: #{repair.fetch('staged')}"
    end
    actual_sha = Digest::SHA256.file(output_path).hexdigest
    unless actual_sha == repair.fetch('result_sha256')
      abort "staged result SHA-256 differs from approved bytes: #{repair.fetch('staged')}"
    end
  end
  puts 'Verified two approved staged libc source repairs and unchanged originals'
end
