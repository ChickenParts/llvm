#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
dir, manifest = ARGV
abort 'expected bootstrap results directory and manifest' unless dir && manifest && ARGV.size == 2
JSON.parse(File.read(manifest)).each do |name, expected|
  path = File.join(dir, name)
  abort "bootstrap input changed: #{path}" unless File.file?(path) && Digest::SHA256.file(path).hexdigest == expected
end
puts 'Verified original guest bootstrap results'
