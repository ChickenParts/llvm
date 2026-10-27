#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'open3'
require 'tmpdir'
mod, source, kernel, sdk, toolchain, compiler, cmake, ninja, parent = ARGV
abort 'missing arguments' unless parent
Dir.mktmpdir('tail-config-', File.dirname(parent)) do |tmp|
  src = File.join(tmp, 'source'); FileUtils.mkdir_p(src)
  File.write(File.join(src, 'CMakeLists.txt'), "cmake_minimum_required(VERSION 3.20)\nproject(probe NONE)\ninclude(\"#{mod}\")\n")
  common = ["-DNEXT_SOURCE_ROOT=#{source}", "-DNEXT_LIBC_MACH_KERNEL_ROOT=#{kernel}", "-DNEXT_SYSROOT=#{sdk}", "-DNEXT_TOOLCHAIN=#{toolchain}", "-DNEXT_CLANG=#{compiler}", "-DNEXT_RUBY=#{RbConfig.ruby}"]
  config = ->(build, *args) { Open3.capture3(cmake, '-S', src, '-B', build, '-G', 'Ninja', *args) }
  off = File.join(tmp, 'off'); _, err, st = config.call(off)
  abort "default off configure failed: #{err}" unless st.success?
  out, err, st = Open3.capture3(ninja, '-C', off, '-t', 'targets', 'all')
  abort "default-off target exposed: #{err}" unless st.success? && !out.include?('nextstep-original-runtime-tail-providers')
  invalid = File.join(tmp, 'invalid'); _, err, st = config.call(invalid, *common, '-DNEXT_ENABLE_ORIGINAL_RUNTIME_TAIL_PROVIDERS=ON', '-DNEXT_OPTIMIZATION_LEVEL=2')
  abort "O2 was accepted or wrong error: #{err}" if st.success? || !err.include?('requires O0 or O1')
  guarded = File.join(tmp, 'guarded'); output = File.join(guarded, 'runtime-tail-providers'); FileUtils.mkdir_p(output)
  sentinel = File.join(tmp, 'sentinel'); File.write(sentinel, 'unchanged')
  File.symlink(sentinel, File.join(output, 'libnext-original-runtime-tail.a'))
  _, err, st = config.call(guarded, *common, '-DNEXT_ENABLE_ORIGINAL_RUNTIME_TAIL_PROVIDERS=ON', '-DNEXT_OPTIMIZATION_LEVEL=1')
  abort "symlink output accepted: #{err}" if st.success? || File.read(sentinel) != 'unchanged'
  build = File.join(tmp, 'build'); _, err, st = config.call(build, *common, '-DNEXT_ENABLE_ORIGINAL_RUNTIME_TAIL_PROVIDERS=ON', '-DNEXT_OPTIMIZATION_LEVEL=1')
  abort "configured O1 failed: #{err}" unless st.success?
  out, err, st = Open3.capture3(ninja, '-C', build, 'nextstep-original-runtime-tail-providers')
  abort "initial build failed: #{err}\n#{out[-3000..]}" unless st.success?
  object = File.join(build, 'runtime-tail-providers', 'except.o')
  [object + '.d', object + '.provenance.json', File.join(build, 'runtime-tail-providers', 'strtod.o.provenance.json'), File.join(build, 'runtime-tail-providers', 'libnext-original-runtime-tail.a.provenance.json')].each do |path|
    File.unlink(path)
    out, err, st = Open3.capture3(ninja, '-C', build, 'nextstep-original-runtime-tail-providers')
    abort "missing output not recovered: #{path}: #{err}\n#{out[-3000..]}" unless st.success? && File.file?(path)
  end
end
puts 'runtime tail default-off, O1, output guard and missing-output recovery tests passed'
