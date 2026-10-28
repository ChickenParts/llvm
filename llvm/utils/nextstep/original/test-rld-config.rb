#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'open3'
require 'tmpdir'
mod, source, kernel, sdk, toolchain, compiler, cmake, ninja, parent, version_root, version_sha, acceptance, acceptance_sha = ARGV
abort 'missing arguments' unless acceptance_sha
Dir.mktmpdir('rld-config-', File.dirname(parent)) do |tmp|
  src = File.join(tmp, 'source'); FileUtils.mkdir_p(src)
  File.write(File.join(src, 'CMakeLists.txt'), "cmake_minimum_required(VERSION 3.20)\nproject(probe NONE)\ninclude(\"#{mod}\")\n")
  common = ["-DNEXT_SOURCE_ROOT=#{source}", "-DNEXT_LIBC_MACH_KERNEL_ROOT=#{kernel}", "-DNEXT_SYSROOT=#{sdk}", "-DNEXT_TOOLCHAIN=#{toolchain}", "-DNEXT_CLANG=#{compiler}", "-DNEXT_RUBY=#{RbConfig.ruby}", "-DNEXT_RLD_VERSION_ROOT=#{version_root}", "-DNEXT_RLD_VERSION_SHA256=#{version_sha}", "-DNEXT_RLD_VERSION_ACCEPTANCE=#{acceptance}", "-DNEXT_RLD_VERSION_ACCEPTANCE_SHA256=#{acceptance_sha}"]
  config = ->(build, *args) { Open3.capture3(cmake, '-S', src, '-B', build, '-G', 'Ninja', *args) }
  off = File.join(tmp, 'off'); _, err, st = config.call(off)
  abort "default off configure failed: #{err}" unless st.success?
  out, err, st = Open3.capture3(ninja, '-C', off, '-t', 'targets', 'all')
  abort "default-off target exposed: #{err}" unless st.success? && !out.include?('nextstep-original-rld-providers')
  invalid = File.join(tmp, 'invalid'); _, err, st = config.call(invalid, *common, '-DNEXT_ENABLE_ORIGINAL_RLD_PROVIDERS=ON', '-DNEXT_OPTIMIZATION_LEVEL=2')
  abort "O2 was accepted or wrong error: #{err}" if st.success? || !err.include?('requires O0 or O1')
  guarded = File.join(tmp, 'guarded'); output = File.join(guarded, 'rld-providers'); FileUtils.mkdir_p(output)
  sentinel = File.join(tmp, 'sentinel'); File.write(sentinel, 'unchanged')
  File.symlink(sentinel, File.join(output, 'libnext-original-rld-providers.a'))
  _, err, st = config.call(guarded, *common, '-DNEXT_ENABLE_ORIGINAL_RLD_PROVIDERS=ON', '-DNEXT_OPTIMIZATION_LEVEL=1')
  abort "symlink output accepted: #{err}" if st.success? || File.read(sentinel) != 'unchanged'
  build = File.join(tmp, "build"); _, err, st = config.call(build, *common, "-DNEXT_ENABLE_ORIGINAL_RLD_PROVIDERS=ON", "-DNEXT_OPTIMIZATION_LEVEL=1")
  abort "O1 configure failed: #{err}" unless st.success?
  out, err, st = Open3.capture3(ninja, "-C", build, "-j2", "rld-providers/ld.o")
  abort "initial member build failed: #{err}\n#{out[-3000..]}" unless st.success?
  object = File.join(build, "rld-providers/ld.o")
  [object + ".d", object + ".provenance.json"].each do |path|
    File.unlink(path)
    out, err, st = Open3.capture3(ninja, "-C", build, "-j2", "rld-providers/ld.o")
    abort "missing output not recovered: #{path}: #{err}\n#{out[-3000..]}" unless st.success? && File.file?(path)
  end
end
puts 'RLD default-off, O2 rejection, output guard and missing-output recovery verified'
