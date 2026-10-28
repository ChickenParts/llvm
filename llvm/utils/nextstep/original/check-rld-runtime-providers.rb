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
OptionParser.new { |p| %w[manifest source-root kernel-root build-root compiler mc ar nm receipt].each { |k| p.on("--#{k} VALUE") { |v| o[k]=v } } }.parse!
abort 'unexpected arguments' unless ARGV.empty?
def hash(path) = Digest::SHA256.file(path).hexdigest
def deps(text) = Shellwords.split(text.gsub("\\\n", ' ').sub(/\A.*?:/, '')).map { |p| File.expand_path(p) }.uniq.sort
begin
  if o['receipt']
    root = File.realpath(o.fetch('build-root')); dir = File.join(root, 'libc-rld-runtime-providers'); receipt = File.join(dir,'receipt.json')
    abort 'unsafe receipt' unless File.directory?(dir) && !File.symlink?(dir) && File.realpath(dir)==dir && o['receipt']==receipt && !File.symlink?(receipt) && (!File.exist?(receipt) || File.file?(receipt))
    File.unlink(receipt) if File.exist?(receipt)
  end
  roots = %w[source kernel].to_h { |k| [k,File.realpath(o.fetch("#{k}-root"))] }
  m = JSON.parse(File.read(o.fetch('manifest')))
  names = %w[setjmp sigstack fsync ftruncate]
  definitions = {'setjmp'=>[['T','_longjmp'],['T','_setjmp']], 'sigstack'=>[['T','_sigstack']], 'fsync'=>[['T','_fsync']], 'ftruncate'=>[['T','_ftruncate']]}
  abort 'unexpected manifest membership or definitions' unless m.fetch('format')=='next-rld-runtime-providers-v1' && m.fetch('names')==names && m.fetch('definitions')==definitions
  pins = {}
  m.fetch('inputs').each do |i|
    path = i.fetch('path'); pn = Pathname.new(path)
    abort 'unsafe input path' unless !pn.absolute? && pn.cleanpath.to_s==path && !path.split('/').include?('..')
    full = File.join(roots.fetch(i.fetch('root')),path)
    abort "duplicate input: #{full}" if pins.key?(full)
    abort "changed or missing input: #{full}" unless File.file?(full) && hash(full)==i.fetch('sha256')
    pins[full]=i.fetch('sha256')
  end
  names.each do |name|
    group=name=='setjmp' ? 'gen' : 'sys'
    base=File.join(roots['source'],'libc-34.1/libc/next',group)
    recipe=File.join(base,'Makefile'); input=File.join(base,name+'.s')
    abort "missing source or recipe: #{name}" unless pins.key?(input) && pins.key?(recipe) && File.read(recipe).match?(/(?<![\w.])#{Regexp.escape(name)}\.s(?![\w.])/)
  end
  if o['build-root']
    build=File.realpath(o.fetch('build-root')); dir=File.join(build,'libc-rld-runtime-providers')
    compiler,mc,ar,nm=%w[compiler mc ar nm].map { |k| o.fetch(k) }
    objects=names.map { |n| File.join(dir,n+'.o') }
    records={}
    objects.zip(names).each do |object,name|
      out,err,st=Open3.capture3(nm,'--defined-only','--extern-only',object)
      abort "invalid object: #{object}: #{err}" unless st.success?
      actual=out.lines.map { |l| f=l.split; [f[-2],f[-1]] }.sort
      abort "definitions mismatch: #{object}" unless actual==definitions.fetch(name)
      pp=object.sub(/\.o\z/,'.pp.s'); dep=pp+'.d'
      paths=deps(File.read(dep)); abort "unpinned dependency: #{object}" if paths.empty? || paths.any? { |p| !pins.key?(p) }
      record=JSON.parse(File.read(object+'.provenance.json'))
      source=roots.fetch('source'); kernel=roots.fetch('kernel'); group=name=='setjmp' ? 'gen' : 'sys'
      input=File.join(source,'libc-34.1/libc/next',group,name+'.s')
      cpp=[compiler,'--target=m68k-next-nextstep','-E','-x','assembler-with-cpp','-DASSEMBLER','-D__GNU__=1','-fgnu-escaped-hash',"-I#{source}/libc-34.1/libc/next","-I#{source}/libc-34.1/libc","-I#{source}/libc-34.1/usr.include","-I#{kernel}",'-MD','-MT',object,'-MF',dep,input,'-o',pp]
      assemble=[mc,'-triple=m68k-next-nextstep','-mcpu=M68040','-m68k-register-prefix-optional','-filetype=obj',pp,'-o',object]
      abort "argv mismatch: #{object}" unless record.fetch('commands')==[cpp,assemble]
      tools=[compiler,mc].to_h { |p| [File.realpath(p),hash(p)] }
      helpers=[RbConfig.ruby,File.join(File.dirname(__FILE__),'compile-rld-runtime-provider.rb')].to_h { |p| [File.realpath(p),hash(p)] }
      abort "producer mismatch: #{object}" unless record.fetch('format')=='next-rld-runtime-asm-v1' && record.fetch('tools')==tools && record.fetch('helpers')==helpers
      abort "dependency mismatch: #{object}" unless record.fetch('inputs')==paths.to_h { |p| [p,pins.fetch(p)] } && paths.include?(input)
      abort "object mismatch: #{object}" unless record.fetch('object_sha256')==hash(object) && record.fetch('preprocessed_sha256')==hash(pp)
      records[object]=record
    end
    archive=File.join(dir,'libnext-original-libc-rld-runtime-providers.a')
    listing,err,st=Open3.capture3(ar,'t',archive)
    abort "archive order mismatch: #{err}" unless st.success? && listing.lines.map(&:strip)==objects.map { |p| File.basename(p) }
    Dir.mktmpdir('rld-runtime-canonical-') do |tmp|
      canonical=File.join(tmp,'canonical.a'); _,err,st=Open3.capture3(ar,'qc',canonical,*objects)
      abort "canonical archive failed: #{err}" unless st.success?
      abort 'canonical archive mismatch' unless File.binread(archive)==File.binread(canonical)
    end
    a=JSON.parse(File.read(archive+'.provenance.json'))
    helpers=[RbConfig.ruby,File.join(File.dirname(__FILE__),'archive-rld-runtime-providers.rb')].to_h { |p| [File.realpath(p),hash(p)] }
    inputs=objects.flat_map { |p| [p,p+'.provenance.json'] }.to_h { |p| [p,hash(p)] }
    expected={'format'=>'next-rld-runtime-archive-v1','tool'=>{'path'=>File.realpath(ar),'sha256'=>hash(ar)},'helpers'=>helpers,'argv'=>[ar,'qc',archive,*objects],'inputs'=>inputs,'archive_sha256'=>hash(archive)}
    abort 'archive provenance mismatch' unless a==expected
    objects.each do |obj|
      data,err,st=Open3.capture3(ar,'p',archive,File.basename(obj),binmode:true)
      abort "archive member mismatch: #{obj}: #{err}" unless st.success? && data==File.binread(obj)+"\n"*(-File.size(obj)%8)
    end
    qualification_paths=[RbConfig.ruby,__FILE__,o.fetch('manifest'),File.join(File.dirname(__FILE__),'validate-provider-outputs.rb')]
    qualification=qualification_paths.to_h { |p| [File.realpath(p),hash(p)] }
    receipt_data={'format'=>'next-rld-runtime-receipt-v1','inputs'=>pins,'qualification'=>qualification,'objects'=>records,'archive_provenance'=>a,'archive'=>{'path'=>archive,'sha256'=>hash(archive)},'tools'=>%w[compiler mc ar nm].to_h { |k| [k,{'path'=>File.realpath(o.fetch(k)),'sha256'=>hash(o.fetch(k))}] }}
    File.write(o.fetch('receipt'),JSON.pretty_generate(receipt_data)+"\n")
  end
  puts "Verified #{names.size} original RLD runtime sources and #{pins.size} pins"
rescue KeyError,TypeError,Errno::ENOENT,JSON::ParserError => e
  abort "invalid RLD runtime inputs: #{e.message}"
end
