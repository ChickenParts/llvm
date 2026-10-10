#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'open3'
require 'optparse'
require 'pathname'

def load_manifest(path)
  records = {}
  File.readlines(path, chomp: true).each do |line|
    next if line.empty? || line.start_with?('#')

    group, sha256, files = line.split('|', 3)
    abort "invalid static libc C recipe manifest line: #{line.inspect}" unless
      group&.match?(/\A[A-Za-z0-9_.-]+\z/) &&
      sha256&.match?(/\A[0-9a-f]{64}\z/) && files
    cfiles = files.split
    abort "empty or duplicate CFILES in manifest for #{group}" if
      cfiles.empty? || cfiles.uniq != cfiles
    abort "invalid C source in manifest for #{group}" unless
      cfiles.all? { |source| source.match?(/\A[A-Za-z0-9_]+\.c\z/) }
    abort "duplicate static libc C recipe for #{group}" if records.key?(group)

    records[group] = { sha256: sha256, cfiles: cfiles }
  end
  abort 'static libc C recipe manifest is empty' if records.empty?

  records
end

def makefile_cfiles(path)
  lines = File.binread(path).lines
  assignments = lines.each_index.select { |index| lines[index].match?(/\ACFILES\s*=/) }
  abort "#{path}: expected one CFILES assignment, found #{assignments.length}" unless
    assignments.length == 1

  first = assignments.fetch(0)
  text = +''
  index = first
  loop do
    line = lines.fetch(index)
    line = line.sub(/\ACFILES\s*=\s*/, '') if index == first
    continued = line.match?(/\\\s*\z/)
    text << line.sub(/\\\s*\z/, ' ')
    break unless continued

    index += 1
    abort "#{path}: unterminated CFILES continuation" if index >= lines.length
  end
  cfiles = text.split
  abort "#{path}: duplicate CFILES entries" unless cfiles.uniq == cfiles

  cfiles
end

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-static-recipe.rb --libc-root DIR --manifest FILE --group NAME [options]'
  parser.on('--libc-root DIR') { |value| options[:libc_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--group NAME') { |value| options[:group] = value }
  parser.on('--cmake-cfiles LIST') { |value| options[:cmake_cfiles] = value }
  parser.on('--ar PATH') { |value| options[:ar] = value }
  parser.on('--archive PATH') { |value| options[:archive] = value }
end.parse!

required = %i[libc_root manifest group]
abort 'missing required option' unless required.all? { |key| options.key?(key) }
abort 'unexpected arguments' unless ARGV.empty?
abort '--ar and --archive must be supplied together' unless
  options.key?(:ar) == options.key?(:archive)
%i[libc_root manifest ar archive].each do |key|
  next unless options.key?(key)
  abort "#{key} path must be absolute" unless Pathname.new(options.fetch(key)).absolute?
  path_exists = key == :libc_root ? File.directory?(options.fetch(key)) : File.file?(options.fetch(key))
  abort "missing #{key}: #{options.fetch(key)}" unless path_exists
end

record = load_manifest(options.fetch(:manifest)).fetch(options.fetch(:group)) do
  abort "group #{options.fetch(:group)} is absent from the static libc C recipe manifest"
end
makefile = File.join(options.fetch(:libc_root), options.fetch(:group), 'Makefile')
abort "missing original Makefile: #{makefile}" unless File.file?(makefile)
actual_sha = Digest::SHA256.file(makefile).hexdigest
abort "#{options.fetch(:group)} Makefile SHA-256 differs from pinned recipe" unless
  actual_sha == record.fetch(:sha256)

actual_cfiles = makefile_cfiles(makefile)
unless actual_cfiles == record.fetch(:cfiles)
  abort "#{options.fetch(:group)} CFILES differ from pinned ordered recipe"
end
if options.key?(:cmake_cfiles)
  cmake_cfiles = options.fetch(:cmake_cfiles).split
  unless cmake_cfiles == record.fetch(:cfiles)
    abort "#{options.fetch(:group)} CMake source list differs from original CFILES"
  end
end

if options.key?(:archive)
  stdout, stderr, status = Open3.capture3(options.fetch(:ar), 't', options.fetch(:archive))
  abort "llvm-ar could not list #{options.fetch(:group)} archive: #{stderr}#{stdout}" unless
    status.success?
  members = stdout.lines.map(&:strip).reject(&:empty?)
  expected_members = record.fetch(:cfiles).map { |source| "#{source}.obj" }
  unless members == expected_members
    abort "#{options.fetch(:group)} archive members differ from ordered CFILES (expected=#{expected_members.join(',')} actual=#{members.join(',')})"
  end
end

puts "Verified original libc/#{options.fetch(:group)}: units=#{record.fetch(:cfiles).length} ordered CFILES match"
