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
  parser.on('--clang PATH') { |value| options[:clang] = value }
  parser.on('--nm PATH') { |value| options[:nm] = value }
end.parse!
abort 'unexpected arguments' unless ARGV.empty?
LLVM_CLANG = options[:clang] || ENV['LLVM_CLANG'] || 'clang'
LLVM_NM = options[:nm] || ENV['LLVM_NM'] || 'llvm-nm'
HELPER = File.join(__dir__, 'prepare-libc-runtime-version.rb')
OVERLAY_HASH = 'a' * 40
TEST_RAW_C = "static const char SGS_VERS[160] = \"BOOTSTRAP BUILT 2011\\n\";\n".b

class RuntimeVersionReceiptTest < Minitest::Test
  def setup
    @tmp = Dir.mktmpdir('next-runtime-version-test-')
    @source_root = File.join(@tmp, 'source')
    @script_relative = 'sgcmds-18/usr.bin/vers_string/vers_string.csh'
    @script_path = File.join(@source_root, @script_relative)
    @receipt_dir = File.join(@tmp, 'receipt-input')
    @build_root = File.join(@tmp, 'build')
    @output_dir = File.join(@build_root, 'libc-runtime-version')
    FileUtils.mkdir_p(File.dirname(@script_path))
    FileUtils.mkdir_p(@receipt_dir)
    FileUtils.mkdir_p(@build_root)
    @script_bytes = "#!/bin/sh\n# license-free fixture\nexit 0\n".b
    File.binwrite(@script_path, @script_bytes)
    File.binwrite(File.join(@receipt_dir, 'vers_string.csh'), @script_bytes)
    File.binwrite(File.join(@receipt_dir, 'libc_vers.raw.c'), TEST_RAW_C)
    File.binwrite(File.join(@receipt_dir, 'version-results.txt'),
      "VERSION-STATUS=0\nVERSION-PASS\n")
    File.binwrite(File.join(@receipt_dir, 'version.stderr'), ''.b)
    @script_sha = Digest::SHA256.hexdigest(@script_bytes)
    @llvm_hash = clang_git_hash
  end

  def teardown
    FileUtils.remove_entry(@tmp) if @tmp && File.directory?(@tmp)
  end

  def test_preserves_original_c_prefix_and_appends_both_git_metadata_strings
    result = run_helper('prepare')
    assert result.success?, result.stderr

    generated = File.binread(File.join(@output_dir, 'libc_vers.c'))
    assert_equal TEST_RAW_C, generated.byteslice(0, TEST_RAW_C.bytesize)
    assert_includes generated, "LLVM_GIT:#{@llvm_hash}"
    assert_includes generated, "OVERLAY_GIT:#{OVERLAY_HASH}"
    assert_includes generated, 'static const char NEXT_LIBC_LLVM_GIT[]'
    assert_includes generated, 'static const char NEXT_LIBC_OVERLAY_GIT[]'
    refute_match(/SGS_VERS\[160\]\s*=\s*".*LLVM_GIT/, generated)
  end

  def test_compile_retains_metadata_symbols_and_final_receipt_hashes_object
    result = run_helper('prepare')
    assert result.success?, result.stderr
    source = File.join(@output_dir, 'libc_vers.c')
    object = File.join(@build_root, 'libc_vers.o')
    stdout, stderr, status = Open3.capture3(LLVM_CLANG,
      '--target=m68k-next-nextstep', '-mcpu=M68040', '-fkeep-static-consts',
      '-c', source, '-o', object)
    assert status.success?, "#{stderr}#{stdout}"
    symbols, nm_stderr, nm_status = Open3.capture3(LLVM_NM, '--defined-only', object)
    assert nm_status.success?, nm_stderr
    assert_match(/NEXT_LIBC_LLVM_GIT/, symbols)
    assert_match(/NEXT_LIBC_OVERLAY_GIT/, symbols)
    object_bytes = File.binread(object)
    assert_includes object_bytes, "LLVM_GIT:#{@llvm_hash}"
    assert_includes object_bytes, "OVERLAY_GIT:#{OVERLAY_HASH}"

    finalized = run_helper('finalize', object: object)
    assert finalized.success?, finalized.stderr
    receipt = JSON.parse(File.read(File.join(@output_dir, 'receipt.json')))
    assert_equal Digest::SHA256.hexdigest(TEST_RAW_C), receipt.fetch('raw_c_sha256')
    assert_equal Digest::SHA256.hexdigest(File.binread(source)),
      receipt.fetch('generated_source_sha256')
    assert_equal Digest::SHA256.hexdigest(object_bytes), receipt.fetch('object_sha256')
    assert_equal @llvm_hash, receipt.fetch('llvm_git_hash')
    assert_equal OVERLAY_HASH, receipt.fetch('overlay_git_hash')
    assert_equal 0, receipt.fetch('generator_status')
    assert_match(/original vers_string receipt/, receipt.fetch('build_metadata_provenance'))
    assert_match(/clang --version/, receipt.fetch('git_metadata_provenance'))
  end

  def test_finalize_rejects_object_outside_owned_build_tree
    result = run_helper('prepare')
    assert result.success?, result.stderr
    outside_object = File.join(@tmp, 'outside.o')
    File.binwrite(outside_object, 'fixture object')

    finalized = run_helper('finalize', object: outside_object)
    refute finalized.success?
    assert_match(/outside the owned build root/, finalized.stderr)
  end

  def test_verify_only_accepts_the_pinned_script_and_success_receipt
    result = run_helper('verify-only')
    assert result.success?, result.stderr
    assert_match(/verified original version receipt/i, result.stdout)
  end

  def test_rejects_wrong_receipt_copy_of_original_script
    File.open(File.join(@receipt_dir, 'vers_string.csh'), 'ab') do |file|
      file.write("# changed\n")
    end

    result = run_helper('verify-only')
    refute result.success?
    assert_match(/receipt script.*pinned|script.*differ/i, result.stderr)
    refute File.exist?(File.join(@output_dir, 'libc_vers.c'))
  end

  def test_rejects_raw_c_with_extra_declarations
    File.open(File.join(@receipt_dir, 'libc_vers.raw.c'), 'ab') do |file|
      file.write("int injected;\n")
    end

    result = run_helper('prepare')
    refute result.success?
    assert_match(/single.*SGS_VERS|extra C|raw C/i, result.stderr)
    refute File.exist?(File.join(@output_dir, 'libc_vers.c'))
  end

  def test_rejects_missing_or_failed_generator_status_receipt
    FileUtils.rm(File.join(@receipt_dir, 'version-results.txt'))
    missing = run_helper('verify-only')
    refute missing.success?
    assert_match(/version receipt input is missing/, missing.stderr)

    File.binwrite(File.join(@receipt_dir, 'version-results.txt'),
      "VERSION-STATUS=1\nVERSION-FAIL\n")

    failed = run_helper('verify-only')
    refute failed.success?
    assert_match(/version.*status|VERSION-PASS/i, failed.stderr)
  end

  def test_rejects_invalid_overlay_git_hash
    result = run_helper('verify-only', overlay: 'not-a-commit')
    refute result.success?
    assert_match(/overlay.*40|Git hash/i, result.stderr)
  end

  def test_rejects_raw_string_that_does_not_fit_historical_array
    raw = "static const char SGS_VERS[160] = \"#{'x' * 160}\";\n"
    File.binwrite(File.join(@receipt_dir, 'libc_vers.raw.c'), raw)

    result = run_helper('prepare')
    refute result.success?
    assert_match(/fit.*160|SGS_VERS.*160/i, result.stderr)
  end

  def test_rejects_generator_stderr
    File.binwrite(File.join(@receipt_dir, 'version.stderr'), "warning from generator\n")

    result = run_helper('verify-only')
    refute result.success?
    assert_match(/stderr/i, result.stderr)
  end

  private

  def clang_git_hash
    stdout, stderr, status = Open3.capture3(LLVM_CLANG, '--version')
    abort "cannot query test clang: #{stderr}" unless status.success?
    match = stdout.lines.first.match(/\b([0-9a-f]{40})\b/i)
    abort 'test clang version has no 40-hex revision' unless match
    match[1].downcase
  end

  def run_helper(mode, object: nil, overlay: OVERLAY_HASH)
    command = [RbConfig.ruby, HELPER, '--mode', mode,
      '--source-root', @source_root,
      '--receipt-dir', @receipt_dir,
      '--clang', LLVM_CLANG,
      '--script-sha256', @script_sha,
      '--overlay-git-hash', overlay]
    if mode == 'prepare'
      command.concat(['--build-root', @build_root, '--output-dir', @output_dir])
    elsif mode == 'finalize'
      command.concat(['--build-root', @build_root, '--output-dir', @output_dir,
        '--object', object])
    end
    stdout, stderr, status = Open3.capture3(*command)
    Struct.new(:stdout, :stderr, :status) { def success? = status.success? }
      .new(stdout, stderr, status)
  end
end
