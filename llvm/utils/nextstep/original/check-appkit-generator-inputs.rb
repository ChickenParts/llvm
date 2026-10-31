#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'
require 'digest'
source, dps, manifest = ARGV
abort 'expected source root, DPS root, manifest' unless ARGV.size == 3
roots = {'lex' => File.join(source, 'sgcmds-18/usr.bin/lex'),
         'yacc' => File.join(source, 'sgcmds-18/usr.bin/yacc'),
         'pswrap' => File.join(dps, 'pswrap-117.0.2')}
entries = JSON.parse(File.read(manifest))
abort 'unexpected generator input groups' unless entries.keys.sort == roots.keys.sort
entries.each do |group, files|
  files.each do |name, hash|
    abort "invalid input name: #{name}" unless File.basename(name) == name
    path = File.join(roots.fetch(group), name)
    abort "generator input mismatch: #{path}" unless File.file?(path) && Digest::SHA256.file(path).hexdigest == hash
  end
end
puts 'Original lex, yacc and pswrap inputs verified'
