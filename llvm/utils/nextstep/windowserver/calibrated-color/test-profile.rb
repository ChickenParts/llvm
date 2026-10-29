#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require_relative 'bundle'
require 'tmpdir'
config,profile,receipt=ARGV
abort 'usage: test-profile.rb CONFIG PROFILE LINK_RECEIPT' unless ARGV.size==3
source=JSON.parse(File.read(profile+'/profile-receipt.json')).fetch('source_root')
Dir.mktmpdir('next31-profile-tests-', '/mnt/build/llvm') do |dir|
 staged=dir+'/derived'
 run=lambda do |*args|
  Open3.capture2e(RbConfig.ruby,__dir__+'/stage.rb','--source-root',source,'--output-dir',staged,*args).last.success?
 end
 raise 'staging failed' unless run.call && run.call('--verify')
 original=File.binread(staged+'/colorops1.c')
 File.write(staged+'/colorops1.c',original+'/* changed */')
 raise 'accepted changed source' if run.call('--verify')
 File.write(staged+'/colorops1.c',original)
 helper=File.binread(staged+'/operators.h')
 File.unlink(staged+'/operators.h');File.symlink(profile+'/operators.h',staged+'/operators.h')
 raise 'accepted helper symlink' if run.call('--verify')
 File.unlink(staged+'/operators.h');File.write(staged+'/operators.h',helper)
 File.link(staged+'/colorops1.c',dir+'/alias')
 raise 'accepted hardlinked derived source' if run.call('--verify')
 File.unlink(dir+'/alias')
 raise 'restored staging failed' unless run.call('--verify')
 Next31ColorBundle.context(config,profile,dir+'/bundle',receipt)
 bad=JSON.parse(File.read(receipt));bad.fetch('server')['sha256']='0'*64
 File.write(dir+'/bad-receipt.json',JSON.generate(bad))
 rejected=false
 begin
  Next31ColorBundle.context(config,profile,dir+'/bundle',dir+'/bad-receipt.json')
 rescue RuntimeError=>e
  raise unless e.message=='unbound server/profile pairing'
  rejected=true
 end
 raise 'accepted unbound server' unless rejected
end
puts 'next31 source/profile/server guard checks PASS'
