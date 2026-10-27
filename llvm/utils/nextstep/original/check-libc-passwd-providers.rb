#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'shellwords'

options = { roots: {} }
OptionParser.new do |p|
  p.on('--root NAME=DIR') { |v| name, dir = v.split('=', 2); options[:roots][name] = dir }
  p.on('--manifest FILE') { |v| options[:manifest] = v }
  p.on('--objects-json FILE') { |v| options[:objects] = v }
  p.on('--build-root DIR') { |v| options[:build] = v }
  p.on('--profile LEVEL') { |v| options[:profile] = v }
  p.on('--nm FILE') { |v| options[:nm] = v }
end.parse!
abort 'unexpected arguments' unless ARGV.empty?
abort 'expected --manifest' unless options[:manifest]
roots = options[:roots].transform_values do |dir|
  abort 'root must name an existing directory' unless dir && File.directory?(dir)
  File.realpath(dir)
end
abort 'expected source, kernel, mach and netinfo roots' unless
  %w[source kernel mach netinfo].all? { |name| roots.key?(name) }

def input_path(roots, root, relative)
  abort "unknown input root: #{root}" unless roots.key?(root)
  abort "unsafe input path: #{relative}" unless relative.is_a?(String) &&
    !Pathname.new(relative).absolute? && relative.split('/').none? { |s| s.empty? || s == '..' } &&
    Pathname.new(relative).cleanpath.to_s == relative
  File.join(roots.fetch(root), relative)
end

begin
  manifest = JSON.parse(File.read(options[:manifest]))
  abort 'unexpected passwd manifest format' unless manifest.fetch('format') == 'next-original-passwd-providers-v1'
  sources = manifest.fetch('sources')
  abort 'expected 41 unique passwd provider sources' unless sources.length == 41 &&
    sources.map { |s| s.fetch('name') }.uniq.length == 41 &&
    sources.map { |s| [s.fetch('root'), s.fetch('path')] }.uniq.length == 41
  pins = {}
  manifest.fetch('files').each do |entry|
    path = input_path(roots, entry.fetch('root'), entry.fetch('path'))
    abort "duplicate input pin: #{path}" if pins.key?(path)
    abort "missing original input: #{path}" unless File.file?(path)
    abort "changed original input: #{path}" unless Digest::SHA256.file(path).hexdigest == entry.fetch('sha256')
    pins[path] = true
  end
  sources.each do |source|
    path = input_path(roots, source.fetch('root'), source.fetch('path'))
    abort "source missing identity pin: #{path}" unless pins[path]
    recipe = input_path(roots, 'source', source.fetch('recipe'))
    abort "recipe missing identity pin: #{recipe}" unless pins[recipe]
    name = File.basename(source.fetch('path'))
    abort "source not selected by original recipe: #{name}" unless
      File.read(recipe).match?(/(?<![\w.])#{Regexp.escape(name)}(?![\w.])/)
    abort 'invalid provider language' unless %w[c asm].include?(source.fetch('language'))
    abort 'invalid provider output name' unless source.fetch('name').match?(/\A[A-Za-z_][A-Za-z0-9_]*\z/)
  end
  if options[:objects]
    abort 'object checking requires --build-root, --profile 0/1 and --nm' unless
      options[:build] && %w[0 1].include?(options[:profile]) && options[:nm]
    build = File.realpath(options[:build])
    objects = JSON.parse(File.read(options[:objects])).fetch('object_paths')
    expected = sources.map { |s| File.join(build, 'libc-passwd-providers', s.fetch('name') + '.o') }
    abort 'unexpected provider object paths' unless objects == expected
    sources.zip(objects).each do |source, object|
      abort "missing provider object: #{object}" unless File.file?(object)
      depfile = object + '.d'
      abort "missing provider depfile: #{depfile}" unless File.file?(depfile)
      dependencies = Shellwords.split(File.read(depfile).gsub("\\\n", ' ').sub(/\A.*?:/, ''))
      abort "empty provider depfile: #{depfile}" if dependencies.empty?
      dependencies.each do |dependency|
        path = File.expand_path(dependency, build)
        abort "unpinned compiler dependency: #{path}" unless pins[path]
      end
      out, err, status = Open3.capture3(options[:nm], '--extern-only', '--format=posix', object)
      abort "nm failed: #{err}" unless status.success?
      actual = out.lines.filter_map do |line|
        match = line.match(/\A(\S+) ([A-Za-z])\s/)
        [match[1], match[2]] if match
      end.sort
      abort "provider symbol mismatch: #{object}" unless actual == source.fetch('symbols')
    end
  elsif %i[build profile nm].any? { |key| options[key] }
    abort 'object options require --objects-json'
  end
  puts "Verified #{sources.length} original passwd providers and #{pins.length} pinned inputs#{options[:objects] ? '; object symbols match' : ''}"
rescue Errno::ENOENT, JSON::ParserError, KeyError, TypeError => error
  abort "invalid passwd provider inputs: #{error.message}"
end
