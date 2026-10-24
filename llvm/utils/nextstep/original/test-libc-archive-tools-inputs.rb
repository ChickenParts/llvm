#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'fileutils'
require 'minitest/autorun'
require 'open3'
require 'rbconfig'
require 'tmpdir'

class OriginalArchiveToolsInputsTest < Minitest::Test
  SOURCE_ROOT = '/home/blanham/projects/NeXT/references/original-source/NeXTSrc'
  MANIFEST = File.join(__dir__, 'libc-archive-tools-inputs.txt')
  CHECKER = File.join(__dir__, 'check-libc-archive-tools-inputs.rb')

  def setup
    @directory = Dir.mktmpdir('next-original-tools-identity-', '/mnt/build/llvm')
    File.readlines(MANIFEST, chomp: true).each do |line|
      next if line.empty? || line.start_with?('#')
      _kind, relative, = line.split('|', 3)
      destination = File.join(@directory, relative)
      FileUtils.mkdir_p(File.dirname(destination))
      FileUtils.copy_file(File.join(SOURCE_ROOT, relative), destination)
    end
    @manifest = File.join(@directory, 'pins.txt')
    FileUtils.copy_file(MANIFEST, @manifest)
  end

  def teardown
    FileUtils.remove_entry(@directory) if @directory && File.directory?(@directory)
  end

  def test_original_source_recipe_and_script_pins_pass
    stdout, stderr, status = run_checker

    assert status.success?, stderr
    assert_match(/Verified 17 original archive\/order tool source and recipe inputs/, stdout)
  end

  def test_mutated_original_c_source_is_rejected
    mutate('cc-31.1/misc/ranlib.c')
    assert_mismatch(/source SHA-256 differs.*ranlib\.c/)
  end

  def test_mutated_original_makefile_is_rejected
    mutate('libc-34.1/libc/Makefile')
    assert_mismatch(/makefile SHA-256 differs.*libc\/Makefile/)
  end

  def test_mutated_original_recipe_script_is_rejected
    mutate('sgcmds-18/usr.bin/lorder/lorder.sh')
    assert_mismatch(/script SHA-256 differs.*lorder\.sh/)
  end

  def test_missing_original_header_is_rejected
    FileUtils.rm(File.join(@directory, 'cc-31.1/misc/mlist.h'))
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/missing pinned original archive-tools input.*mlist\.h/, stdout + stderr)
  end

  private

  def run_checker
    Open3.capture3(RbConfig.ruby, CHECKER, '--source-root', @directory,
      '--manifest', @manifest)
  end

  def mutate(relative)
    path = File.join(@directory, relative)
    File.open(path, 'ab') { |file| file.write("\nmutation\n") }
  end

  def assert_mismatch(pattern)
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(pattern, stdout + stderr)
  end
end
