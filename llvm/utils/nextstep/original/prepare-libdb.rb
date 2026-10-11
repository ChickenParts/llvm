#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage only the historical libdb archive inputs used by next_libdb.
require 'digest'
require 'fileutils'
require 'open3'
require 'optparse'
require 'pathname'
require 'tmpdir'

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

def check_stage_entries(path)
  return unless File.exist?(path) || File.symlink?(path)
  abort "staging directory is a symlink: #{path}" if File.lstat(path).symlink?
  abort "staging path is not a directory: #{path}" unless File.directory?(path)
  Dir.children(path).each do |name|
    entry = File.join(path, name)
    stat = File.lstat(entry)
    abort "staging entry is a symlink: #{entry}" if stat.symlink?
    abort "unexpected non-file staging entry: #{entry}" unless stat.file?
  end
end

options = {}
OptionParser.new do |parser|
  parser.on('--source-dir DIR') { |value| options['source-dir'] = value }
  parser.on('--staging-dir DIR') { |value| options['staging-dir'] = value }
  parser.on('--patch FILE') { |value| options['patch'] = value }
  parser.on('--patch-tool FILE') { |value| options['patch-tool'] = value }
end.parse!
abort 'source-dir, staging-dir, patch and patch-tool are required' unless
  %w[source-dir staging-dir patch patch-tool].all? { |key| options.key?(key) }
abort 'unexpected arguments' unless ARGV.empty?

source_arg = File.expand_path(options.fetch('source-dir'))
patch_arg = File.expand_path(options.fetch('patch'))
stage_arg = File.expand_path(options.fetch('staging-dir'))
abort 'staging-dir must be absolute' unless Pathname.new(options.fetch('staging-dir')).absolute?

reject_symlink_components(source_arg, 'source')
reject_symlink_components(patch_arg, 'patch')
parent_arg = File.dirname(stage_arg)
reject_symlink_components(parent_arg, 'staging parent')
abort "missing source directory: #{source_arg}" unless File.directory?(source_arg)
abort "missing patch file: #{patch_arg}" unless File.file?(patch_arg)
abort "missing staging parent directory: #{parent_arg}" unless File.directory?(parent_arg)

source_dir = File.realpath(source_arg)
patch_file = File.realpath(patch_arg)
stage_dir = File.join(File.realpath(parent_arg), File.basename(stage_arg))
output_root = File.realpath(OUTPUT_ROOT)
abort "staging directory must be below #{output_root}" unless inside?(stage_dir, output_root)
abort 'staging directory must not be the output root' if stage_dir == output_root
abort 'staging directory overlaps the original source tree' if
  inside?(stage_dir, source_dir) || inside?(source_dir, stage_dir)
abort 'staging directory overlaps the compatibility patch' if inside?(patch_file, stage_dir)
check_stage_entries(stage_dir)

source_files = {}
INPUTS.each do |relative|
  path = File.join(source_dir, relative)
  reject_symlink_components(path, 'source input')
  abort "missing source input: #{path}" unless File.file?(path)
  source_files[relative] = File.binread(path)
end

patch_text = File.binread(patch_file)
patch_headers = patch_text.lines.select { |line| line.start_with?('--- ', '+++ ') }
unless patch_headers == [
  "--- a/db.c\n", "+++ b/db.c\n",
  "--- a/internal.h\n", "+++ b/internal.h\n"
]
  abort 'compatibility patch must edit only a/db.c and b/db.c, then a/internal.h and b/internal.h'
end

def expected_internal_header(original)
  lines = original.lines
  set_indices = lines.each_index.select { |index| lines[index].start_with?('#define _dbSetLen(x,y)') }
  get_indices = lines.each_index.select { |index| lines[index].start_with?('#define _dbGetLen(y,x)') }
  abort 'expected exactly one historical _dbSetLen definition' unless set_indices.length == 1
  abort 'expected exactly one historical _dbGetLen definition' unless get_indices.length == 1
  set_index = set_indices.first
  get_index = get_indices.first
  abort 'unexpected _dbSetLen assignment' unless
    lines[set_index].include?('*((u_short *) (x)) = ((u_short) y)')
  abort 'unexpected _dbGetLen assignment' unless
    lines[get_index].include?('(((u_short) (y)) = *((u_short *) (x))')
  [set_index + 1, get_index + 1].each do |index|
    abort 'unexpected historical length pointer cast' unless
      lines[index].match?(/\A\s+\(\(u_char \*\) \(x\)\) \+= SS\)\s*\z/)
  end
  abort 'unexpected _dbSetLen continuation' unless lines[set_index].end_with?("\\\n")
  abort 'unexpected _dbGetLen continuation' unless lines[get_index].end_with?("\\\n")

  lines[set_index + 1] = lines[set_index + 1].sub('((u_char *) (x)) += SS', '(x) += SS')
  lines[get_index] = lines[get_index].sub('(((u_short) (y)) =', '((y) =')
  lines[get_index + 1] = lines[get_index + 1].sub('((u_char *) (x)) += SS', '(x) += SS')
  lines.join
end

def expected_db_source(original)
  old_accumulator = "\tregister long lo = 0L;\n"
  new_accumulator = "\tregister unsigned long lo = 0UL;\n"
  abort 'expected exactly one historical signed libdb hash accumulator' unless
    original.scan(old_accumulator).length == 1

  updated = original.sub(old_accumulator, new_accumulator)
  old_loop = "\tregister unsigned long lo = 0UL;\n\t\n\tfor(i = d->k.n - 1; i >= 0; i--)"
  new_loop = "\tregister unsigned long lo = 0UL;\n\n\tif (depth == 0)\n\t\treturn 0;\n\n\tfor(i = d->k.n - 1; i >= 0; i--)"
  abort 'expected exactly one historical libdb hash loop entry' unless
    updated.scan(old_loop).length == 1

  updated.sub(old_loop, new_loop)
end

expected_files = source_files.dup
expected_files['internal.h'] = expected_internal_header(source_files.fetch('internal.h'))
expected_files['db.c'] = expected_db_source(source_files.fetch('db.c'))
inputs_digest = Digest::SHA256.new
source_files.keys.sort.each do |relative|
  inputs_digest.update("file\0#{relative}\0")
  inputs_digest.update(Digest::SHA256.hexdigest(source_files.fetch(relative)))
  inputs_digest.update("\0")
end
inputs_digest.update("patch\0#{Digest::SHA256.hexdigest(patch_text)}\0")
fingerprint = inputs_digest.hexdigest

stage_matches = false
if File.directory?(stage_dir)
  expected_names = (expected_files.keys + [STAMP]).sort
  stage_matches = Dir.children(stage_dir).sort == expected_names &&
    File.read(File.join(stage_dir, STAMP)).strip == fingerprint &&
    expected_files.all? do |relative, content|
      Digest::SHA256.file(File.join(stage_dir, relative)).hexdigest == Digest::SHA256.hexdigest(content)
    end
end
exit 0 if stage_matches

patch_tool = File.realpath(options.fetch('patch-tool'))
abort "patch tool is not executable: #{patch_tool}" unless File.executable?(patch_tool)
Dir.mktmpdir('libdb-25-compat-', File.realpath(parent_arg)) do |temporary_dir|
  source_files.each do |relative, content|
    File.binwrite(File.join(temporary_dir, relative), content)
  end
  output, status = Open3.capture2e(
    patch_tool, '--batch', '--forward', '-p1', '-d', temporary_dir,
    '--input', patch_file
  )
  unless status.success?
    warn "libdb compatibility patch failed:\n#{output}"
    exit 1
  end
  expected_files.each do |relative, content|
    path = File.join(temporary_dir, relative)
    abort "patch produced an unexpected file set at #{relative}" unless File.file?(path)
    abort "patch changed unexpected bytes in #{relative}" unless File.binread(path) == content
  end
  abort 'patch created unexpected files' unless Dir.children(temporary_dir).sort == expected_files.keys.sort

  FileUtils.mkdir_p(stage_dir)
  check_stage_entries(stage_dir)
  expected_files.each do |relative, content|
    destination = File.join(stage_dir, relative)
    next if File.file?(destination) && File.binread(destination) == content
    temporary_destination = File.join(stage_dir, ".#{relative}.#{$$}.tmp")
    FileUtils.copy_file(File.join(temporary_dir, relative), temporary_destination)
    File.rename(temporary_destination, destination)
  end
  Dir.children(stage_dir).each do |name|
    next if expected_files.key?(name) || name == STAMP
    File.delete(File.join(stage_dir, name))
  end
  stamp_temporary = File.join(stage_dir, ".#{STAMP}.#{$$}.tmp")
  File.write(stamp_temporary, "#{fingerprint}\n")
  File.rename(stamp_temporary, File.join(stage_dir, STAMP))
end
