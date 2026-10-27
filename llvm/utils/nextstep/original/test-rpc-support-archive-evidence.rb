#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'; require 'digest'; require 'open3'; require 'tmpdir'; require 'shellwords'; require 'rbconfig'
manifest,objects_path,checker,ar,archiver,*args=ARGV
m=JSON.parse(File.read(manifest));abort "expected nine provider members" unless m.fetch("sources").size==9 && m.fetch("sources").sum{|x|x.fetch("defines").size}==19
data=JSON.parse(File.read(objects_path));data.fetch('archives').each_value{|p|abort "missing archive evidence #{p}" unless File.file?(p+'.json')}
Dir.mktmpdir('group-ar-evidence') do |dir|
 # Rebuild both archives using one private archiver wrapper; its binary changes
 # without an mtime change after a successful qualification.
 fake_ar=File.join(dir,'ar');File.write(fake_ar,"#!/bin/sh\nexec #{Shellwords.escape(File.realpath(ar))} \"$@\"\n");File.chmod(0755,fake_ar)
 data.fetch('archives').each_key do |group|
  archive=File.join(dir,"#{group}.a");members=data.fetch('object_paths').select{|p|File.basename(data.fetch('plans').fetch(p)).start_with?("#{group}-")}
  out,err,st=Open3.capture3(RbConfig.ruby,archiver,fake_ar,archive,archive+'.json',*members);abort "archive fixture failed #{out}#{err}" unless st.success?
  data['archives'][group]=archive
 end
 objects=File.join(dir,'objects.json');File.write(objects,JSON.generate(data));receipt=File.join(dir,'receipt.json');cmd=[RbConfig.ruby,checker,*args,'--ar',fake_ar,'--objects-json',objects,'--receipt',receipt]
 out,err,st=Open3.capture3(*cmd);abort "archive fixture qualification failed #{out}#{err}" unless st.success?
 object=data.fetch("object_paths").find{|p|File.basename(p)=="inet_addr.c.o"};plan=JSON.parse(File.read(data.fetch("plans").fetch(object)));plan.fetch("flags") << "-fnext-pointer-target-qualifier-compat";badplan=File.join(dir,"bad-plan.json");File.write(badplan,JSON.generate(plan));bad=JSON.parse(File.read(objects));bad.fetch("plans")[object]=badplan;bad_objects=File.join(dir,"bad-objects.json");File.write(bad_objects,JSON.generate(bad))
 out,err,st=Open3.capture3(*cmd,"--objects-json",bad_objects);abort "out-of-scope compatibility flag accepted #{out}#{err}" if st.success? || !err.include?("invalid qualifier compatibility scope")
 puts "out-of-scope compatibility flag rejected"
 nm=args.fetch(args.index("--nm")+1); fake_nm=File.join(dir,"nm")
 %w[_clnt_sperror _authunix_create _many_cast_args _clnttcp_create _inet_addr _xdrrec_create].each do |name|
  File.write(fake_nm,"#!/bin/sh\n#{Shellwords.escape(nm)} \"$@\" | sed '/ #{name}$/d'\n");File.chmod(0755,fake_nm)
  out,err,st=Open3.capture3(*cmd,"--nm",fake_nm)
  abort "missing #{name} was accepted #{out}#{err}" if st.success? || !err.include?("missing definition #{name}")
 end
 puts "all additional required exports enforced"
 stat=File.stat(fake_ar);File.open(fake_ar,'a'){|f|f.puts '# replaced archiver'};File.utime(stat.atime,stat.mtime,fake_ar);abort 'mtime changed' unless File.stat(fake_ar).mtime==stat.mtime
 out,err,st=Open3.capture3(*cmd);abort "replaced archiver accepted #{out}#{err}" if st.success? || !err.include?('archive producer identity mismatch')
 puts 'archive producer replacement with preserved mtime rejected'
end
