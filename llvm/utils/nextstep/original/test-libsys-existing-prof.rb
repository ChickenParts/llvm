#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'minitest/autorun'
require 'tmpdir'
require_relative 'check-libsys-existing-prof-archive'

class LibsysExistingProfileArchiveCheckTest < Minitest::Test
  Checker = LibsysExistingProfileArchiveCheck

  def test_manifest_pins_each_project_recipe_and_source_membership
    manifest = Checker.parse_manifest(File.join(__dir__, 'libsys-existing-prof-manifest.txt'))

    assert_equal %w[libm objc db], manifest.fetch('projects').keys
    assert_equal 30, manifest.fetch('projects').fetch('libm').fetch('sources').length
    assert_equal 17, manifest.fetch('projects').fetch('objc').fetch('sources').length
    assert_equal 11, manifest.fetch('projects').fetch('db').fetch('sources').length
    assert_equal '-l', manifest.fetch('projects').fetch('libm').fetch('version_flags')
    assert_equal '-l', manifest.fetch('projects').fetch('objc').fetch('version_flags')
    assert_equal '-l', manifest.fetch('projects').fetch('db').fetch('version_flags')
  end

  def test_expected_member_order_matches_original_profile_recipe
    assert_equal 'libm_vers.c.obj', Checker.expected_members('libm')[23]
    assert_equal 'atan2.c.obj', Checker.expected_members('libm')[24]
    assert_equal 'objc-msg.s.obj', Checker.expected_members('objc')[16]
    assert_equal 'objc_vers.c.obj', Checker.expected_members('objc')[17]
    assert_equal 'db_vers.c.obj', Checker.expected_members('db')[11]
  end

  def test_receipt_pool_member_names_are_unique_for_extraction
    assert Checker.validate_profile_pool_members!([
      {'profile_pool_member' => 'List.o'}, {'profile_pool_member' => 'objc-msg.o'}
    ], 'objc')
    error = assert_raises(Checker::Failure) do
      Checker.validate_profile_pool_members!([
        {'profile_pool_member' => 'libm_vers.o'}, {'profile_pool_member' => 'libm_vers.o'}
      ], 'libm')
    end
    assert_match(/maps multiple inputs/, error.message)
  end

  def test_code_members_require_bare_mcount_but_version_and_assembly_do_not
    Checker.validate_profile_symbols!('libm', 'acosh.c.obj', "         U mcount\n", "00000000 T acosh\n")
    Checker.validate_profile_symbols!('objc', 'objc-msg.s.obj', "         U _objc_msgSend\n", "00000000 T _objc_msgSend\n", assembly: true)
    Checker.validate_profile_symbols!('db', 'db_vers.c.obj', "", "00000000 d SGS_VERS\n", version: true)

    refute Checker.validate_profile_symbols!('libm', 'signgam.c.obj', "", "00000000 S _signgam\n")
    refute Checker.validate_profile_symbols!('objc', 'objc-globaltext.m.o', "", "00000000 S _NXPtrPrototype\n")
    refute Checker.validate_profile_symbols!('db', 'dbGlobals.c.obj', "", "00000000 S __DB\n")
    assert Checker.validate_profile_symbols!('objc', 'List.m.o', "         U mcount\n",
      "00000000 t +[List initialize]\n")

    error = assert_raises(Checker::Failure) do
      Checker.validate_profile_symbols!('db', 'db.c.obj', "         U _mcount\n", "00000000 T dbopen\n")
    end
    assert_match(/bare mcount/, error.message)

    error = assert_raises(Checker::Failure) do
      Checker.validate_profile_symbols!('db', 'db.c.obj', "", "00000000 T dbopen\n")
    end
    assert_match(/has no undefined bare mcount/, error.message)
  end

  def test_libm_fpu_policy_is_unambiguous_and_receipted
    soft = Checker.validate_libm_float_policy!(%w[-msoft-float])
    assert_equal({'mode' => 'soft-float', 'fpu_emulation' => false}, soft)

    native_flags = %w[-Xclang -target-feature -Xclang +native-fpu]
    native = Checker.validate_libm_float_policy!(native_flags)
    assert_equal({'mode' => 'native-fpu', 'fpu_emulation' => false}, native)

    emulated = Checker.validate_libm_float_policy!(native_flags +
      %w[-Xclang -target-feature -Xclang +fpu-emulation])
    assert_equal({'mode' => 'native-fpu', 'fpu_emulation' => true}, emulated)

    assert_raises(Checker::Failure) { Checker.validate_libm_float_policy!([]) }
    assert_raises(Checker::Failure) do
      Checker.validate_libm_float_policy!(%w[-msoft-float -Xclang -target-feature -Xclang +native-fpu])
    end
    assert_raises(Checker::Failure) do
      Checker.validate_libm_float_policy!(%w[-Xclang -target-feature -Xclang +fpu-emulation])
    end
  end

  def test_output_paths_reject_source_overlap_and_symlink_components
    Dir.mktmpdir('libsys-prof-paths-', '/mnt/build/llvm') do |root|
      source = File.join(root, 'source')
      output = File.join(root, 'output')
      FileUtils.mkdir_p([source, output])
      archive = File.join(output, 'libm_p.a')
      receipt = File.join(output, 'receipt.json')

      assert Checker.validate_output_paths!(output, archive, receipt, [source])
      assert_raises(Checker::Failure) do
        Checker.validate_output_paths!(source, File.join(source, 'libm_p.a'),
          File.join(source, 'receipt.json'), [source])
      end

      File.symlink(source, File.join(root, 'linked-output'))
      assert_raises(Checker::Failure) do
        Checker.validate_output_paths!(File.join(root, 'linked-output'),
          File.join(root, 'linked-output', 'libm_p.a'),
          File.join(root, 'linked-output', 'receipt.json'), [source])
      end
    end
  end

  def test_version_source_keeps_library_mode_and_not_program_mode
    source = Checker.render_version_source(project: 'libdb-25', program: 'libdb_p.a',
      user: 'builder', date: 'Sun Oct 11 12:00:00 UTC 2026', flags: '-l')

    assert_includes source, '@(#)LIBRARY:libdb_p.a  PROJECT:libdb-25'
    refute_includes source, 'PROGRAM:'
    refute_includes source, 'VERS_NUM'
    assert_raises(Checker::Failure) do
      Checker.render_version_source(project: 'libdb-25', program: 'libdb_p.a',
        user: 'builder', date: 'now', flags: '-c')
    end
  end
end
