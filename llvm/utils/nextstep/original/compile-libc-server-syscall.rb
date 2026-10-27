#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'shellwords'

extended = ARGV.delete('--extended')
hostname = ARGV.delete('--hostname')
abort 'choose one syscall profile' if extended && hostname
clang, mc, source, kernel, input, output, manifest, checker, ruby, validator, output_root = ARGV
abort 'expected clang mc source-root kernel-root input output manifest checker ruby validator output-root' unless output_root && ARGV.length == 11
pp = output.sub(/\.o\z/, '.pp.s')
dep = "#{pp}.d"
guard = [ruby, validator, '--root', output_root, '--directory', File.dirname(output),
         '--path', output, '--path', "#{output}.json", '--path', pp, '--path', dep]
check = [ruby, checker, '--source-root', source, '--kernel-root', kernel, '--manifest', manifest]
check << '--extended' if extended
check << '--hostname' if hostname
abort 'output path validation failed' unless system(*guard)
abort 'source identity failed' unless system(*check)
hash = ->(path) { Digest::SHA256.file(path).hexdigest }
paths = File.readlines(manifest).filter_map do |line|
  fields = line.strip.split('|')
  next unless %w[makefile source header].include?(fields[0])
  File.realpath(File.join(fields[1] == 'source' ? source : kernel, fields[2]))
end
watched = (paths + [clang, mc, manifest, checker, ruby, __FILE__]).map { |p| File.realpath(p) }.uniq
before = watched.to_h { |p| [p, hash.call(p)] }
check_unchanged = lambda do
  watched.each { |p| abort "input changed during compilation: #{p}" unless hash.call(p) == before.fetch(p) }
end
commands = [
  [clang, '--target=m68k-next-nextstep', '-E', '-x', 'assembler-with-cpp', '-DASSEMBLER', '-D__GNU__=1', '-fgnu-escaped-hash', "-I#{source}/libc-34.1/usr.include", "-I#{kernel}", '-MD', '-MT', output, '-MF', dep, input, '-o', pp],
  [mc, '-triple=m68k-next-nextstep', '-mcpu=M68040', '-m68k-register-prefix-optional', '-filetype=obj', pp, '-o', output]
]
File.unlink("#{output}.json") if File.exist?("#{output}.json")
commands.each_with_index do |argv, index|
  abort 'output path validation failed' unless system(*guard)
  check_unchanged.call
  pp_hash = hash.call(pp) if index == 1
  abort "command failed: #{argv.inspect}" unless system(*argv)
  check_unchanged.call
  abort 'preprocessed assembly changed during MC' if index == 1 && pp_hash != hash.call(pp)
end
abort 'source identity failed after compilation' unless system(*check)
check_unchanged.call
deps = Shellwords.split(File.read(dep).gsub(/\\\n/, ' ').sub(/\A[^:]*:\s*/, ''))
record = { 'commands' => commands, 'tools' => [clang, mc].to_h { |p| [File.realpath(p), hash.call(p)] },
  'dependencies' => deps.to_h { |p| [File.realpath(p), hash.call(p)] },
  'preprocessed' => hash.call(pp), 'object' => hash.call(output) }
abort 'output path validation failed' unless system(*guard)
File.write("#{output}.json", JSON.pretty_generate(record) + "\n")
