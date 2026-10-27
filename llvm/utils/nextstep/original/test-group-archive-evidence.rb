#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'; require 'digest'; require 'open3'; require 'tmpdir'; require 'shellwords'; require 'rbconfig'
manifest,objects_path,checker,ar,archiver,*args=ARGV
m=JSON.parse(File.read(manifest));expected={'gen'=>%w[__old_getgrent __old_setgrent __old_endgrent __old_getgrgid __old_getgrnam __old_setgrfile __old_fgetgrent _setgrjunk], 'netinfo'=>%w[_getgrent _setgrent _endgrent _getgrgid _getgrnam _setgrfile]}
expected.each{|group,names|actual=m.fetch('sources').find{|s|s['group']==group}.fetch('defines');abort "missing required exports #{(names-actual).join(',')}" unless (names-actual).empty?}
data=JSON.parse(File.read(objects_path));data.fetch('archives').each_value{|p|abort "missing archive evidence #{p}" unless File.file?(p+'.json')}
Dir.mktmpdir('group-ar-evidence') do |dir|
 # Rebuild both archives using one private archiver wrapper; its binary changes
 # without an mtime change after a successful qualification.
 fake_ar=File.join(dir,'ar');File.write(fake_ar,"#!/bin/sh\nexec #{Shellwords.escape(File.realpath(ar))} \"$@\"\n");File.chmod(0755,fake_ar)
 data.fetch('archives').each_key do |group|
  archive=File.join(dir,"#{group}.a");members=data.fetch('object_paths').select{|p|data.fetch('plans').fetch(p).include?("/#{group}-")}
  out,err,st=Open3.capture3(RbConfig.ruby,archiver,fake_ar,archive,archive+'.json',*members);abort "archive fixture failed #{out}#{err}" unless st.success?
  data['archives'][group]=archive
 end
 objects=File.join(dir,'objects.json');File.write(objects,JSON.generate(data));receipt=File.join(dir,'receipt.json');cmd=[RbConfig.ruby,checker,*args,'--ar',fake_ar,'--objects-json',objects,'--receipt',receipt]
 out,err,st=Open3.capture3(*cmd);abort "archive fixture qualification failed #{out}#{err}" unless st.success?
 nm=args.fetch(args.index("--nm")+1); fake_nm=File.join(dir,"nm")
 %w[_getgrgid _getgrnam _setgrfile __old_fgetgrent _setgrjunk].each do |name|
  File.write(fake_nm,"#!/bin/sh\n#{Shellwords.escape(nm)} \"$@\" | sed '/ #{name}$/d'\n");File.chmod(0755,fake_nm)
  out,err,st=Open3.capture3(*cmd,"--nm",fake_nm)
  abort "missing #{name} was accepted #{out}#{err}" if st.success? || !err.include?("missing definition #{name}")
 end
 puts "all additional required exports enforced"
 stat=File.stat(fake_ar);File.open(fake_ar,'a'){|f|f.puts '# replaced archiver'};File.utime(stat.atime,stat.mtime,fake_ar);abort 'mtime changed' unless File.stat(fake_ar).mtime==stat.mtime
 out,err,st=Open3.capture3(*cmd);abort "replaced archiver accepted #{out}#{err}" if st.success? || !err.include?('archive producer identity mismatch')
 puts 'archive producer replacement with preserved mtime rejected'
end
