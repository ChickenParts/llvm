#!/usr/bin/env ruby
require 'json'
require 'digest'
receipt_path, source, headers = ARGV
abort 'usage: mig-tool-inventory.rb RECEIPT SOURCE ORIGINAL_LIBC_HEADERS' unless headers
roots = { 'mig' => File.realpath(source), 'libc_headers' => File.realpath(headers) }
inputs = roots.to_h do |label, root|
  paths = Dir.glob(File.join(root, '**', '*')).select do |path|
    File.file?(path) && (path.match?(/\.(?:c|h|y|l|mk)\z/) || File.basename(path) == 'Makefile')
  end
  [label, paths.sort.to_h { |p| [p.delete_prefix(root + '/'), Digest::SHA256.file(p).hexdigest] }]
end
if File.exist?(receipt_path)
  previous = JSON.parse(File.read(receipt_path))
  abort 'Original MIG sources or libc headers changed' unless previous == inputs
else
  File.write(receipt_path, JSON.pretty_generate(inputs) + "\n")
end
puts "#{inputs.values.sum(&:size)} original MIG/libc inputs retain identical bytes"
