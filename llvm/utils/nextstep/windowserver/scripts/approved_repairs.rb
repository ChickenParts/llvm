#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'optparse'

REPAIRS = {
  'cacheimpl' => ['a5fbee8aa18cb77875f1e7fd336ab72ea3cc719f60c20f0d7a5235cdbd1e6d14', 'eff42bad4c3fa66f56bae9f55a90dd5a87a7e772e51988c33f94867940b48de3', '0fc588b14aa4bd1980f96bd3f76239ab40393ce4fe05cf93d411398dc97fabfe', { "\tDisposeEntry(displaced);\n" => "\tDisposeEntry(cache, displaced);\n", "      FreeHdr(cache->tooBig);\n" => "      FreeHdr(cache, cache->tooBig);\n" }],
  'fontshow' => ['6ff1da03ceb06efa8c80794ea3b18b6322ee23b543f88fa7eaf4ab8edc0e75ee', '3bb1d48e43621ce43987f7ff100c0de321f92464bf2e84b4ce5beed83da630be', '80870959728fb178331e3e04796b4b331f4027523487301aca71b048f61cf8d1', { "    pcn, &args->name, &args->nameLength, &args->font, &args->matrix);\n" => "    pcn, &args->name, &args->nameLength, &args->font, args->matrix);\n" }]
}.freeze
options = {}
OptionParser.new do |p|
  p.on('--source-root DIR') { |v| options[:source] = v }
  p.on('--output-dir DIR') { |v| options[:output] = v }
  p.on('--profile NAME') { |v| options[:profile] = v }
  p.on('--stage') { abort 'multiple modes' if options[:mode]; options[:mode] = :stage }
  p.on('--verify') { abort 'multiple modes' if options[:mode]; options[:mode] = :verify }
end.parse!
abort 'missing options or unexpected arguments' unless ARGV.empty? && %i[source output profile mode].all? { |k| options[k] }
profile = options.fetch(:profile)
original_hash, patch_hash, result_hash, replacements = REPAIRS.fetch(profile) { abort 'unknown approved repair profile' }
source_root = File.realpath(options.fetch(:source))
output = File.expand_path(options.fetch(:output))
inside = ->(a, b) { a == b || a.start_with?(b + '/') }
abort 'output overlaps original source' if inside.call(output, source_root) || inside.call(source_root, output)
project_root = File.realpath(File.join(__dir__, '..'))
abort 'output overlaps repair inputs' if inside.call(output, project_root) || inside.call(project_root, output)
allowed_root = File.realpath('/mnt/build/llvm')
abort 'output must be a dedicated directory below /mnt/build/llvm' unless inside.call(output, allowed_root) && output != allowed_root
cursor = '/'
output.split('/').reject(&:empty?).each do |part|
  cursor = File.join(cursor, part)
  abort "symlink in output: #{cursor}" if File.symlink?(cursor)
end
source = File.realpath(File.join(source_root, 'fonts', "#{profile}.c"))
abort 'source escapes original root' unless inside.call(source, source_root) && File.file?(source)
original = File.binread(source)
abort 'original SHA-256 mismatch' unless Digest::SHA256.hexdigest(original) == original_hash
patch = File.join(__dir__, '..', 'approved-repairs', "#{profile}.patch")
abort 'patch SHA-256 mismatch' unless Digest::SHA256.file(patch).hexdigest == patch_hash
result = original.dup
replacements.each do |before, after|
  abort 'repair context mismatch' unless result.scan(before).length == 1
  result = result.sub(before, after)
end
abort 'derived SHA-256 mismatch' unless Digest::SHA256.hexdigest(result) == result_hash
if File.directory?(output)
  unexpected = Dir.children(output) - %w[cacheimpl.c fontshow.c]
  abort "unexpected derived output: #{unexpected.join(', ')}" unless unexpected.empty?
  Dir.children(output).each do |name|
    existing = File.join(output, name)
    expected = REPAIRS.fetch(name.delete_suffix('.c'))[2]
    unless !File.symlink?(existing) && File.file?(existing) && Digest::SHA256.file(existing).hexdigest == expected
      abort "existing derived output mismatch: #{name}"
    end
  end
end
path = File.join(output, "#{profile}.c")
abort 'output is symlink' if File.symlink?(path)
if options[:mode] == :stage
  FileUtils.mkdir_p(output)
  if File.exist?(path)
    abort 'existing derived file mismatch' unless File.file?(path) && Digest::SHA256.file(path).hexdigest == result_hash
  else
    File.binwrite(path, result)
  end
else
  abort 'derived file mismatch' unless File.file?(path) && Digest::SHA256.file(path).hexdigest == result_hash
end
puts "#{profile}: #{options[:mode]} verified #{result_hash}"
