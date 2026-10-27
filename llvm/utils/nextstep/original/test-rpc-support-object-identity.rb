#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json';require 'tmpdir';require 'digest';require 'open3'
abort 'expected checker, objects JSON and checker arguments' if ARGV.size < 3
checker,objects,*args=ARGV;original=JSON.parse(File.read(objects)); object=original.fetch('object_paths').find{|p|File.basename(p)=='mcast_args.c.o'};abort 'mcast_args object missing' unless object
Dir.mktmpdir('group-object-identity') do |dir|
 copy=File.join(dir,'mcast_args.c.o'); bytes=File.binread(object); bytes.setbyte(bytes.size-1,bytes.getbyte(bytes.size-1)^1); File.binwrite(copy,bytes)
 old_plan=original.fetch('plans').delete(object);plan=JSON.parse(File.read(old_plan)); old_sidecar=plan.fetch('sidecar'); sidecar=JSON.parse(File.read(old_sidecar));new_sidecar=File.join(dir,'mcast_args.c.o.json');plan['object']=copy;plan['sidecar']=new_sidecar
 new_plan=File.join(dir,'plan.json');File.write(new_plan,JSON.generate(plan));sidecar['object']=copy;sidecar['object_sha256']=Digest::SHA256.file(copy).hexdigest;sidecar['plan_sha256']=Digest::SHA256.file(new_plan).hexdigest;sidecar['argv'].map!{|v|v==object ? copy : v};File.write(new_sidecar,JSON.generate(sidecar))
 original['object_paths'].map!{|p|p==object ? copy : p};original['plans'][copy]=new_plan;modified=File.join(dir,'objects.json');File.write(modified,JSON.generate(original));receipt=File.join(dir,'receipt.json')
 out,err,status=Open3.capture3('ruby',checker,*args,'--objects-json',modified,'--receipt',receipt)
 abort "object tampering was not rejected as an archive identity mismatch: #{out}#{err}" if status.success? || !err.include?('archive canonical mismatch')
 puts 'tampered object rejected by archive member identity check'
original=JSON.parse(File.read(objects));rpc_objects=original.fetch('object_paths').select{|p|File.basename(original.fetch('plans').fetch(p)).start_with?('rpc-')};abort 'rpc members missing' if rpc_objects.empty?
rpc_copies=rpc_objects.map do |p|
 dst=File.join(dir,File.basename(p));content=File.binread(p);content << "\n" * 9 if File.basename(p)=='mcast_args.c.o';File.binwrite(dst,content);dst
end
ar=args[args.index('--ar')+1];tampered_archive=File.join(dir,'tampered.a');out,err,status=Open3.capture3(ar,'crsD',tampered_archive,*rpc_copies);abort "tampered archive creation failed #{out}#{err}" unless status.success?
original['archives']['rpc']=tampered_archive;bad_archive=File.join(dir,'bad-archive.json');File.write(bad_archive,JSON.generate(original))
out,err,status=Open3.capture3('ruby',checker,*args,'--objects-json',bad_archive,'--receipt',receipt)
abort "newline archive tampering was not rejected: #{out}#{err}" if status.success? || !err.include?('archive canonical mismatch')
puts 'newline archive-member tampering rejected'
end
