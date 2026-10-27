#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json';require 'open3';require 'tmpdir';require 'fileutils';require 'rbconfig'
checker,manifest,*args=ARGV
m=JSON.parse(File.read(manifest)); expected=%w[auth_unix authunix_prot clnt_perror clnt_tcp mcast_args rpc_callmsg xdr_rec inet_addr inet_ntoa].sort
abort 'wrong member set' unless m.fetch('sources').map{|x|File.basename(x.fetch('path'),'.c')}.sort==expected
out,err,st=Open3.capture3(RbConfig.ruby,checker,'--manifest',manifest,*args);abort "valid inputs rejected #{out}#{err}" unless st.success?
Dir.mktmpdir('rpc-input-test') do |dir|
 source=args[args.index('--source-root')+1]
 m.fetch('inputs').select{|x|x.fetch('root')=='source'}.each do |x|
  target=File.join(dir,x.fetch('path'));FileUtils.mkdir_p(File.dirname(target));FileUtils.cp(File.join(source,x.fetch('path')),target)
 end
 %w[libc-34.1/libc/rpc/mcast_args.c libc-34.1/usr.include/rpc/rpc.h libc-34.1/libc/rpc/Makefile].each do |path|
  victim=File.join(dir,path);bytes=File.binread(victim);File.open(victim,"a"){|f|f.puts " "};bad=args.dup;bad[bad.index("--source-root")+1]=dir
  out,err,st=Open3.capture3(RbConfig.ruby,checker,"--manifest",manifest,*bad);abort "tampered #{path} accepted #{out}#{err}" if st.success?
  File.binwrite(victim,bytes);puts "original RPC input tampering rejected: #{path}"
 end
end
