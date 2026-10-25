#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'fileutils'
require 'minitest/autorun'
require 'open3'
require 'optparse'
require 'rbconfig'
require 'tmpdir'

options = {}
OptionParser.new do |parser|
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
end.parse!
abort 'missing source root or libdb manifest' unless
  %i[source_root manifest].all? { |key| options[key] }
options.each { |key, value| options[key] = File.expand_path(value) }

$original_libdb_source_profile_options = options

class OriginalLibdbSourceProfileTest < Minitest::Test
  def setup
    @options = $original_libdb_source_profile_options
    @checker = File.join(__dir__, 'check-libdb-source-identity.rb')
    @prepare = File.join(__dir__, 'prepare-libdb.rb')
  end

  def checker_args(source_root: @options.fetch(:source_root),
                   manifest: @options.fetch(:manifest), staging_dir: nil)
    args = [RbConfig.ruby, @checker,
      '--source-root', source_root,
      '--manifest', manifest]
    args.concat(['--staging-dir', staging_dir]) if staging_dir
    args
  end

  def test_original_libdb_recipe_sources_and_headers_match_the_manifest
    stdout, stderr, status = Open3.capture3(*checker_args)

    assert status.success?, stderr
    assert_match(/Verified original libdb sources: 11 CFILES/, stdout)
  end

  def test_valid_staged_inputs_match_the_pinned_original_bytes
    with_staging_copy do |staging_dir|
      stdout, stderr, status = Open3.capture3(
        *checker_args(staging_dir: staging_dir))

      assert status.success?, stderr
      assert_match(/Verified staged libdb inputs: 14/, stdout)
    end
  end

  def test_missing_staged_header_is_rejected
    with_staging_copy do |staging_dir|
      File.delete(File.join(staging_dir, 'defaults.h'))
      assert_rejected(staging_dir: staging_dir,
        message: /missing staged pinned input defaults\.h/)
    end
  end

  def test_modified_staged_source_is_rejected
    with_staging_copy do |staging_dir|
      append_newline(staging_dir, 'db.c')
      assert_rejected(staging_dir: staging_dir,
        message: /SHA-256 differs for staged input db\.c/)
    end
  end

  def test_symlinked_staged_source_is_rejected
    with_staging_copy do |staging_dir|
      staged_source = File.join(staging_dir, 'db.c')
      File.delete(staged_source)
      File.symlink(File.join(@options.fetch(:source_root), 'libdb-25/db.c'),
        staged_source)
      assert_rejected(staging_dir: staging_dir,
        message: /staged input is a symlink: db\.c/)
    end
  end

  def test_missing_c_source_is_rejected
    with_source_copy do |source_root|
      File.delete(File.join(source_root, 'libdb-25/db.c'))
      assert_rejected(source_root: source_root,
        message: /missing pinned input.*db\.c/)
    end
  end

  def test_modified_c_source_is_rejected
    with_source_copy do |source_root|
      append_newline(File.join(source_root, 'libdb-25'), 'defaults.c')
      assert_rejected(source_root: source_root,
        message: /SHA-256 differs.*defaults\.c/)
    end
  end

  def test_modified_private_header_is_rejected
    with_source_copy do |source_root|
      append_newline(File.join(source_root, 'libdb-25'), 'internal.h')
      assert_rejected(source_root: source_root,
        message: /SHA-256 differs.*internal\.h/)
    end
  end

  def test_modified_public_header_is_rejected
    with_source_copy do |source_root|
      append_newline(File.join(source_root, 'libdb-25'), 'defaults.h')
      assert_rejected(source_root: source_root,
        message: /SHA-256 differs.*defaults\.h/)
    end
  end

  def test_reordered_makefile_cfiles_are_rejected
    with_source_copy do |source_root|
      makefile = File.join(source_root, 'libdb-25/Makefile')
      text = File.read(makefile)
      replaced = text.sub!(/(CFILES\s*=\s*)db\.c dbInit\.c/,
        '\1dbInit.c db.c')
      refute_nil replaced, 'could not create a reordered CFILES fixture'
      File.write(makefile, text)
      assert_rejected(source_root: source_root,
        message: /CFILES order differs from pinned manifest/)
    end
  end

  private

  def assert_rejected(source_root: @options.fetch(:source_root),
                      staging_dir: nil, message:)
    stdout, stderr, status = Open3.capture3(
      *checker_args(source_root: source_root, staging_dir: staging_dir))
    refute status.success?
    assert_match message, stdout + stderr
  end

  def append_newline(directory, relative_path)
    path = File.join(directory, relative_path)
    File.open(path, 'ab') { |file| file.write("\n") }
  end

  def with_staging_copy
    Dir.mktmpdir('nextstep-libdb-profile-stage-', '/mnt/build/llvm') do |directory|
      staging_dir = File.join(directory, 'stage')
      stdout, stderr, status = Open3.capture3(
        RbConfig.ruby, @prepare,
        '--source-dir', File.join(@options.fetch(:source_root), 'libdb-25'),
        '--staging-dir', staging_dir)
      raise "could not prepare staged fixture: #{stdout}#{stderr}" unless
        status.success?
      yield staging_dir
    end
  end

  def with_source_copy
    Dir.mktmpdir('nextstep-libdb-profile-', '/mnt/build/llvm') do |directory|
      source_root = File.join(directory, 'source')
      FileUtils.mkdir_p(source_root)
      FileUtils.cp_r(
        File.join(@options.fetch(:source_root), 'libdb-25'), source_root)
      yield source_root
    end
  end
end
