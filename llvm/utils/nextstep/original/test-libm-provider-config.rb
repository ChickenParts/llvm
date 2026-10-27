#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'minitest/autorun'
require 'open3'
require 'tmpdir'
require 'fileutils'
require 'json'

class LibmProviderConfigurationTest < Minitest::Test
  def test_opt_in_profile_and_incremental_sidecar_recovery
    Dir.mktmpdir('libm-config-', '/mnt/build/llvm') do |tmp|
      source = File.join(tmp, 'source')
      FileUtils.mkdir_p(source)
      module_path = File.join(__dir__, 'LibmProviderTargets.cmake')
      source_root = File.join(tmp, 'original')
      manifest = JSON.parse(File.read(File.join(__dir__, 'libm-provider-manifest.json')))
      manifest.fetch('files').select { |f| f.fetch('root') == 'source' }.each do |f|
        path = f.fetch('path')
        destination = File.join(source_root, path)
        FileUtils.mkdir_p(File.dirname(destination))
        FileUtils.cp(File.join(ENV.fetch('NEXT_SOURCE_ROOT'), path), destination)
      end
      File.write(File.join(source, 'CMakeLists.txt'), <<~CMAKE)
        cmake_minimum_required(VERSION 3.20)
        project(libm NONE)
        set(NEXT_SOURCE_ROOT [==[#{source_root}]==])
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
      receipt = File.join(build, 'libm-providers/receipt.json')
      assert File.file?(receipt)
      input = File.join(source_root, 'libm-11/acosh.c')
      original_input = File.binread(input)
      File.open(input, 'ab') { |f| f.write("\nchanged\n") }
      # Force Ninja's configure dependency to notice even on coarse filesystems.
      File.utime(Time.now + 2, Time.now + 2, input)
      out, err, status = Open3.capture3(ninja, '-C', build, 'nextstep-original-libm-providers')
      refute status.success?
      assert_includes(out + err, 'identity check failed')
      refute File.exist?(receipt), 'failed prerequisite must invalidate the previous receipt'
      File.binwrite(input, original_input)
      out, err, status = Open3.capture3(ninja, '-C', build, 'nextstep-original-libm-providers')
      assert status.success?, out + err
      assert File.file?(receipt)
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
  def test_reconfigure_invalidates_receipt_before_input_validation
    Dir.mktmpdir('libm-reconfigure-', '/mnt/build/llvm') do |tmp|
      module_dir = File.join(tmp, 'module')
      source = File.join(tmp, 'source')
      build = File.join(tmp, 'build')
      FileUtils.mkdir_p([module_dir, source])
      %w[LibmProviderTargets.cmake libm-provider-manifest.json check-libm-providers.rb validate-provider-outputs.rb].each do |name|
        FileUtils.cp(File.join(__dir__, name), module_dir)
      end
      File.write(File.join(source, 'CMakeLists.txt'), <<~CMAKE)
        cmake_minimum_required(VERSION 3.20)
        project(libm NONE)
        set(NEXT_SOURCE_ROOT [==[#{ENV.fetch('NEXT_SOURCE_ROOT')}]==] CACHE PATH "")
        set(NEXT_SYSROOT [==[#{ENV.fetch('NEXT_SYSROOT')}]==])
        set(NEXT_TOOLCHAIN [==[#{ENV.fetch('NEXT_TOOLCHAIN')}]==])
        set(NEXT_CLANG [==[#{ENV.fetch('NEXT_CLANG')}]==])
        set(NEXT_RUBY [==[#{RbConfig.ruby}]==])
        set(NEXT_OPTIMIZATION_LEVEL 0)
        add_library(next_original_common_policy INTERFACE)
        include([==[#{File.join(module_dir, 'LibmProviderTargets.cmake')}]==])
      CMAKE
      cmake = ENV.fetch('NEXT_CMAKE')
      base = [cmake, '-G', 'Ninja', '-S', source, '-B', build, '-DNEXT_ENABLE_ORIGINAL_LIBM_PROVIDERS=ON']
      out, err, status = Open3.capture3(*base)
      assert status.success?, out + err
      receipt = File.join(build, 'libm-providers/receipt.json')
      File.write(receipt, 'existing receipt')
      out, err, status = Open3.capture3(*base, "-DNEXT_SOURCE_ROOT=#{File.join(tmp, 'missing')}")
      refute status.success?
      assert_includes out + err, 'require NEXT_SOURCE_ROOT'
      refute File.exist?(receipt), 'missing root must invalidate receipt'
      out, err, status = Open3.capture3(*base, "-DNEXT_SOURCE_ROOT=#{ENV.fetch('NEXT_SOURCE_ROOT')}")
      assert status.success?, out + err
      File.write(receipt, 'existing receipt')
      File.write(File.join(module_dir, 'libm-provider-manifest.json'), '{ malformed')
      out, err, status = Open3.capture3(*base)
      refute status.success?
      refute File.exist?(receipt), 'malformed manifest must invalidate receipt'
    end
  end

end
