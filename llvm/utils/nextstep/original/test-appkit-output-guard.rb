#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'open3'
require 'tmpdir'
source, toolchain_file, archives, sysroot, toolchain = ARGV
abort 'expected CMake source, toolchain file, archives, sysroot, and toolchain' unless ARGV.size == 5
Dir.mktmpdir('appkit-output-guard-', '/mnt/build/llvm') do |dir|
  build = File.join(dir, 'build')
  out, err, status = Open3.capture3('cmake', '-S', source, '-B', build, '-G', 'Ninja',
    "-DCMAKE_TOOLCHAIN_FILE=#{toolchain_file}", "-DNEXT_SOURCE_ROOT=#{archives}",
    "-DNEXT_SYSROOT=#{sysroot}", "-DNEXT_TOOLCHAIN=#{toolchain}", '-DNEXT_ENABLE_APPKIT_GENERATORS=ON')
  abort "fixture configuration failed: #{out}\n#{err}" unless status.success?
  sentinel_dir = File.join(dir, 'sentinel'); Dir.mkdir(sentinel_dir)
  sentinel = File.join(sentinel_dir, 'yacc-y1.o'); File.write(sentinel, 'unchanged')
  File.symlink(sentinel_dir, File.join(build, 'appkit-generators'))
  out, err, status = Open3.capture3('ninja', '-C', build, 'nextstep-original-appkit-yacc-objects')
  abort "Ninja did not reject redirected output: #{out}\n#{err}" if status.success? || !out.include?('refusing symlinked output path')
  abort 'Ninja modified redirected output' unless File.read(sentinel) == 'unchanged' && Dir.children(sentinel_dir) == ['yacc-y1.o']
  puts 'Ninja rejected a symlinked generator directory and preserved the sentinel'
end
