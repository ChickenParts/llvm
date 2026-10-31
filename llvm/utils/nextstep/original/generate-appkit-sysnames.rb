#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'open3'
awk, script, source, output = ARGV
abort 'expected awk, script, source, output' unless ARGV.size == 4
paths = [awk, script, source].map { |p| File.realpath(p) }
hashes = paths.to_h { |p| [p, Digest::SHA256.file(p).hexdigest] }
text, errors, status = Open3.capture3(awk, '-f', script, source)
abort "systemnames generation failed: #{errors}" unless status.success?
abort 'empty systemnames output' if text.empty?
abort 'generator input changed during generation' unless hashes.all? { |p,h| Digest::SHA256.file(p).hexdigest == h }
File.write(output, text)
File.write(output + '.provenance.json', JSON.pretty_generate({'argv' => [awk, '-f', script, source], 'inputs' => hashes, 'output_sha256' => Digest::SHA256.file(output).hexdigest}) + "\n")
