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
  parser.on('--sdk-root DIR') { |value| options[:sdk_root] = value }
  parser.on('--toolchain-root DIR') { |value| options[:toolchain_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--version-dir DIR') { |value| options[:version_dir] = value }
end.parse!
abort 'expected --source-root, --sdk-root, --toolchain-root, and --manifest' unless
  %i[source_root sdk_root toolchain_root manifest].all? { |key| options[key] }
abort 'unexpected arguments' unless ARGV.empty?
options.each { |key, value| options[key] = File.expand_path(value) }

$original_rpcgen_test_options = options

class OriginalRpcgenIdentityTest < Minitest::Test
  def setup
    @options = $original_rpcgen_test_options
    @checker = File.join(__dir__, 'check-rpcgen.rb')
    @output_validator = File.join(__dir__, 'validate-provider-outputs.rb')
    @manifest_source = @options.fetch(:manifest)
    @directory = Dir.mktmpdir('nextstep-rpcgen-',
      '/mnt/build/llvm/next217-passwd-20261026')
    @roots = {}
    %w[source sdk toolchain].each do |root_name|
      @roots[root_name] = File.join(@directory, root_name)
      FileUtils.mkdir_p(@roots.fetch(root_name))
    end
    @manifest = File.join(@directory, 'rpcgen-source-manifest.txt')
    FileUtils.cp(@manifest_source, @manifest)
    copy_manifest_inputs
    @version_dir = nil
    if @options[:version_dir]
      @version_dir = File.join(@directory, 'version')
      FileUtils.mkdir_p(@version_dir)
      %w[vers.c receipt.json].each do |name|
        FileUtils.cp(File.join(@options.fetch(:version_dir), name),
          File.join(@version_dir, name))
      end
    end
    @build_root = File.join(@directory, 'build')
    FileUtils.mkdir_p(@build_root)
  end

  def teardown
    FileUtils.remove_entry(@directory) if @directory && File.exist?(@directory)
  end

  def test_checker_exists_and_accepts_pinned_original_inputs_and_version
    assert File.file?(@checker), 'pinned rpcgen identity checker should be present'
    return unless File.file?(@checker)

    stdout, stderr, status = run_checker
    assert status.success?, stderr + stdout
    if @version_dir
      assert_match(/Verified original rpcgen source identity and version receipt/, stdout)
    else
      assert_match(/Verified original rpcgen source identity and Makefile recipes/, stdout)
    end
  end

  def test_changed_original_source_is_rejected
    require_checker
    File.open(source_path('sgcmds-18/usr.bin/rpcgen/rpc_main.c'), 'ab') do |file|
      file.write("\n")
    end
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/source SHA-256 differs.*rpc_main\.c/, stderr + stdout)
  end

  def test_makefile_recipe_change_is_rejected_even_after_hash_refresh
    require_checker
    path = source_path('sgcmds-18/usr.bin/rpcgen/Makefile')
    text = File.read(path)
    assert text.sub!('LIBS= -lsys_s', 'LIBS= -lsys')
    File.write(path, text)
    refresh_makefile_hash
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/LIBS recipe mismatch/, stderr + stdout)
  end

  def test_source_manifest_membership_and_order_are_fixed
    require_checker
    rows = manifest_rows
    source_rows = rows.select { |fields| fields[0] == 'source' }
    rows.reject! { |fields| fields[0] == 'source' }
    rows.concat(source_rows.reverse)
    write_manifest(rows)
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/source membership\/order mismatch/, stderr + stdout)
  end

  def test_mutated_pinned_sdk_header_is_rejected
    require_checker
    File.open(sdk_path('usr/include/ansi/stdio.h'), 'ab') do |file|
      file.write("\n")
    end
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/header SHA-256 differs.*stdio\.h/, stderr + stdout)
  end

  def test_sdk_header_symlink_outside_root_is_rejected
    require_checker
    outside = File.join(@directory, 'outside-stdio.h')
    FileUtils.cp(sdk_path('usr/include/ansi/stdio.h'), outside)
    path = sdk_path('usr/include/ansi/stdio.h')
    FileUtils.rm(path)
    File.symlink(outside, path)
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/missing or out-of-root header.*stdio\.h/, stderr + stdout)
  end

  def test_wrong_version_generator_command_is_rejected
    require_checker
    require_version
    mutate_version_receipt { |receipt| receipt['generator_command'] = 'host-rpcgen -c rpcgen' }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/generator command.*vers_string -c rpcgen/i, stderr + stdout)
  end

  def test_failed_version_generator_status_is_rejected
    require_checker
    require_version
    mutate_version_receipt { |receipt| receipt['generator_status'] = 1 }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/generator status.*zero|status.*success/i, stderr + stdout)
  end

  def test_version_source_hash_mismatch_is_rejected
    require_checker
    require_version
    File.open(File.join(@version_dir, 'vers.c'), 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/vers\.c.*receipt|version source.*hash/i, stderr + stdout)
  end

  def test_receipt_script_hash_mismatch_is_rejected
    require_checker
    require_version
    mutate_version_receipt { |receipt| receipt['generator_sha256'] = '0' * 64 }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/generator script.*receipt|script hash/i, stderr + stdout)
  end

  def test_version_receipt_inside_an_input_root_is_rejected
    require_checker
    require_version
    args = checker_args
    version_index = args.index('--version-dir')
    refute_nil version_index
    args[version_index + 1] = @roots.fetch('source')
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, @checker, *args)

    refute status.success?
    assert_match(/version receipt directory overlaps RPCgen input root/, stderr + stdout)
  end

  def test_output_guard_rejects_symlinked_object_escape
    outside = File.join(@directory, 'outside.o')
    File.write(outside, 'not an object')
    path = File.join(@build_root, 'rpcgen-object.o')
    File.symlink(outside, path)
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, @output_validator,
      '--root', @build_root, '--path', path)

    refute status.success?
    assert_match(/symlink component/, stderr + stdout)
  end

  def test_cmake_configure_rejects_json_output_aliases_before_touching_sentinels
    cases = [
      ['objects.json', :symlink],
      ['objects.json', :hardlink],
      ['output-guards.json', :symlink],
      ['output-guards.json', :hardlink]
    ]
    cases.each_with_index do |(name, kind), index|
      case_root = File.join(@directory, "configure-output-guard-#{index}")
      build_root = File.join(case_root, 'build')
      output_dir = File.join(build_root, 'rpcgen')
      FileUtils.mkdir_p(output_dir)
      sentinel = File.join(case_root, 'outside-sentinel.json')
      sentinel_contents = "sentinel #{name} #{kind}\n"
      File.write(sentinel, sentinel_contents)
      destination = File.join(output_dir, name)
      kind == :symlink ? File.symlink(sentinel, destination) : File.link(sentinel, destination)

      stdout, stderr, status = Open3.capture3(*cmake_configure_args(build_root))
      output = stderr + stdout
      refute status.success?, "CMake accepted #{kind} #{name}: #{output}"
      assert_match(/provider output (?:contains symlink component|is hard-linked)[\s\S]*#{Regexp.escape(name)}/,
        output)
      assert_equal sentinel_contents, File.read(sentinel),
        "CMake changed external sentinel contents through #{kind} #{name}"
      assert File.symlink?(destination) if kind == :symlink
      assert_equal 2, File.stat(sentinel).nlink if kind == :hardlink
    end
  end

  private

  def require_checker
    skip 'pinned rpcgen identity checker has not been added yet' unless File.file?(@checker)
  end

  def require_version
    skip 'genuine original vers_string receipt is unavailable' unless @version_dir
  end
  def checker_args
    args = [
      '--source-root', @roots.fetch('source'),
      '--sdk-root', @roots.fetch('sdk'),
      '--toolchain-root', @roots.fetch('toolchain'),
      '--manifest', @manifest
    ]
    args.concat(['--version-dir', @version_dir]) if @version_dir
    args
  end

  def cmake_configure_args(build_root)
    cmake_source = File.expand_path(__dir__)
    toolchain = File.join(cmake_source, 'NeXTSTEPToolchain.cmake')
    [
      'cmake', '-S', cmake_source, '-B', build_root, '-G', 'Ninja',
      "-DCMAKE_TOOLCHAIN_FILE=#{toolchain}",
      "-DNEXT_SOURCE_ROOT=#{@options.fetch(:source_root)}",
      "-DNEXT_SYSROOT=#{@options.fetch(:sdk_root)}",
      "-DNEXT_TOOLCHAIN=#{@options.fetch(:toolchain_root)}",
      '-DNEXT_ENABLE_ORIGINAL_RPCGEN=ON',
      '-DNEXT_OPTIMIZATION_LEVEL=0'
    ]
  end
  def run_checker(*extra)
    Open3.capture3(RbConfig.ruby, @checker, *checker_args, *extra)
  end

  def manifest_rows
    File.readlines(@manifest, chomp: true).filter_map do |line|
      stripped = line.strip
      next if stripped.empty? || stripped.start_with?('#')

      stripped.split('|', -1)
    end
  end

  def write_manifest(rows)
    File.write(@manifest, rows.map { |fields| fields.join('|') }.join("\n") + "\n")
  end

  def copy_manifest_inputs
    manifest_rows.each do |fields|
      next unless %w[makefile source header sdkfile generator toolfile].include?(fields.fetch(0))

      root_name = fields.fetch(1)
      relative_path = fields.fetch(2)
      source = File.join(@options.fetch("#{root_name}_root".to_sym), relative_path)
      target = File.join(@roots.fetch(root_name), relative_path)
      FileUtils.mkdir_p(File.dirname(target))
      FileUtils.cp(source, target)
    end
  end

  def source_path(relative_path)
    File.join(@roots.fetch('source'), relative_path)
  end

  def sdk_path(relative_path)
    File.join(@roots.fetch('sdk'), relative_path)
  end

  def refresh_makefile_hash
    rows = manifest_rows
    row = rows.find { |fields| fields[0] == 'makefile' }
    refute_nil row
    row[3] = Digest::SHA256.file(source_path(row.fetch(2))).hexdigest
    write_manifest(rows)
  end

  def mutate_version_receipt
    path = File.join(@version_dir, 'receipt.json')
    receipt = JSON.parse(File.read(path))
    yield receipt
    File.write(path, JSON.pretty_generate(receipt) + "\n")
  end
end
