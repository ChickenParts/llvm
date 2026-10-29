#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest';require 'json';require 'fileutils';require 'open3';require 'optparse'
o={}
OptionParser.new do |p|
 p.on('--source-root DIR'){|v|o[:source]=v}
 p.on('--output-dir DIR'){|v|o[:output]=v}
 p.on('--verify'){o[:verify]=true}
end.parse!
abort 'missing/unexpected arguments' unless ARGV.empty? && o[:source] && o[:output]
source=File.realpath(o[:source]);output=File.expand_path(o[:output]);root=File.realpath(__dir__)
inside=->(a,b){a==b || a.start_with?(b+'/')}
abort 'dedicated /mnt/build/llvm output required' unless output.start_with?('/mnt/build/llvm/')
abort 'output overlaps inputs' if [source,root].any?{|p|inside.call(output,p)||inside.call(p,output)}
cursor='/'
output.split('/').reject(&:empty?).each{|p|cursor=File.join(cursor,p);abort 'symlink in output' if File.symlink?(cursor)}
sha=->(p){Digest::SHA256.file(p).hexdigest};m=JSON.parse(File.read(root+'/profile.json'))
m.fetch('helpers').each{|f,h|abort "helper changed: #{f}" unless sha.call(root+'/'+f)==h}
FileUtils.mkdir_p(output) unless o[:verify]
allowed=m.fetch('files').keys.map{|p|File.basename(p)}+m.fetch('helpers').keys+['profile-receipt.json']
abort 'unexpected derived files' unless (Dir.children(output)-allowed).empty?
m.fetch('files').each do |rel,pin|
 input=File.realpath(source+'/'+rel);abort 'source escape' unless inside.call(input,source)
 abort 'original hash mismatch' unless sha.call(input)==pin.fetch('original_sha256')
 patch=root+'/'+pin.fetch('patch');abort 'patch hash mismatch' unless sha.call(patch)==pin.fetch('patch_sha256')
 dest=output+'/'+File.basename(rel);abort 'derived alias' if File.symlink?(dest) || (File.file?(dest) && File.stat(dest).nlink>1)
 if !o[:verify] && !File.exist?(dest)
  FileUtils.cp(input,dest);text,status=Open3.capture2e('patch','--batch','--fuzz=0',dest,patch);abort text unless status.success?
 end
 abort 'derived hash mismatch' unless File.file?(dest) && sha.call(dest)==pin.fetch('derived_sha256')
end
m.fetch('helpers').each do |f,h|
 dest=output+'/'+f;abort 'helper alias' if File.symlink?(dest) || (File.file?(dest) && File.stat(dest).nlink>1)
 FileUtils.cp(root+'/'+f,dest) unless o[:verify] || File.exist?(dest)
 abort 'derived helper hash mismatch' unless sha.call(dest)==h
end
receipt=m.merge('source_root'=>source,'output_dir'=>output,'metadata_sha256'=>sha.call(root+'/profile.json'),'stage_sha256'=>sha.call(__FILE__))
path=output+'/profile-receipt.json';abort 'receipt alias' if File.symlink?(path) || (File.file?(path) && File.stat(path).nlink>1)
if o[:verify]
 abort 'receipt mismatch' unless JSON.parse(File.read(path))==receipt
else
 File.write(path,JSON.pretty_generate(receipt)+"\n")
end
puts "next31 calibrated-color profile verified: #{output}"
