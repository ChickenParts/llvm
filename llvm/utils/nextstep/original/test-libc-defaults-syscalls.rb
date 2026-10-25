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
  parser.on('--kernel-root DIR') { |value| options[:kernel_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
end.parse!
abort 'expected --source-root, --kernel-root, and --manifest' unless
  %i[source_root kernel_root manifest].all? { |key| options[key] }
abort 'unexpected arguments' unless ARGV.empty?

$libc_defaults_syscall_test_options = options.transform_values do |value|
  File.expand_path(value)
end

class LibcDefaultsSyscallsTest < Minitest::Test
  EXPECTED_STEMS = %w[
    chown fchmod flock getgid getuid lseek mkdir read rename stat unlink
    getegid geteuid
  ].freeze

  def setup
    @options = $libc_defaults_syscall_test_options
    @checker = File.join(__dir__, 'check-libc-defaults-syscalls.rb')
    @directory = Dir.mktmpdir('next-libc-defaults-syscalls-', '/mnt/build/llvm')
    @source_root = File.join(@directory, 'source')
    @kernel_root = File.join(@directory, 'kernel')
    @manifest = File.join(@directory, 'manifest.txt')
    FileUtils.cp(@options.fetch(:manifest), @manifest)
    copy_manifest_inputs
  end

  def teardown
    FileUtils.remove_entry(@directory) if @directory && File.exist?(@directory)
  end

  def test_original_makefile_selection_order_sources_and_headers_pass
    stdout, stderr, status = run_checker

    assert status.success?, stderr + stdout
    assert_match(/Verified thirteen original next\/sys syscall providers/, stdout)
  end

  def test_cmake_rejects_build_output_nested_inside_toolchain_root
    toolchain = File.join(@directory, 'fake-toolchain')
    make_fake_toolchain(toolchain)
    build_dir = File.join(toolchain, 'nested-output')
    stdout, stderr, status = configure_fake_toolchain(toolchain, build_dir)

    refute status.success?, stdout + stderr
    assert_match(
      /Original defaults syscall build directory overlaps\s+#{Regexp.escape(File.realpath(toolchain))}/,
      stdout + stderr)
  end

  def test_cmake_rejects_toolchain_root_nested_inside_build_output
    build_dir = File.join(@directory, 'output-containing-toolchain')
    toolchain = File.join(build_dir, 'fake-toolchain')
    external_tools = File.join(@directory, 'external-fake-tool-files')
    make_fake_toolchain(external_tools)
    make_fake_toolchain(toolchain, symlink_tools_to: external_tools)
    stdout, stderr, status = configure_fake_toolchain(toolchain, build_dir)

    refute status.success?, stdout + stderr
    assert_match(
      /Original defaults syscall build directory overlaps\s+#{Regexp.escape(File.realpath(toolchain))}/,
      stdout + stderr)
  end

  def test_changed_original_source_is_rejected
    File.open(source_path('libc-34.1/libc/next/sys/read.s'), 'ab') do |file|
      file.write("\n")
    end
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/source SHA-256 differs.*read\.s/, stderr + stdout)
  end

  def test_changed_transitive_kernel_header_is_rejected
    File.open(kernel_path('next/syscall_sw.h'), 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/header SHA-256 differs.*syscall_sw\.h/, stderr + stdout)
  end

  def test_changed_recipe_include_flags_are_rejected_after_hash_refresh
    path = source_path('libc-34.1/libc/next/sys/Makefile')
    text = File.read(path)
    assert text.sub!(/^CFLAGS=.*$/, 'CFLAGS= -I../../sys')
    File.write(path, text)
    refresh_makefile_hash('libc-34.1/libc/next/sys/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/CFLAGS recipe mismatch/, stderr + stdout)
  end

  def test_changed_original_directory_selection_is_rejected_after_hash_refresh
    path = source_path('libc-34.1/libc/next/Makefile')
    text = File.read(path)
    assert text.sub!(/^ALL=.*$/, 'ALL= ansi gen net stdio compat-4.1')
    File.write(path, text)
    refresh_makefile_hash('libc-34.1/libc/next/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/Makefile.*ALL.*sys/, stderr + stdout)
  end

  def test_reordered_selected_sfiles_are_rejected_after_hash_refresh
    path = source_path('libc-34.1/libc/next/sys/Makefile')
    text = File.read(path)
    assert text.sub!(/getegid\.s\s+geteuid\.s/, 'geteuid.s getegid.s')
    File.write(path, text)
    refresh_makefile_hash('libc-34.1/libc/next/sys/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/SFILES selected source order mismatch/, stderr + stdout)
  end

  def test_thirteen_objects_and_exact_symbol_contract_pass
    object_json, fake_nm = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm)

    assert status.success?, stderr + stdout
    assert_match(/13 definitions.*1 unresolved symbol.*cerror/, stdout)
  end

  def test_missing_provider_object_is_rejected
    object_json, fake_nm = object_fixture(stems: EXPECTED_STEMS.drop(1))
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm)

    refute status.success?
    assert_match(/exactly thirteen object paths/, stderr + stdout)
  end

  def test_duplicate_object_files_are_rejected
    object_json, fake_nm = object_fixture(duplicate_object: true)
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm)

    refute status.success?
    assert_match(/object paths contain duplicates/, stderr + stdout)
  end

  def test_missing_provider_definition_is_rejected
    object_json, fake_nm = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm,
      env: { 'FAKE_OMIT_DEFINED' => '_getegid' })

    refute status.success?
    assert_match(/definition mismatch.*getegid/, stderr + stdout)
  end

  def test_unexpected_definition_is_rejected
    object_json, fake_nm = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm,
      env: { 'FAKE_EXTRA_DEFINED' => '_unexpected' })

    refute status.success?
    assert_match(/definition mismatch.*chown/, stderr + stdout)
  end

  def test_unexpected_undefined_symbol_is_rejected
    object_json, fake_nm = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm,
      env: { 'FAKE_EXTRA_UNDEFINED' => '_unexpected' })

    refute status.success?
    assert_match(/unresolved-symbol contract mismatch.*_unexpected/, stderr + stdout)
  end

  def test_missing_cerror_reference_is_rejected
    object_json, fake_nm = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm,
      env: { 'FAKE_OMIT_CERROR' => '1' })

    refute status.success?
    assert_match(/unresolved-symbol contract mismatch/, stderr + stdout)
  end

  private

  def manifest_records
    File.readlines(@manifest, chomp: true).filter_map do |line|
      next if line.empty? || line.start_with?('#')

      line.split('|', -1)
    end
  end

  def copy_manifest_inputs
    manifest_records.each do |fields|
      kind = fields.fetch(0)
      next unless %w[makefile source header].include?(kind)

      root_name = fields.fetch(1)
      relative = fields.fetch(2)
      root = root_name == 'source' ? @source_root : @kernel_root
      input_root = root_name == 'source' ? @options.fetch(:source_root) :
        @options.fetch(:kernel_root)
      output = File.join(root, relative)
      FileUtils.mkdir_p(File.dirname(output))
      FileUtils.cp(File.join(input_root, relative), output)
    end
  end

  def source_path(relative)
    File.join(@source_root, relative)
  end

  def kernel_path(relative)
    File.join(@kernel_root, relative)
  end

  def run_checker(*extra, env: {})
    Open3.capture3(env, RbConfig.ruby, @checker,
      '--source-root', @source_root,
      '--kernel-root', @kernel_root,
      '--manifest', @manifest, *extra)
  end

  def make_fake_toolchain(root, symlink_tools_to: nil)
    bin = File.join(root, 'bin')
    FileUtils.mkdir_p(bin)
    %w[clang llvm-mc llvm-nm].each do |name|
      path = File.join(bin, name)
      if symlink_tools_to
        File.symlink(File.join(symlink_tools_to, 'bin', name), path)
      else
        File.write(path, "disposable fake tool #{name}\n")
      end
    end
  end

  def configure_fake_toolchain(toolchain, build_dir)
    overlay = File.join(@directory, 'cmake-overlay')
    FileUtils.mkdir_p(overlay)
    File.write(File.join(overlay, 'CMakeLists.txt'), <<~CMAKE)
      cmake_minimum_required(VERSION 3.20)
      project(DefaultsSyscallOverlapTest NONE)
      include("#{@checker.sub('check-libc-defaults-syscalls.rb', 'DefaultsSyscallTargets.cmake')}")
    CMAKE
    Open3.capture3(
      'cmake', '-G', 'Ninja', '-S', overlay, '-B', build_dir,
      '-DNEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_SYSCALLS=ON',
      "-DNEXT_SOURCE_ROOT=#{@options.fetch(:source_root)}",
      "-DNEXT_LIBC_MACH_KERNEL_ROOT=#{@options.fetch(:kernel_root)}",
      "-DNEXT_TOOLCHAIN=#{toolchain}",
      "-DNEXT_CLANG=#{File.join(toolchain, 'bin', 'clang')}",
      "-DNEXT_RUBY=#{RbConfig.ruby}")
  end

  def refresh_makefile_hash(relative)
    digest = Digest::SHA256.file(source_path(relative)).hexdigest
    rows = File.readlines(@manifest, chomp: true).map do |line|
      fields = line.split('|', -1)
      if fields[0] == 'makefile' && fields[2] == relative
        fields[3] = digest
        fields.join('|')
      else
        line
      end
    end
    File.write(@manifest, rows.join("\n") + "\n")
  end

  def object_fixture(stems: EXPECTED_STEMS, duplicate_object: false)
    object_root = File.join(@directory, 'objects')
    FileUtils.mkdir_p(object_root)
    paths = stems.map do |stem|
      path = File.join(object_root, "#{stem}.o")
      File.write(path, 'synthetic original object identity fixture\n')
      path
    end
    if duplicate_object && paths.length == EXPECTED_STEMS.length
      File.unlink(paths.last)
      File.symlink(paths.first, paths.last)
    end
    object_json = File.join(@directory, 'objects.json')
    File.write(object_json, JSON.pretty_generate(object_paths: paths))
    fake_nm = File.join(@directory, 'fake-nm.rb')
    File.write(fake_nm, <<~'FAKE_NM')
      #!/usr/bin/env ruby
      stem = File.basename(ARGV.fetch(-1)).sub(/\.o\z/, '')
      symbols = {
        'chown' => '_chown', 'fchmod' => '_fchmod', 'flock' => '_flock',
        'getgid' => '_getgid', 'getuid' => '_getuid', 'lseek' => '_lseek',
        'mkdir' => '_mkdir', 'read' => '_read', 'rename' => '_rename',
        'stat' => '_stat', 'unlink' => '_unlink', 'getegid' => '_getegid',
        'geteuid' => '_geteuid'
      }
      if ARGV.include?('--defined-only')
        symbol = symbols.fetch(stem)
        print "00000000 T #{symbol}\n" unless ENV['FAKE_OMIT_DEFINED'] == symbol
        print "00000004 T #{ENV.fetch('FAKE_EXTRA_DEFINED')}\n" if ENV['FAKE_EXTRA_DEFINED']
      elsif ARGV.include?('--undefined-only')
        print "         U cerror\n" unless ENV['FAKE_OMIT_CERROR']
        print "         U #{ENV.fetch('FAKE_EXTRA_UNDEFINED')}\n" if ENV['FAKE_EXTRA_UNDEFINED']
      end
    FAKE_NM
    FileUtils.chmod(0o755, fake_nm)
    [object_json, fake_nm]
  end
end
