#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'optparse'
require 'pathname'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-ansi-source-identity.rb --source-root DIR --kernel-root DIR --manifest FILE'
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--kernel-root DIR') { |value| options[:kernel_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
end.parse!
abort 'missing --source-root, --kernel-root, or --manifest' unless
  %i[source_root kernel_root manifest].all? { |key| options[key] }
abort 'unexpected arguments' unless ARGV.empty?

options.each { |key, value| options[key] = File.expand_path(value) }
%i[source_root kernel_root].each do |key|
  abort "#{key} is not a directory: #{options.fetch(key)}" unless
    File.directory?(options.fetch(key))
  options[key] = File.realpath(options.fetch(key))
end
manifest_path = options.fetch(:manifest)
abort "manifest does not exist: #{manifest_path}" unless File.file?(manifest_path)

records = File.readlines(manifest_path, chomp: true).filter_map do |line|
  next if line.empty? || line.start_with?('#')

  fields = line.split('|', -1)
  abort "malformed ANSI source manifest line: #{line}" unless fields.length == 3
  kind, relative_path, digest = fields
  abort "unsupported ANSI source manifest kind: #{kind}" unless
    %w[makefile cfile private kernel].include?(kind)
  abort "malformed SHA-256 for #{relative_path}" unless digest.match?(/\A[0-9a-f]{64}\z/)
  abort "unsafe manifest path: #{relative_path}" if
    Pathname.new(relative_path).absolute? ||
    relative_path.split('/').any? { |part| part == '..' || part.empty? } ||
    Pathname.new(relative_path).cleanpath.to_s != relative_path

  { kind: kind, path: relative_path, sha256: digest }
end

abort 'ANSI source manifest must pin exactly one original Makefile' unless
  records.count { |record| record[:kind] == 'makefile' } == 1
abort 'ANSI source manifest must pin exactly 42 CFILES' unless
  records.count { |record| record[:kind] == 'cfile' } == 42
abort 'ANSI source manifest must pin exactly one private header' unless
  records.count { |record| record[:kind] == 'private' } == 1
abort 'ANSI source manifest must pin exactly one matching kernel header' unless
  records.count { |record| record[:kind] == 'kernel' } == 1
abort 'ANSI source manifest contains duplicate input paths' unless
  records.map { |record| [record[:kind], record[:path]] }.uniq.length == records.length

makefile = records.find { |record| record[:kind] == 'makefile' }
cfiles = records.select { |record| record[:kind] == 'cfile' }
unless cfiles.all? { |record| File.dirname(record[:path]) == File.dirname(makefile[:path]) }
  abort 'pinned CFILES do not share the original ANSI Makefile directory'
end

makefile_path = File.expand_path(makefile[:path], options.fetch(:source_root))
unless makefile_path.start_with?(options.fetch(:source_root) + File::SEPARATOR)
  abort "Makefile path escapes source root: #{makefile[:path]}"
end
abort "missing pinned input (makefile): #{makefile[:path]}" unless File.file?(makefile_path)

makefile_lines = File.readlines(makefile_path)
cfiles_start = makefile_lines.index { |line| line.match?(/\ACFILES\s*=/) }
abort 'original ANSI Makefile has no CFILES assignment' unless cfiles_start
cfiles_text = +''
index = cfiles_start
loop do
  line = makefile_lines.fetch(index)
  line = line.sub(/\ACFILES\s*=\s*/, '') if index == cfiles_start
  continued = line.match?(/\\\s*\z/)
  cfiles_text << line.sub(/\\\s*\z/, ' ')
  break unless continued
  index += 1
  abort 'unterminated original ANSI Makefile CFILES continuation' if index >= makefile_lines.length
end
makefile_cfiles = cfiles_text.split
pinned_cfiles = cfiles.map { |record| File.basename(record[:path]) }
abort 'original ANSI Makefile CFILES contains duplicate sources' unless
  makefile_cfiles.uniq.length == makefile_cfiles.length
abort 'CFILES order differs from pinned manifest' unless makefile_cfiles == pinned_cfiles

records.each do |record|
  root = record[:kind] == 'kernel' ? options.fetch(:kernel_root) : options.fetch(:source_root)
  path = File.expand_path(record[:path], root)
  unless path.start_with?(root + File::SEPARATOR)
    abort "manifest input path escapes its root: #{record[:path]}"
  end
  abort "missing pinned input (#{record[:kind]}): #{record[:path]}" unless File.file?(path)
  next if Digest::SHA256.file(path).hexdigest == record[:sha256]

  abort "#{record[:kind]} SHA-256 differs from pinned input: #{record[:path]}"
end

private_header = records.find { |record| record[:kind] == 'private' }
kernel_header = records.find { |record| record[:kind] == 'kernel' }
puts "Verified original ANSI sources: 42 CFILES, private=#{private_header[:path]}, kernel=#{kernel_header[:path]}"
