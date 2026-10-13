#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'fileutils'
require 'minitest/autorun'
require 'tmpdir'
require_relative '../lib/firmware'

class StandaloneRuntimeTest < Minitest::Test
  LIBSA_SOURCES_SHA256 = '557d78c585addfe8bef29f9a14cda4f02bda319386cadd0c38e518c6715be6d8'
  LIBSA_OBJECTS_SHA256 = '640c7b5ec11107a2b3e4d1f2608f323430d00863ddd1375a81a5d2b4304ce727'

  def setup
    @libc_root = File.realpath(ENV.fetch('NEXT_LIBC_ROOT'))
    @sysroot = ENV.fetch('NEXT_SYSROOT')
    @clang = ENV.fetch('NEXT_CLANG')
    @llvm_nm = ENV.fetch('NEXT_LLVM_NM')
    @toolchain_root = ENV.fetch('NEXT_TOOLCHAIN_ROOT')
    @output_root = ENV.fetch('NEXT_STANDALONE_RUNTIME_TEST_TMPDIR')
    FileUtils.mkdir_p(@output_root)
  end

  def test_memcpy_original_and_makefile_inputs_remain_pinned
    source = File.join(@libc_root, 'next/ansi/memcpy.s')
    makefile = File.join(@libc_root, 'next/ansi/Makefile')

    assert_equal NextFirmware::MEMCPY_SOURCE_SHA256, Digest::SHA256.file(source).hexdigest
    assert_equal NextFirmware::MEMCPY_MAKEFILE_SHA256, Digest::SHA256.file(makefile).hexdigest
    assert_match(/^\.s\.o:\s*$/m, File.read(makefile))
    refute File.exist?(File.join(@libc_root, 'next/ansi/memcpy.translated.s'))
  end

  def test_compiler_rt_query_uses_the_target_toolchain_and_required_symbols
    archive = NextFirmware.compiler_rt_builtins(clang: @clang, llvm_nm: @llvm_nm,
                                                 toolchain_root: @toolchain_root)

    assert File.file?(archive)
    assert archive.start_with?(File.realpath(@toolchain_root) + File::SEPARATOR)
    assert_match(%r{/libclang_rt\.builtins\.a\z}, archive)
  end

  def test_rom_package_output_path_rejects_source_tree_outputs
    error = assert_raises(ArgumentError) do
      NextFirmware.output_path(File.join(@libc_root, 'next/ansi/package'),
                               @libc_root, 'test package output')
    end

    assert_match(/outside the archived source tree/, error.message)
    refute File.exist?(File.join(@libc_root, 'next/ansi/package'))
  end

  def test_output_path_resolves_outside_build_output_without_changing_source_tree
    Dir.mktmpdir('firmware-output-path-') do |directory|
      source_root = File.join(directory, 'source')
      output_root = File.join(directory, 'build')
      FileUtils.mkdir_p(source_root)
      path = File.join(output_root, 'package')

      assert_equal path, NextFirmware.output_path(path, source_root, 'test package output')
      refute File.exist?(path)
      refute File.exist?(File.join(source_root, 'package'))
    end
  end

  def test_historical_libsa_source_and_object_manifest_remain_unchanged
    assert_equal 19, NextFirmware::STAND_LIBSA_OBJECTS.length
    assert_equal 19, NextFirmware::STAND_LIBSA_SOURCES.length
    assert_equal LIBSA_SOURCES_SHA256,
                 Digest::SHA256.hexdigest(JSON.generate(NextFirmware::STAND_LIBSA_SOURCES))
    assert_equal LIBSA_OBJECTS_SHA256,
                 Digest::SHA256.hexdigest(JSON.generate(NextFirmware::STAND_LIBSA_OBJECTS))
    refute_includes NextFirmware::STAND_LIBSA_OBJECTS, 'memcpy.o'
  end

  def test_standalone_and_rom_links_keep_original_runtime_order
    cmake = File.read(File.expand_path('../CMakeLists.txt', __dir__))
    standalone_link = /"\$\{stand_libsa_archive\}"\s+"\$\{stand_memcpy_object\}"\s+"\$\{NEXT_COMPILER_RT_BUILTINS\}"\s+-o\s+"\$\{stand_(?:boot|diagnostics)\}"/
    assert_equal 2, cmake.scan(standalone_link).length

    rom_link = cmake[/add_custom_command\(\s*OUTPUT "\$\{rom_mon\}"(.*?)\n  VERBATIM/m, 1]
    assert rom_link, 'ROM link custom command must remain defined'
    assert_match(/\$\{rom_objects\}\s+"\$\{stand_memcpy_object\}"\s+"\$\{NEXT_COMPILER_RT_BUILTINS\}"\s+-o\s+"\$\{rom_mon\}/, rom_link)
  end

  def test_cmake_passes_archived_assembly_sources_directly_through_cpp
    cmake = File.read(File.expand_path('../CMakeLists.txt', __dir__))

    assert_match(/list\(APPEND compile_flags -DASSEMBLER -x assembler-with-cpp\)/, cmake)
    assert_match(/-c "\$\{source\}" -o "\$\{object\}"/, cmake)
    assert_match(/-c "\$\{full_source\}" -o "\$\{object\}"/, cmake)
    refute_match(/prepare-(?:standalone|rom)|translate-only|translated\.s/, cmake)
  end
end
