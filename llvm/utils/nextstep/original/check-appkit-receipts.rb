#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
mode, *outputs = ARGV
abort 'expected --seal or --check and at least one output' unless %w[--seal --check].include?(mode) && !outputs.empty?
outputs.each do |output|
  receipt = output + '.provenance.json'
  seal = receipt + '.sha256'
  abort "missing receipt: #{receipt}" unless File.file?(receipt)
  actual_seal = Digest::SHA256.file(receipt).hexdigest
  if mode == '--check'
    abort "receipt changed: #{receipt}" unless File.file?(seal) && File.read(seal).strip == actual_seal
  end
  data = JSON.parse(File.read(receipt))
  expected_output = data['object_sha256'] || data.fetch('output_sha256')
  abort "output changed: #{output}" unless File.file?(output) && Digest::SHA256.file(output).hexdigest == expected_output
  hashes = data.fetch('inputs').dup
  if data['compiler']
    compiler = data.fetch('compiler')
    hashes[compiler.fetch('path')] = compiler.fetch('sha256')
  end
  hashes.each do |path, expected|
    abort "input changed: #{path}" unless File.file?(path) && Digest::SHA256.file(path).hexdigest == expected
  end
  File.write(seal, actual_seal + "\n") if mode == '--seal'
end
puts "Verified #{outputs.size} AppKit build receipts" if mode == '--check'
