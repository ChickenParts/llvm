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
  parser.on('--sdk-root DIR') { |value| options[:sdk_root] = value }
  parser.on('--toolchain-root DIR') { |value| options[:toolchain_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
end.parse!
abort 'expected --source-root, --kernel-root, --sdk-root, --toolchain-root, and --manifest' unless
  %i[source_root kernel_root sdk_root toolchain_root manifest].all? { |key| options[key] }
abort 'unexpected arguments' unless ARGV.empty?
options.each { |key, value| options[key] = File.expand_path(value) }

$original_libc_atof_test_options = options

class OriginalLibcAtofTest < Minitest::Test
  def setup
    @options = $original_libc_atof_test_options
    @checker = File.join(__dir__, 'check-libc-atof.rb')
    @output_validator = File.join(__dir__, 'validate-provider-outputs.rb')
    @directory = Dir.mktmpdir('nextstep-libc-atof-', '/mnt/build/llvm')
    @roots = {}
    %i[source_root kernel_root sdk_root toolchain_root].each do |option|
      name = option.to_s.delete_suffix('_root')
      @roots[name] = File.join(@directory, name)
      FileUtils.mkdir_p(@roots.fetch(name))
    end
    @manifest = File.join(@directory, 'manifest.txt')
    FileUtils.cp(@options.fetch(:manifest), @manifest)
    copy_manifest_inputs
    @build_root = File.join(@directory, 'build')
    FileUtils.mkdir_p(@build_root)
  end

  def teardown
    FileUtils.remove_entry(@directory) if @directory && File.exist?(@directory)
  end

  def checker_args
    [
      '--source-root', @roots.fetch('source'),
      '--kernel-root', @roots.fetch('kernel'),
      '--sdk-root', @roots.fetch('sdk'),
      '--toolchain-root', @roots.fetch('toolchain'),
      '--manifest', @manifest
    ]
  end

  def run_checker(*extra, env: {})
    Open3.capture3(env, RbConfig.ruby, @checker, *checker_args, *extra)
  end

  def test_original_identity_recipe_and_headers_pass
    stdout, stderr, status = run_checker

    assert status.success?, stderr + stdout
    assert_match(/Verified original atof and _pdfptodbl source identity/, stdout)
  end

  def test_modified_original_c_source_is_rejected
    File.open(source_path('libc-34.1/libc/next/gen/atof.c'), 'ab') do |file|
      file.write("\n")
    end
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/source SHA-256 differs.*atof\.c/, stderr + stdout)
  end

  def test_recipe_change_is_rejected_even_after_manifest_hash_refresh
    path = source_path('libc-34.1/libc/next/gen/Makefile')
    text = File.read(path)
    assert text.sub!('STD_COPTS= -O -g', 'STD_COPTS= -O1 -g')
    File.write(path, text)
    refresh_hash('makefile', 'libc-34.1/libc/next/gen/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/STD_COPTS recipe mismatch/, stderr + stdout)
  end

  def test_missing_pinned_kernel_header_is_rejected
    FileUtils.rm_f(File.join(@roots.fetch('kernel'), 'sys/errno.h'))
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/missing or out-of-root header.*sys\/errno\.h/, stderr + stdout)
  end

  def test_manifest_source_membership_change_is_rejected
    rows = manifest_rows
    row = rows.find { |fields| fields[0] == 'source' && fields[3] == 'CFILES' }
    row[2] = 'libc-34.1/libc/next/gen/dtoa.c'
    write_manifest(rows)
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/source membership\/order mismatch/, stderr + stdout)
  end

  def test_actual_two_object_ownership_and_unresolved_symbols_pass
    object_json, fake_nm = object_fixture
    stdout, stderr, status = run_checker('--objects-json', object_json,
      '--build-root', @build_root, '--nm', fake_nm)

    assert status.success?, stderr + stdout
    assert_match(/Validated two original atof objects/, stdout)
  end

  def test_wrong_object_symbol_owner_is_rejected
    object_json, fake_nm = object_fixture
    stdout, stderr, status = run_checker('--objects-json', object_json,
      '--build-root', @build_root, '--nm', fake_nm,
      env: { 'FAKE_ATOF_DEFINES_PDFPTODBL' => '1' })

    refute status.success?
    assert_match(/definition mismatch for atof/, stderr + stdout)
  end

  def test_object_output_escape_is_rejected
    object_json, fake_nm = object_fixture
    data = JSON.parse(File.read(object_json))
    outside = File.join(@directory, 'outside', 'atof.c.o')
    FileUtils.mkdir_p(File.dirname(outside))
    File.write(outside, 'fake object')
    data.fetch('object_paths')[0] = outside
    File.write(object_json, JSON.pretty_generate(data))
    stdout, stderr, status = run_checker('--objects-json', object_json,
      '--build-root', @build_root, '--nm', fake_nm)

    refute status.success?
    assert_match(/object path is outside its build root/, stderr + stdout)
  end

  def test_output_guard_rejects_symlinked_output_escape
    outside = File.join(@directory, 'outside.o')
    File.write(outside, 'object')
    path = File.join(@build_root, 'linked.o')
    File.symlink(outside, path)
    _stdout, stderr, status = Open3.capture3(RbConfig.ruby,
      @output_validator, '--root', @build_root, '--path', path)

    refute status.success?
    assert_match(/symlink component/, stderr)
  end

  private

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
      kind = fields.fetch(0)
      next unless %w[makefile source header].include?(kind)

      copy_input(fields.fetch(1), fields.fetch(2))
    end
  end

  def copy_input(root_name, relative_path)
    source_root = @options.fetch("#{root_name}_root".to_sym)
    source = File.join(source_root, relative_path)
    target = File.join(@roots.fetch(root_name), relative_path)
    FileUtils.mkdir_p(File.dirname(target))
    FileUtils.cp(source, target)
    target
  end

  def source_path(relative_path)
    File.join(@roots.fetch('source'), relative_path)
  end

  def refresh_hash(kind, relative_path, root_name = 'source')
    rows = manifest_rows
    row = rows.find do |fields|
      fields[0] == kind && fields[1] == root_name && fields[2] == relative_path
    end
    refute_nil row
    hash_index = kind == 'source' ? 5 : 3
    row[hash_index] = Digest::SHA256.file(
      File.join(@roots.fetch(root_name), relative_path)).hexdigest
    write_manifest(rows)
  end

  def object_fixture
    directory = File.join(@build_root, 'libc-atof')
    FileUtils.mkdir_p(directory)
    object_paths = %w[atof.c.o _pdfptodbl.o].map do |basename|
      path = File.join(directory, basename)
      File.write(path, 'fake object')
      path
    end
    preprocessed = File.join(directory, '_pdfptodbl.pp.s')
    depfiles = [object_paths.fetch(0) + '.d', preprocessed + '.d']
    depfiles.each { |path| File.write(path, "#{path}: fake-header.h\n") }
    File.write(preprocessed, 'fake assembly')
    json_path = File.join(directory, 'objects.json')
    File.write(json_path, JSON.pretty_generate(
      'object_paths' => object_paths,
      'preprocessed_paths' => [preprocessed],
      'depfile_paths' => depfiles
    ))
    [json_path, fake_nm]
  end

  def fake_nm
    path = File.join(@roots.fetch('toolchain'), 'bin/llvm-nm')
    return path if File.file?(path)

    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, <<~'FAKE_NM')
      #!/usr/bin/env ruby
      basename = File.basename(ARGV.fetch(-1))
      defined = {
        'atof.c.o' => ['_atof'],
        '_pdfptodbl.o' => ['__pdfptodbl']
      }.fetch(basename)
      undefined = {
        'atof.c.o' => %w[__ctype_ __pdfptodbl _bzero _errno],
        '_pdfptodbl.o' => []
      }.fetch(basename)
      if ARGV.include?('--defined-only')
        defined.each_with_index do |symbol, index|
          puts format('%08x T %s', index * 4, symbol)
        end
        if basename == 'atof.c.o' && ENV['FAKE_ATOF_DEFINES_PDFPTODBL']
          puts '00000004 T __pdfptodbl'
        end
      elsif ARGV.include?('--undefined-only')
        undefined.each { |symbol| puts "U #{symbol}" }
      end
    FAKE_NM
    FileUtils.chmod(0o755, path)
    path
  end
end
