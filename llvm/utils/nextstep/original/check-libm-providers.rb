#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'shellwords'
opt = {}
OptionParser.new do |p|
  %w[source-root sdk manifest build-root archive compiler ar nm receipt].each { |name| p.on("--#{name} VALUE") { |v| opt[name] = v } }
end.parse!
abort 'unexpected arguments' unless ARGV.empty?
begin
  roots = {'source' => File.realpath(opt.fetch('source-root')), 'sdk' => File.realpath(opt.fetch('sdk'))}
  manifest = JSON.parse(File.read(opt.fetch('manifest')))
  abort 'invalid manifest format' unless manifest.fetch('format') == 'next-original-libm-providers-v1'
  sources = manifest.fetch('sources')
  abort 'expected 30 unique providers' unless sources.size == 30 && sources.map { |s| s.fetch('name') }.uniq.size == 30 && sources.map { |s| s.fetch('path') }.uniq.size == 30
  pins = {}
  manifest.fetch('files').each do |f|
    relative = f.fetch('path')
    abort "unsafe path: #{relative}" unless Pathname.new(relative).cleanpath.to_s == relative && !Pathname.new(relative).absolute? && !relative.split('/').include?('..')
    path = File.join(roots.fetch(f.fetch('root')), relative)
    abort "duplicate input: #{path}" if pins.key?(path)
    abort "changed or missing input: #{path}" unless File.file?(path) && Digest::SHA256.file(path).hexdigest == f.fetch('sha256')
    pins[path] = f.fetch('sha256')
  end
  sources.each do |s|
    name, path, recipe = s.values_at('name', 'path', 'recipe')
    abort 'invalid source name' unless name.match?(/\A[A-Za-z_][A-Za-z0-9_]*\z/) && File.basename(path) == name + '.c'
    abort 'unavailable source or recipe pin' unless pins.key?(File.join(roots['source'], path)) && pins.key?(File.join(roots['source'], recipe))
    text = File.read(File.join(roots['source'], recipe))
    selected = recipe.include?('/IEEE/') ? name + '.o' : name + '.c'
    abort "source absent from original recipe: #{path}" unless text.match?(/(?<![\w.])#{Regexp.escape(selected)}(?![\w.])/)
  end
  if opt['archive']
    %w[build-root compiler ar nm receipt].each { |k| opt.fetch(k) }
    build = File.realpath(opt['build-root'])
    objects = sources.map { |s| File.join(build, 'libm-providers', s.fetch('name') + '.o') }
    members, err, status = Open3.capture3(opt['ar'], 't', opt['archive'])
    abort "archive read failed: #{err}" unless status.success?
    abort 'archive members differ from recipe' unless members.lines.map(&:strip) == objects.map { |o| File.basename(o) }
    objects.each do |object|
      abort "missing object: #{object}" unless File.file?(object)
      contents, err, status = Open3.capture3(opt['ar'], 'p', opt['archive'], File.basename(object), binmode: true)
      abort "archive object differs: #{object}: #{err}" unless status.success? && contents.start_with?(File.binread(object)) && contents.byteslice(File.size(object)..).match?(/\A\n{0,7}\z/)
      _, err, status = Open3.capture3(opt['nm'], object)
      abort "invalid object: #{object}: #{err}" unless status.success?
      deps = Shellwords.split(File.read(object + '.d').gsub("\\\n", ' ').sub(/\A.*?:/, ''))
      abort "empty dependency list: #{object}" if deps.empty?
      deps.each { |d| abort "unpinned dependency: #{d}" unless pins.key?(File.expand_path(d, build)) }
    end
    commands, err, status = Open3.capture3('ninja', '-C', build, '-t', 'commands', 'nextstep-original-libm-provider-archive')
    abort "cannot read Ninja commands: #{err}" unless status.success?
    receipt = {'format'=>'next-original-libm-provider-receipt-v1', 'compiler'=>{'path'=>File.realpath(opt['compiler']), 'sha256'=>Digest::SHA256.file(opt['compiler']).hexdigest}, 'inputs'=>pins, 'objects'=>objects.to_h { |p| [p, Digest::SHA256.file(p).hexdigest] }, 'archive'=>{'path'=>opt['archive'], 'sha256'=>Digest::SHA256.file(opt['archive']).hexdigest}, 'commands'=>commands.lines.map(&:chomp)}
    File.write(opt['receipt'], JSON.pretty_generate(receipt) + "\n")
  end
  puts "Verified #{sources.size} original libm providers and #{pins.size} pinned inputs"
rescue KeyError, TypeError, Errno::ENOENT, JSON::ParserError => e
  abort "invalid libm provider inputs: #{e.message}"
end
