#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'digest'
require 'fileutils'
require 'json'
require 'minitest/autorun'
require 'open3'
require 'optparse'
require 'rbconfig'
require 'tmpdir'

options = {}
OptionParser.new do |parser|
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--test-root DIR') { |value| options[:test_root] = value }
end.parse!
abort 'expected --source-root DIR and --test-root DIR' unless
  %i[source_root test_root].all? { |key| options[key] }
abort 'unexpected arguments' unless ARGV.empty?

$strchr_char_repair_test_options = {
  source_root: File.realpath(options.fetch(:source_root)),
  test_root: File.realpath(options.fetch(:test_root)),
  profile: File.join(__dir__, 'strchr-char-repair-profile.json'),
  patches: File.join(__dir__, 'approved-strchr-char-repair'),
  patch: File.join(__dir__, 'approved-strchr-char-repair',
    'strchr-char-argument.patch'),
  checker: File.join(__dir__, 'check-strchr-char-repair.rb')
}

class ApprovedStrchrCharRepairTest < Minitest::Test
  EXPECTED_RESULT =
    '0c635758e9a2c121ee0f47508097bcd1beda71d6c295326f978d45f85bb98e16'

  def setup
    @options = $strchr_char_repair_test_options
    @directory = Dir.mktmpdir('nextstep-strchr-repair-',
      @options.fetch(:test_root))
    @source_root = File.join(@directory, 'source')
    @patches = File.join(@directory, 'patches')
    @profile = File.join(@directory, 'profile.json')
    @output = File.join(@directory, 'staged')
    source = File.join(@source_root,
      'libc-34.1/libc/next/ansi/strchr.s')
    FileUtils.mkdir_p(File.dirname(source))
    FileUtils.cp(File.join(@options.fetch(:source_root),
      'libc-34.1/libc/next/ansi/strchr.s'), source)
    FileUtils.cp(@options.fetch(:profile), @profile)
    FileUtils.cp_r(@options.fetch(:patches), @patches)
  end

  def teardown
    FileUtils.remove_entry(@directory) if @directory && File.exist?(@directory)
  end

  def test_stages_the_exact_single_approved_result_and_preserves_original
    original_hash = Digest::SHA256.file(source_path).hexdigest
    stdout, stderr, status = run_checker('--stage')

    assert status.success?, stderr + stdout
    assert_equal ['strchr.s'], Dir.children(@output)
    assert_equal EXPECTED_RESULT,
      Digest::SHA256.file(File.join(@output, 'strchr.s')).hexdigest
    assert_equal 1, File.stat(File.join(@output, 'strchr.s')).nlink
    assert_equal original_hash, Digest::SHA256.file(source_path).hexdigest
  end

  def test_changed_original_is_rejected
    File.open(source_path, 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker('--stage')

    refute status.success?
    assert_match(/original source SHA-256 differs/, stderr + stdout)
  end

  def test_changed_patch_is_rejected
    patch = File.join(@patches, 'strchr-char-argument.patch')
    File.open(patch, 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker('--stage')

    refute status.success?
    assert_match(/patch SHA-256 differs/, stderr + stdout)
  end

  def test_extra_patch_is_rejected
    File.write(File.join(@patches, 'unapproved.patch'), "unapproved\n")
    stdout, stderr, status = run_checker('--stage')

    refute status.success?
    assert_match(/patch directory must contain only/, stderr + stdout)
  end

  def test_profile_cannot_redirect_or_add_a_repair
    profile = JSON.parse(File.read(@profile))
    profile.fetch('repair')['source'] = 'libc-34.1/libc/next/ansi/other.s'
    File.write(@profile, JSON.pretty_generate(profile) + "\n")
    stdout, stderr, status = run_checker('--stage')

    refute status.success?
    assert_match(/profile must match the single approved strchr repair record/, stderr + stdout)
  end

  def test_changed_staged_result_is_rejected
    stdout, stderr, status = run_checker('--stage')
    assert status.success?, stderr + stdout
    File.open(File.join(@output, 'strchr.s'), 'ab') { |file| file.write("\n") }

    stdout, stderr, status = run_checker('--verify')
    refute status.success?
    assert_match(/staged result SHA-256 differs/, stderr + stdout)
  end

  def test_stage_refuses_to_overwrite_changed_result
    stdout, stderr, status = run_checker('--stage')
    assert status.success?, stderr + stdout
    path = File.join(@output, 'strchr.s')
    File.open(path, 'ab') { |file| file.write("changed\n") }
    changed_bytes = File.binread(path)

    stdout, stderr, status = run_checker('--stage')
    refute status.success?
    assert_match(/staged result SHA-256 differs/, stderr + stdout)
    assert_equal changed_bytes, File.binread(path)
  end

  def test_missing_staged_result_is_rejected
    stdout, stderr, status = run_checker('--stage')
    assert status.success?, stderr + stdout
    File.unlink(File.join(@output, 'strchr.s'))

    stdout, stderr, status = run_checker('--verify')
    refute status.success?
    assert_match(/staged output must contain only strchr\.s/, stderr + stdout)
  end

  def test_extra_shadow_header_is_rejected
    stdout, stderr, status = run_checker('--stage')
    assert status.success?, stderr + stdout
    File.write(File.join(@output, 'string.h'), "#define strchr shadow\n")

    stdout, stderr, status = run_checker('--verify')
    refute status.success?
    assert_match(/staged output must contain only strchr\.s/, stderr + stdout)
  end

  def test_symlinked_staged_result_is_rejected_without_touching_target
    stdout, stderr, status = run_checker('--stage')
    assert status.success?, stderr + stdout
    staged = File.join(@output, 'strchr.s')
    target = source_path
    original = File.binread(target)
    File.unlink(staged)
    File.symlink(target, staged)

    stdout, stderr, status = run_checker('--verify')
    refute status.success?
    assert_match(/output path contains symlink/, stderr + stdout)
    assert_equal original, File.binread(target)
  end

  def test_hardlinked_staged_result_is_rejected_without_touching_target
    stdout, stderr, status = run_checker('--stage')
    assert status.success?, stderr + stdout
    staged = File.join(@output, 'strchr.s')
    target = File.join(@source_root,
      'libc-34.1/libc/next/ansi/strchr.s')
    original = File.binread(target)
    File.unlink(staged)
    File.link(target, staged)

    stdout, stderr, status = run_checker('--verify')
    refute status.success?
    assert_match(/single-link regular file/, stderr + stdout)
    assert_equal original, File.binread(target)
  end

  def test_extra_staged_entry_is_rejected_before_staging
    FileUtils.mkdir_p(@output)
    File.write(File.join(@output, 'strchr.h'), "#define strchr shadow\n")
    stdout, stderr, status = run_checker('--stage')

    refute status.success?
    assert_match(/staged output must contain only strchr\.s/, stderr + stdout)
    refute File.exist?(File.join(@output, 'strchr.s'))
  end

  def test_symlinked_output_directory_is_rejected
    protected = File.join(@directory, 'protected')
    FileUtils.mkdir_p(protected)
    File.symlink(protected, @output)
    stdout, stderr, status = run_checker('--stage')

    refute status.success?
    assert_match(/output path contains symlink/, stderr + stdout)
    assert_empty Dir.children(protected)
  end

  def test_output_overlap_with_source_is_rejected
    output = File.join(@source_root, 'repair-output')
    stdout, stderr, status = run_checker('--stage', output_dir: output)

    refute status.success?
    assert_match(/output directory overlaps an approved input/, stderr + stdout)
    refute File.exist?(output)
  end

  private

  def source_path
    File.join(@source_root, 'libc-34.1/libc/next/ansi/strchr.s')
  end

  def run_checker(mode, output_dir: @output)
    Open3.capture3(RbConfig.ruby, @options.fetch(:checker),
      '--source-root', @source_root,
      '--profile', @profile,
      '--patch-dir', @patches,
      '--output-dir', output_dir,
      mode)
  end
end

exit 0
