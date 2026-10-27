#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json';require 'open3';require 'tmpdir';require 'fileutils';require 'rbconfig'
checker,manifest,*args=ARGV
m=JSON.parse(File.read(manifest));exports=m.fetch("sources").flat_map{|entry|entry.fetch("defines")}
required=%w[_ni_open _ni_root _ni_pathsearch _ni_namelist_insert _ni_proplist_insert _ni_create _ni_proplist_free _ni_free _ni_children _ni_self _ni_read _ni_name_match _ni_name_dup _ni_idlist_free]
abort "missing required client exports #{(required-exports).join(",")}" unless (required-exports).empty?

out,err,st=Open3.capture3(RbConfig.ruby,checker,'--manifest',manifest,*args);abort "valid inputs rejected #{out}#{err}" unless st.success?
Dir.mktmpdir('ni-generation-test') do |dir|
 receipt=args[args.index('--generation-receipt')+1];copy=File.join(dir,'receipt.json');FileUtils.cp(receipt,copy);File.open(copy,'a'){|f|f.puts ' '};modified=args.dup;modified[modified.index('--generation-receipt')+1]=copy
 out,err,st=Open3.capture3(RbConfig.ruby,checker,'--manifest',manifest,*modified);abort "tampered generation receipt accepted #{out}#{err}" if st.success?
 puts 'tampered generation receipt rejected'
 m=JSON.parse(File.read(manifest))
 [["generated","ni_prot_clnt.c"],["stage","netinfo/ni_prot.h"],["source","libc-34.1/usr.include/netinfo/ni_prot.x"]].each do |root,victim|
  original=args[args.index("--#{root}-root")+1];copyroot=File.join(dir,root);FileUtils.mkdir_p(copyroot)
  m.fetch("inputs").select{|e|e.fetch("root")==root}.each do |entry|
   dest=File.join(copyroot,entry.fetch("path"));FileUtils.mkdir_p(File.dirname(dest));FileUtils.cp(File.join(original,entry.fetch("path")),dest)
  end
  File.open(File.join(copyroot,victim),"a"){|f|f.puts " "};changed=args.dup;changed[changed.index("--#{root}-root")+1]=copyroot
  out,err,st=Open3.capture3(RbConfig.ruby,checker,"--manifest",manifest,*changed);abort "tampered #{root} input accepted #{out}#{err}" if st.success?
  puts "tampered #{root} input rejected"
 end
end
