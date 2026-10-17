#!/usr/bin/env ruby
# Verify original-tool outputs before copying them into the external build.
require 'json'
require 'digest'
require 'fileutils'
source, generated, destination = ARGV
abort 'usage: generated-config.rb SOURCE GENERATED [DESTINATION]' unless source && generated
source = File.realpath(source)
generated = File.realpath(generated)
receipt = JSON.parse(File.read(File.join(generated, 'receipt.json')))
abort 'wrong receipt format' unless receipt.fetch('format') == 'next-original-config-grammar-v1'
inputs = receipt.fetch('inputs')
outputs = receipt.fetch('outputs')
abort 'wrong grammar input set' unless inputs.keys.sort == %w[config.l config.y]
abort 'wrong generated output set' unless outputs.keys.sort == %w[lex.yy.c y.tab.c y.tab.h]
inputs.each do |name, sha|
  abort "changed original grammar: #{name}" unless Digest::SHA256.file(File.join(source, 'src/config', name)).hexdigest == sha
end
outputs.each do |name, sha|
  abort "changed generated output: #{name}" unless Digest::SHA256.file(File.join(generated, name)).hexdigest == sha
end
if destination
  destination = File.realpath(destination)
  allowed = '/mnt/build/llvm/'
  abort 'output must be below /mnt/build/llvm' unless destination.start_with?(allowed)
  [source, generated].each do |input|
    abort 'output overlaps input' if destination == input || destination.start_with?(input + '/') || input.start_with?(destination + '/')
  end
  outputs.each_key do |name|
    abort 'generated destination is a symlink' if File.symlink?(File.join(destination, name))
  end
  outputs.each_key { |name| FileUtils.cp(File.join(generated, name), File.join(destination, name)) }
end
puts 'Original grammar and three unmodified generated outputs verified'
