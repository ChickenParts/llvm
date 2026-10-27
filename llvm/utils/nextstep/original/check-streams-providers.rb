#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'shellwords'
require 'tmpdir'
o = {}
OptionParser.new { |p| %w[manifest source-root kernel-root streams-root sdk-root build-root compiler ar nm receipt].each { |k| p.on("--#{k} VALUE") { |v| o[k] = v } } }.parse!
abort 'unexpected arguments' unless ARGV.empty?
begin
  roots = %w[source kernel streams sdk].to_h { |k| [k, File.realpath(o.fetch("#{k}-root"))] }
  m = JSON.parse(File.read(o.fetch('manifest')))
  names = %w[streams streams_internal indir_ops file_funcs ipc_funcs memory_funcs streams_doscan streams_doprnt globals]
  abort 'unexpected manifest or membership' unless m.fetch('format') == 'next-original-streams-providers-v1' && m.fetch('names') == names
  pins = {}
  m.fetch('inputs').each do |i|
    path = i.fetch('path'); pn = Pathname.new(path)
    abort 'unsafe input path' unless !pn.absolute? && pn.cleanpath.to_s == path && !path.split('/').include?('..')
    full = File.join(roots.fetch(i.fetch('root')), path)
    abort "duplicate input: #{full}" if pins.key?(full)
    abort "changed or missing input: #{full}" unless File.file?(full) && Digest::SHA256.file(full).hexdigest == i.fetch('sha256')
    pins[full] = i.fetch('sha256')
  end
  recipe = File.join(roots.fetch('streams'), 'Makefile')
  abort 'missing recipe pin' unless pins.key?(recipe)
  names.each { |name| abort "missing source or recipe member: #{name}" unless pins.key?(File.join(roots['streams'], "#{name}.c")) && File.read(recipe).match?(/(?<![\w.])#{Regexp.escape(name)}\.c(?![\w.])/) }
  if o['build-root']
    build = File.realpath(o.fetch('build-root')); dir = File.join(build, 'streams-providers')
    archive = File.join(dir, 'libnext-original-streams-providers.a')
    compiler, ar, nm = %w[compiler ar nm].map { |k| o.fetch(k) }
    objects = names.map { |name| File.join(dir, "#{name}.o") }
    listing, err, st = Open3.capture3(ar, 't', archive)
    abort "archive listing failed: #{err}" unless st.success? && listing.lines.map(&:strip) == objects.map { |p| File.basename(p) }
    Dir.mktmpdir('streams-canonical-') do |tmp|
      canonical = File.join(tmp, 'canonical.a')
      _, err, st = Open3.capture3(ar, 'qc', canonical, *objects)
      abort "canonical archive creation failed: #{err}" unless st.success?
      abort 'canonical archive mismatch' unless File.binread(archive) == File.binread(canonical)
    end
    archive_record = JSON.parse(File.read(archive + '.provenance.json'))
    expected_tool = {'path'=>File.realpath(ar), 'sha256'=>Digest::SHA256.file(ar).hexdigest}
    helper_paths = [RbConfig.ruby, File.join(File.dirname(__FILE__), 'archive-streams-providers.rb')]
    helpers = helper_paths.to_h { |path| [File.realpath(path), Digest::SHA256.file(path).hexdigest] }
    expected_archive_inputs = objects.flat_map { |p| [p, p + '.provenance.json'] }.to_h { |p| [p, Digest::SHA256.file(p).hexdigest] }
    abort 'archive provenance mismatch' unless archive_record == {'format'=>'next-streams-archive-v1', 'tool'=>expected_tool, 'helpers'=>helpers, 'argv'=>[ar, 'qc', archive, *objects], 'inputs'=>expected_archive_inputs, 'archive_sha256'=>Digest::SHA256.file(archive).hexdigest}
    records = {}
    objects.zip(names).each do |object, name|
      data, err, st = Open3.capture3(ar, 'p', archive, File.basename(object), binmode: true)
      abort "archive member mismatch: #{object}: #{err}" unless st.success? && data == File.binread(object) + "\n" * (-File.size(object) % 8)
      symbols, err, st = Open3.capture3(nm, object)
      abort "invalid object: #{object}: #{err}" unless st.success?
      target = {'file_funcs' => '_NXOpenFile', 'streams' => '_NXClose'}[name]
      abort "missing definition #{target}" if target && !symbols.match?(/\b[Tt] #{Regexp.escape(target)}$/)
      deps = Shellwords.split(File.read(object + '.d').gsub("\\\n", ' ').sub(/\A.*?:/, '')).map { |d| File.expand_path(d, build) }.uniq.sort
      abort "untracked dependency: #{object}" if deps.empty? || deps.any? { |d| !pins.key?(d) }
      record = JSON.parse(File.read(object + '.provenance.json'))
      abort "invalid provenance format: #{object}" unless record.fetch('format') == 'next-libm-compile-v1'
      expected = [compiler, '--target=m68k-next-nextstep', "--sysroot=#{roots['sdk']}", "-I#{roots['streams']}", "-I#{roots['source']}/libc-34.1/usr.include", "-I#{roots['source']}/cc-31.1/include", "-I#{roots['kernel']}", "-I#{roots['kernel']}/kern", '-DEXPORT_BOOLEAN', '-fnext-pointer-target-qualifier-compat', '-mcpu=M68040', '-std=gnu89', '-fcommon', '-fwritable-strings', '-fno-builtin', '-fno-stack-protector', '-fno-pic', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables', '-msoft-float', '-O1', '-MD', '-MF', object+'.d', '-c', File.join(roots['streams'], name+'.c'), '-o', object]
      abort "argv mismatch: #{object}" unless record.fetch('argv') == expected
      abort "compiler mismatch: #{object}" unless record.fetch('compiler') == {'path'=>File.realpath(compiler), 'sha256'=>Digest::SHA256.file(compiler).hexdigest}
      abort "input mismatch: #{object}" unless record.fetch('inputs') == deps.to_h { |d| [d, pins.fetch(d)] }
      abort "object mismatch: #{object}" unless record.fetch('object_sha256') == Digest::SHA256.file(object).hexdigest
      records[object] = record
    end
    tools = %w[compiler ar nm].to_h { |k| [k, {'path'=>File.realpath(o.fetch(k)), 'sha256'=>Digest::SHA256.file(o.fetch(k)).hexdigest}] }
    File.write(o.fetch('receipt'), JSON.pretty_generate({'format'=>'next-original-streams-provider-receipt-v1', 'inputs'=>pins, 'tools'=>tools, 'archive_provenance'=>archive_record, 'objects'=>records, 'archive'=>{'path'=>archive, 'sha256'=>Digest::SHA256.file(archive).hexdigest}})+"\n")
  end
  puts "Verified #{names.size} streams sources and #{pins.size} inputs"
rescue KeyError, TypeError, Errno::ENOENT, JSON::ParserError => e
  abort "invalid streams inputs: #{e.message}"
end
