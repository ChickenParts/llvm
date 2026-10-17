#!/usr/bin/env ruby
# Verify target-executed original genassym output before copying it unchanged.
require 'json'
require 'digest'
require 'fileutils'
require 'shellwords'
source, generated, generator, depfile, release_receipt, destination = ARGV
abort 'usage: generated-assym.rb SOURCE GENERATED GENERATOR DEPFILE RELEASE_RECEIPT [DESTINATION]' unless release_receipt
source = File.realpath(source)
generated = File.realpath(generated)
r = JSON.parse(File.read(File.join(generated, 'receipt.json')))
abort 'wrong assym receipt format' unless r.fetch('format') == 'next-original-assym-v1'
sha = ->(p) { Digest::SHA256.file(p).hexdigest }
abort 'changed genassym executable' unless sha.call(generator) == r.fetch('generator_sha256')
abort 'changed RELEASE receipt' unless sha.call(release_receipt) == r.fetch('release_receipt_sha256')
required = %w[next/genassym.c conf/Makefile.template conf/Makefile.NeXT]
abort 'wrong assym original recipe set' unless r.fetch('original_recipe_inputs').keys.sort == required.sort
r.fetch('original_recipe_inputs').each do |name, hash|
  abort "changed original assym recipe: #{name}" unless sha.call(File.join(source, name)) == hash
end
inputs = r.fetch('compile_inputs')
abort 'missing genassym compile input' unless inputs.key?(File.join(source, 'next/genassym.c'))
dependencies = Shellwords.split(File.read(depfile).gsub(/\\\r?\n/, ' ').split(':', 2).fetch(1))
abort 'genassym compile dependency set changed' unless inputs.keys.sort == dependencies.uniq.sort
inputs.each do |path, hash|
  abort "changed genassym compile input: #{path}" unless sha.call(path) == hash
end
abort 'assym generation or repeat comparison failed' unless r.fetch('execution_status') == [0, 0, 0]
outputs = r.fetch('outputs')
abort 'wrong assym output set' unless outputs.keys.sort == %w[assym-repeat.s assym.s]
outputs.each do |name, hash|
  path = File.join(generated, name)
  abort 'assym output escapes generated root' unless File.realpath(path).start_with?(generated + '/')
  abort "changed generated assym output: #{name}" unless sha.call(path) == hash
end
abort 'assym repeat differs' unless outputs.fetch('assym.s') == outputs.fetch('assym-repeat.s')
if destination
  parent = File.realpath(File.dirname(destination))
  destination = File.join(parent, File.basename(destination))
  abort 'assym output must be below /mnt/build/llvm' unless destination.start_with?('/mnt/build/llvm/')
  [source, generated].each do |input|
    abort 'assym destination overlaps input' if destination == input || destination.start_with?(input + '/')
  end
  abort 'assym destination is a symlink' if File.symlink?(destination)
  FileUtils.cp(File.join(generated, 'assym.s'), destination)
end
puts 'Original target genassym inputs and two identical unmodified outputs verified'
