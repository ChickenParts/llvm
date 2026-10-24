#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'json'
require 'tmpdir'
require 'fileutils'
require 'open3'
require 'rbconfig'
require 'minitest/autorun'

abort 'expected generated root, receipt, source root, kernel root, release root, work root' unless ARGV.size == 6
MIG_INPUTS = ARGV.shift(5).map { |p| File.realpath(p) }.freeze
MIG_WORK_ROOT = File.realpath(ARGV.shift)

class LibcMachMigIdentityTest < Minitest::Test
  def setup
    @work = Dir.mktmpdir('mach-mig-identity-', MIG_WORK_ROOT)
    @receipt = JSON.parse(File.read(MIG_INPUTS[1]))
  end

  def teardown
    FileUtils.remove_entry(@work)
  end

  def check_receipt(generated = MIG_INPUTS[0])
    path = File.join(@work, 'receipt.json')
    File.write(path, JSON.generate(@receipt))
    Open3.capture2e(RbConfig.ruby, File.join(__dir__, 'check-libc-mach-mig.rb'),
                   generated, path, *MIG_INPUTS.drop(2))
  end

  def test_qualified_inputs
    output, status = check_receipt
    assert status.success?, output
  end

  def test_changed_generated_bytes
    @receipt.fetch('files')['mach_u.c'] = '0' * 64
    output, status = check_receipt
    refute status.success?
    assert_includes output, 'generated MIG bytes changed: mach_u.c'
  end

  def test_failed_generator
    @receipt.fetch('observed_exit_codes')['mach'] = 1
    output, status = check_receipt
    refute status.success?
    assert_includes output, 'original MIG generation failed'
  end

  def test_changed_original_recipe
    @receipt.fetch('source_inputs')['libc-34.1/libc/mach/Makefile'] = '0' * 64
    output, status = check_receipt
    refute status.success?
    assert_includes output, 'original MIG source input changed'
  end

  def test_changed_kernel_definition
    key = @receipt.fetch('kernel_inputs').keys.first
    @receipt['kernel_inputs'][key] = '0' * 64
    output, status = check_receipt
    refute status.success?
    assert_includes output, 'kernel_inputs changed'
  end

  def test_changed_release_profile
    key = @receipt.fetch('release_inputs').keys.first
    @receipt['release_inputs'][key] = '0' * 64
    output, status = check_receipt
    refute status.success?
    assert_includes output, 'release_inputs changed'
  end

  def test_generated_file_cannot_escape_root
    generated = File.join(@work, 'generated')
    FileUtils.mkdir_p(generated)
    # This is a distinct test tree: never change the qualified external inputs.
    @receipt.fetch('files').each_key do |name|
      next unless name.end_with?('.c', '.h')
      dest = File.join(generated, name)
      FileUtils.mkdir_p(File.dirname(dest))
      FileUtils.cp(File.join(MIG_INPUTS[0], name), dest)
    end
    path = File.join(generated, 'mach_u.c')
    FileUtils.rm(path)
    File.symlink(File.join(MIG_INPUTS[0], 'mach_u.c'), path)
    output, status = check_receipt(generated)
    refute status.success?
    assert_includes output, 'MIG input escapes external root: mach_u.c'
  end
end
