#!/usr/bin/env ruby
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'fileutils'
require 'minitest/autorun'
require 'open3'
require 'rbconfig'
require 'tmpdir'

class PackFlagsFloppyTest < Minitest::Test
  PACKER = File.join(__dir__, 'pack-floppy.rb')

  def setup
    @directory = Dir.mktmpdir('ia16-flags-floppy-', '/mnt/build/llvm')
    @boot = File.join(@directory, 'boot.bin')
    @payload = File.join(@directory, 'runtime.bin')
    @image = File.join(@directory, 'runtime.img')
    File.binwrite(@boot, ("\0" * 510) + "\x55\xaa".b)
  end

  def teardown
    FileUtils.remove_entry(@directory) if @directory && File.directory?(@directory)
  end

  def test_packs_eight_sector_payload_into_floppy_image
    payload = (0...4096).map { |index| index & 0xff }.pack('C*')
    File.binwrite(@payload, payload)

    stdout, stderr, status = run_packer

    assert status.success?, stdout + stderr
    image = File.binread(@image)
    assert_equal 1_474_560, image.bytesize
    assert_equal File.binread(@boot), image.byteslice(0, 512)
    assert_equal payload, image.byteslice(512, payload.bytesize)
  end

  def test_packs_empty_payload_and_zero_fills_floppy_image
    File.binwrite(@payload, '')

    stdout, stderr, status = run_packer

    assert status.success?, stdout + stderr
    image = File.binread(@image)
    assert_equal 1_474_560, image.bytesize
    assert_equal File.binread(@boot), image.byteslice(0, 512)
    assert image.byteslice(512..).bytes.all?(&:zero?)
  end

  def test_rejects_payload_that_would_cross_a_nine_sector_track
    File.binwrite(@payload, "\0" * 4097)

    stdout, stderr, status = run_packer

    refute status.success?
    assert_match(/eight-sector loader limit/, stdout + stderr)
    refute File.exist?(@image)
  end

  def test_rejects_boot_sector_without_signature
    File.binwrite(@boot, "\0" * 512)
    File.binwrite(@payload, '')

    stdout, stderr, status = run_packer

    refute status.success?
    assert_match(/0xaa55 signature/, stdout + stderr)
  end

  private

  def run_packer
    Open3.capture3(RbConfig.ruby, PACKER, @boot, @payload, @image)
  end
end
