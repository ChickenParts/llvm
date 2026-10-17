#!/usr/bin/env ruby
# Inventory read-only kernel inputs; never synthesize configuration headers.
require 'json'
require 'digest'
require 'optparse'
options = {}
OptionParser.new do |p|
  p.on('--source PATH') { |v| options[:source] = v }
  p.on('--output PATH') { |v| options[:output] = v }
  p.on('--verify PATH') { |v| options[:verify] = v }
end.parse!
root = File.realpath(options.fetch(:source))
paths = Dir.glob(File.join(root, '**', '*'), File::FNM_DOTMATCH).select do |path|
  File.file?(path) && (path.match?(/\.(?:c|h|s|sa|y|l|defs|csh|sh)\z/) ||
    File.basename(path).match?(/\A(?:Makefile(?:\..*)?|MASTER(?:\..*)?|files(?:\..*)?|DEBUG|version(?:\..*)?|release)\z/))
end
identities = paths.sort.to_h do |path|
  [path.delete_prefix(root + '/'), Digest::SHA256.file(path).hexdigest]
end
if options[:verify]
  previous = JSON.parse(File.read(options.fetch(:verify))).fetch('original_inputs')
  abort 'Original kernel source inventory changed' unless identities == previous
  puts "#{identities.size} original kernel inputs retain identical bytes"
  exit
end
lists = %w[conf/files conf/files.NeXT].to_h do |name|
  entries = File.readlines(File.join(root, name)).filter_map do |line|
    tokens = line.sub(/#.*/, '').split
    next if tokens.empty?
    path = tokens.shift
    {path: path, recipe: tokens, kind: path.start_with?('OPTIONS/') ? 'configuration-option' :
      (File.file?(File.join(root, path)) ? 'present' : 'absent-or-generated')}
  end
  [name, entries]
end
report = {source_root: root, original_inputs: identities, unselected_file_lists: lists,
  warning: 'File lists include optional entries; they are not a selected RELEASE link manifest.',
  configuration_binary_present: File.file?(File.join(root, 'conf/config')),
  generated_release_present: File.file?(File.join(root, 'RELEASE/Makefile')),
  required_generators: ['original doconf/config for options, counts, ioconf and source selection',
    'original MIG recipes in kern, kernserv and nextdev',
    'target-ABI next/genassym.c for assym.s; never run as an x86 host executable',
    'original conf/newvers.sh for version information']}
File.write(options.fetch(:output), JSON.pretty_generate(report) + "\n")
puts "Inventoried #{identities.size} original inputs; file lists remain unselected"
