#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'optparse'
require 'pathname'
require 'open3'
require 'shellwords'
require 'tmpdir'
o = {}
OptionParser.new { |p| %w[manifest source-root kernel-root sdk-root version-root version-sha256 version-acceptance version-acceptance-sha256 build-root compiler ar nm receipt profile].each { |k| p.on("--#{k} VALUE") { |v| o[k] = v } } }.parse!
abort 'unexpected arguments' unless ARGV.empty?
begin
  if o["receipt"]
    root = File.realpath(o.fetch("build-root"))
    dir = File.join(root, "rld-providers")
    abort "unsafe receipt directory" unless File.directory?(dir) && !File.symlink?(dir) && File.realpath(dir) == dir
    receipt = File.join(dir, "receipt.json")
    abort "unsafe receipt path" unless o["receipt"] == receipt && !File.symlink?(receipt) && (!File.exist?(receipt) || File.file?(receipt))
    File.unlink(receipt) if File.exist?(receipt)
  end
  roots = %w[source kernel sdk].to_h { |k| [k, File.realpath(o.fetch("#{k}-root"))] }
  m = JSON.parse(File.read(o.fetch('manifest')))
  names = %w[ld pass1 objects sections cstring_literals symbols fvmlibs layout specs pass2 generic_reloc rld sets ld_vers 4byte_literals 8byte_literals literal_pointers]
  abort 'unexpected manifest or membership' unless m.fetch('format') == 'next-original-rld-providers-v1' && m.fetch('names') == names
  pins = {}
  m.fetch('inputs').each do |i|
    path = i.fetch('path'); pn = Pathname.new(path)
    abort 'unsafe input path' unless !pn.absolute? && pn.cleanpath.to_s == path && !path.split('/').include?('..')
    full = File.join(roots.fetch(i.fetch('root')), path)
    abort "duplicate input: #{full}" if pins.key?(full)
    abort "changed or missing input: #{full}" unless File.file?(full) && Digest::SHA256.file(full).hexdigest == i.fetch('sha256')
    pins[full] = i.fetch('sha256')
  end
  recipe = File.join(roots.fetch('source'), 'cc-31.1/ld/Makefile')
  abort 'missing recipe pin' unless pins.key?(recipe)
  cfiles = File.read(recipe).match(/^CFILES = (.*?)\n\n/m)
  abort "invalid recipe CFILES" unless cfiles
  actual_names = cfiles[1].gsub(92.chr + "\n", " ").split.map { |file| file.delete_suffix(".c") }
  actual_names = cfiles[1].gsub(92.chr + "\n", " ").split.map { |file| file.delete_suffix(".c") }
  names.each do |name|
    next if name == 'ld_vers'
    abort "missing source pin: #{name}" unless pins.key?(File.join(roots['source'], "cc-31.1/ld/#{name}.c"))
  end
  if o['version-root']
    vr = File.realpath(o.fetch('version-root'))
    script = File.join(vr, 'vers_string')
    results = File.join(vr, 'results.txt')
    cwd = File.join(vr, 'cc-31.1/ld/cwd.txt')
    errors = File.join(vr, 'cc-31.1/ld/generation.err')
    generated = File.join(vr, 'cc-31.1/ld/ld_vers.c')
    original_script = File.join(roots['source'], 'sgcmds-18/usr.bin/vers_string/vers_string.csh')
    [script, results, cwd, errors, generated].each { |p| abort "invalid version file: #{p}" unless File.file?(p) && !File.symlink?(p) }
    abort 'version generator mismatch' unless File.binread(script) == File.binread(original_script)
    abort 'version generation failed' unless File.binread(results) == "LD=0\nSOUND=0\n" && File.binread(errors).empty? && File.binread(cwd) == "/private/tmp/vers217/cc-31.1/ld\n"
    bytes = File.binread(generated)
    match = bytes.match(/\Aconst char SGS_VERS\[160\] = "(@\(#\)PROGRAM:ld  PROJECT:cc-31\.1  DEVELOPER:[^"\\\n]*  BUILT:[^"\\\n]*\\n)";\nconst char VERS_NUM\[10\] = "31\.1";\n\z/n)
    abort 'invalid version source' unless match
    stamp = match[1].sub(/\\n\z/, "\n") + "\0"
    sha = o.fetch('version-sha256')
    abort 'version SHA mismatch' unless sha.match?(/\A[0-9a-f]{64}\z/) && Digest::SHA256.hexdigest(bytes) == sha
    acceptance_path = File.realpath(o.fetch('version-acceptance'))
    acceptance_sha = o.fetch('version-acceptance-sha256')
    abort 'version acceptance SHA mismatch' unless acceptance_sha.match?(/\A[0-9a-f]{64}\z/) && Digest::SHA256.file(acceptance_path).hexdigest == acceptance_sha
    acceptance = JSON.parse(File.read(acceptance_path))
    output = acceptance.fetch('outputs').fetch('ld')
    abort 'version acceptance output mismatch' unless output == {'path'=>generated, 'sha256'=>sha, 'bytes'=>bytes.bytesize, 'command'=>'vers_string -c ld', 'working_directory'=>'/private/tmp/vers217/cc-31.1/ld', 'status'=>0} && acceptance.fetch('guest_stopped') == true
    abort 'version generator mismatch' unless acceptance.fetch('generator') == {'path'=>original_script, 'sha256'=>pins.fetch(original_script)}
    abort 'version recipe mismatch' unless acceptance.fetch('recipes').fetch(recipe) == pins.fetch(recipe)
    controller = File.join(vr, 'run.sh'); env = File.join(vr, 'environment.txt')
    abort 'version controller mismatch' unless Digest::SHA256.file(controller).hexdigest == acceptance.fetch('controller_sha256')
    abort 'version environment mismatch' unless acceptance.fetch('environment').fetch('path') == env && Digest::SHA256.file(env).hexdigest == acceptance.fetch('environment').fetch('sha256')
    extraction = acceptance.fetch('extraction'); tar = File.join(File.dirname(acceptance_path), 'results', extraction.fetch('path'))
    abort 'version extraction mismatch' unless extraction.fetch('path') == 'vers217-results.tar' && extraction.fetch('method') == 'read-only stopped image' && File.size(tar) == extraction.fetch('bytes') && Digest::SHA256.file(tar).hexdigest == extraction.fetch('sha256')
    version = {'source'=>generated, 'stamp'=>stamp, 'inputs'=>[script, results, cwd, errors, generated, acceptance_path, controller, env, tar].to_h { |p| [p, Digest::SHA256.file(p).hexdigest] }}
    pins[generated] = sha
  end
  if o['build-root']
    abort 'version required' unless version
    build = File.realpath(o.fetch('build-root')); dir = File.join(build, 'rld-providers')
    abort 'unsafe provider directory' unless File.directory?(dir) && !File.symlink?(dir) && File.realpath(dir) == dir
    receipt = File.join(dir, 'receipt.json')
    abort 'unsafe receipt path' unless o.fetch('receipt') == receipt && !File.symlink?(receipt) && (!File.exist?(receipt) || File.file?(receipt))
    File.unlink(receipt) if File.exist?(receipt)
    compiler, ar, nm = %w[compiler ar nm].map { |k| o.fetch(k) }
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
      source = name == 'ld_vers' ? version.fetch('source') : File.join(roots['source'], "cc-31.1/ld/#{name}.c")
      extra = name == 'symbols' ? ['-fgnu-zero-ifdef'] : []
      expected = [compiler, '--target=m68k-next-nextstep', "--sysroot=#{roots['sdk']}", '-fnext-pointer-target-qualifier-compat', "-I#{roots['kernel']}/kern", "-I#{roots['source']}/cc-31.1/ld", "-I#{roots['source']}/cc-31.1/include", "-I#{roots['source']}/libc-34.1/usr.include", "-I#{roots['kernel']}", "-I#{roots['sdk']}/usr/include/defaults", '-DRLD', '-g', '-Wall', '-DTARGET_PAGESIZE=8192', '-mcpu=M68040', '-std=gnu89', '-fcommon', '-fwritable-strings', '-fno-builtin', '-fno-stack-protector', '-fno-pic', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables', '-msoft-float', "-O#{profile}", *extra, '-MD', '-MF', object+'.d', '-c', source, '-o', object]
      abort "argv mismatch: #{object}" unless record.fetch('argv') == expected
      abort "compiler mismatch: #{object}" unless record.fetch('compiler') == {'path'=>File.realpath(compiler), 'sha256'=>Digest::SHA256.file(compiler).hexdigest}
      helpers = [RbConfig.ruby, File.join(File.dirname(__FILE__), 'compile-rld-provider.rb')].to_h { |p| [File.realpath(p), Digest::SHA256.file(p).hexdigest] }
      abort "producer mismatch: #{object}" unless record.fetch('format') == 'next-rld-compile-v1' && record.fetch('helpers') == helpers
      abort "input mismatch: #{object}" unless record.fetch('inputs') == deps.to_h { |d| [d, pins.fetch(d)] }
      abort "object mismatch: #{object}" unless record.fetch('object_sha256') == Digest::SHA256.file(object).hexdigest
      abort 'version stamp mismatch' if name == 'ld_vers' && (!File.binread(object).include?(version.fetch('stamp')) || !File.binread(object).include?("31.1\0"))
      records[object] = record
    end
    objects = names.map { |n| File.join(dir, "#{n}.o") }
    archive = File.join(dir, 'libnext-original-rld-providers.a')
    listing, err, st = Open3.capture3(ar, 't', archive)
    abort "archive listing failed: #{err}" unless st.success? && listing.lines.map(&:strip) == objects.map { |p| File.basename(p) }
    Dir.mktmpdir('rld-canonical-') do |tmp|
      canonical = File.join(tmp, 'canonical.a')
      _, err, st = Open3.capture3(ar, 'qc', canonical, *objects)
      abort "canonical archive failed: #{err}" unless st.success?
      abort 'canonical archive mismatch' unless File.binread(archive) == File.binread(canonical)
    end
    archive_record = JSON.parse(File.read(archive + '.provenance.json'))
    tool = {'path'=>File.realpath(ar), 'sha256'=>Digest::SHA256.file(ar).hexdigest}
    helpers = [RbConfig.ruby, File.join(File.dirname(__FILE__), 'archive-rld-providers.rb')].to_h { |p| [File.realpath(p), Digest::SHA256.file(p).hexdigest] }
    inputs = objects.flat_map { |p| [p, p + '.provenance.json'] }.to_h { |p| [p, Digest::SHA256.file(p).hexdigest] }
    abort 'archive provenance mismatch' unless archive_record == {'format'=>'next-rld-archive-v1', 'tool'=>tool, 'helpers'=>helpers, 'argv'=>[ar, 'qc', archive, *objects], 'inputs'=>inputs, 'archive_sha256'=>Digest::SHA256.file(archive).hexdigest}
    objects.each do |obj|
      data, err, st = Open3.capture3(ar, 'p', archive, File.basename(obj), binmode: true)
      abort "archive member mismatch: #{obj}: #{err}" unless st.success? && data == File.binread(obj) + "\n" * (-File.size(obj) % 8)
    end
    receipt_data = {'format'=>'next-original-rld-provider-receipt-v1', 'inputs'=>pins, 'version'=>version, 'objects'=>records, 'archive_provenance'=>archive_record, 'archive'=>{'path'=>archive, 'sha256'=>Digest::SHA256.file(archive).hexdigest}, 'tools'=>%w[compiler ar nm].to_h { |k| [k, {'path'=>File.realpath(o.fetch(k)), 'sha256'=>Digest::SHA256.file(o.fetch(k)).hexdigest}] }}
    File.write(receipt, JSON.pretty_generate(receipt_data)+"\n")
  end
  puts "Verified #{names.size} RLD recipe members and #{pins.size} input pins"
rescue KeyError, TypeError, Errno::ENOENT, JSON::ParserError => e
  abort "invalid RLD inputs: #{e.message}"
end
