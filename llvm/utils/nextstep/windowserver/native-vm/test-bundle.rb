#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'
require 'digest'
require 'fileutils'
require 'open3'
require 'tmpdir'
parent,source,server,clang,which=ARGV
abort 'usage: test-bundle.rb TEST_PARENT SOURCE SERVER CLANG [valid]' unless clang
FileUtils.mkdir_p(parent)
sha=->(p) { Digest::SHA256.file(p).hexdigest }
manifest=JSON.parse(File.read(File.join(__dir__,'inputs.json')))
Dir.mktmpdir('native-vm-',parent) do |tmp|
  root=tmp+'/source'; FileUtils.mkdir_p(root)
  manifest.fetch('inputs').each_key { |rel| p=root+'/'+rel; FileUtils.mkdir_p(File.dirname(p)); FileUtils.cp(source+'/'+rel,p) }
  build=tmp+'/build'; FileUtils.mkdir_p(build)
  config={'build'=>build,'source_root'=>root,'server'=>File.realpath(server),'server_sha256'=>sha.call(server),'clang'=>clang,'sed'=>'/usr/bin/sed','tar'=>'/usr/bin/tar'}
  path=tmp+'/config.json'
  run=->(mode='bundle') { File.write(path,JSON.generate(config)); Open3.capture3(RbConfig.ruby,File.join(__dir__,'bundle.rb'),mode,path) }
  out,err,status=run.call
  abort "valid original recipe bundle rejected (feature missing): #{err}\n#{out}" unless status.success?
  receipt=build+'/bundle-receipt.json'; archive=build+'/nextvm.tar'
  abort 'bundle receipt/archive absent' unless File.file?(receipt) && File.file?(archive)
  record=JSON.parse(File.read(receipt))
  %w[registernames.ps exec_copyright.ps].each { |n| abort "generated #{n} differs from archived recipe output" unless sha.call(build+'/payload/nextvm/source/DEVELOP-mc68020/'+n)==manifest.fetch('inputs').fetch('product/'+n) }
  abort 'input/payload identity incomplete' unless record.fetch('inputs').size==71 && record.fetch('payload').size==70
  abort 'invalid host/runtime boundary' unless record.fetch('runtime_status')=='NOT_EXECUTED'
  puts 'Original recipe outputs, all source pins and bundle identity verified'
  next if which=='valid'
  out,err,status=run.call('check'); abort "live check failed: #{err}" unless status.success?
  header=root+'/include/environment.h'; original=File.binread(header); File.open(header,'a') { |f| f.puts 'changed test input' }
  _,err,status=run.call
  abort "changed original source accepted: #{err}" if status.success? || File.exist?(receipt) || File.exist?(archive)
  File.binwrite(header,original)
  _,err,status=run.call; abort "recovery failed: #{err}" unless status.success?
  file=build+'/payload/nextvm/source/product/errs.ps'; old=File.binread(file); File.open(file,'a') { |f| f.puts 'changed payload' }
  _,err,status=run.call('check'); abort "changed payload accepted: #{err}" if status.success? || File.exist?(receipt)
  File.binwrite(file,old)
  _,err,status=run.call; abort "payload recovery failed: #{err}" unless status.success?
current=JSON.parse(File.read(receipt)); current['commands']['cpp'].insert(1,'-DUNRECORDED_PROFILE')
File.write(receipt,JSON.generate(current))
_,err,status=run.call('check'); abort "mutated producing argv accepted: #{err}" if status.success? || File.exist?(receipt)
_,err,status=run.call; abort "argv recovery failed: #{err}" unless status.success?
current=JSON.parse(File.read(receipt)); current['payload'].delete('source/product/errs.ps')
File.write(receipt,JSON.generate(current))
_,err,status=run.call('check'); abort "incomplete payload receipt accepted: #{err}" if status.success? || File.exist?(receipt)
_,err,status=run.call; abort "membership recovery failed: #{err}" unless status.success?
  sentinel=tmp+'/sentinel'; File.write(sentinel,'unchanged')
  File.unlink(file); File.symlink(sentinel,file)
  _,err,status=run.call; abort "output symlink accepted: #{err}" if status.success? || File.read(sentinel)!='unchanged'
  File.unlink(file); File.link(sentinel,file)
  _,err,status=run.call; abort "output hardlink accepted: #{err}" if status.success? || File.read(sentinel)!='unchanged'
  File.unlink(file)
  _,err,status=run.call; abort "alias recovery failed: #{err}" unless status.success?
  original_build=config['build']; config['build']=root
  _,err,status=run.call; abort "overlapping source/output accepted: #{err}" if status.success?
  abort 'source overwritten by overlap probe' unless manifest.fetch('inputs').all? { |rel,h| sha.call(root+'/'+rel)==h }
  config['build']=original_build
  config['server_sha256']='0'*64
  _,err,status=run.call; abort "changed server pin accepted: #{err}" if status.success? || File.exist?(receipt)
  puts 'Source/server mutations, live payload corruption, output aliases and input overlap rejected; recovery passes'
end
