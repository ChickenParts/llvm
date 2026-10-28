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
OptionParser.new { |p| %w[manifest source-root kernel-root sound-root sdk-root build-root compiler ar nm receipt profile version-root version-sha256 version-acceptance version-acceptance-sha256].each { |k| p.on("--#{k} VALUE") { |v| o[k] = v } } }.parse!
abort 'unexpected arguments' unless ARGV.empty?
begin
  if o['receipt']
    root = File.realpath(o.fetch('build-root'))
    dir = File.join(root, 'sound-providers')
    abort 'unsafe receipt directory' unless File.directory?(dir) && !File.symlink?(dir) && File.realpath(dir) == dir
    receipt = File.join(dir, 'receipt.json')
    abort 'unsafe receipt path' unless o['receipt'] == receipt && !File.symlink?(receipt)
    abort 'receipt is not a regular file' if File.exist?(receipt) && !File.file?(receipt)
    File.unlink(receipt) if File.exist?(receipt)
  end
  roots = %w[source kernel sound sdk].to_h { |k| [k, File.realpath(o.fetch("#{k}-root"))] }
  m = JSON.parse(File.read(o.fetch('manifest')))
  names = %w[sounderror utilsound filesound editsound sounddriver accesssound convertsound performsound]
  abort 'unexpected manifest or membership' unless m.fetch('format') == 'next-original-sound-providers-v1' && m.fetch('names') == names
  pins = {}
  m.fetch('inputs').each do |i|
    path = i.fetch('path'); pn = Pathname.new(path)
    abort 'unsafe input path' unless !pn.absolute? && pn.cleanpath.to_s == path && !path.split('/').include?('..')
    full = File.join(roots.fetch(i.fetch('root')), path)
    abort "duplicate input: #{full}" if pins.key?(full)
    abort "changed or missing input: #{full}" unless File.file?(full) && Digest::SHA256.file(full).hexdigest == i.fetch('sha256')
    pins[full] = i.fetch('sha256')
  end
  recipe = File.join(roots.fetch('sound'), 'Makefile')
  abort 'missing recipe pin' unless pins.key?(recipe)
  names.each { |name| abort "missing source or recipe member: #{name}" unless pins.key?(File.join(roots['sound'], "#{name}.c")) && File.read(recipe).match?(/(?<![\w.])#{Regexp.escape(name)}\.c(?![\w.])/) }
  asset_names = %w[booter codec mulawcodec mono monobyte dsprecord encodemulawsquelch mulawcodecsquelch decodemulawsquelch hostdecompress sndoutdecompress ssicompress hostcompress ssiplay derecord22m].map { |n| "#{n}.snd" }
  assets = asset_names.to_h do |name|
    path = File.join(roots.fetch('sound'), name)
    abort "missing shipped DSP asset pin: #{name}" unless pins.key?(path)
    [path, pins.fetch(path)]
  end
  version = nil
  if o['version-root']
    version_root = File.realpath(o.fetch('version-root'))
    script = File.join(version_root, 'vers_string')
    results = File.join(version_root, 'results.txt')
    cwd = File.join(version_root, 'sound-33', 'cwd.txt')
    errors = File.join(version_root, 'sound-33', 'generation.err')
    generated = File.join(version_root, 'sound-33', 'sound_vers.c')
    original_script = File.join(roots['source'], 'sgcmds-18/usr.bin/vers_string/vers_string.csh')
    [script, results, cwd, errors, generated].each { |p| abort "invalid version receipt file: #{p}" unless File.file?(p) && !File.symlink?(p) }
    abort 'version generator differs from original' unless File.binread(script) == File.binread(original_script)
    abort 'version generation failed' unless File.binread(results) == "LD=0\nSOUND=0\n" && File.binread(errors).empty?
    abort 'version generation cwd mismatch' unless File.binread(cwd) == "/private/tmp/vers217/sound-33\n"
    bytes = File.binread(generated)
    match = bytes.match(/\Astatic const char SGS_VERS\[160\] = "(@\(#\)LIBRARY:sound  PROJECT:sound-33  DEVELOPER:[^"\\\n]*  BUILT:[^"\\\n]*\\n)";\n\z/n)
    abort 'invalid version source' unless match
    stamp = match[1].sub(/\\n\z/, "\n") + "\0"
    abort 'version source exceeds SGS_VERS array' unless stamp.bytesize <= 160
    sha = o.fetch('version-sha256')
    abort 'version source SHA mismatch' unless sha.match?(/\A[0-9a-f]{64}\z/) && Digest::SHA256.hexdigest(bytes) == sha
    acceptance_path = File.realpath(o.fetch('version-acceptance'))
    acceptance_sha = o.fetch('version-acceptance-sha256')
    abort 'version acceptance SHA mismatch' unless acceptance_sha.match?(/\A[0-9a-f]{64}\z/) && Digest::SHA256.file(acceptance_path).hexdigest == acceptance_sha
    acceptance = JSON.parse(File.read(acceptance_path))
    output = acceptance.fetch('outputs').fetch('sound')
    abort 'version acceptance output mismatch' unless output.fetch('path') == generated && output.fetch('sha256') == sha && output.fetch('bytes') == bytes.bytesize && output.fetch('command') == 'vers_string -l sound' && output.fetch('working_directory') == '/private/tmp/vers217/sound-33' && output.fetch('status') == 0 && acceptance.fetch('guest_stopped') == true
    abort 'version acceptance generator mismatch' unless acceptance.fetch('generator').fetch('path') == original_script && acceptance.fetch('generator').fetch('sha256') == pins.fetch(original_script)
    abort 'version acceptance recipe mismatch' unless acceptance.fetch('recipes').fetch(recipe) == pins.fetch(recipe)
    controller = File.join(version_root, 'run.sh'); env = File.join(version_root, 'environment.txt')
    abort 'version controller mismatch' unless Digest::SHA256.file(controller).hexdigest == acceptance.fetch('controller_sha256')
    abort 'version environment mismatch' unless acceptance.fetch('environment').fetch('path') == env && Digest::SHA256.file(env).hexdigest == acceptance.fetch('environment').fetch('sha256')
    extraction = acceptance.fetch('extraction'); tar = File.join(File.dirname(acceptance_path), 'results', extraction.fetch('path'))
    abort 'version extraction mismatch' unless extraction.fetch('path') == 'vers217-results.tar' && extraction.fetch('method') == 'read-only stopped image' && File.size(tar) == extraction.fetch('bytes') && Digest::SHA256.file(tar).hexdigest == extraction.fetch('sha256')
    version = {'source'=>generated, 'stamp'=>stamp, 'inputs'=>[script, results, cwd, errors, generated, acceptance_path, controller, env, tar].to_h { |p| [p, Digest::SHA256.file(p).hexdigest] }}
    pins[generated] = sha
  end
  if o['build-root']
    build = File.realpath(o.fetch('build-root')); dir = File.join(build, 'sound-providers')
    compiler, nm = %w[compiler nm].map { |k| o.fetch(k) }
    profile = o.fetch('profile'); abort 'invalid profile' unless %w[0 1].include?(profile)
    records = {}
    names.each do |name|
      object = File.join(dir, "#{name}.o")
      symbols, err, st = Open3.capture3(nm, '--defined-only', '--extern-only', object)
      abort "invalid object: #{object}: #{err}" unless st.success?
      actual_defs = symbols.lines.map { |line| fields = line.split; [fields[-2], fields[-1]] }.sort
      abort "definitions mismatch: #{object}" unless actual_defs == m.fetch('definitions').fetch(name)
      deps = Shellwords.split(File.read(object + '.d').gsub("\\\n", ' ').sub(/\A.*?:/, '')).map { |d| File.expand_path(d, build) }.uniq.sort
      abort "untracked dependency: #{object}" if deps.empty? || deps.any? { |d| !pins.key?(d) }
      record = JSON.parse(File.read(object + '.provenance.json'))
      abort "invalid provenance format: #{object}" unless record.fetch('format') == 'next-sound-compile-v1'
      extra = {'editsound'=>['-fgnu-knr-calls'], 'sounddriver'=>['-fgnu-lvalue-casts']}.fetch(name, [])
      expected = [compiler, '--target=m68k-next-nextstep', "--sysroot=#{roots['sdk']}", "-I#{roots['sound']}", "-I#{roots['source']}/libc-34.1/usr.include", "-I#{roots['source']}/cc-31.1/include", "-I#{roots['kernel']}", "-I#{roots['kernel']}/kern", '-DEXPORT_BOOLEAN', '-fnext-pointer-target-qualifier-compat', *extra, '-mcpu=M68040', '-std=gnu89', '-fcommon', '-fwritable-strings', '-fno-builtin', '-fno-stack-protector', '-fno-pic', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables', '-msoft-float', "-O#{profile}", '-MD', '-MF', object+'.d', '-c', File.join(roots['sound'], name+'.c'), '-o', object]
      abort "argv mismatch: #{object}" unless record.fetch('argv') == expected
      abort "compiler mismatch: #{object}" unless record.fetch('compiler') == {'path'=>File.realpath(compiler), 'sha256'=>Digest::SHA256.file(compiler).hexdigest}
      helper_paths = [RbConfig.ruby, File.join(File.dirname(__FILE__), 'compile-sound-provider.rb')]
      helpers = helper_paths.to_h { |path| [File.realpath(path), Digest::SHA256.file(path).hexdigest] }
      abort "compile helper mismatch: #{object}" unless record.fetch('helpers') == helpers
      abort "input mismatch: #{object}" unless record.fetch('inputs') == deps.to_h { |d| [d, pins.fetch(d)] }
      abort "object mismatch: #{object}" unless record.fetch('object_sha256') == Digest::SHA256.file(object).hexdigest
      records[object] = record
    end
    if version
      object = File.join(dir, 'sound_vers.o')
      deps = Shellwords.split(File.read(object + '.d').gsub("\\\n", ' ').sub(/\A.*?:/, '')).map { |d| File.expand_path(d, build) }.uniq.sort
      abort 'version dependency mismatch' unless deps == [version.fetch('source')]
      record = JSON.parse(File.read(object + '.provenance.json'))
      expected = [compiler, '--target=m68k-next-nextstep', "--sysroot=#{roots['sdk']}", "-I#{roots['sound']}", "-I#{roots['source']}/libc-34.1/usr.include", "-I#{roots['source']}/cc-31.1/include", "-I#{roots['kernel']}", "-I#{roots['kernel']}/kern", '-DEXPORT_BOOLEAN', '-fnext-pointer-target-qualifier-compat', '-fkeep-static-consts', '-mcpu=M68040', '-std=gnu89', '-fcommon', '-fwritable-strings', '-fno-builtin', '-fno-stack-protector', '-fno-pic', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables', '-msoft-float', "-O#{profile}", '-MD', '-MF', object+'.d', '-c', version.fetch('source'), '-o', object]
      abort 'version argv mismatch' unless record.fetch('argv') == expected
      abort 'version compiler mismatch' unless record.fetch('compiler') == {'path'=>File.realpath(compiler), 'sha256'=>Digest::SHA256.file(compiler).hexdigest}
      helper_paths = [RbConfig.ruby, File.join(File.dirname(__FILE__), 'compile-sound-provider.rb')]
      helpers = helper_paths.to_h { |p| [File.realpath(p), Digest::SHA256.file(p).hexdigest] }
      abort 'version compile producer mismatch' unless record.fetch('format') == 'next-sound-compile-v1' && record.fetch('helpers') == helpers
      abort 'version source mismatch' unless record.fetch('inputs') == deps.to_h { |d| [d, pins.fetch(d)] }
      local_symbols, err, st = Open3.capture3(nm, '--defined-only', object)
      abort "version local symbol missing: #{err}" unless st.success? && local_symbols.lines.any? { |line| line.match?(/\bs _SGS_VERS$/) }
      abort 'version stamp mismatch' unless File.binread(object).include?(version.fetch('stamp'))
      abort 'version object mismatch' unless record.fetch('object_sha256') == Digest::SHA256.file(object).hexdigest
      symbols, err, st = Open3.capture3(nm, '--defined-only', '--extern-only', object)
      abort "version external definitions mismatch: #{err}" unless st.success? && symbols.strip.empty?
      records[object] = record
      objects = names.map { |n| File.join(dir, "#{n}.o") } + [object]
      archive = File.join(dir, 'libnext-original-sound-providers.a'); ar = o.fetch('ar')
      listing, err, st = Open3.capture3(ar, 't', archive)
      abort "archive listing failed: #{err}" unless st.success? && listing.lines.map(&:strip) == objects.map { |p| File.basename(p) }
      Dir.mktmpdir('sound-canonical-') do |tmp|
        canonical = File.join(tmp, 'canonical.a')
        _, err, st = Open3.capture3(ar, 'qc', canonical, *objects)
        abort "canonical archive creation failed: #{err}" unless st.success?
        abort 'canonical archive mismatch' unless File.binread(archive) == File.binread(canonical)
      end
      archive_record = JSON.parse(File.read(archive + '.provenance.json'))
      expected_tool = {'path'=>File.realpath(ar), 'sha256'=>Digest::SHA256.file(ar).hexdigest}
      helpers = [RbConfig.ruby, File.join(File.dirname(__FILE__), 'archive-sound-providers.rb')].to_h { |p| [File.realpath(p), Digest::SHA256.file(p).hexdigest] }
      archive_inputs = objects.flat_map { |p| [p, p + '.provenance.json'] }.to_h { |p| [p, Digest::SHA256.file(p).hexdigest] }
      abort 'archive provenance mismatch' unless archive_record == {'format'=>'next-sound-archive-v1', 'tool'=>expected_tool, 'helpers'=>helpers, 'argv'=>[ar, 'qc', archive, *objects], 'inputs'=>archive_inputs, 'archive_sha256'=>Digest::SHA256.file(archive).hexdigest}
      objects.each do |obj|
        data, err, st = Open3.capture3(ar, 'p', archive, File.basename(obj), binmode: true)
        abort "archive member mismatch: #{obj}: #{err}" unless st.success? && data == File.binread(obj) + "\n" * (-File.size(obj) % 8)
      end
      receipt = {'format'=>'next-original-sound-provider-receipt-v1', 'inputs'=>pins, 'version'=>version, 'shipped_dsp_assets'=>{'provenance'=>'shipped sound-33 files; not regenerated or installed', 'inputs'=>assets}, 'objects'=>records, 'archive_provenance'=>archive_record, 'archive'=>{'path'=>archive, 'sha256'=>Digest::SHA256.file(archive).hexdigest}, 'tools'=>%w[compiler ar nm].to_h { |k| [k, {'path'=>File.realpath(o.fetch(k)), 'sha256'=>Digest::SHA256.file(o.fetch(k)).hexdigest}] }}
      File.write(o.fetch('receipt'), JSON.pretty_generate(receipt)+"\n")
    end
  end
  puts "Verified #{names.size} sound sources and #{pins.size} inputs"
rescue KeyError, TypeError, Errno::ENOENT, JSON::ParserError => e
  abort "invalid sound inputs: #{e.message}"
end
