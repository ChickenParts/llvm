#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'json'
require 'minitest/autorun'
require 'open3'
require 'rbconfig'
require 'tmpdir'
require_relative 'check-libsys-prof-install'
require_relative 'build-libsys-prof-install'

class LibsysProfInstallCheckTest < Minitest::Test
  Check = LibsysProfInstallCheck
  Builder = LibsysProfInstallBuilder

  def write(path, bytes)
    FileUtils.mkdir_p(File.dirname(path))
    File.binwrite(path, bytes)
    path
  end

  def sha(path)
    Digest::SHA256.file(path).hexdigest
  end

  def aggregate_receipt(archive, profile: 'PROF', members: ['clock.o'])
    {
      'format' => Check::AGGREGATE_FORMAT,
      'profile' => profile,
      'scope' => 'original libsys-44.5 profile recipe: ordered profile_obj pool',
      'archive' => {
        'path' => File.realpath(archive), 'sha256' => sha(archive),
        'members' => members, 'member_count' => members.length
      }
    }
  end

  def gcrt0_validation(object)
    {
      'format' => 'NeXT libc-34.1 profiling object gate v1',
      'mode' => 'gcrt0',
      'result' => {
        'translated_object' => {
          'path' => File.realpath(object), 'sha256' => sha(object)
        }
      }
    }
  end

  def test_aggregate_receipt_pins_the_prof_archive_and_members
    Dir.mktmpdir('libsys-prof-install-') do |root|
      archive = write(File.join(root, 'libsys_p.a'), '!archive')
      receipt = write(File.join(root, 'aggregate.json'),
                      JSON.pretty_generate(aggregate_receipt(archive)) + "\n")
      parsed = Check.validate_aggregate_receipt!(archive: archive, receipt: receipt)
      assert_equal Check::AGGREGATE_FORMAT, parsed.fetch('format')

      stale = JSON.parse(File.binread(receipt))
      stale['profile'] = 'STD'
      write(receipt, JSON.pretty_generate(stale))
      assert_raises(Check::Failure) do
        Check.validate_aggregate_receipt!(archive: archive, receipt: receipt)
      end
    end
  end

  def test_aggregate_receipt_rejects_sdk_or_std_members
    Dir.mktmpdir('libsys-prof-install-') do |root|
      archive = write(File.join(root, 'libsys_p.a'), '!archive')
      receipt = write(File.join(root, 'aggregate.json'),
                      JSON.pretty_generate(aggregate_receipt(archive,
                        members: ['libsys_s.a', 'clock.o'])) + "\n")
      error = assert_raises(Check::Failure) do
        Check.validate_aggregate_receipt!(archive: archive, receipt: receipt)
      end
      assert_match(/forbidden|STD|libsys_s/, error.message)
    end
  end

  def test_stage_receipt_and_output_paths_are_disjoint_and_complete
    Dir.mktmpdir('libsys-prof-install-') do |root|
      build_root = File.join(root, 'build')
      sdk_root = File.join(root, 'sdk')
      stage_root = File.join(build_root, 'stage')
      archive = write(File.join(root, 'libsys_p.a'), '!archive')
      aggregate = write(File.join(root, 'aggregate.json'),
                        JSON.pretty_generate(aggregate_receipt(archive)) + "\n")
      gcrt0 = write(File.join(root, 'gcrt0.o'), 'gcrt0')
      gcrt0_receipt = write(File.join(root, 'gcrt0.json'),
                            JSON.pretty_generate(gcrt0_validation(gcrt0)) + "\n")
      write(File.join(sdk_root, 'usr/include/stdio.h'), 'stdio')
      write(File.join(sdk_root, 'usr/lib/libsys_s.a'), 'must not stage')
      FileUtils.mkdir_p(build_root)

      stage_receipt = File.join(stage_root, 'install-receipt.json')
      result = Builder.stage!(aggregate_archive: archive,
        aggregate_receipt: aggregate, gcrt0_object: gcrt0,
        gcrt0_validation: gcrt0_receipt, sdk_root: sdk_root,
        build_root: build_root, stage_root: stage_root,
        stage_receipt: stage_receipt)
      assert_equal stage_root, result.fetch('stage_root')
      assert_equal '!archive', File.binread(File.join(stage_root, 'usr/lib/libsys_p.a'))
      assert_equal 'gcrt0', File.binread(File.join(stage_root, 'usr/lib/gcrt0.o'))
      assert_equal 'stdio', File.binread(File.join(stage_root, 'usr/include/stdio.h'))
      refute_path_exists File.join(stage_root, 'usr/lib/libsys_s.a')
      Check.validate_stage_receipt!(stage_receipt: stage_receipt,
        stage_root: stage_root, aggregate_archive: archive, gcrt0_object: gcrt0)
      assert_equal 'must not stage', File.binread(File.join(sdk_root, 'usr/lib/libsys_s.a'))

      assert_raises(Check::Failure) do
        Check.validate_stage_paths!(sdk_root, build_root, [sdk_root])
      end
    end
  end

  def test_stage_rejects_a_symlinked_output_before_writing
    Dir.mktmpdir('libsys-prof-install-') do |root|
      build_root = File.join(root, 'build')
      sdk_root = File.join(root, 'sdk')
      stage_root = File.join(build_root, 'stage')
      FileUtils.mkdir_p([build_root, sdk_root])
      File.symlink(sdk_root, stage_root)
      archive = write(File.join(root, 'libsys_p.a'), '!archive')
      aggregate = write(File.join(root, 'aggregate.json'),
                        JSON.pretty_generate(aggregate_receipt(archive)) + "\n")
      gcrt0 = write(File.join(root, 'gcrt0.o'), 'gcrt0')
      gcrt0_receipt = write(File.join(root, 'gcrt0.json'),
                            JSON.pretty_generate(gcrt0_validation(gcrt0)) + "\n")
      assert_raises(Check::Failure) do
        Builder.stage!(aggregate_archive: archive, aggregate_receipt: aggregate,
          gcrt0_object: gcrt0, gcrt0_validation: gcrt0_receipt,
          sdk_root: sdk_root, build_root: build_root, stage_root: stage_root,
          stage_receipt: File.join(stage_root, 'install.json'))
      end
      refute_path_exists File.join(sdk_root, 'usr/lib/libsys_p.a')
    end
  end

  def test_driver_trace_requires_staged_startup_prof_archive_and_builtins
    trace = <<~TRACE
      "clang" "-cc1" "-pg"
      "ld64.lld" "-syslibroot" "/build/stage" "/build/stage/usr/lib/gcrt0.o" "caller.o" "/tool/libclang_rt.builtins.a" "-lsys_p"
    TRACE
    Check.validate_driver_trace!(trace: trace, stage_root: '/build/stage',
      gcrt0_object: '/build/stage/usr/lib/gcrt0.o',
      aggregate_archive: '/build/stage/usr/lib/libsys_p.a',
      builtins_archive: '/tool/libclang_rt.builtins.a')

    assert_raises(Check::Failure) do
      Check.validate_driver_trace!(trace: trace.delete('-pg'), stage_root: '/build/stage',
        gcrt0_object: '/build/stage/usr/lib/gcrt0.o',
        aggregate_archive: '/build/stage/usr/lib/libsys_p.a',
        builtins_archive: '/tool/libclang_rt.builtins.a')
    end
    assert_raises(Check::Failure) do
      Check.validate_driver_trace!(trace: trace.sub('-lsys_p', 'libsys_s.a'),
        stage_root: '/build/stage', gcrt0_object: '/build/stage/usr/lib/gcrt0.o',
        aggregate_archive: '/build/stage/usr/lib/libsys_p.a',
        builtins_archive: '/tool/libclang_rt.builtins.a')
    end
  end

  def test_link_map_rejects_std_sdk_substitution
    map = <<~MAP
      # Object files:
      [  1] /build/stage/usr/lib/gcrt0.o
      [  2] /build/stage/usr/lib/libsys_p.a(clock.o)
      [  3] /tool/libclang_rt.builtins.a
    MAP
    Check.validate_link_map!(map: map, stage_root: '/build/stage',
      gcrt0_object: '/build/stage/usr/lib/gcrt0.o',
      aggregate_archive: '/build/stage/usr/lib/libsys_p.a',
      builtins_archive: '/tool/libclang_rt.builtins.a')
    assert_raises(Check::Failure) do
      Check.validate_link_map!(map: map.sub('libsys_p.a', 'libsys_s.a'),
        stage_root: '/build/stage', gcrt0_object: '/build/stage/usr/lib/gcrt0.o',
        aggregate_archive: '/build/stage/usr/lib/libsys_p.a',
        builtins_archive: '/tool/libclang_rt.builtins.a')
    end
  end

  def test_stage_receipt_rechecks_aggregate_and_gcrt0_provenance
    Dir.mktmpdir('libsys-prof-install-') do |root|
      build_root = File.join(root, 'build')
      sdk_root = File.join(root, 'sdk')
      stage_root = File.join(build_root, 'stage')
      archive = write(File.join(root, 'libsys_p.a'), '!archive')
      aggregate = write(File.join(root, 'aggregate.json'),
                        JSON.pretty_generate(aggregate_receipt(archive)) + "\n")
      gcrt0 = write(File.join(root, 'gcrt0.o'), 'gcrt0')
      gcrt0_receipt = write(File.join(root, 'gcrt0.json'),
                            JSON.pretty_generate(gcrt0_validation(gcrt0)) + "\n")
      write(File.join(sdk_root, 'usr/include/stdio.h'), 'stdio')
      FileUtils.mkdir_p(build_root)
      stage_receipt = File.join(stage_root, 'install-receipt.json')
      Builder.stage!(aggregate_archive: archive, aggregate_receipt: aggregate,
        gcrt0_object: gcrt0, gcrt0_validation: gcrt0_receipt, sdk_root: sdk_root,
        build_root: build_root, stage_root: stage_root, stage_receipt: stage_receipt)

      stale = JSON.parse(File.binread(aggregate))
      stale.fetch('archive').fetch('members') << 'late.o'
      stale.fetch('archive')['member_count'] += 1
      write(aggregate, JSON.pretty_generate(stale))
      assert_raises(Check::Failure) do
        Check.validate_stage_receipt!(stage_receipt: stage_receipt, stage_root: stage_root,
          aggregate_archive: archive, gcrt0_object: gcrt0)
      end
    end
  end

  def test_stage_cli_entrypoint_invokes_builder
    Dir.mktmpdir('libsys-prof-install-') do |root|
      build_root = File.join(root, 'build')
      sdk_root = File.join(root, 'sdk')
      stage_root = File.join(build_root, 'stage')
      archive = write(File.join(root, 'libsys_p.a'), '!archive')
      aggregate = write(File.join(root, 'aggregate.json'),
                        JSON.pretty_generate(aggregate_receipt(archive)) + "\n")
      gcrt0 = write(File.join(root, 'gcrt0.o'), 'gcrt0')
      gcrt0_receipt = write(File.join(root, 'gcrt0.json'),
                            JSON.pretty_generate(gcrt0_validation(gcrt0)) + "\n")
      write(File.join(sdk_root, 'usr/include/stdio.h'), 'stdio')
      FileUtils.mkdir_p(build_root)
      stage_receipt = File.join(stage_root, 'install-receipt.json')
      builder = File.expand_path('build-libsys-prof-install.rb', __dir__)

      stdout, stderr, status = Open3.capture3(RbConfig.ruby, builder, '--stage',
        '--aggregate-archive', archive, '--aggregate-receipt', aggregate,
        '--gcrt0-object', gcrt0, '--gcrt0-validation', gcrt0_receipt,
        '--sdk-root', sdk_root, '--build-root', build_root,
        '--stage-root', stage_root, '--stage-receipt', stage_receipt)
      assert status.success?, "#{stdout}\n#{stderr}"
      assert_path_exists stage_receipt
      assert_equal '!archive', File.binread(File.join(stage_root, 'usr/lib/libsys_p.a'))
      assert_equal 'gcrt0', File.binread(File.join(stage_root, 'usr/lib/gcrt0.o'))
    end
  end

  def test_cli_without_mode_reports_a_controlled_error
    builder = File.expand_path('build-libsys-prof-install.rb', __dir__)
    _stdout, stderr, status = Open3.capture3(RbConfig.ruby, builder)
    refute status.success?
    assert_match(/select --self-test, --stage, or --driver-link/, stderr)
    refute_match(/NameError|NoMethodError/, stderr)
  end

  def test_tool_input_allows_a_final_symlink
    Dir.mktmpdir('libsys-prof-install-') do |root|
      real = write(File.join(root, 'clang-24'), '#!/bin/sh\n')
      File.chmod(0o755, real)
      link = File.join(root, 'clang')
      File.symlink(File.basename(real), link)
      assert_equal File.realpath(real), Check.canonical_tool(link, 'Clang')
    end
  end

  def test_existing_regular_output_is_a_valid_retry_target
    Dir.mktmpdir('libsys-prof-install-') do |root|
      build_root = File.join(root, 'build')
      output = write(File.join(build_root, 'driver/probe'), 'stale output')
      assert_equal File.expand_path(output),
        Check.validate_output_file!(output, build_root, [], 'normal PROF output')
    end
  end

  def test_executable_checks_reject_undefined_symbols_and_dynamic_loads
    Check.validate_no_undefined_symbols!("_main T 0\n")
    Check.validate_no_fvmlib!('Load command 0: LC_SEGMENT')
    Check.validate_no_fvmlib!('Section __fvmlib_init0')
    assert_raises(Check::Failure) do
      Check.validate_no_undefined_symbols!("_missing U 0\n")
    end
    assert_raises(Check::Failure) do
      Check.validate_no_fvmlib!('Load command: LC_LOADFVMLIB')
    end
  end
end
