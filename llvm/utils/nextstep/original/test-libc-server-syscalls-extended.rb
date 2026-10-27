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
  parser.on('--extended') { }
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--kernel-root DIR') { |value| options[:kernel_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
end.parse!
abort 'expected --source-root, --kernel-root, and --manifest' unless
  %i[source_root kernel_root manifest].all? { |key| options[key] }
abort 'unexpected arguments' unless ARGV.empty?

$libc_server_extended_syscall_test_options = options.transform_values do |value|
  File.expand_path(value)
end

class LibcServerExtendedSyscallsTest < Minitest::Test
  def setup
    @options = $libc_server_extended_syscall_test_options
    @checker = File.join(__dir__, 'check-libc-server-syscalls.rb')
    @directory = Dir.mktmpdir('next-libc-server-syscalls-', '/mnt/build/llvm')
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
    assert_match(/Verified sixteen original next\/sys syscall providers/, stdout)
  end

  def test_cmake_rejects_build_output_nested_inside_toolchain_root
    toolchain = File.join(@directory, 'fake-toolchain')
    make_fake_toolchain(toolchain)
    build_dir = File.join(toolchain, 'nested-output')
    stdout, stderr, status = configure_fake_toolchain(toolchain, build_dir)

    refute status.success?, stdout + stderr
    assert_match(
      /Server syscall build directory overlaps\s+NEXT_TOOLCHAIN/,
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
      /Server syscall build directory overlaps\s+NEXT_TOOLCHAIN/,
      stdout + stderr)
  end

def test_cmake_rejects_symlinked_output_directory_before_removing_receipt
  toolchain = File.join(@directory, 'fake-toolchain')
  make_fake_toolchain(toolchain)
  build_dir = File.join(@directory, 'build')
  victim = File.join(@directory, 'victim')
  FileUtils.mkdir_p([build_dir, victim])
  File.write(File.join(victim, 'receipt.json'), 'keep')
  File.symlink(victim, File.join(build_dir, 'libc-server-syscalls-extended'))
  stdout, stderr, status = configure_fake_toolchain(toolchain, build_dir)
  refute status.success?, stdout + stderr
  assert_match(/symlink/, stdout + stderr)
  assert_equal 'keep', File.read(File.join(victim, 'receipt.json'))
end

def test_compile_rejects_source_changed_during_cpp
  clang = File.join(@directory, 'fake-clang')
  mc = File.join(@directory, 'fake-mc')
  source = source_path('libc-34.1/libc/next/sys/chdir.s')
  File.write(clang, "#!/bin/sh\nprintf '\\n' >> '#{source}'\nexit 0\n")
  File.write(mc, "#!/bin/sh\nexit 0\n")
  FileUtils.chmod(0o755, [clang, mc])
  helper = File.join(__dir__, 'compile-libc-server-syscall.rb')
  stdout, stderr, status = Open3.capture3(RbConfig.ruby, helper, clang, mc,
    @source_root, @kernel_root, source, File.join(@directory, 'chdir.o'),
    @manifest, @checker, RbConfig.ruby,
      File.join(__dir__, 'validate-provider-outputs.rb'), @directory, '--extended')
  refute status.success?, stdout + stderr
  assert_match(/changed during/, stdout + stderr)
end

  def test_changed_original_source_is_rejected
    File.open(source_path('libc-34.1/libc/next/sys/chdir.s'), 'ab') do |file|
      file.write("\n")
    end
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/source SHA-256 differs.*chdir\.s/, stderr + stdout)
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
    assert text.sub!(/chdir\.s\s+chmod\.s/, 'chmod.s chdir.s')
    File.write(path, text)
    refresh_makefile_hash('libc-34.1/libc/next/sys/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/SFILES selected source order mismatch/, stderr + stdout)
  end

def test_execv_dependency_contract
  paths, nm = symbol_fixture
  stdout, stderr, status = run_checker('--objects-json', paths, '--nm', nm)
  assert status.success?, stdout + stderr
  assert_match(/16 definitions.*_environ, cerror/, stdout)
end

def test_execv_missing_environment_reference_is_rejected
  paths, nm = symbol_fixture
  stdout, stderr, status = run_checker('--objects-json', paths, '--nm', nm,
    env: { 'OMIT_ENVIRON' => '1' })
  refute status.success?, stdout + stderr
  assert_match(/undefined mismatch for execv/, stdout + stderr)
end

  private

def symbol_fixture
  stems = %w[chdir chmod creat dup dup2 execve getgroups getpagesize mmap setgroups setregid setreuid setrlimit umask execv pipe]
  objects = stems.map do |stem|
    path = File.join(@directory, "#{stem}.o")
    File.write(path, stem)
    path
  end
  paths = File.join(@directory, 'objects.json')
  File.write(paths, JSON.generate('object_paths' => objects))
  nm = File.join(@directory, 'nm')
  File.write(nm, <<~'SCRIPT')
    #!/usr/bin/env ruby
    stem = File.basename(ARGV.last, '.o')
    if ARGV.include?('--defined-only')
      puts "00000000 T _#{stem}"
    elsif stem == 'execv'
      puts 'U _execve'
      puts 'U _environ' unless ENV['OMIT_ENVIRON']
    else
      puts 'U cerror'
    end
  SCRIPT
  FileUtils.chmod(0o755, nm)
  [paths, nm]
end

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
      '--manifest', @manifest, '--extended', *extra)
  end

  def make_fake_toolchain(root, symlink_tools_to: nil)
    bin = File.join(root, 'bin')
    FileUtils.mkdir_p(bin)
    %w[clang llvm-mc llvm-nm llvm-ar].each do |name|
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
      project(ServerSyscallOverlapTest NONE)
      include("#{@checker.sub('check-libc-server-syscalls.rb', 'ServerSyscallExtendedTargets.cmake')}")
    CMAKE
    Open3.capture3(
      'cmake', '-G', 'Ninja', '-S', overlay, '-B', build_dir,
      '-DNEXT_ENABLE_ORIGINAL_LIBC_SERVER_SYSCALLS_EXTENDED=ON',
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

end
