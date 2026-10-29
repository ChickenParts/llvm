#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'open3'
require 'tmpdir'
source,parent,cmake,ninja,original,server,pin,clang=ARGV
abort 'missing configuration test arguments' unless clang
Dir.mktmpdir('native-vm-config-',parent) do |tmp|
  configure=->(dir,*args) { Open3.capture3(cmake,'-G','Ninja','-S',source,'-B',dir,*args) }
  off=tmp+'/off'
  _,err,status=configure.call(off)
  abort "default-off configure failed: #{err}" unless status.success?
  out,err,status=Open3.capture3(ninja,'-C',off,'-t','targets','all')
  abort "default-off target exposed: #{err}" unless status.success? && !out.include?('nextstep-native-psvm-bundle')
  build=tmp+'/enabled'
  args=['-DNEXT_ENABLE_NATIVE_PSVM=ON',"-DNEXT_SOURCE_ROOT=#{original}",
    "-DNEXT_PSVM_SERVER=#{server}","-DNEXT_PSVM_SERVER_SHA256=#{pin}","-DNEXT_CLANG=#{clang}"]
  _,err,status=configure.call(build,*args)
  abort "enabled configure failed: #{err}" unless status.success?
  %w[bundle-receipt.json acceptance.json].each { |n| File.write(build+'/'+n,'stale') }
  bad=args.reject { |a| a.start_with?('-DNEXT_PSVM_SERVER_SHA256=') }+['-DNEXT_PSVM_SERVER_SHA256='+'0'*64]
  _,_,status=configure.call(build,*bad)
  abort 'invalid server pin configured' if status.success?
  abort 'stale receipt survives failed reconfigure' if %w[bundle-receipt.json acceptance.json].any? { |n| File.exist?(build+'/'+n) }
  _,err,status=configure.call(build,*args)
  abort "reconfiguration recovery failed: #{err}" unless status.success?
sentinel=tmp+'/sentinel'; File.write(sentinel,'unchanged')
config=build+'/native-vm-config.json'; File.unlink(config); File.symlink(sentinel,config)
_,_,status=configure.call(build,*args)
abort 'config symlink was followed' if status.success? || File.read(sentinel)!='unchanged'
File.unlink(config); File.link(sentinel,config)
_,_,status=configure.call(build,*args)
abort 'config hardlink was followed' if status.success? || File.read(sentinel)!='unchanged'
end
puts 'Native PS.VM default-off configuration, invalid-pin reconfiguration and recovery verified'
