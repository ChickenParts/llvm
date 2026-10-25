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
end.parse!
abort 'expected --source-root DIR' unless options[:source_root]
abort 'unexpected arguments' unless ARGV.empty?

$libc_source_repair_test_options = {
  source_root: File.realpath(options.fetch(:source_root)),
  profile: File.join(__dir__, 'libc-source-repair-profile.json'),
  patches: File.join(__dir__, 'approved-libc-source-repairs'),
  checker: File.join(__dir__, 'check-libc-source-repairs.rb')
}

class ApprovedLibcSourceRepairsTest < Minitest::Test
  EXPECTED_RESULTS = {
    'atexit.c' => '2135bbd7154dc1906c2890bc0c8dde1ecd234c8d07e1820f93280038d7c55502',
    'strcmp.s' => 'e8bc177893360a9983b422575462bda7281faf0bc30c7fee67d1fb64a7e49553'
  }.freeze

  def setup
    @options = $libc_source_repair_test_options
    @directory = Dir.mktmpdir('nextstep-libc-repairs-', '/mnt/build/llvm')
    @source_root = File.join(@directory, 'source')
    @patches = File.join(@directory, 'patches')
    @profile = File.join(@directory, 'profile.json')
    @output = File.join(@directory, 'staged')
    FileUtils.cp(@options.fetch(:profile), @profile)
    FileUtils.cp_r(@options.fetch(:patches), @patches)
    %w[
      libc-34.1/libc/ansi/atexit.c
      libc-34.1/libc/next/gen/strcmp.s
    ].each do |relative|
      path = File.join(@source_root, relative)
      FileUtils.mkdir_p(File.dirname(path))
      FileUtils.cp(File.join(@options.fetch(:source_root), relative), path)
    end
  end

  def teardown
    FileUtils.remove_entry(@directory) if @directory && File.exist?(@directory)
  end

  def test_stages_only_the_exact_approved_results_and_preserves_originals
    original_hashes = source_hashes
    stdout, stderr, status = run_checker('--stage')

    assert status.success?, stderr + stdout
    EXPECTED_RESULTS.each do |name, expected_hash|
      assert_equal expected_hash, Digest::SHA256.file(File.join(@output, name)).hexdigest
    end
    assert_equal original_hashes, source_hashes
  end

  def test_changed_original_source_is_rejected
    File.open(source_path('libc-34.1/libc/ansi/atexit.c'), 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker('--stage')

    refute status.success?
    assert_match(/original source SHA-256 differs.*atexit\.c/, stderr + stdout)
  end

  def test_changed_approved_patch_file_is_rejected
    patch_name = JSON.parse(File.read(@profile)).fetch('repairs')
      .find { |repair| repair.fetch('name') == 'strcmp-unsigned' }.fetch('patch')
    path = File.join(@patches, patch_name)
    bytes = File.binread(path)
    bytes.setbyte(0, bytes.getbyte(0) == 'X'.ord ? 'Y'.ord : 'X'.ord)
    File.binwrite(path, bytes)
    stdout, stderr, status = run_checker('--stage')

    refute status.success?
    assert_match(/patch SHA-256 differs.*strcmp-unsigned\.patch/, stderr + stdout)
  end

  def test_staged_output_mutation_is_rejected
    stdout, stderr, status = run_checker('--stage')
    assert status.success?, stderr + stdout
    File.open(File.join(@output, 'strcmp.s'), 'ab') { |file| file.write("\n") }

    stdout, stderr, status = run_checker('--verify')
    refute status.success?
    assert_match(/staged result SHA-256 differs.*strcmp\.s/, stderr + stdout)
  end

  def test_stage_refuses_to_overwrite_a_changed_existing_result
    stdout, stderr, status = run_checker('--stage')
    assert status.success?, stderr + stdout
    path = File.join(@output, 'atexit.c')
    File.open(path, 'ab') { |file| file.write("changed\n") }
    changed_bytes = File.binread(path)

    stdout, stderr, status = run_checker('--stage')
    refute status.success?
    assert_match(/staged result SHA-256 differs.*atexit\.c/, stderr + stdout)
    assert_equal changed_bytes, File.binread(path)
  end

  def test_extra_staged_source_is_rejected
    stdout, stderr, status = run_checker('--stage')
    assert status.success?, stderr + stdout
    File.write(File.join(@output, 'unapproved.c'), 'unapproved source\n')

    stdout, stderr, status = run_checker('--verify')
    refute status.success?
    assert_match(/unexpected staged output.*unapproved\.c/, stderr + stdout)
  end

  def test_symlinked_output_path_into_source_tree_is_rejected_before_writing
    source_link = File.join(@directory, 'source-link')
    File.symlink(@source_root, source_link)
    symlink_output = File.join(source_link, 'derived')

    stdout, stderr, status = run_checker('--stage', output_dir: symlink_output)
    refute status.success?
    assert_match(/output path contains symlink/, stderr + stdout)
    refute File.exist?(File.join(@source_root, 'derived'))

    stdout, stderr, status = run_checker('--verify', output_dir: symlink_output)
    refute status.success?
    assert_match(/output path contains symlink/, stderr + stdout)
  end

  def test_profile_cannot_add_or_redirect_a_repair
    profile = JSON.parse(File.read(@profile))
    profile.fetch('repairs').first['source'] = 'libc-34.1/libc/ansi/atexit2.c'
    File.write(@profile, JSON.pretty_generate(profile) + "\n")
    stdout, stderr, status = run_checker('--stage')

    refute status.success?
    assert_match(/profile must match the two approved repair records/, stderr + stdout)
  end

  private

  def source_path(relative)
    File.join(@source_root, relative)
  end

  def source_hashes
    %w[
      libc-34.1/libc/ansi/atexit.c
      libc-34.1/libc/next/gen/strcmp.s
    ].to_h do |relative|
      [relative, Digest::SHA256.file(source_path(relative)).hexdigest]
    end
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
