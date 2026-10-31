#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Build real DOS callers which exercise every legal incoming stack residue.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: build.rb --tool-root DIR --out DIR'
  parser.on('--tool-root DIR') { |value| options[:tools] = Pathname(value).realpath / 'bin' }
  parser.on('--out DIR') { |value| options[:out] = Pathname(value).expand_path }
end.parse!
abort 'missing --tool-root or --out' unless options[:tools] && options[:out]
out = options.fetch(:out)
abort "output directory already contains files: #{out}" if out.exist? && !out.children.empty?
out.mkpath
source = Pathname(__dir__)
results = []
%w[tiny small medium compact large].each_with_index do |model, index|
  identity = out / "#{model}-identity.o"
  caller = out / "#{model}-caller.o"
  image = out / "P#{index}.EXE"
  commands = [
    [options[:tools] / 'clang', '--target=ia16-pc-msdos', '-march=8086',
     "-mmemory-model=#{model}", '-O0', '-ffreestanding', '-c', source / 'identity.c', '-o', identity],
    [options[:tools] / 'clang', '--target=ia16-pc-msdos', '-march=8086',
     "-mmemory-model=#{model}", '-c', source / 'caller.S', '-o', caller],
    [options[:tools] / 'ld.lld', '-m', 'elf_ia16', '--oformat=mz', '-T', source / 'layout.ld',
     caller, identity, '-o', image]
  ]
  commands.each do |args|
    output, error, status = Open3.capture3(*args.map(&:to_s))
    abort "#{model}: #{output}#{error}" unless status.success?
  end
  results << { model: model, image: image.basename.to_s, sha256: Digest::SHA256.file(image).hexdigest }
end
batch = "@echo off\r\n" + results.map.with_index do |result, index|
  "#{result.fetch(:image)} > P#{index}.TXT\r\nif errorlevel 1 goto fail\r\n"
end.join + "echo DONE>DONE.TXT\r\ngoto end\r\n:fail\r\necho FAIL>FAIL.TXT\r\n:end\r\n"
File.binwrite(out / 'RUN.BAT', batch)
File.write(out / 'images.json', JSON.pretty_generate(results) + "\n")
puts "Built #{results.length} DOS stack-alignment probes in #{out}"
