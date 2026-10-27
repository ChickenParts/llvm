#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'shellwords'
require 'tmpdir'
o={}
OptionParser.new { |p| %w[manifest source-root kernel-root sdk-root build-root compiler ar nm receipt profile].each { |k| p.on("--#{k} VALUE") { |v| o[k]=v } } }.parse!
abort 'unexpected arguments' unless ARGV.empty?
begin
  roots=%w[source kernel sdk].to_h { |k| [k,File.realpath(o.fetch("#{k}-root"))] }
  m=JSON.parse(File.read(o.fetch('manifest')))
  sources=[{'name'=>'except','path'=>'objc-34/except.c','recipe'=>'objc-34/Makefile'},{'name'=>'strtod','path'=>'libc-34.1/libc/next/ansi/strtod.c','recipe'=>'libc-34.1/libc/next/ansi/Makefile'}]
  exports={'except'=>%w[_NXAllocErrorData _NXDefaultExceptionRaiser _NXGetExceptionRaiser _NXResetErrorData _NXSetExceptionRaiser __NXAddAltHandler __NXAddHandler __NXRaiseError __NXRemoveAltHandler __NXRemoveHandler].sort, 'strtod'=>%w[_strtod]}
  sources.each { |source| source['exports'] = exports.fetch(source['name']).map { |name| {'name'=>name, 'kind'=>'T'} } }
  abort 'unexpected manifest or membership' unless m.fetch('format')=='next-runtime-tail-providers-v1' && m.fetch('sources')==sources
  pins={}
  m.fetch('inputs').each do |i|
    path=i.fetch('path'); pn=Pathname.new(path)
    abort 'unsafe input path' unless !pn.absolute? && pn.cleanpath.to_s==path && !path.split('/').include?('..')
    full=File.join(roots.fetch(i.fetch('root')),path)
    abort "duplicate input: #{full}" if pins.key?(full)
    abort "changed or missing input: #{full}" unless File.file?(full) && Digest::SHA256.file(full).hexdigest==i.fetch('sha256')
    pins[full]=i.fetch('sha256')
  end
  sources.each do |s|
    path=File.join(roots['source'],s['path']); recipe=File.join(roots['source'],s['recipe'])
    abort "missing source or recipe member: #{path}" unless pins.key?(path) && pins.key?(recipe) && File.read(recipe).match?(/(?<![\w.])#{Regexp.escape(s['name'])}\.c(?![\w.])/)
  end
  if o['build-root']
    profile=o.fetch('profile'); abort 'invalid profile' unless %w[0 1].include?(profile)
    build=File.realpath(o.fetch('build-root')); dir=File.join(build,'runtime-tail-providers')
    archive=File.join(dir,'libnext-original-runtime-tail.a'); compiler,ar,nm=%w[compiler ar nm].map { |k| o.fetch(k) }
    objects=sources.map { |s| File.join(dir,s['name']+'.o') }
    Dir.mktmpdir('tail-canonical-') do |tmp|
      canonical=File.join(tmp,'canonical.a'); _,err,st=Open3.capture3(ar,'qc',canonical,*objects)
      abort "canonical archive failed: #{err}" unless st.success?
      abort 'canonical archive mismatch' unless File.binread(archive)==File.binread(canonical)
    end
    a=JSON.parse(File.read(archive+'.provenance.json'))
    helpers=[RbConfig.ruby,File.join(File.dirname(__FILE__),'archive-runtime-tail.rb')].to_h { |p| [File.realpath(p),Digest::SHA256.file(p).hexdigest] }
    ar_inputs=objects.flat_map { |p| [p,p+'.provenance.json'] }.to_h { |p| [p,Digest::SHA256.file(p).hexdigest] }
    expected={'format'=>'next-runtime-tail-archive-v1','tool'=>{'path'=>File.realpath(ar),'sha256'=>Digest::SHA256.file(ar).hexdigest},'helpers'=>helpers,'argv'=>[ar,'qc',archive,*objects],'inputs'=>ar_inputs,'archive_sha256'=>Digest::SHA256.file(archive).hexdigest}
    abort 'archive provenance mismatch' unless a==expected
    records={}
    objects.zip(sources).each do |obj,s|
      nm_out,err,st=Open3.capture3(nm,'--defined-only','--extern-only','--format=posix',obj)
      abort "invalid object #{obj}: #{err}" unless st.success?
      actual=nm_out.lines.map do |line|
        fields=line.split
        abort "unrecognized nm output: #{line}" unless fields.size >= 2 && fields[1].match?(/\A[A-Za-z?]\z/)
        {'name'=>fields[0], 'kind'=>fields[1]}
      end.sort_by { |entry| [entry.fetch('name'), entry.fetch('kind')] }
      abort "exports mismatch: #{obj}" unless actual==s.fetch('exports')
      deps=Shellwords.split(File.read(obj+'.d').gsub("\\\n",' ').sub(/\A.*?:/, '')).map { |d| File.expand_path(d,build) }.uniq.sort
      abort "unpinned dependency: #{obj}" if deps.empty? || deps.any? { |d| !pins.key?(d) }
      record=JSON.parse(File.read(obj+'.provenance.json'))
      abort 'invalid provenance format' unless record.fetch('format')=='next-libm-compile-v1'
      source=roots['source']; kernel=roots['kernel']; sdk=roots['sdk']
      inc=if s['name']=='except'
        ["-I#{source}/objc-34","-I#{source}/libc-34.1/usr.include","-I#{source}/cc-31.1/include","-I#{kernel}","-I#{kernel}/kern",'-fnext-pointer-target-qualifier-compat']
      else
        ["-I#{source}/libc-34.1/libc/next/ansi","-I#{source}/libc-34.1/libc","-I#{source}/libc-34.1/usr.include","-I#{source}/cc-31.1/include","-I#{kernel}","-I#{sdk}/usr/include/defaults"]
      end
      argv=[compiler,'--target=m68k-next-nextstep',"--sysroot=#{sdk}",*inc,'-mcpu=M68040','-std=gnu89','-fcommon','-fwritable-strings','-fno-builtin','-fno-stack-protector','-fno-pic','-fno-unwind-tables','-fno-asynchronous-unwind-tables','-msoft-float',"-O#{profile}",'-MD','-MF',obj+'.d','-c',File.join(source,s['path']),'-o',obj]
      abort "argv mismatch: #{obj}" unless record.fetch('argv')==argv
      abort "compiler mismatch: #{obj}" unless record.fetch('compiler')=={'path'=>File.realpath(compiler),'sha256'=>Digest::SHA256.file(compiler).hexdigest}
      abort "input mismatch: #{obj}" unless record.fetch('inputs')==deps.to_h { |d| [d,pins.fetch(d)] }
      abort "object mismatch: #{obj}" unless record.fetch('object_sha256')==Digest::SHA256.file(obj).hexdigest
      records[obj]=record
    end
    tools=%w[compiler ar nm].to_h { |k| [k,{'path'=>File.realpath(o.fetch(k)),'sha256'=>Digest::SHA256.file(o.fetch(k)).hexdigest}] }
    File.write(o.fetch('receipt'),JSON.pretty_generate({'format'=>'next-runtime-tail-receipt-v1','profile'=>profile,'inputs'=>pins,'tools'=>tools,'objects'=>records,'archive_provenance'=>a,'archive'=>{'path'=>archive,'sha256'=>Digest::SHA256.file(archive).hexdigest}})+"\n")
  end
  puts "Verified #{sources.size} original runtime tail sources and #{pins.size} pins"
rescue KeyError,TypeError,Errno::ENOENT,JSON::ParserError => e
  abort "invalid runtime tail inputs: #{e.message}"
end
