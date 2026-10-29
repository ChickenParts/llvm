#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'tmpdir'
require 'fileutils'
require 'open3'
require 'rbconfig'
source=File.realpath(ARGV.fetch(0));helper=File.join(__dir__,'stage.rb')
Dir.mktmpdir('next31-image-stage-', '/mnt/build/llvm') do |root|
 input=File.join(root,'original');out=File.join(root,'derived');FileUtils.mkdir_p(input+'/product')
 %w[ipcstream.c windowimage.c].each{|f|FileUtils.cp(source+'/product/'+f,input+'/product/'+f)}
 run=->(*args){Open3.capture2e(RbConfig.ruby,helper,'--source-root',input,'--output-dir',out,*args)}
 text,status=run.call;abort text unless status.success?
 text,status=run.call('--verify');abort text unless status.success?
 File.open(out+'/windowimage.c','a'){|f|f.puts('changed')}
 text,status=run.call('--verify');abort 'altered derived input accepted' if status.success?
 FileUtils.rm_f(out+'/windowimage.c');run.call
 File.open(input+'/product/ipcstream.c','a'){|f|f.puts('changed')}
 text,status=run.call;abort 'altered archive source accepted' if status.success?
 FileUtils.cp(source+'/product/ipcstream.c',input+'/product/ipcstream.c')
 FileUtils.rm_f(out+'/next31-image.h');File.symlink(File.join(__dir__,'next31-image.h'),out+'/next31-image.h')
 text,status=run.call('--verify');abort 'symlinked derived header accepted' if status.success?
 puts 'next31 image profile staging tests PASS'
end
