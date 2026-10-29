#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'json'
require 'fileutils'
require 'open3'
require 'optparse'
options={}
OptionParser.new do |o|
 o.on('--source-root DIR'){|v|options[:source]=v}
 o.on('--output-dir DIR'){|v|options[:output]=v}
 o.on('--verify'){options[:verify]=true}
end.parse!
abort 'missing/unexpected arguments' unless ARGV.empty? && options[:source] && options[:output]
source=File.realpath(options[:source]);output=File.expand_path(options[:output]);root=File.realpath(__dir__)
inside=->(a,b){a==b || a.start_with?(b+'/')}
abort 'dedicated output below /mnt/build/llvm required' unless output.start_with?('/mnt/build/llvm/')
abort 'output overlaps inputs' if [source,root].any?{|p|inside.call(output,p)||inside.call(p,output)}
cursor='/'
output.split('/').reject(&:empty?).each{|p|cursor=File.join(cursor,p);abort 'symlink in output' if File.symlink?(cursor)}
sha=->(p){Digest::SHA256.file(p).hexdigest}
metadata=JSON.parse(File.read(root+'/profile.json'))
abort 'helper changed' unless sha.call(root+'/next31-image.h')==metadata.fetch('helper_sha256')
FileUtils.mkdir_p(output) unless options[:verify]
allowed=metadata.fetch('files').keys.map{|p|File.basename(p)}+%w[next31-image.h profile-receipt.json]
abort 'unexpected derived files' unless (Dir.children(output)-allowed).empty?
metadata.fetch('files').each do |rel,pin|
 input=File.realpath(source+'/'+rel);abort 'source escape' unless inside.call(input,source)
 abort 'original hash mismatch' unless sha.call(input)==pin.fetch('original_sha256')
 patch=root+'/'+pin.fetch('patch');abort 'patch hash mismatch' unless sha.call(patch)==pin.fetch('patch_sha256')
 dest=output+'/'+File.basename(rel);abort 'output symlink' if File.symlink?(dest)
 if !options[:verify] && !File.exist?(dest)
  FileUtils.cp(input,dest)
  text,status=Open3.capture2e('patch','--batch','--fuzz=0',dest,patch)
  abort text unless status.success?
 end
 abort 'derived hash mismatch' unless File.file?(dest) && sha.call(dest)==pin.fetch('derived_sha256')
end
header=output+'/next31-image.h';abort 'header symlink' if File.symlink?(header)
FileUtils.cp(root+'/next31-image.h',header) unless options[:verify] || File.exist?(header)
abort 'derived header mismatch' unless sha.call(header)==metadata.fetch('helper_sha256')
receipt=metadata.merge('source_root'=>source,'output_dir'=>output,'metadata_sha256'=>sha.call(root+'/profile.json'),'stage_sha256'=>sha.call(__FILE__))
path=output+'/profile-receipt.json';abort 'receipt symlink' if File.symlink?(path)
if options[:verify]
 abort 'receipt mismatch' unless JSON.parse(File.read(path))==receipt
else
 File.write(path,JSON.pretty_generate(receipt)+"\n")
end
puts "next31 packed-image profile verified: #{output}"
