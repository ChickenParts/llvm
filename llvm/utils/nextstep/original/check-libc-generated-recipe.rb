#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Verify generated libc group source expansion and ordered C archive ownership.
require 'digest'
require 'open3'
require 'optparse'
require 'pathname'

def fail(message)
  abort message
end

def load_manifest(path)
  records = {}
  File.readlines(path, chomp: true).each do |line|
    next if line.empty? || line.start_with?('#')
    group, sha, expanded = line.split('|', 3)
    fail "invalid generated libc recipe entry: #{line.inspect}" unless
      group&.match?(/\A[A-Za-z0-9_.-]+\z/) &&
      sha&.match?(/\A[0-9a-f]{64}\z/) && expanded
    cfiles = expanded.split
    fail "empty generated libc CFILES manifest: #{group}" if cfiles.empty?
    fail "invalid C source in generated recipe for #{group}" unless
      cfiles.all? { |name| name.match?(/\A[A-Za-z0-9_]+\.c\z/) }
    fail "duplicate generated libc recipe: #{group}" if records.key?(group)
    records[group] = { sha: sha, cfiles: cfiles }
  end
  records
end

def make_assignments(path)
  lines = File.binread(path).lines
  values = {}
  index = 0
  while index < lines.length
    match = lines[index].chomp.match(/\A([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)\z/)
    unless match
      index += 1
      next
    end
    name, value = match.captures
    chunks = [value.sub(/\\\s*\z/, ' ')]
    while value.match?(/\\\s*\z/)
      index += 1
      fail "#{path}: unterminated #{name} assignment" if index >= lines.length
      value = lines[index].chomp
      chunks << value.sub(/\\\s*\z/, ' ')
    end
    values[name] = chunks.join
    index += 1
  end
  values
end

def expand(value, assignments, stack = [])
  value.gsub(/\$\(([A-Za-z_][A-Za-z0-9_]*)\)/) do
    name = Regexp.last_match(1)
    fail "recursive or unresolved Make variable #{name}" if stack.include?(name) || !assignments.key?(name)
    expand(assignments.fetch(name), assignments, stack + [name])
  end
end

options = {}
OptionParser.new do |parser|
  parser.on('--libc-root DIR') { |value| options[:libc_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--group NAME') { |value| options[:group] = value }
  parser.on('--cmake-cfiles LIST') { |value| options[:cmake_cfiles] = value }
  parser.on('--ar FILE') { |value| options[:ar] = value }
  parser.on('--archive FILE') { |value| options[:archive] = value }
end.parse!
fail 'missing required generated libc recipe options' unless
  %i[libc_root manifest group cmake_cfiles].all? { |key| options.key?(key) }
fail '--ar and --archive must be supplied together' unless options.key?(:ar) == options.key?(:archive)
fail 'unexpected arguments' unless ARGV.empty?
%i[libc_root manifest ar archive].each do |key|
  next unless options.key?(key)
  fail "#{key} path must be absolute" unless Pathname.new(options.fetch(key)).absolute?
  exists = key == :libc_root ? File.directory?(options.fetch(key)) : File.file?(options.fetch(key))
  fail "missing #{key}: #{options.fetch(key)}" unless exists
end

record = load_manifest(options.fetch(:manifest)).fetch(options.fetch(:group)) do
  fail "generated libc recipe is not pinned: #{options.fetch(:group)}"
end
makefile = File.join(options.fetch(:libc_root), options.fetch(:group), 'Makefile')
fail "missing original libc Makefile: #{makefile}" unless File.file?(makefile)
actual_sha = Digest::SHA256.file(makefile).hexdigest
fail "#{options.fetch(:group)} Makefile SHA-256 differs from pinned generated recipe" unless
  actual_sha == record.fetch(:sha)
assignments = make_assignments(makefile)
fail "#{makefile} must have exactly one CFILES assignment" unless
  File.binread(makefile).scan(/^CFILES\s*=/).length == 1
actual_cfiles = expand(assignments.fetch('CFILES'), assignments).split
unless actual_cfiles == record.fetch(:cfiles)
  fail "#{options.fetch(:group)} CFILES differ from pinned expanded recipe: expected=#{record.fetch(:cfiles).inspect} actual=#{actual_cfiles.inspect}"
end
expected_unique = record.fetch(:cfiles).uniq
cmake_cfiles = options.fetch(:cmake_cfiles).split
fail "#{options.fetch(:group)} CMake C source order differs from the original Makefile" unless
  cmake_cfiles == expected_unique

if options.key?(:archive)
  stdout, stderr, status = Open3.capture3(options.fetch(:ar), 't', options.fetch(:archive))
  fail "llvm-ar could not list generated libc archive: #{stderr}#{stdout}" unless status.success?
  members = stdout.lines.map(&:strip).reject(&:empty?)
  expected_members = expected_unique.map { |source| "#{source}.obj" }
  fail "#{options.fetch(:group)} generated archive members differ from original CFILES order (expected=#{expected_members.join(',')} actual=#{members.join(',')})" unless
    members == expected_members
end

puts "Verified original libc/#{options.fetch(:group)} generated recipe: expanded=#{actual_cfiles.length} unique=#{expected_unique.length}"
