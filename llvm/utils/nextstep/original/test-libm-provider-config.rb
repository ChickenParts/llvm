#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'minitest/autorun'
require 'open3'
require 'tmpdir'
require 'fileutils'

class LibmProviderConfigurationTest < Minitest::Test
  def test_opt_in_profile_and_incremental_sidecar_recovery
    Dir.mktmpdir('libm-config-', '/mnt/build/llvm') do |tmp|
      source = File.join(tmp, 'source')
      FileUtils.mkdir_p(source)
      module_path = File.join(__dir__, 'LibmProviderTargets.cmake')
      File.write(File.join(source, 'CMakeLists.txt'), <<~CMAKE)
        cmake_minimum_required(VERSION 3.20)
        project(libm NONE)
        set(NEXT_SOURCE_ROOT [==[#{ENV.fetch('NEXT_SOURCE_ROOT')}]==])
        set(NEXT_SYSROOT [==[#{ENV.fetch('NEXT_SYSROOT')}]==])
        set(NEXT_TOOLCHAIN [==[#{ENV.fetch('NEXT_TOOLCHAIN')}]==])
        if(NOT DEFINED NEXT_CLANG)
          set(NEXT_CLANG [==[#{ENV.fetch('NEXT_CLANG')}]==])
        endif()
        if(NOT DEFINED NEXT_RUNTIME_RESOURCE_DIR_FLAG)
          set(NEXT_RUNTIME_RESOURCE_DIR_FLAG [==[#{ENV.fetch('NEXT_RUNTIME_RESOURCE_DIR_FLAG')}]==])
        endif()
        set(NEXT_RUBY [==[#{RbConfig.ruby}]==])
        if(NOT DEFINED NEXT_OPTIMIZATION_LEVEL)
          set(NEXT_OPTIMIZATION_LEVEL 0)
        endif()
        add_library(next_original_common_policy INTERFACE)
        target_compile_options(next_original_common_policy INTERFACE -mcpu=M68040 -std=gnu89 -fcommon -fwritable-strings -fno-builtin -fno-stack-protector -fno-pic -fno-unwind-tables -fno-asynchronous-unwind-tables -O0)
        if(NEXT_RUNTIME_RESOURCE_DIR_FLAG)
          target_compile_options(next_original_common_policy INTERFACE "${NEXT_RUNTIME_RESOURCE_DIR_FLAG}")
        endif()
        include([==[#{module_path}]==])
      CMAKE
      cmake = ENV.fetch('NEXT_CMAKE')
      ninja = ENV.fetch('NEXT_NINJA')
      off = File.join(tmp, 'off')
      _, err, status = Open3.capture3(cmake, '-G', 'Ninja', '-S', source, '-B', off)
      assert status.success?, err
      out, err, status = Open3.capture3(ninja, '-C', off, '-t', 'targets', 'all')
      assert status.success?, err
      refute_includes out, 'nextstep-original-libm-providers'
      bad = File.join(tmp, 'bad')
      out, err, status = Open3.capture3(cmake, '-G', 'Ninja', '-S', source, '-B', bad,
        '-DNEXT_ENABLE_ORIGINAL_LIBM_PROVIDERS=ON', '-DNEXT_OPTIMIZATION_LEVEL=1')
      refute status.success?
      assert_includes(out + err, 'qualified only at O0')
      build = File.join(tmp, 'build')
      out, err, status = Open3.capture3(cmake, '-G', 'Ninja', '-S', source, '-B', build,
        '-DNEXT_ENABLE_ORIGINAL_LIBM_PROVIDERS=ON')
      assert status.success?, out + err
      out, err, status = Open3.capture3(ninja, '-C', build, 'nextstep-original-libm-providers')
      assert status.success?, out + err
      dep = File.join(build, 'libm-providers/acosh.o.d')
      provenance = File.join(build, 'libm-providers/asincos.o.provenance.json')
      FileUtils.rm([dep, provenance])
      out, err, status = Open3.capture3(ninja, '-C', build, 'nextstep-original-libm-providers')
      assert status.success?, out + err
      assert File.file?(dep)
      assert File.file?(provenance)
      assert_includes out, 'Generating libm-providers/acosh.o'
      assert_includes out, 'Generating libm-providers/asincos.o'
    end
  end
end
