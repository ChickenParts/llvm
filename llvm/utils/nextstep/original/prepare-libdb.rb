#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage the historical libdb inputs without changing any source or header byte.
require 'digest'
require 'fileutils'
require 'optparse'
require 'pathname'

CFILES = %w[
  db.c dbInit.c dbError.c dbCat.c defaults.c dbUnlink.c dbLock.c dbPrint.c
  dbData.c dbExists.c dbGlobals.c
].freeze
INPUTS = (CFILES + %w[db.h defaults.h internal.h]).freeze
STAMP = '.prepare-libdb-fingerprint'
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

def write_if_changed(path, content)
  return if File.file?(path) && File.binread(path) == content

  temporary = "#{path}.#{$$}.tmp"
  File.binwrite(temporary, content)
  File.rename(temporary, path)
ensure
  File.delete(temporary) if defined?(temporary) && temporary && File.exist?(temporary)
end

options = {}
OptionParser.new do |parser|
  parser.on('--source-dir DIR') { |value| options['source-dir'] = value }
  parser.on('--staging-dir DIR') { |value| options['staging-dir'] = value }
end.parse!
abort 'source-dir and staging-dir are required' unless
  %w[source-dir staging-dir].all? { |key| options.key?(key) }
abort 'unexpected arguments' unless ARGV.empty?

source_arg = File.expand_path(options.fetch('source-dir'))
stage_arg = File.expand_path(options.fetch('staging-dir'))
abort 'staging-dir must be absolute' unless Pathname.new(options.fetch('staging-dir')).absolute?
reject_symlink_components(source_arg, 'source')
parent_arg = File.dirname(stage_arg)
reject_symlink_components(parent_arg, 'staging parent')
abort "missing source directory: #{source_arg}" unless File.directory?(source_arg)
abort "missing staging parent directory: #{parent_arg}" unless File.directory?(parent_arg)

source_dir = File.realpath(source_arg)
stage_dir = File.join(File.realpath(parent_arg), File.basename(stage_arg))
output_root = File.realpath(OUTPUT_ROOT)
abort "staging directory must be below #{output_root}" unless inside?(stage_dir, output_root)
abort 'staging directory must not be the output root' if stage_dir == output_root
abort 'staging directory overlaps the original source tree' if
  inside?(stage_dir, source_dir) || inside?(source_dir, stage_dir)

source_files = INPUTS.to_h do |relative|
  path = File.join(source_dir, relative)
  reject_symlink_components(path, 'source input')
  abort "missing source input: #{path}" unless File.file?(path)

  [relative, File.binread(path)]
end
fingerprint = Digest::SHA256.hexdigest(
  source_files.keys.sort.map do |relative|
    "file\0#{relative}\0#{Digest::SHA256.hexdigest(source_files.fetch(relative))}\0"
  end.join
)

if File.exist?(stage_dir) || File.symlink?(stage_dir)
  abort "staging directory is a symlink: #{stage_dir}" if File.lstat(stage_dir).symlink?
  abort "staging path is not a directory: #{stage_dir}" unless File.directory?(stage_dir)
  Dir.children(stage_dir).each do |name|
    path = File.join(stage_dir, name)
    stat = File.lstat(path)
    abort "staging entry is a symlink: #{path}" if stat.symlink?
    abort "staging entry is not a regular file: #{path}" unless stat.file?
  end
end

stage_matches = File.directory?(stage_dir) &&
                Dir.children(stage_dir).sort == (INPUTS + [STAMP]).sort &&
                File.read(File.join(stage_dir, STAMP)).strip == fingerprint &&
                source_files.all? do |relative, content|
                  File.binread(File.join(stage_dir, relative)) == content
                end
exit 0 if stage_matches

FileUtils.mkdir_p(stage_dir)
source_files.each do |relative, content|
  write_if_changed(File.join(stage_dir, relative), content)
end
(Dir.children(stage_dir) - INPUTS - [STAMP]).each do |name|
  File.delete(File.join(stage_dir, name))
end
write_if_changed(File.join(stage_dir, STAMP), "#{fingerprint}\n")
puts "Staged #{INPUTS.length} original libdb inputs byte-for-byte in #{stage_dir}"
