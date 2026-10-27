#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json';require 'tmpdir';require 'fileutils';require 'open3'
abort 'expected module, manifest, source, kernel, SDK, toolchain, work root' unless ARGV.size==9
mod,manifest,source,kernel,sdk,toolchain,workroot,mach,netinfo=ARGV
Dir.mktmpdir('group-receipt-',workroot) do |tmp|
 src=File.join(tmp,'original');project=File.join(tmp,'project');build=File.join(tmp,'build');FileUtils.mkdir_p(project)
 JSON.parse(File.read(manifest)).fetch('inputs').select{|x|x['root']=='source'}.each do |x|
  from=File.join(source,x['path']);to=File.join(src,x['path']);FileUtils.mkdir_p(File.dirname(to));FileUtils.cp(from,to)
 end
 File.write(File.join(project,'CMakeLists.txt'),<<~CMAKE)
 cmake_minimum_required(VERSION 3.26)
 project(direct_receipt C)
 set(NEXT_SOURCE_ROOT "#{src}")
 set(NEXT_LIBC_MACH_KERNEL_ROOT "#{kernel}")
 set(NEXT_SYSROOT "#{sdk}")
 set(NEXT_NETINFO_GENERATED_DIR "#{mach}")
 set(NEXT_NETINFO_GENERATION_RECEIPT "#{netinfo}")
 set(NEXT_TOOLCHAIN "#{toolchain}")
 set(NEXT_CLANG "#{toolchain}/bin/clang")
 find_program(NEXT_RUBY ruby REQUIRED)
 set(NEXT_OPTIMIZATION_LEVEL 0)
 set(NEXT_LEGACY_DIAGNOSTICS ON)
 set(NEXT_ENABLE_ORIGINAL_NETINFO_CLIENT ON)
 add_library(next_original_common_policy INTERFACE)
 target_compile_options(next_original_common_policy INTERFACE -mcpu=M68040 -std=gnu89 -fcommon -fwritable-strings -fno-builtin -fno-stack-protector -fno-pic -fno-unwind-tables -fno-asynchronous-unwind-tables -O0)
 add_library(next_original_soft_float_policy INTERFACE)
 target_compile_options(next_original_soft_float_policy INTERFACE -msoft-float)
 add_library(next_original_legacy_diagnostics_policy INTERFACE)
 target_compile_options(next_original_legacy_diagnostics_policy INTERFACE -Wno-error=return-mismatch -Wno-error=int-conversion -Wno-error=incompatible-function-pointer-types)
 include("#{mod}")
 CMAKE
 configure=['cmake','-S',project,'-B',build,'-G','Ninja',"-DCMAKE_C_COMPILER=#{toolchain}/bin/clang",'-DCMAKE_C_COMPILER_TARGET=m68k-next-nextstep',"-DCMAKE_SYSROOT=#{sdk}","-DCMAKE_AR=#{toolchain}/bin/llvm-ar","-DCMAKE_RANLIB=#{toolchain}/bin/llvm-ranlib",'-DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY']
 out,err,status=Open3.capture3(*configure);abort "configure failed #{out}#{err}" unless status.success?
 cmd=['ninja','-C',build,'nextstep-original-netinfo-client'];out,err,status=Open3.capture3(*cmd);abort "initial build failed #{out}#{err}" unless status.success?
 receipt=File.join(build,'netinfo-client/receipt.json');abort 'initial receipt missing' unless File.file?(receipt)
 victim=File.join(src,'libc-34.1/libc/netinfo/ni_glue.c');original=File.binread(victim);stat=File.stat(victim);File.open(victim,'a'){|f|f.puts ' '};File.utime(stat.atime,stat.mtime,victim)
 out,err,status=Open3.capture3(*cmd);abort "tampered input was not rejected #{out}#{err}" if status.success? || !(out+err).include?('hash mismatch')
 abort 'stale receipt survived failed input validation' if File.exist?(receipt)
 puts 'failed input validation invalidated the prior receipt'
File.binwrite(victim,original);File.utime(stat.atime,stat.mtime,victim)
out,err,status=Open3.capture3(*cmd);abort "restore build failed #{out}#{err}" unless status.success? && File.file?(receipt)
plan=File.join(build,'netinfo-client/netinfo-ni_glue-plan.json');plan_bytes=File.binread(plan);bad=JSON.parse(plan_bytes);bad.fetch('flags') << '--group-invalid-compile-option';File.write(plan,JSON.generate(bad))
out,err,status=Open3.capture3('ninja','-j1','-C',build,'nextstep-original-netinfo-client');abort "compile failure was not observed #{out}#{err}" if status.success? || !(out+err).include?('compile failed')
abort 'stale receipt survived failed compile' if File.exist?(receipt)
puts 'failed compile invalidated the prior receipt'
File.binwrite(plan,plan_bytes);out,err,status=Open3.capture3(*cmd);abort "second restore failed #{out}#{err}" unless status.success? && File.file?(receipt)
data=JSON.parse(File.read(File.join(build,'netinfo-client/objects.json')));archive=data.fetch('archives').fetch('netinfo');archive_bytes=File.binread(archive);archive_stat=File.stat(archive)
gen=data.fetch('object_paths').select{|path|data.fetch('plans').fetch(path).include?('/netinfo-')};copies=gen.map do |path|
 copy=File.join(tmp,File.basename(path));bytes=File.binread(path);bytes << "\n" * 9 if File.basename(path)=='ni_glue.c.o';File.binwrite(copy,bytes);copy
end
altered=File.join(tmp,'altered.a');out,err,status=Open3.capture3("#{toolchain}/bin/llvm-ar",'crsD',altered,*copies);abort "archive corruption fixture failed #{out}#{err}" unless status.success?
File.binwrite(archive,File.binread(altered));File.utime(archive_stat.atime,archive_stat.mtime,archive)
out,err,status=Open3.capture3('ninja','-j1','-C',build,'nextstep-original-netinfo-client');abort "archive failure was not observed #{out}#{err}" if status.success? || !(out+err).include?('archive canonical mismatch')
abort 'stale receipt survived failed archive validation' if File.exist?(receipt)
puts 'failed archive validation invalidated the prior receipt'
File.binwrite(archive,archive_bytes);File.utime(archive_stat.atime,archive_stat.mtime,archive)
out,err,status=Open3.capture3(*cmd);abort "archive restore failed #{out}#{err}" unless status.success? && File.file?(receipt)
cmakelists=File.join(project,'CMakeLists.txt');cmake_bytes=File.binread(cmakelists);File.write(cmakelists,cmake_bytes.sub("set(NEXT_SOURCE_ROOT \"#{src}\")","set(NEXT_SOURCE_ROOT \"#{tmp}/missing-source\")"))
out,err,status=Open3.capture3(*cmd);abort "configure failure was not observed #{out}#{err}" if status.success? || !(out+err).include?('NetInfo client require NEXT_SOURCE_ROOT')
abort 'stale receipt survived failed configure' if File.exist?(receipt)
puts 'failed configure invalidated the prior receipt'
File.binwrite(cmakelists,cmake_bytes);out,err,status=Open3.capture3(*cmd);abort "configure restore failed #{out}#{err}" unless status.success? && File.file?(receipt)
File.write(cmakelists,cmake_bytes.sub('find_program(NEXT_RUBY ruby REQUIRED)',"set(NEXT_RUBY \"#{tmp}/missing-ruby\")"))
out,err,status=Open3.capture3(*cmd);abort "missing Ruby failure was not observed #{out}#{err}" if status.success? || !(out+err).include?('NetInfo client require NEXT_RUBY')
abort 'stale receipt survived missing Ruby configure' if File.exist?(receipt)
puts 'missing Ruby prerequisite invalidated the prior receipt'
File.binwrite(cmakelists,cmake_bytes);out,err,status=Open3.capture3(*cmd);abort "Ruby restore failed #{out}#{err}" unless status.success? && File.file?(receipt)
sentinel=File.join(tmp,'sentinel');File.write(sentinel,'do not alter');File.unlink(receipt);File.symlink(sentinel,receipt)
out,err,status=Open3.capture3(*cmd);abort "unsafe receipt path was not rejected #{out}#{err}" if status.success? || !(out+err).include?('symlink')
abort 'unsafe receipt path was touched' unless File.symlink?(receipt) && File.read(sentinel)=='do not alter'
puts 'receipt symlink rejected before invalidation'
end
