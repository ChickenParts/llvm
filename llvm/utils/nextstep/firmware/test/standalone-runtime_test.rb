#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'fileutils'
require 'json'
require 'minitest/autorun'
require 'tmpdir'
require_relative '../lib/firmware'
require_relative '../lib/prepare-standalone-runtime'

class StandaloneRuntimeTest < Minitest::Test
  RUNTIME = NextStandaloneRuntime
  SOURCE_SHA256 = '76e395f81ed384847ad745a1f6d0f6b4f5884a024200762cec3f1d07ea696432'
  MAKEFILE_SHA256 = '517da6a1cb34014b01a88f560de832d752505f5c7894828d3dc6bf18ae3bdde6'
  LIBSA_SOURCES_SHA256 = '557d78c585addfe8bef29f9a14cda4f02bda319386cadd0c38e518c6715be6d8'
  LIBSA_OBJECTS_SHA256 = '640c7b5ec11107a2b3e4d1f2608f323430d00863ddd1375a81a5d2b4304ce727'

  def setup
    @libc_root = ENV.fetch('NEXT_LIBC_ROOT')
    @sysroot = ENV.fetch('NEXT_SYSROOT')
    @clang = ENV.fetch('NEXT_CLANG')
    @llvm_nm = ENV.fetch('NEXT_LLVM_NM')
    @toolchain_root = ENV.fetch('NEXT_TOOLCHAIN_ROOT')
    @output_root = ENV.fetch('NEXT_STANDALONE_RUNTIME_TEST_TMPDIR')
    FileUtils.mkdir_p(@output_root)
  end

  def test_memcpy_is_preprocessed_from_pinned_original_and_only_generates_under_build_output
    output_dir = File.join(@output_root, 'source-pinned')

    receipt = RUNTIME.prepare_memcpy(libc_root: @libc_root, sysroot: @sysroot,
                                     clang: @clang, output_dir: output_dir)

    source = File.join(@libc_root, 'next/ansi/memcpy.s')
    assert_equal SOURCE_SHA256, Digest::SHA256.file(source).hexdigest
    assert_equal MAKEFILE_SHA256, receipt.fetch('historical_makefile_sha256')
    assert_equal SOURCE_SHA256, receipt.fetch('source_sha256')
    assert_equal ['_memcpy'], receipt.fetch('inventory').fetch('globals')
    assert_equal 37, receipt.fetch('inventory').fetch('instruction_count')
    assert_equal 0, receipt.fetch('inventory').fetch('data_bytes')
    assert File.file?(receipt.fetch('preprocessed').fetch('path'))
    assert File.file?(receipt.fetch('translated').fetch('path'))
    assert File.file?(receipt.fetch('receipt_path'))
    assert File.realpath(output_dir).start_with?(File.realpath(@output_root) + File::SEPARATOR)
    refute File.exist?(File.join(@libc_root, 'next/ansi/memcpy.translated.s'))
  end

  def test_memcpy_adapter_rejects_changed_original_bytes_before_writing_outputs
    Dir.mktmpdir('standalone-memcpy-tamper-') do |temporary_root|
      libc_root = File.join(temporary_root, 'libc')
      source = File.join(libc_root, 'next/ansi/memcpy.s')
      makefile = File.join(libc_root, 'next/ansi/Makefile')
      FileUtils.mkdir_p(File.dirname(source))
      FileUtils.cp(File.join(@libc_root, 'next/ansi/memcpy.s'), source)
      FileUtils.cp(File.join(@libc_root, 'next/ansi/Makefile'), makefile)
      File.open(source, 'ab') { |file| file.write("\n") }
      output_dir = File.join(@output_root, 'tampered')

      error = assert_raises(ArgumentError) do
        RUNTIME.prepare_memcpy(libc_root: libc_root, sysroot: @sysroot,
                               clang: @clang, output_dir: output_dir)
      end

      assert_match(/SHA-256 mismatch/, error.message)
      refute File.exist?(output_dir)
      assert File.file?(source)
    end
  end

  def test_memcpy_adapter_refuses_generated_files_outside_the_build_root
    output_dir = File.join(@libc_root, 'next/ansi/adapter-output')

    error = assert_raises(NextStandaloneAssembly::UnsupportedSyntax) do
      RUNTIME.prepare_memcpy(libc_root: @libc_root, sysroot: @sysroot,
                             clang: @clang, output_dir: output_dir)
    end

    assert_match(/standalone outputs must stay below/, error.message)
    refute File.exist?(output_dir)
  end

  def test_runtime_archive_query_uses_target_compiler_rt_and_requires_both_symbols
    archive = RUNTIME.compiler_rt_builtins(clang: @clang, llvm_nm: @llvm_nm,
                                            toolchain_root: @toolchain_root)

    assert File.file?(archive)
    assert archive.start_with?(File.realpath(@toolchain_root) + File::SEPARATOR)
    assert_match(%r{/libclang_rt\.builtins\.a\z}, archive)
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

  def test_both_links_place_memcpy_and_compiler_rt_after_the_unchanged_libsa_archive
    cmake = File.read(File.expand_path('../CMakeLists.txt', __dir__))
    expected = /"\$\{stand_libsa_archive\}"\s+"\$\{stand_memcpy_object\}"\s+"\$\{NEXT_COMPILER_RT_BUILTINS\}"\s+-o\s+"\$\{stand_(?:boot|diagnostics)\}"/

    assert_equal 2, cmake.scan(expected).length
  end

  def test_rom_link_places_original_memcpy_and_compiler_rt_after_recipe_objects
    cmake = File.read(File.expand_path('../CMakeLists.txt', __dir__))
    link = cmake[/add_custom_command\(\s*OUTPUT "\$\{rom_mon\}"(.*?)\n  VERBATIM/m, 1]

    assert link, 'ROM link custom command must remain defined'
    assert_match(/\$\{rom_objects\}\s+"\$\{stand_memcpy_object\}"\s+"\$\{NEXT_COMPILER_RT_BUILTINS\}"\s+-o\s+"\$\{rom_mon\}"/, link)
    assert_match(/DEPENDS.*?\$\{rom_objects\}.*?"\$\{stand_memcpy_object\}".*?"\$\{NEXT_COMPILER_RT_BUILTINS\}"/m, link)
  end

  def test_rom_size_gate_tracks_the_helper_that_parses_the_macho
    cmake = File.read(File.expand_path('../CMakeLists.txt', __dir__))
    link = cmake[/add_custom_command\(\s*OUTPUT "\$\{rom_mon\}"(.*?)\n  VERBATIM/m, 1]

    assert link
    assert_match(/DEPENDS.*?"\$\{NEXT_FIRMWARE_HELPER\}"/m, link)
  end
end
