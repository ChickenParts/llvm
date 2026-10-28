#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'open3'
require 'tmpdir'
mod,source,kernel,toolchain,compiler,cmake,ninja,parent=ARGV
abort 'missing args' unless parent
Dir.mktmpdir('rld-runtime-config-',File.dirname(parent)) do |tmp|
  src=File.join(tmp,'source'); FileUtils.mkdir_p(src)
  File.write(File.join(src,'CMakeLists.txt'),"cmake_minimum_required(VERSION 3.20)\nproject(probe NONE)\ninclude(\"#{mod}\")\n")
  common=["-DNEXT_SOURCE_ROOT=#{source}","-DNEXT_LIBC_MACH_KERNEL_ROOT=#{kernel}","-DNEXT_TOOLCHAIN=#{toolchain}","-DNEXT_CLANG=#{compiler}","-DNEXT_RUBY=#{RbConfig.ruby}"]
  config=->(dir,*args) { Open3.capture3(cmake,'-S',src,'-B',dir,'-G','Ninja',*args) }
  off=File.join(tmp,'off'); _,err,st=config.call(off); abort "default off failed: #{err}" unless st.success?
  out,err,st=Open3.capture3(ninja,'-C',off,'-t','targets','all'); abort "default-off target exposed: #{err}" unless st.success? && !out.include?('nextstep-original-libc-rld-runtime-providers')
  guarded=File.join(tmp,'guarded'); output=File.join(guarded,'libc-rld-runtime-providers'); FileUtils.mkdir_p(output)
  sentinel=File.join(tmp,'sentinel'); File.write(sentinel,'unchanged'); File.symlink(sentinel,File.join(output,'libnext-original-libc-rld-runtime-providers.a'))
  _,_,st=config.call(guarded,*common,'-DNEXT_ENABLE_ORIGINAL_LIBC_RLD_RUNTIME_PROVIDERS=ON'); abort 'output symlink accepted' if st.success? || File.read(sentinel)!='unchanged'
  build=File.join(tmp,'build'); _,err,st=config.call(build,*common,'-DNEXT_ENABLE_ORIGINAL_LIBC_RLD_RUNTIME_PROVIDERS=ON'); abort "configure failed: #{err}" unless st.success?
  out,err,st=Open3.capture3(ninja,'-C',build,'-j2','nextstep-original-libc-rld-runtime-providers'); abort "provider build failed: #{err}\n#{out[-4000..]}" unless st.success?
  object=File.join(build,'libc-rld-runtime-providers/setjmp.o')
  [object+'.provenance.json',object.sub(/\.o\z/,'.pp.s.d')].each do |path|
    File.unlink(path); out,err,st=Open3.capture3(ninja,'-C',build,'-j2','nextstep-original-libc-rld-runtime-providers')
    abort "missing output not recovered: #{path}: #{err}\n#{out[-4000..]}" unless st.success? && File.file?(path)
  end
end
puts 'RLD runtime default-off, output guard and missing-output recovery verified'
