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
  end

  def checker_args(source_root: @options.fetch(:source_root),
                   manifest: @options.fetch(:manifest))
    [RbConfig.ruby, @checker,
      '--source-root', source_root,
      '--manifest', manifest]
  end

  def test_original_libdb_recipe_sources_and_headers_match_the_manifest
    stdout, stderr, status = Open3.capture3(*checker_args)

    assert status.success?, stderr
    assert_match(/Verified original libdb sources: 11 CFILES/, stdout)
  end

  def test_missing_c_source_is_rejected
    with_source_copy do |source_root|
      File.delete(File.join(source_root, 'libdb-25/db.c'))
      assert_rejected(source_root, /missing pinned input.*db\.c/)
    end
  end

  def test_modified_c_source_is_rejected
    with_source_copy do |source_root|
      append_newline(source_root, 'libdb-25/defaults.c')
      assert_rejected(source_root, /SHA-256 differs.*defaults\.c/)
    end
  end

  def test_modified_private_header_is_rejected
    with_source_copy do |source_root|
      append_newline(source_root, 'libdb-25/internal.h')
      assert_rejected(source_root, /SHA-256 differs.*internal\.h/)
    end
  end

  def test_modified_public_header_is_rejected
    with_source_copy do |source_root|
      append_newline(source_root, 'libdb-25/defaults.h')
      assert_rejected(source_root, /SHA-256 differs.*defaults\.h/)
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
      assert_rejected(source_root, /CFILES order differs from pinned manifest/)
    end
  end

  private

  def assert_rejected(source_root, message)
    stdout, stderr, status = Open3.capture3(
      *checker_args(source_root: source_root))
    refute status.success?
    assert_match message, stdout + stderr
  end

  def append_newline(source_root, relative_path)
    path = File.join(source_root, relative_path)
    File.open(path, 'ab') { |file| file.write("\n") }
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
