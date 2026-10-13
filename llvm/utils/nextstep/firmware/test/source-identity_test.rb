#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'fileutils'
require 'minitest/autorun'
require 'tmpdir'
require_relative '../lib/firmware'
require_relative 'source-identity'

class FirmwareVersionIdentityTest < Minitest::Test
  SOURCE = <<~C.freeze
    const char SGS_VERS[160] = "@(#)PROGRAM:boot  PROJECT:mk-108  DEVELOPER:root  BUILT:2026-10-13\\n";
    const char VERS_NUM[10] = "108";
  C
  REVISION = '0123456789abcdef0123456789abcdef01234567'.freeze

  def setup
    @directory = Dir.mktmpdir('firmware-version-identity-')
    @original = File.join(@directory, 'bootvers.c')
    @generated = File.join(@directory, 'generated', 'bootvers.c')
    FileUtils.mkdir_p(File.dirname(@generated))
    File.binwrite(@original, SOURCE)
    File.binwrite(@generated,
                  NextFirmware.version_source(SOURCE, 'boot', git_revision: REVISION))
  end

  def teardown
    FileUtils.remove_entry(@directory) if @directory && File.exist?(@directory)
  end

  def test_accepts_exact_authorized_git_suffix
    receipt = NextFirmwareSourceIdentity.verify_version_copy(
      path: @generated, original_path: @original, program: 'boot',
      git_revision: REVISION, dirty: false)

    expected = NextFirmware.version_source(SOURCE, 'boot', git_revision: REVISION)
    assert_equal expected, File.binread(@generated)
    assert_includes expected, "LLVM overlay Git: #{REVISION}\\n"
    assert_equal Digest::SHA256.hexdigest(expected), receipt.fetch('sha256')
    assert_equal REVISION, receipt.fetch('git_revision')
    refute receipt.fetch('dirty')
  end

  def test_rejects_unrelated_code_change_in_generated_copy
    File.open(@generated, 'ab') { |file| file.write("\nint unrelated_change;\n") }

    error = assert_raises(ArgumentError) do
      NextFirmwareSourceIdentity.verify_version_copy(
        path: @generated, original_path: @original, program: 'boot',
        git_revision: REVISION, dirty: false)
    end
    assert_match(/does not match the authorized version-source transformation/, error.message)
  end

  def test_rejects_missing_generated_copy
    File.unlink(@generated)

    error = assert_raises(ArgumentError) do
      NextFirmwareSourceIdentity.verify_version_copy(
        path: @generated, original_path: @original, program: 'boot',
        git_revision: REVISION, dirty: false)
    end
    assert_match(/generated version source is missing/, error.message)
  end
end
