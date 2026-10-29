#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require_relative 'bundle'
require 'tmpdir'
Dir.mktmpdir('next31-tar-', '/mnt/build/llvm') do |dir|
 archive=dir+'/results.tar'
 write=lambda do |entries|
  File.open(archive,'wb') do |f|
   entries.each do |name,data,type|
    f.write(Gem::Package::TarHeader.new(name:name,prefix:'',mode:0755,uid:0,gid:0,size:data.bytesize,mtime:0,typeflag:type,magic:'ustar').to_s)
    f.write(data);f.write("\0"*((512-data.bytesize%512)%512))
   end
   f.write("\0"*1024)
  end
 end
 allowed=['payload']
 [['5','nextvm'],['0','nextvm/']].each do |type,name|
  write.call([[name,'',type],['nextvm/payload','content','0']])
  raise 'directory encoding failed' unless Next31ColorBundle.read_entries(archive,allowed)=={'payload'=>'content'}
 end
 [
  [['nextvm/payload','a','0'],['nextvm/payload','b','0']],
  [['nextvm/','bad','0']], [['nextvm/unknown/','','0']],
  [['nextvm/payload','','2']], [['nextvm/../escape','x','0']],
  [['nextvm/payload','x','0'],['nextvm/extra','x','0']]
 ].each do |entries|
  write.call(entries)
  rejected=false
  begin
   Next31ColorBundle.read_entries(archive,allowed)
  rescue RuntimeError
   rejected=true
  end
  raise "accepted unsafe archive #{entries.inspect}" unless rejected
 end
end
puts 'next31 archive encoding and rejection checks PASS'
