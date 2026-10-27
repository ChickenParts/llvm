#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json';require 'digest';require 'open3';require 'fileutils'
abort 'expected plan path' unless ARGV.size==1
plan_path=ARGV.fetch(0);p=JSON.parse(File.read(plan_path));hash=->(f){Digest::SHA256.file(f).hexdigest}
checker=[p.fetch('ruby'),p.fetch('checker'),'--manifest',p.fetch('manifest'),'--source-root',p.fetch('source_root'),'--kernel-root',p.fetch('kernel_root'),'--sdk-root',p.fetch('sdk_root'),'--generated-root',p.fetch('generated_root'),'--stage-root',p.fetch('stage_root'),'--generation-receipt',p.fetch('generation_receipt')]
verify=lambda do
 out,err,status=Open3.capture3(*checker);abort "input validation failed: #{out}#{err}" unless status.success?
end
manifest_hash=hash.call(p.fetch('manifest')); checker_hash=hash.call(p.fetch('checker')); wrapper_hash=hash.call(__FILE__)
verify.call
compiler=File.realpath(p.fetch('compiler'));compiler_hash=hash.call(compiler)
object=p.fetch('object');sidecar=p.fetch('sidecar');depfile=p.fetch('depfile')
[object,sidecar,depfile].each do |path|
 begin
  st=File.lstat(path);abort "unsafe existing output #{path}" unless st.file? && !st.symlink? && st.nlink==1
 rescue Errno::ENOENT
 end
end
FileUtils.mkdir_p(File.dirname(object))
argv=[compiler,"--target=#{p.fetch('target')}","--sysroot=#{p.fetch('sdk_root')}"]+p.fetch('include_dirs').map{|x|"-I#{x}"}+p.fetch('flags').reject(&:empty?)+['-MD','-MF',depfile,'-MT',object,'-o',object,'-c',p.fetch('source')]
out,err,status=Open3.capture3(*argv);$stdout.write(out);$stderr.write(err);abort "compile failed: #{p['source']}" unless status.success?
verify.call
abort 'compile evidence changed during compile' unless hash.call(p.fetch('manifest'))==manifest_hash && hash.call(p.fetch('checker'))==checker_hash && hash.call(__FILE__)==wrapper_hash
abort 'compiler changed during compile' unless hash.call(compiler)==compiler_hash
manifest=JSON.parse(File.read(p.fetch('manifest')));roots={'source'=>File.realpath(p.fetch('source_root')),'kernel'=>File.realpath(p.fetch('kernel_root')),'sdk'=>File.realpath(p.fetch('sdk_root')),'generated'=>File.realpath(p.fetch('generated_root')),'stage'=>File.realpath(p.fetch('stage_root'))};pinned=manifest.fetch('inputs').to_h{|x|[File.realpath(File.join(roots.fetch(x.fetch('root')),x.fetch('path'))),x.fetch('sha256')]}
deps=File.read(depfile).gsub(92.chr+10.chr,' ').sub(/\A[^:]+:\s*/,'').split.map{|f|File.realpath(f)}.uniq
entries=deps.map{|f| actual=hash.call(f);abort "unpinned compiler dependency #{f}" unless pinned[f]==actual;{'path'=>f,'sha256'=>actual}}
abort 'source absent in dependencies' unless deps.include?(File.realpath(p.fetch('source')))
record={'manifest_sha256'=>manifest_hash,'checker_sha256'=>checker_hash,'wrapper'=>File.realpath(__FILE__),'wrapper_sha256'=>wrapper_hash,'plan_sha256'=>hash.call(plan_path),'compiler'=>compiler,'compiler_sha256'=>compiler_hash,'argv'=>argv,'source'=>File.realpath(p.fetch('source')),'object'=>object,'object_sha256'=>hash.call(object),'depfile'=>depfile,'depfile_sha256'=>hash.call(depfile),'dependencies'=>entries}
File.write(sidecar,JSON.pretty_generate(record)+"\n")
