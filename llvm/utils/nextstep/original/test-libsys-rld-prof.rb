#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'minitest/autorun'
require 'tmpdir'
require_relative 'check-libsys-rld-prof'
require_relative 'build-libsys-rld-prof'

class LibsysRldProfCheckTest < Minitest::Test
  Checker = LibsysRldProfCheck

  def test_manifest_and_order_match_the_librld_profile_recipe
    manifest = Checker.parse_manifest(File.join(__dir__, 'libsys-rld-prof-manifest.txt'))
    assert_equal 16, manifest.fetch('sources').length
    assert_equal %w[
      ld.c pass1.c objects.c sections.c cstring_literals.c symbols.c
      fvmlibs.c layout.c specs.c pass2.c generic_reloc.c rld.c sets.c
      4byte_literals.c 8byte_literals.c literal_pointers.c
    ], manifest.fetch('sources').map { |row| row.fetch('path') }
    assert_equal %w[-DRLD -pg], manifest.fetch('profile_flags')
    assert_equal %w[-g -O -Wall -DTARGET_PAGESIZE=8192 -I.. -I../../include],
                 manifest.fetch('cflags')
    assert_equal %w[alias.s pointers.s], manifest.fetch('excluded_shared_library_sources')
    assert_equal %w[ld.c.obj pass1.c.obj objects.c.obj sections.c.obj
                    cstring_literals.c.obj symbols.c.obj fvmlibs.c.obj
                    layout.c.obj specs.c.obj pass2.c.obj generic_reloc.c.obj
                    rld.c.obj sets.c.obj 4byte_literals.c.obj 8byte_literals.c.obj
                    literal_pointers.c.obj ld_vers.c.obj],
                 Checker.expected_members(manifest)
  end

  def test_manifest_source_and_recipe_fingerprints_match_the_pinned_archive
    manifest = Checker.parse_manifest(File.join(__dir__, 'libsys-rld-prof-manifest.txt'))
    source_root = '/home/blanham/projects/NeXT/references/original-source/NeXTSrc'
    inputs = Checker.validate_manifest_inputs!(manifest, source_root)
    assert_equal 16, inputs.fetch('sources').length
    assert_equal File.realpath(File.join(source_root, 'cc-31.1/ld/Makefile')),
                 inputs.fetch('recipe').fetch('path')
    assert_equal File.realpath(File.join(source_root,
      'sgcmds-18/usr.bin/vers_string/vers_string.csh')),
                 inputs.fetch('version_script').fetch('path')
  end

  def test_manifest_rejects_a_symlinked_source_root
    manifest = Checker.parse_manifest(File.join(__dir__, 'libsys-rld-prof-manifest.txt'))
    Dir.mktmpdir('libsys-rld-source-', '/mnt/build/llvm') do |root|
      link = File.join(root, 'NeXTSrc-link')
      File.symlink('/home/blanham/projects/NeXT/references/original-source/NeXTSrc', link)
      assert_raises(Checker::Failure) do
        Checker.validate_manifest_inputs!(manifest, link)
      end
    end
  end

  def test_version_source_is_the_original_c_mode
    source = Checker.render_version_source(user: 'builder', date: 'Sun Oct 11 12:00:00 UTC 2026')
    assert_includes source, 'const char SGS_VERS[160] = "@(#)PROGRAM:ld  PROJECT:cc-31.1'
    assert_includes source, 'const char VERS_NUM[10] = "31";'
    refute_includes source, 'LIBRARY:'
  end

  def test_profile_symbols_require_bare_mcount_and_version_has_no_code
    Checker.validate_profile_symbols!('ld.c.obj', "         U mcount\n", "00000000 T main\n")
    Checker.validate_profile_symbols!('ld_vers.c.obj', '', "00000000 d SGS_VERS\n", version: true)

    error = assert_raises(Checker::Failure) do
      Checker.validate_profile_symbols!('ld.c.obj', "         U _mcount\n", "00000000 T main\n")
    end
    assert_match(/bare mcount/, error.message)

    error = assert_raises(Checker::Failure) do
      Checker.validate_profile_symbols!('ld.c.obj', "         U _malloc\n",
                                        "00000000 T main\n")
    end
    assert_match(/no undefined bare mcount/, error.message)
  end

  def test_member_name_mapping_preserves_cmake_source_suffixes
    assert_equal 'ld.c.obj', Checker.object_member_name('/build/CMakeFiles/x.dir/ld.c.o')
    assert_equal 'ld_vers.c.obj',
                 Checker.object_member_name('/build/CMakeFiles/x.dir/ld_vers.c.obj')
  end

  def test_builder_preserves_the_checker_member_contract
    manifest = Checker.parse_manifest(File.join(__dir__, 'libsys-rld-prof-manifest.txt'))
    assert_equal Checker.expected_members(manifest),
                 LibsysRldProfBuilder.expected_members(manifest)
    assert_equal %w[-DRLD -pg], LibsysRldProfBuilder.profile_flags(manifest)
  end

  def test_output_paths_reject_source_overlap_and_symlink_components
    Dir.mktmpdir('libsys-rld-prof-', '/mnt/build/llvm') do |root|
      source = File.join(root, 'source')
      output = File.join(root, 'output')
      FileUtils.mkdir_p([source, output])
      archive = File.join(output, 'librld_p.a')
      receipt = File.join(output, 'receipt.json')
      assert Checker.validate_output_paths!(output, archive, receipt, [source])

      assert_raises(Checker::Failure) do
        Checker.validate_output_paths!(source, File.join(source, 'librld_p.a'),
                                       File.join(source, 'receipt.json'), [source])
      end
      File.symlink(source, File.join(root, 'output-link'))
      assert_raises(Checker::Failure) do
        Checker.validate_output_paths!(File.join(root, 'output-link'),
                                       File.join(root, 'output-link', 'librld_p.a'),
                                       File.join(root, 'output-link', 'receipt.json'), [source])
      end
    end
  end
end

