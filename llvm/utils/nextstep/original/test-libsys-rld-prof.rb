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
    assert_equal %w[ld.o pass1.o objects.o sections.o
                    cstring_literals.o symbols.o fvmlibs.o
                    layout.o specs.o pass2.o generic_reloc.o
                    rld.o sets.o 4byte_literals.o 8byte_literals.o
                    literal_pointers.o ld_vers.o],
                 Checker.expected_members(manifest)
  end

  def test_manifest_source_and_recipe_fingerprints_match_the_pinned_archive
    manifest = Checker.parse_manifest(File.join(__dir__, 'libsys-rld-prof-manifest.txt'))
    source_root = '/home/blanham/projects/NeXT/references/original-source/NeXTSrc'
    sysroot = '/mnt/build/llvm/nextstep-bringup/sdk-nextstep31'
    inputs = Checker.validate_manifest_inputs!(manifest, source_root, sysroot)
    assert_equal 16, inputs.fetch('sources').length
    assert_equal File.realpath(File.join(source_root, 'cc-31.1/ld/Makefile')),
                 inputs.fetch('recipe').fetch('path')
    assert_equal File.realpath(File.join(source_root,
      'sgcmds-18/usr.bin/vers_string/vers_string.csh')),
                 inputs.fetch('version_script').fetch('path')
    assert_equal File.realpath(sysroot), inputs.fetch('sysroot')
    assert_equal 7, inputs.fetch('sdk_headers').length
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
    Checker.validate_profile_symbols!('ld.o', "         U mcount\n", "00000000 T main\n")
    Checker.validate_profile_symbols!('ld.o', "mcount\n", "00000000 T main\n")
    Checker.validate_profile_symbols!('ld_vers.o', '', "00000000 d SGS_VERS\n", version: true)

    error = assert_raises(Checker::Failure) do
      Checker.validate_profile_symbols!('ld.o', "         U _mcount\n", "00000000 T main\n")
    end
    assert_match(/bare mcount/, error.message)

    error = assert_raises(Checker::Failure) do
      Checker.validate_profile_symbols!('ld.o', "_mcount\n", "00000000 T main\n")
    end
    assert_match(/bare mcount/, error.message)

    error = assert_raises(Checker::Failure) do
      Checker.validate_profile_symbols!('ld.o', "         U _malloc\n",
                                        "00000000 T main\n")
    end
    assert_match(/no undefined bare mcount/, error.message)
  end

  def test_member_name_mapping_preserves_cmake_source_suffixes
    assert_equal 'ld.o', Checker.object_member_name('/build/CMakeFiles/x.dir/ld.c.o')
    assert_equal 'ld.o', Checker.object_member_name('/build/CMakeFiles/x.dir/ld.c.obj')
    assert_equal 'ld_vers.o',
                 Checker.object_member_name('/build/CMakeFiles/x.dir/ld_vers.c.o')
  end

  def test_sdk_compatibility_aliases_are_pinned
    manifest = Checker.parse_manifest(File.join(__dir__, 'libsys-rld-prof-manifest.txt'))
    assert_equal %w[
      mach.h mach_error.h libc.h nlist.h sys/machine.h vm/vm_prot.h
      machine/thread_status.h
    ], manifest.fetch('sdk_headers').map { |row| row.fetch('path') }
  end

  def test_sdk_compatibility_headers_preserve_legacy_api_contracts
    manifest = Checker.parse_manifest(File.join(__dir__, 'libsys-rld-prof-manifest.txt'))
    headers = manifest.fetch('sdk_headers').to_h { |row| [row.fetch('path'), row] }
    libc = LibsysRldProfBuilder.compatibility_header_content(headers.fetch('libc.h'))
    assert_includes libc, '#define getsegbyname __next_rld_modern_getsegbyname'
    assert_includes libc, '#undef getsegbyname'
    assert_includes libc, '#include <bsd/errno.h>'
    thread_status = LibsysRldProfBuilder.compatibility_header_content(
      headers.fetch('machine/thread_status.h'))
    assert_includes thread_status, '#define NeXT_thread_state_regs m68k_thread_state_regs'
    assert_includes thread_status, '#define NeXT_THREAD_STATE_REGS M68K_THREAD_STATE_REGS'
    assert_equal "#include <mach/mach.h>\n",
                 LibsysRldProfBuilder.compatibility_header_content(headers.fetch('mach.h'))
  end

  def test_source_compatibility_adapters_are_narrow_and_deterministic
    rld = <<~'C'
      static long internal_rld_load(
          const char *obj_addr,
          long obj_size);
    C
    adapted, names = LibsysRldProfBuilder.compatibility_source('rld.c', rld)
    assert_equal ['rld-internal-object-address-mutability'], names
    assert_includes adapted, 'char *obj_addr'
    refute_includes adapted, 'const char *obj_addr'

    symbols = "before\n#ifdef 0\nafter\n"
    adapted, names = LibsysRldProfBuilder.compatibility_source('symbols.c', symbols)
    assert_equal ['symbols-disabled-branch-preprocessor'], names
    assert_includes adapted, '#if 0'
    refute_includes adapted, '#ifdef 0'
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

