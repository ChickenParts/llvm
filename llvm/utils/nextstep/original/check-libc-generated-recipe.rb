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

def load_input_manifest(path)
  records = []
  File.readlines(path, chomp: true).each_with_index do |line, index|
    next if line.empty? || line.start_with?('#')
    fields = line.split('|', -1)
    fail "invalid generated libc input pin at line #{index + 1}" unless fields.length == 3
    kind, relative, sha = fields
    fail "unknown generated libc input kind #{kind.inspect} at line #{index + 1}" unless
      %w[mach sdk source].include?(kind)
    fail "invalid generated libc input path at line #{index + 1}" unless
      !Pathname.new(relative).absolute? && !relative.split('/').include?('..') && !relative.empty?
    fail "invalid SHA-256 for generated libc input #{relative}" unless sha.match?(/\A[0-9a-f]{64}\z/)
    records << { kind: kind, path: relative, sha: sha }
  end
  records
end

def verify_pinned_file(root, relative, expected_sha, label)
  path = File.join(root, relative)
  fail "missing pinned #{label}: #{path}" unless File.file?(path)
  actual_sha = Digest::SHA256.file(path).hexdigest
  fail "#{label} SHA-256 differs from pinned input: #{relative}" unless actual_sha == expected_sha
  path
end

def verify_original_generator_recipes(options)
  source_root = options.fetch(:source_root)
  sysroot = options.fetch(:sysroot)
  recipe_manifest = options.fetch(:recipe_manifest)
  input_manifest = options.fetch(:input_manifest)
  [source_root, sysroot].each do |path|
    fail "source/input root path must be absolute: #{path}" unless Pathname.new(path).absolute?
    fail "source/input root must be a directory: #{path}" unless File.directory?(path)
  end
  [recipe_manifest, input_manifest].each do |path|
    fail "manifest path must be absolute: #{path}" unless Pathname.new(path).absolute?
    fail "missing manifest: #{path}" unless File.file?(path)
  end

  recipes = load_manifest(recipe_manifest)
  fail 'generated recipe manifest must pin exactly mach and netinfo' unless
    recipes.keys.sort == %w[mach netinfo]
  recipes.each do |group, record|
    makefile = File.join(source_root, 'libc-34.1', 'libc', group, 'Makefile')
    actual_sha = Digest::SHA256.file(makefile).hexdigest if File.file?(makefile)
    fail "missing original libc Makefile: #{makefile}" unless actual_sha
    fail "#{group} Makefile SHA-256 differs from pinned generated recipe" unless
      actual_sha == record.fetch(:sha)
    assignments = make_assignments(makefile)
    fail "#{makefile} must have exactly one CFILES assignment" unless
      File.binread(makefile).scan(/^CFILES\s*=/).length == 1
    actual_cfiles = expand(assignments.fetch('CFILES'), assignments).split
    fail "#{group} CFILES differ from pinned expanded recipe" unless
      actual_cfiles == record.fetch(:cfiles)
  end

  inputs = load_input_manifest(input_manifest)
  source_inputs = inputs.select { |entry| entry.fetch(:kind) == 'source' }
  sdk_inputs = inputs.select { |entry| entry.fetch(:kind) == 'sdk' }
  source_inputs.each do |entry|
    verify_pinned_file(source_root, entry.fetch(:path), entry.fetch(:sha), 'original source input')
  end
  sdk_inputs.each do |entry|
    verify_pinned_file(sysroot, entry.fetch(:path), entry.fetch(:sha), 'original SDK input')
  end

  makefiles = source_inputs.select { |entry| entry.fetch(:path).end_with?('/Makefile') }
  required_makefiles = %w[
    libc-34.1/libc/mach/Makefile
    libc-34.1/libc/netinfo/Makefile
    libc-34.1/usr.include/Makefile
    sgcmds-18/usr.bin/mig/Makefile
    sgcmds-18/usr.bin/rpcgen/Makefile
  ]
  missing_makefiles = required_makefiles - makefiles.map { |entry| entry.fetch(:path) }
  fail "generator invocation Makefile pins are incomplete: #{missing_makefiles.join(', ')}" unless
    missing_makefiles.empty?

  mach = File.binread(File.join(source_root, required_makefiles[0]))
  netinfo = File.binread(File.join(source_root, required_makefiles[1]))
  includes = File.binread(File.join(source_root, required_makefiles[2]))
  fail 'pinned Mach Makefile no longer records its make interface generation rule' unless
    mach.include?('make interface TOFILE=$$CWD/$@ FROMFILE=$@')
  fail 'pinned NetInfo Makefile no longer records the original rpcgen and mig rules' unless
    netinfo.include?('$(RPCGEN) -c $? -o $@') &&
      netinfo.include?('$(RPCGEN) -l $? |') && netinfo.include?('mig $?')
  fail 'pinned include Makefile no longer records the original MIG invocation' unless
    includes.include?('mig -q mach.defs -I.') && includes.include?('$(DOMIG)')

  puts "Verified original generator recipes: mach, netinfo, usr.include; " \
       "source inputs=#{source_inputs.length}, SDK inputs=#{sdk_inputs.length}; " \
       "invocations remain pinned as " \
       'Makefile recipes (rpcgen, mig, make interface)'

  if options[:require_original_generators]
    fail 'original rpcgen and mig executables are not pinned or provisioned; generation is unavailable and no generated consumer files were produced'
  end
end

options = {}
OptionParser.new do |parser|
  parser.on('--verify-original-generator-recipes') { options[:verify_original_generator_recipes] = true }
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
  parser.on('--recipe-manifest FILE') { |value| options[:recipe_manifest] = value }
  parser.on('--input-manifest FILE') { |value| options[:input_manifest] = value }
  parser.on('--require-original-generators') { options[:require_original_generators] = true }
  parser.on('--libc-root DIR') { |value| options[:libc_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--group NAME') { |value| options[:group] = value }
  parser.on('--cmake-cfiles LIST') { |value| options[:cmake_cfiles] = value }
  parser.on('--ar FILE') { |value| options[:ar] = value }
  parser.on('--archive FILE') { |value| options[:archive] = value }
end.parse!
if options[:verify_original_generator_recipes]
  fail 'unexpected arguments' unless ARGV.empty?
  verify_original_generator_recipes(options)
  exit 0
end
fail '--require-original-generators requires --verify-original-generator-recipes' if
  options[:require_original_generators]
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
