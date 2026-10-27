#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json';require 'tmpdir';require 'open3';require 'shellwords';require 'rbconfig'
abort 'expected manifest, source root, kernel root, SDK, clang, ar, nm, checker, wrapper' unless ARGV.size==9
manifest,source,kernel,sdk,clang,ar,nm,checker,wrapper=ARGV
Dir.mktmpdir('direct-c-provenance') do |dir|
 m=JSON.parse(File.read(manifest));entry=m.fetch('sources').find{|s|File.basename(s['path'])=='qsort.c'};needed=[entry.fetch('path'),entry.fetch('makefile')];m['sources']=[entry];m['inputs']=m.fetch('inputs').select{|x|x['root']=='source' && needed.include?(x['path'])};mp=File.join(dir,'manifest.json');File.write(mp,JSON.generate(m))
 compiler=File.join(dir,'clang');File.write(compiler,"#!/bin/sh\nexec #{Shellwords.escape(File.realpath(clang))} \"$@\"\n");File.chmod(0755,compiler)
 obj=File.join(dir,'qsort.c.o');dep=obj+'.d';side=obj+'.json';planfile=File.join(dir,'plan.json');source_file=File.realpath(File.join(source,entry.fetch('path')))
 plan={'ruby'=>RbConfig.ruby,'checker'=>File.realpath(checker),'manifest'=>mp,'source_root'=>File.realpath(source),'kernel_root'=>File.realpath(kernel),'sdk_root'=>File.realpath(sdk),'compiler'=>compiler,'target'=>'m68k-next-nextstep','profile'=>'0','source'=>source_file,'object'=>obj,'sidecar'=>side,'depfile'=>dep,'include_dirs'=>[],'flags'=>%w[-mcpu=M68040 -std=gnu89 -fcommon -fwritable-strings -fno-builtin -fno-stack-protector -fno-pic -fno-unwind-tables -fno-asynchronous-unwind-tables -O0 -msoft-float -Wno-error=return-mismatch -Wno-error=int-conversion -Wno-error=incompatible-function-pointer-types]}
 File.write(planfile,JSON.generate(plan));out,err,status=Open3.capture3(RbConfig.ruby,wrapper,planfile);abort "fixture compile failed #{out}#{err}" unless status.success?
 archive=File.join(dir,'gen.a');out,err,status=Open3.capture3(ar,'crs',archive,obj);abort "fixture archive failed #{out}#{err}" unless status.success?
 objects=File.join(dir,'objects.json');File.write(objects,JSON.generate({'object_paths'=>[obj],'plans'=>{obj=>planfile},'archives'=>{'gen'=>archive}}));receipt=File.join(dir,'receipt.json')
 args=[RbConfig.ruby,checker,'--manifest',mp,'--source-root',source,'--kernel-root',kernel,'--sdk-root',sdk,'--objects-json',objects,'--nm',nm,'--ar',ar,'--clang',compiler,'--receipt',receipt]
 out,err,status=Open3.capture3(*args);abort "fixture baseline failed #{out}#{err}" unless status.success?
 stat=File.stat(compiler);File.open(compiler,'a'){|f|f.puts '# replaced compiler'};File.utime(stat.atime,stat.mtime,compiler);abort 'mtime not preserved' unless File.stat(compiler).mtime==stat.mtime
 out,err,status=Open3.capture3(*args);abort "stale compiler not rejected #{out}#{err}" if status.success? || !err.include?('compiler identity mismatch')
 puts 'compiler replacement with preserved mtime rejected'
end
