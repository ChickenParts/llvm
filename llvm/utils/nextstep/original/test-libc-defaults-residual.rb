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

$original_libc_defaults_residual_test_options = options

class OriginalLibcDefaultsResidualTest < Minitest::Test
  EXPECTED_STEMS = %w[
    timezone index fcntl getdirentries lstat sendto setitimer socket wait fork
  ].freeze
  EXPECTED_DEFINITIONS = {
    'timezone' => %w[_timezone _tztab],
    'index' => ['_index'],
    'fcntl' => ['_fcntl'],
    'getdirentries' => ['_getdirentries'],
    'lstat' => ['_lstat'],
    'sendto' => ['_sendto'],
    'setitimer' => ['_setitimer'],
    'socket' => ['_socket'],
    'wait' => ['_wait'],
    'fork' => %w[_fork _vfork]
  }.freeze
  EXPECTED_UNDEFINED_BY_STEM = {
    'timezone' => %w[_getenv _sprintf _strchr _strncpy],
    'index' => [],
    'fcntl' => ['cerror'],
    'getdirentries' => ['cerror'],
    'lstat' => ['cerror'],
    'sendto' => ['cerror'],
    'setitimer' => ['cerror'],
    'socket' => ['cerror'],
    'wait' => ['cerror'],
    'fork' => %w[__cthread_fork_child __cthread_fork_parent
                 __cthread_fork_prepare _fork_mach_init cerror]
  }.freeze
  EXPECTED_UNRESOLVED = %w[
    __cthread_fork_child __cthread_fork_parent __cthread_fork_prepare
    _fork_mach_init _getenv _sprintf _strchr _strncpy cerror
  ].freeze

  def setup
    @options = $original_libc_defaults_residual_test_options
    @checker = File.join(__dir__, 'check-libc-defaults-residual.rb')
    @output_validator = File.join(__dir__, 'validate-provider-outputs.rb')
    @directory = Dir.mktmpdir('nextstep-defaults-residual-', '/mnt/build/llvm')
    @roots = {}
    %i[source_root kernel_root sdk_root toolchain_root].each do |option|
      name = option.to_s.delete_suffix('_root')
      @roots[name] = File.join(@directory, name)
      FileUtils.mkdir_p(@roots.fetch(name))
    end
    @manifest = File.join(@directory, 'manifest.txt')
    FileUtils.cp(@options.fetch(:manifest), @manifest)
    copy_manifest_inputs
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

  def test_original_identity_recipe_membership_and_group_order_pass
    stdout, stderr, status = run_checker

    assert status.success?, stderr + stdout
    assert_match(/Verified ten original residual providers/, stdout)
  end

  def test_modified_selected_original_source_is_rejected
    path = source_path('libc-34.1/libc/gen/timezone.c')
    File.open(path, 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/SHA-256 differs.*timezone\.c/, stderr + stdout)
  end

  def test_changed_pinned_depfile_header_is_rejected
    path = source_path('libc-34.1/libc/next/cframe.h')
    File.open(path, 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/header SHA-256 differs.*cframe\.h/, stderr + stdout)
  end

  def test_depfile_header_manifest_membership_change_is_rejected
    rows = manifest_rows
    header_index = rows.index { |fields| fields[0] == 'header' }
    rows.delete_at(header_index)
    write_manifest(rows)
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/depfile header membership mismatch/, stderr + stdout)
  end

  def test_manifest_source_membership_change_is_rejected
    rows = manifest_rows
    row = rows.find do |fields|
      fields[0] == 'source' && fields[2].end_with?('/timezone.c')
    end
    row[2] = 'libc-34.1/libc/gen/time.c'
    copy_input('source', row[2])
    row[5] = Digest::SHA256.file(source_path(row[2])).hexdigest
    write_manifest(rows)
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/source manifest membership\/order mismatch/, stderr + stdout)
  end

  def test_manifest_object_order_change_is_rejected
    rows = manifest_rows
    source_indices = rows.each_index.select { |index| rows[index][0] == 'source' }
    rows[source_indices[1]], rows[source_indices[2]] =
      rows[source_indices[2]], rows[source_indices[1]]
    write_manifest(rows)
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/source manifest membership\/order mismatch/, stderr + stdout)
  end

  def test_original_filtered_sfiles_order_is_rejected_after_hash_refresh
    path = source_path('libc-34.1/libc/next/sys/Makefile')
    text = File.read(path)
    assert text.sub!('fcntl.s', 'TEMP.s')
    assert text.sub!('getdirentries.s', 'fcntl.s')
    assert text.sub!('TEMP.s', 'getdirentries.s')
    File.write(path, text)
    refresh_hash('makefile', 'libc-34.1/libc/next/sys/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/SFILES filtered source order mismatch/, stderr + stdout)
  end

  def test_original_cross_group_order_is_rejected_after_hash_refresh
    path = source_path('libc-34.1/libc/Makefile')
    text = File.read(path)
    assert text.sub!('$(MACHINE)/gen $(MACHINE)/compat-4.1',
      '$(MACHINE)/sys $(MACHINE)/gen $(MACHINE)/compat-4.1')
    File.write(path, text)
    refresh_hash('makefile', 'libc-34.1/libc/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/source group order mismatch/, stderr + stdout)
  end

  def test_recipe_mutation_is_rejected_even_when_hash_is_refreshed
    path = source_path('libc-34.1/libc/next/gen/Makefile')
    text = File.read(path)
    assert text.sub!('STD_COPTS= -O -g', 'STD_COPTS= -O1 -g')
    File.write(path, text)
    refresh_hash('makefile', 'libc-34.1/libc/next/gen/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/STD_COPTS recipe mismatch/, stderr + stdout)
  end

  def test_wrong_output_object_membership_is_rejected
    object_json, fake_nm = object_fixture(stems: EXPECTED_STEMS.drop(1))
    stdout, stderr, status = run_checker('--objects-json', object_json,
      '--nm', fake_nm)

    refute status.success?
    assert_match(/exactly ten object paths/, stderr + stdout)
  end

  def test_actual_ten_object_set_and_measured_symbols_pass
    object_json, fake_nm = object_fixture
    stdout, stderr, status = run_checker('--objects-json', object_json,
      '--nm', fake_nm)

    assert status.success?, stderr + stdout
    assert_match(/12 definitions, and 9 unresolved symbols/, stdout)
  end

  def test_duplicate_output_object_path_is_rejected
    object_json, fake_nm = object_fixture(duplicate: true)
    stdout, stderr, status = run_checker('--objects-json', object_json,
      '--nm', fake_nm)

    refute status.success?
    assert_match(/membership\/order mismatch|contain duplicates/, stderr + stdout)
  end

  def test_object_symbol_mutation_is_rejected
    object_json, fake_nm = object_fixture
    stdout, stderr, status = run_checker('--objects-json', object_json,
      '--nm', fake_nm, env: { 'FAKE_EXTRA_DEFINED' => '_unexpected' })

    refute status.success?
    assert_match(/definition mismatch/, stderr + stdout)
  end

  def test_missing_output_depfile_is_rejected
    object_json, fake_nm = object_fixture
    data = JSON.parse(File.read(object_json))
    FileUtils.rm_f(data.fetch('depfile_paths').fetch(0))
    stdout, stderr, status = run_checker('--objects-json', object_json,
      '--nm', fake_nm)

    refute status.success?
    assert_match(/missing residual provider depfile/, stderr + stdout)
  end

  def test_changed_depfile_dependency_is_rejected
    object_json, fake_nm = object_fixture
    data = JSON.parse(File.read(object_json))
    depfile = data.fetch('depfile_paths').fetch(-1)
    File.write(depfile, "#{depfile}: /missing/or/replaced/header.h\n")
    stdout, stderr, status = run_checker('--objects-json', object_json,
      '--nm', fake_nm)

    refute status.success?
    assert_match(/missing residual provider depfile dependency|depfile dependency mismatch/,
      stderr + stdout)
  end

  def test_output_guard_accepts_regular_build_output
    root = File.join(@directory, 'guard-root')
    path = File.join(root, 'objects', 'provider.o')
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, 'object')
    stdout, stderr, status = Open3.capture3(RbConfig.ruby,
      @output_validator, '--root', root, '--path', path)

    assert status.success?, stderr + stdout
  end

  def test_output_guard_rejects_path_outside_build_root
    root = File.join(@directory, 'guard-root')
    outside = File.join(@directory, 'outside.o')
    FileUtils.mkdir_p(root)
    File.write(outside, 'object')
    _stdout, stderr, status = Open3.capture3(RbConfig.ruby,
      @output_validator, '--root', root, '--path', outside)

    refute status.success?
    assert_match(/outside its build root/, stderr)
  end

  def test_output_guard_rejects_symlinked_output
    root = File.join(@directory, 'guard-root')
    target = File.join(root, 'target.o')
    path = File.join(root, 'linked.o')
    FileUtils.mkdir_p(root)
    File.write(target, 'object')
    File.symlink(target, path)
    _stdout, stderr, status = Open3.capture3(RbConfig.ruby,
      @output_validator, '--root', root, '--path', path)

    refute status.success?
    assert_match(/symlink component/, stderr)
  end

  def test_output_guard_rejects_hardlinked_output
    root = File.join(@directory, 'guard-root')
    target = File.join(root, 'target.o')
    path = File.join(root, 'hardlinked.o')
    FileUtils.mkdir_p(root)
    File.write(target, 'object')
    File.link(target, path)
    _stdout, stderr, status = Open3.capture3(RbConfig.ruby,
      @output_validator, '--root', root, '--path', path)

    refute status.success?
    assert_match(/hard-linked/, stderr)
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

  def object_fixture(stems: EXPECTED_STEMS, duplicate: false)
    directory = File.join(@directory, 'objects')
    FileUtils.mkdir_p(directory)
    object_paths = stems.map do |stem|
      filename = stem == 'timezone' ? 'timezone.c.o' : "#{stem}.o"
      path = File.join(directory, filename)
      File.write(path, 'fake object')
      path
    end
    object_paths[1] = object_paths[0] if duplicate
    preprocessed_paths = EXPECTED_STEMS.drop(1).map do |stem|
      path = File.join(directory, "#{stem}.pp.s")
      File.write(path, 'fake preprocessed assembly')
      path
    end
    depfile_paths = EXPECTED_STEMS.map do |stem|
      filename = stem == 'timezone' ? 'timezone.c.o.d' : "#{stem}.pp.s.d"
      path = File.join(directory, filename)
      expected = manifest_dependencies.fetch(stem, []).map do |root_name, relative_path|
        File.join(@roots.fetch(root_name), relative_path)
      end
      File.write(path, "#{path}: #{expected.join(' ')}\n")
      path
    end
    json_path = File.join(directory, 'objects.json')
    File.write(json_path, JSON.pretty_generate(
      'object_paths' => object_paths,
      'preprocessed_paths' => preprocessed_paths,
      'depfile_paths' => depfile_paths
    ))
    [json_path, fake_nm]
  end

  def manifest_dependencies
    manifest_rows.each_with_object({}) do |fields, result|
      next unless fields.fetch(0) == 'dependency'

      (result[fields.fetch(1)] ||= []) << fields.values_at(2, 3)
    end
  end

  def fake_nm
    path = File.join(@directory, 'fake-nm.rb')
    unless File.file?(path)
      File.write(path, <<~'FAKE_NM')
        #!/usr/bin/env ruby
        definitions = {
          'timezone.c.o' => %w[_timezone _tztab],
          'index.o' => ['_index'],
          'fcntl.o' => ['_fcntl'],
          'getdirentries.o' => ['_getdirentries'],
          'lstat.o' => ['_lstat'],
          'sendto.o' => ['_sendto'],
          'setitimer.o' => ['_setitimer'],
          'socket.o' => ['_socket'],
          'wait.o' => ['_wait'],
          'fork.o' => %w[_fork _vfork]
        }
        name = File.basename(ARGV.fetch(-1))
        undefined = {
          'timezone.c.o' => %w[_getenv _sprintf _strchr _strncpy],
          'index.o' => [],
          'fcntl.o' => ['cerror'],
          'getdirentries.o' => ['cerror'],
          'lstat.o' => ['cerror'],
          'sendto.o' => ['cerror'],
          'setitimer.o' => ['cerror'],
          'socket.o' => ['cerror'],
          'wait.o' => ['cerror'],
          'fork.o' => %w[__cthread_fork_child __cthread_fork_parent
                         __cthread_fork_prepare _fork_mach_init cerror]
        }.fetch(name)
        if ARGV.include?('--defined-only')
          definitions.fetch(name).each_with_index do |symbol, index|
            puts format('%08x T %s', index * 4, symbol)
          end
          puts "00000040 T #{ENV.fetch('FAKE_EXTRA_DEFINED')}" if ENV['FAKE_EXTRA_DEFINED']
        elsif ARGV.include?('--undefined-only')
          undefined.each { |symbol| puts symbol }
        end
      FAKE_NM
      FileUtils.chmod(0o755, path)
    end
    path
  end
end
