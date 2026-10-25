#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'optparse'

options = {}
OptionParser.new do |parser|
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--staging-dir DIR') { |value| options[:staging_dir] = value }
end.parse!
abort 'missing source root or libdb manifest' unless
  %i[source_root manifest].all? { |key| options[key] }

source_root = File.expand_path(options.fetch(:source_root))
manifest_path = File.expand_path(options.fetch(:manifest))
staging_dir = File.expand_path(options[:staging_dir]) if options[:staging_dir]
abort "source root does not exist: #{source_root}" unless
  File.directory?(source_root)
abort "manifest does not exist: #{manifest_path}" unless
  File.file?(manifest_path)

rows = File.readlines(manifest_path, chomp: true).filter_map do |line|
  next if line.empty? || line.start_with?('#')

  fields = line.split('|', -1)
  abort "malformed manifest row: #{line}" unless fields.length == 3
  kind, relative_path, digest = fields
  unless %w[makefile cfile private public].include?(kind) &&
         relative_path.match?(/\A[a-zA-Z0-9_.\/-]+\z/) &&
         !relative_path.start_with?('/') &&
         relative_path.split('/').none? { |part| part == '..' || part == '.' } &&
         digest.match?(/\A[0-9a-f]{64}\z/)
    abort "invalid manifest row: #{line}"
  end
  [kind, relative_path, digest]
end

makefiles = rows.select { |kind, _path, _digest| kind == 'makefile' }
cfiles = rows.select { |kind, _path, _digest| kind == 'cfile' }
private_headers = rows.select { |kind, _path, _digest| kind == 'private' }
public_headers = rows.select { |kind, _path, _digest| kind == 'public' }
unless makefiles.length == 1 && cfiles.length == 11 &&
       private_headers.length == 1 && public_headers.length == 2 &&
       rows.length == 15
  abort 'manifest must pin one Makefile, eleven CFILES, one private header, and two public headers'
end
unless rows.map { |_kind, path, _digest| path }.uniq.length == rows.length
  abort 'manifest contains duplicate paths'
end

makefile_path = makefiles.first[1]
makefile = File.join(source_root, makefile_path)
unless File.file?(makefile)
  abort "missing pinned input #{makefile_path}"
end

recipe_cfiles = begin
  lines = File.readlines(makefile)
  index = lines.index { |line| line.match?(/^\s*CFILES\s*=/) }
  abort "missing CFILES assignment in #{makefile_path}" unless index

  assignment = +''
  loop do
    line = lines.fetch(index)
    index += 1
    continued = line.sub!(/\\\s*\r?\n\z/, '')
    assignment << ' ' << line.sub(/^\s*CFILES\s*=\s*/, '')
    break unless continued
    abort "unterminated CFILES assignment in #{makefile_path}" if index >= lines.length
  end
  assignment.split
end
manifest_cfiles = cfiles.map do |_kind, path, _digest|
  directory = File.dirname(path)
  directory == 'libdb-25' ? File.basename(path) : path
end
unless recipe_cfiles == manifest_cfiles
  abort "CFILES order differs from pinned manifest: recipe=#{recipe_cfiles.inspect} manifest=#{manifest_cfiles.inspect}"
end

rows.each do |_kind, relative_path, expected_digest|
  path = File.join(source_root, relative_path)
  unless File.file?(path)
    abort "missing pinned input #{relative_path}"
  end
  actual_digest = Digest::SHA256.file(path).hexdigest
  next if actual_digest == expected_digest

  abort "SHA-256 differs for #{relative_path}: expected #{expected_digest}, got #{actual_digest}"
end

puts 'Verified original libdb sources: 11 CFILES, Makefile, internal.h, db.h, defaults.h'

if staging_dir
  abort "staging directory does not exist: #{staging_dir}" unless
    File.directory?(staging_dir) && !File.symlink?(staging_dir)

  staged_rows = rows.reject { |kind, _path, _digest| kind == 'makefile' }
  unless staged_rows.length == 14
    abort "manifest must contain fourteen staged C/header inputs, got #{staged_rows.length}"
  end
  staged_names = staged_rows.map { |_kind, path, _digest| File.basename(path) }
  unless staged_names.uniq.length == staged_names.length
    abort 'manifest has duplicate staged input basenames'
  end

  staged_rows.each do |_kind, relative_path, expected_digest|
    staged_name = File.basename(relative_path)
    staged_path = File.join(staging_dir, staged_name)
    if File.symlink?(staged_path)
      abort "staged input is a symlink: #{staged_name}"
    end
    unless File.file?(staged_path)
      abort "missing staged pinned input #{staged_name}"
    end

    actual_digest = Digest::SHA256.file(staged_path).hexdigest
    next if actual_digest == expected_digest

    abort "SHA-256 differs for staged input #{staged_name}: expected #{expected_digest}, got #{actual_digest}"
  end

  puts 'Verified staged libdb inputs: 14 (11 CFILES, internal.h, db.h, defaults.h)'
end
