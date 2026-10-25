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
  parser.on('--kernel-root DIR') { |value| options[:kernel_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
end.parse!
abort 'missing source root, kernel root, or ANSI manifest' unless
  %i[source_root kernel_root manifest].all? { |key| options[key] }
options.each { |key, value| options[key] = File.expand_path(value) }

$original_libc_ansi_identity_options = options

class OriginalLibcAnsiSourceIdentityTest < Minitest::Test
  def setup
    @options = $original_libc_ansi_identity_options
    @checker = File.join(__dir__, 'check-libc-ansi-source-identity.rb')
  end

  def checker_args(source_root: @options.fetch(:source_root),
                   kernel_root: @options.fetch(:kernel_root))
    [RbConfig.ruby, @checker, '--source-root', source_root,
      '--kernel-root', kernel_root, '--manifest', @options.fetch(:manifest)]
  end

  def test_original_42_cfiles_and_private_headers_match_the_manifest
    stdout, stderr, status = Open3.capture3(*checker_args)

    assert status.success?, stderr
    assert_match(/Verified original ANSI sources: 42 CFILES/, stdout)
  end

  def test_missing_c_source_is_rejected
    with_source_copy do |source_root, _directory|
      File.delete(File.join(source_root, 'libc-34.1/libc/ansi/atexit.c'))
      stdout, stderr, status = Open3.capture3(*checker_args(source_root: source_root))

      refute status.success?
      assert_match(/missing pinned input.*atexit\.c/, stderr + stdout)
    end
  end

  def test_modified_c_source_is_rejected
    with_source_copy do |source_root, _directory|
      path = File.join(source_root, 'libc-34.1/libc/ansi/atexit.c')
      File.open(path, 'ab') { |file| file.write("\n") }
      stdout, stderr, status = Open3.capture3(*checker_args(source_root: source_root))

      refute status.success?
      assert_match(/SHA-256 differs.*atexit\.c/, stderr + stdout)
    end
  end

  def test_modified_private_header_is_rejected
    with_source_copy do |source_root, _directory|
      path = File.join(source_root,
        'libc-34.1/libc/ansi/strftimeprivate.h')
      File.open(path, 'ab') { |file| file.write("\n") }
      stdout, stderr, status = Open3.capture3(*checker_args(source_root: source_root))

      refute status.success?
      assert_match(/SHA-256 differs.*strftimeprivate\.h/, stderr + stdout)
    end
  end

  def test_modified_matching_kernel_header_is_rejected
    with_kernel_copy do |kernel_root, _directory|
      path = File.join(kernel_root, 'sys/time_stamp.h')
      File.open(path, 'ab') { |file| file.write("\n") }
      stdout, stderr, status = Open3.capture3(*checker_args(kernel_root: kernel_root))

      refute status.success?
      assert_match(/SHA-256 differs.*time_stamp\.h/, stderr + stdout)
    end
  end

  def test_different_ordered_makefile_cfiles_are_rejected
    with_source_copy do |source_root, _directory|
      makefile = File.join(source_root,
        'libc-34.1/libc/ansi/Makefile')
      text = File.read(makefile)
      replaced = text.sub!(/(CFILES\s*=\s*)atexit\.c bsearch\.c/,
        '\1bsearch.c atexit.c')
      refute_nil replaced
      File.write(makefile, text)
      stdout, stderr, status = Open3.capture3(*checker_args(source_root: source_root))

      refute status.success?
      assert_match(/CFILES order differs from pinned manifest/, stderr + stdout)
    end
  end

  private

  def with_source_copy
    Dir.mktmpdir('nextstep-ansi-source-', '/mnt/build/llvm') do |directory|
      source_root = File.join(directory, 'source')
      FileUtils.mkdir_p(source_root)
      FileUtils.cp_r(
        File.join(@options.fetch(:source_root), 'libc-34.1'), source_root)
      yield source_root, directory
    end
  end

  def with_kernel_copy
    Dir.mktmpdir('nextstep-ansi-kernel-', '/mnt/build/llvm') do |directory|
      kernel_root = File.join(directory, 'kernel')
      FileUtils.mkdir_p(File.join(kernel_root, 'sys'))
      FileUtils.cp(
        File.join(@options.fetch(:kernel_root), 'sys/time_stamp.h'),
        File.join(kernel_root, 'sys/time_stamp.h'))
      yield kernel_root, directory
    end
  end
end
