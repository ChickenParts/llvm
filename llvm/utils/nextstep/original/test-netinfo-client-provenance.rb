#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'; require 'tmpdir'; require 'open3'; require 'shellwords'; require 'rbconfig'
abort 'expected plan, manifest, ar, nm, wrapper' unless ARGV.size==6
original_plan,manifest,ar,nm,wrapper,archiver=ARGV
Dir.mktmpdir('group-provenance') do |dir|
 p=JSON.parse(File.read(original_plan)); m=JSON.parse(File.read(manifest))
 m['sources'].select!{|s|File.basename(s.fetch('path'))=='ni_glue.c'}
 mp=File.join(dir,'manifest.json'); File.write(mp,JSON.generate(m))
 compiler=File.join(dir,'clang'); File.write(compiler,"#!/bin/sh\nexec #{Shellwords.escape(File.realpath(p.fetch('compiler')))} \"$@\"\n"); File.chmod(0755,compiler)
 object=File.join(dir,'ni_glue.c.o'); p.merge!('manifest'=>mp,'compiler'=>compiler,'object'=>object,'sidecar'=>object+'.json','depfile'=>object+'.d')
 plan=File.join(dir,'plan.json');File.write(plan,JSON.generate(p))
 out,err,status=Open3.capture3(RbConfig.ruby,wrapper,plan);abort "compile failed #{out}#{err}" unless status.success?
 archive=File.join(dir,'netinfo.a');out,err,status=Open3.capture3(RbConfig.ruby,archiver,ar,archive,archive+'.json',object);abort "archive failed #{out}#{err}" unless status.success?
 objects=File.join(dir,'objects.json');File.write(objects,JSON.generate({'object_paths'=>[object],'plans'=>{object=>plan},'archives'=>{'netinfo'=>archive}}))
 args=[RbConfig.ruby,p.fetch('checker'),'--manifest',mp,*%w[source kernel sdk generated stage].flat_map{|x|["--#{x}-root",p.fetch("#{x}_root")]},'--generation-receipt',p.fetch('generation_receipt'),'--objects-json',objects,'--nm',nm,'--ar',ar,'--clang',compiler,'--receipt',File.join(dir,'receipt.json')]
 out,err,status=Open3.capture3(*args);abort "baseline failed #{out}#{err}" unless status.success?
 st=File.stat(compiler);File.open(compiler,'a'){|f|f.puts '# replaced'};File.utime(st.atime,st.mtime,compiler)
 abort 'mtime changed' unless File.stat(compiler).mtime==st.mtime
 out,err,status=Open3.capture3(*args);abort "compiler replacement accepted #{out}#{err}" if status.success? || !err.include?('compiler identity mismatch')
 puts 'compiler replacement with preserved mtime rejected'
end
