#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'open3'
require 'shellwords'

clang, mc, source, kernel, input, output = ARGV
abort 'expected clang mc source-root kernel-root input output' unless output && ARGV.length == 6
pp = output.sub(/\.o\z/, '.pp.s')
dep = "#{pp}.d"
commands = [
  [clang, '--target=m68k-next-nextstep', '-E', '-x', 'assembler-with-cpp', '-DASSEMBLER', '-D__GNU__=1', '-fgnu-escaped-hash', "-I#{source}/libc-34.1/usr.include", "-I#{kernel}", '-MD', '-MF', dep, input, '-o', pp],
  [mc, '-triple=m68k-next-nextstep', '-mcpu=M68040', '-m68k-register-prefix-optional', '-filetype=obj', pp, '-o', output]
]
File.unlink("#{output}.json") if File.exist?("#{output}.json")
commands.each do |argv|
  abort "command failed: #{argv.inspect}" unless system(*argv)
end
deps = Shellwords.split(File.read(dep).gsub(/\\\n/, ' ').sub(/\A[^:]*:\s*/, ''))
hash = ->(path) { Digest::SHA256.file(path).hexdigest }
record = { 'commands' => commands, 'tools' => [clang, mc].to_h { |p| [File.realpath(p), hash.call(p)] },
  'dependencies' => deps.to_h { |p| [File.realpath(p), hash.call(p)] },
  'preprocessed' => hash.call(pp), 'object' => hash.call(output) }
File.write("#{output}.json", JSON.pretty_generate(record) + "\n")
