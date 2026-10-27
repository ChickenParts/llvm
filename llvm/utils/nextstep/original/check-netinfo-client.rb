#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'rbconfig'; require 'tmpdir'; require 'json'; require 'digest'; require 'optparse'; require 'pathname'; require 'open3'
o={}; OptionParser.new{|p|p.on('--manifest PATH'){|v|o[:manifest]=v};p.on('--source-root PATH'){|v|o[:source]=v};p.on('--kernel-root PATH'){|v|o[:kernel]=v};p.on('--sdk-root PATH'){|v|o[:sdk]=v};p.on('--generated-root PATH'){|v|o[:generated]=v};p.on('--stage-root PATH'){|v|o[:stage]=v};p.on('--generation-receipt PATH'){|v|o[:generation_receipt]=v};p.on('--objects-json PATH'){|v|o[:objects]=v};p.on('--nm PATH'){|v|o[:nm]=v};p.on('--ar PATH'){|v|o[:ar]=v};p.on('--clang PATH'){|v|o[:clang]=v};p.on('--receipt PATH'){|v|o[:receipt]=v}}.parse!
abort 'unexpected arguments' unless ARGV.empty?
hash=->p{Digest::SHA256.file(p).hexdigest}; m=JSON.parse(File.read(o.fetch(:manifest)));roots={};%w[source kernel sdk generated stage].each{|k|roots[k]=File.realpath(o[k.to_sym]) if o[k.to_sym]}
def checked(root,rel)
 abort "unsafe path #{rel}" if Pathname.new(rel).absolute? || rel.split('/').any?{|x|x.empty?||x=='..'} || Pathname.new(rel).cleanpath.to_s!=rel
 p=File.realpath(File.join(root,rel));abort "out-of-root #{rel}" unless p.start_with?(root+'/')&&File.file?(p);p
rescue Errno::ENOENT
 abort "missing input #{rel}"
end
receipt_path=o.fetch(:generation_receipt);abort 'generation receipt hash mismatch' unless hash.call(receipt_path)==m.fetch('generation_receipt_sha256')
generation=JSON.parse(File.read(receipt_path));abort 'generation did not complete cleanly' unless generation.fetch('ledger')=="NIHDR=0\nNBHDR=0\nNIXDR=0\nNICLNT=0\nSED=0\nNBXDR=0\n" && generation.fetch('all_guest_input_bytes_match') && generation.fetch('archived_sed_recipe_verified') && generation.fetch('guest_stopped')
%w[generator cpp].each{|key|tool=generation.fetch(key);abort "generation #{key} identity mismatch" unless hash.call(tool.fetch('source'))==tool.fetch('sha256')}
generation.fetch('outputs').each{|name,entry|path=File.join(roots.fetch('generated'),name);abort "generation output mismatch #{name}" unless hash.call(path)==entry.fetch('sha256') && File.size(path)==entry.fetch('bytes')}
abort 'generation controller mismatch' unless hash.call(File.join(roots.fetch('generated'),'run.sh'))==generation.fetch('controller').fetch('sha256')
generation.fetch('inputs').each{|name,entry|abort "generation input mismatch #{name}" unless hash.call(entry.fetch('source'))==entry.fetch('sha256') && hash.call(File.join(roots.fetch('generated'),name))==entry.fetch('sha256')}
inputs=m.fetch('inputs').reject{|entry|entry.fetch('root')=='stage' && !roots.key?('stage')}.map do |entry|
 path=checked(roots.fetch(entry.fetch('root')),entry.fetch('path'));actual=hash.call(path);abort "hash mismatch #{path}" unless actual==entry.fetch('sha256');entry.merge('absolute_path'=>path)
end
m.fetch('sources').each do |entry|
 make=checked(roots.fetch('source'),entry.fetch('makefile')); text=File.read(make).gsub(/\\\n/,' '); vars=text.lines.grep(/^\s*#{Regexp.escape(entry.fetch('variable'))}\s*=/).join(' ');abort "not in Makefile #{entry['path']}" unless vars.split(/[^A-Za-z0-9_.\/-]+/).include?(File.basename(entry.fetch('path')))
end
if o[:objects]
 data=JSON.parse(File.read(o[:objects]));obj=data.fetch('object_paths');abort 'invalid objects' unless obj.is_a?(Array)&&obj.all?{|p|p.is_a?(String)};abort 'duplicate object' unless obj.uniq.size==obj.size
 if o[:receipt]
  abort 'need nm ar clang' unless o[:nm]&&o[:ar]&&o[:clang]; sources=m.fetch('sources');abort 'object count mismatch' unless obj.size==sources.size
  pinned=inputs.to_h{|x|[x.fetch('absolute_path'),x.fetch('sha256')]};plans=data.fetch('plans');abort 'plan count mismatch' unless plans.keys.sort==obj.sort
  objects=sources.map do |s|
   name=File.basename(s.fetch('path')); candidates=obj.select{|p|File.basename(p)=="#{name}.o"};abort "object identity mismatch #{name}" unless candidates.size==1
   path=candidates.first;plan_path=plans.fetch(path);plan=JSON.parse(File.read(plan_path));sidecar=JSON.parse(File.read(plan.fetch('sidecar')));source=File.realpath(File.join(roots.fetch(s.fetch('root')),s.fetch('path')));compiler=File.realpath(o[:clang])
   abort "plan source/object mismatch #{name}" unless plan.fetch('source')==source && plan.fetch('object')==path && File.realpath(plan.fetch('compiler'))==compiler && plan.fetch('source_root')==roots.fetch('source') && plan.fetch('kernel_root')==roots.fetch('kernel') && plan.fetch('sdk_root')==roots.fetch('sdk') && plan.fetch('generated_root')==roots.fetch('generated') && plan.fetch('stage_root')==roots.fetch('stage') && plan.fetch('generation_receipt')==File.realpath(receipt_path)
flags=plan.fetch('flags').reject(&:empty?);profile=plan.fetch('profile')
qualifier="-fnext-pointer-target-qualifier-compat"
abort "invalid qualifier compatibility scope #{name}" unless flags.count(qualifier)==(name=="ni_glue.c" ? 1 : 0)
abort "unsupported provider profile #{name}" unless %w[0 1].include?(profile) && plan.fetch('target')=='m68k-next-nextstep' && flags.count{|x|x.match?(/\A-O(?:[0-9sz]|fast)\z/)}==1 && flags.include?("-O#{profile}") && flags.include?('-mcpu=M68040') && flags.count{|x|x.start_with?('-mcpu=')}==1 && flags.include?('-msoft-float') && !flags.include?('-m68881') && !flags.include?('-mhard-float') && !flags.include?('-pg')
   argv=[compiler,"--target=#{plan.fetch('target')}","--sysroot=#{plan.fetch('sdk_root')}"]+plan.fetch('include_dirs').map{|x|"-I#{x}"}+plan.fetch('flags').reject(&:empty?)+['-MD','-MF',plan.fetch('depfile'),'-MT',path,'-o',path,'-c',source]
   abort "compile plan mismatch #{name}" unless sidecar.fetch('plan_sha256')==hash.call(plan_path) && sidecar.fetch('argv')==argv && sidecar.fetch('compiler')==compiler && sidecar.fetch('source')==source && sidecar.fetch('object')==path
abort "compile evidence identity mismatch #{name}" unless sidecar.fetch('manifest_sha256')==hash.call(o[:manifest]) && sidecar.fetch('checker_sha256')==hash.call(__FILE__) && sidecar.fetch('wrapper_sha256')==hash.call(sidecar.fetch('wrapper'))
   abort "compiler identity mismatch #{name}" unless sidecar.fetch('compiler_sha256')==hash.call(compiler)
   abort "object identity mismatch #{name}" unless sidecar.fetch('object_sha256')==hash.call(path)
   abort "depfile identity mismatch #{name}" unless sidecar.fetch('depfile')==plan.fetch('depfile') && sidecar.fetch('depfile_sha256')==hash.call(plan.fetch('depfile'))
   deps=sidecar.fetch('dependencies');abort "source dependency missing #{name}" unless deps.any?{|x|x['path']==source}
   deps.each{|x|dep=x.fetch('path');digest=x.fetch('sha256');abort "dependency identity mismatch #{dep}" unless pinned[dep]==digest && hash.call(dep)==digest}
   defined,e,st=Open3.capture3(o[:nm],'-g','--defined-only',path);abort e unless st.success?;s.fetch('defines').each{|sym|abort "missing definition #{sym}" unless defined.lines.any?{|line|line.split.last==sym}}
   undefined,e,st=Open3.capture3(o[:nm],'-u',path);abort e unless st.success?
   {'source'=>s.fetch('path'),'group'=>s.fetch('group'),'object'=>path,'sha256'=>hash.call(path),'defined'=>defined.lines.map(&:strip),'undefined'=>undefined.lines.map(&:strip).reject(&:empty?),'compile'=>sidecar}
  end
  archives=data.fetch('archives');abort 'archive count mismatch' unless archives.keys.sort==sources.map{|x|x.fetch('group')}.uniq.sort
  archive_evidence = {}
  archives.each do |group,path|
   output,e,st=Open3.capture3(o[:ar],'t',path);abort e unless st.success?;expected=objects.select{|x|x['group']==group}.map{|x|File.basename(x['object'])};abort "archive membership mismatch #{group}" unless output.lines.map(&:strip).sort==expected.sort
Dir.mktmpdir('direct-c-canonical-archive') do |tmp|
 canonical=File.join(tmp,'expected.a');members=objects.select{|x|x['group']==group}.map{|x|x['object']}
 out,e,st=Open3.capture3(o[:ar],'crsD',canonical,*members);abort "canonical archive failed #{out}#{e}" unless st.success?
 abort "archive canonical mismatch #{group}" unless File.binread(path)==File.binread(canonical)
end
   record=JSON.parse(File.read(path+".json")); tool=File.realpath(o[:ar]); ruby=File.realpath(RbConfig.ruby); wrapper=File.realpath(File.join(__dir__,"archive-group-providers.rb")); members=objects.select{|x|x["group"]==group}.map{|x|x["object"]}
   expected_members=members.map{|member|{"path"=>member,"sha256"=>hash.call(member)}}
   expected_argv=[tool,"crsD",path,*members]
   abort "archive producer identity mismatch #{group}" unless record.fetch("archive")==path && record.fetch("archive_sha256")==hash.call(path) && record.fetch("tool")==tool && record.fetch("tool_sha256")==hash.call(tool) && record.fetch("ruby")==ruby && record.fetch("ruby_sha256")==hash.call(ruby) && record.fetch("wrapper")==wrapper && record.fetch("wrapper_sha256")==hash.call(wrapper) && record.fetch("argv")==expected_argv && record.fetch("members")==expected_members
   archive_evidence[group]={"path"=>path,"sha256"=>hash.call(path),"producer"=>record}
  end
  File.write(o[:receipt],JSON.pretty_generate({'scope'=>'original source component compile and archive qualification only','manifest_sha256'=>hash.call(o[:manifest]),'generation'=>{'receipt'=>File.realpath(receipt_path),'sha256'=>hash.call(receipt_path),'generator'=>generation.fetch('generator'),'cpp'=>generation.fetch('cpp')},'inputs'=>inputs,'objects'=>objects,'archives'=>archive_evidence,'tools'=>[o[:nm],o[:ar],o[:clang]].to_h{|p|[File.realpath(p),hash.call(p)]}})+"\n")
 end
end
puts "validated #{inputs.size} pinned inputs"
