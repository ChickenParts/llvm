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
options.each { |key, value| options[key] = File.expand_path(value) }

$original_libc_ansi_provider_test_options = options

class OriginalLibcAnsiProvidersTest < Minitest::Test
  EXPECTED_STEMS = %w[atoi strcmp memcpy remove access getrusage open].freeze

  def setup
    @options = $original_libc_ansi_provider_test_options
    @checker = File.join(__dir__, 'check-libc-ansi-providers.rb')
    @directory = Dir.mktmpdir('nextstep-ansi-providers-', '/mnt/build/llvm')
    @source_root = File.join(@directory, 'source')
    @kernel_root = File.join(@directory, 'kernel')
    @manifest = File.join(@directory, 'manifest.txt')
    FileUtils.cp(@options.fetch(:manifest), @manifest)
    copy_manifest_inputs
  end

  def teardown
    FileUtils.remove_entry(@directory) if @directory && File.exist?(@directory)
  end

  def test_original_provider_identity_and_makefile_selection_match_manifest
    stdout, stderr, status = run_checker

    assert status.success?, stderr + stdout
    assert_match(/Verified seven original libc ANSI providers/, stdout)
  end

  def test_modified_selected_source_is_rejected
    path = File.join(@source_root, 'libc-34.1/libc/next/ansi/memcpy.s')
    File.open(path, 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/SHA-256 differs.*memcpy\.s/, stderr + stdout)
  end

  def test_changed_original_group_selection_is_rejected_after_recipe_hash_is_refreshed
    path = source_path('libc-34.1/libc/next/Makefile')
    text = File.read(path)
    assert text.sub!(/^ALL=.*\bsys\b/, 'ALL= ansi gen')
    File.write(path, text)
    refresh_makefile_hash('libc-34.1/libc/next/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/original Makefile.*ALL.*sys/, stderr + stdout)
  end

  def test_original_libc_makefile_selects_the_machine_groups
    path = source_path('libc-34.1/libc/Makefile')
    text = File.read(path)
    assert text.sub!(/\$\(MACHINEDIRS\)/, '')
    File.write(path, text)
    refresh_makefile_hash('libc-34.1/libc/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/original Makefile.*SUBDIR.*next\/gen/, stderr + stdout)
  end

  def test_changed_original_recipe_makefile_is_rejected_by_its_hash
    path = source_path('libc-34.1/libc/next/ansi/Makefile')
    File.open(path, 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/SHA-256 differs.*next\/ansi\/Makefile/, stderr + stdout)
  end

  def test_selected_assembly_member_removed_from_original_sfiles_is_rejected
    path = source_path('libc-34.1/libc/next/ansi/Makefile')
    text = File.read(path)
    assert text.sub!(/\bmemcpy\.s\s*/, '')
    File.write(path, text)
    refresh_makefile_hash('libc-34.1/libc/next/ansi/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/SFILES.*memcpy\.s/, stderr + stdout)
  end

  def test_compat_sys5_memcpy_c_is_not_a_selected_replacement
    path = source_path('libc-34.1/libc/compat-sys5/Makefile')
    text = File.read(path)
    assert text.sub!(/CFILES=\s*getopt\.c/, 'CFILES= memcpy.c getopt.c')
    File.write(path, text)
    refresh_makefile_hash('libc-34.1/libc/compat-sys5/Makefile')
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/compat-sys5.*CFILES.*memcpy\.c/, stderr + stdout)
  end

  def test_changed_pinned_source_header_is_rejected
    path = source_path('libc-34.1/libc/next/sys/cframe.h')
    File.open(path, 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/SHA-256 differs.*cframe\.h/, stderr + stdout)
  end

  def test_changed_matching_kernel_header_is_rejected
    path = kernel_path('next/syscall_sw.h')
    File.open(path, 'ab') { |file| file.write("\n") }
    stdout, stderr, status = run_checker

    refute status.success?
    assert_match(/SHA-256 differs.*syscall_sw\.h/, stderr + stdout)
  end

  def test_actual_seven_object_set_and_symbol_contract_pass
    object_json, fake_nm = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm)

    assert status.success?, stderr + stdout
    assert_match(/7 definitions.*1 unresolved symbol.*cerror/, stdout)
  end

  def test_missing_provider_object_is_rejected
    object_json, fake_nm = object_fixture(stems: EXPECTED_STEMS.drop(1))
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm)

    refute status.success?
    assert_match(/seven object paths/, stderr + stdout)
  end

  def test_missing_provider_definition_is_rejected
    object_json, fake_nm = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm,
      env: { 'FAKE_OMIT_DEFINED' => '_strcmp' })

    refute status.success?
    assert_match(/definition mismatch.*_strcmp/, stderr + stdout)
  end

  def test_unresolved_symbol_contract_is_the_cross_object_union
    object_json, fake_nm = object_fixture
    stdout, stderr, status = run_checker(
      '--objects-json', object_json, '--nm', fake_nm,
      env: { 'FAKE_EXTRA_UNDEFINED' => '_missing_provider' })

    refute status.success?
    assert_match(/unresolved-symbol contract mismatch.*_missing_provider/,
      stderr + stdout)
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
      case kind
      when 'makefile'
        copy_input(:source_root, fields.fetch(2))
      when 'source', 'excluded'
        copy_input(fields.fetch(1) == 'source' ? :source_root : :kernel_root,
          fields.fetch(2))
      when 'header'
        copy_input(fields.fetch(1) == 'source' ? :source_root : :kernel_root,
          fields.fetch(2))
      end
    end
  end

  def copy_input(root, relative_path)
    input = File.join(@options.fetch(root), relative_path)
    output = root == :source_root ? File.join(@source_root, relative_path) :
      File.join(@kernel_root, relative_path)
    FileUtils.mkdir_p(File.dirname(output))
    FileUtils.cp(input, output)
  end

  def source_path(relative_path)
    File.join(@source_root, relative_path)
  end

  def kernel_path(relative_path)
    File.join(@kernel_root, relative_path)
  end

  def run_checker(*extra, env: {})
    Open3.capture3(env, RbConfig.ruby, @checker,
      '--source-root', @source_root,
      '--kernel-root', @kernel_root,
      '--manifest', @manifest, *extra)
  end

  def refresh_makefile_hash(relative_path)
    digest = Digest::SHA256.file(source_path(relative_path)).hexdigest
    rows = File.readlines(@manifest, chomp: true).map do |line|
      fields = line.split('|', -1)
      if fields[0] == 'makefile' && fields[2] == relative_path
        fields[3] = digest
        fields.join('|')
      else
        line
      end
    end
    File.write(@manifest, rows.join("\n") + "\n")
  end

  def object_fixture(stems: EXPECTED_STEMS)
    object_root = File.join(@directory, 'objects')
    FileUtils.mkdir_p(object_root)
    paths = stems.map do |stem|
      path = File.join(object_root, "#{stem}.o")
      File.write(path, 'synthetic original-object identity fixture\n')
      path
    end
    object_json = File.join(@directory, 'objects.json')
    File.write(object_json, JSON.pretty_generate(object_paths: paths))
    fake_nm = File.join(@directory, 'fake-nm.rb')
    File.write(fake_nm, <<~'FAKE_NM')
      #!/usr/bin/env ruby
      stem = File.basename(ARGV.fetch(-1)).sub(/\.o\z/, '')
      definitions = {
        'atoi' => '_atoi', 'strcmp' => '_strcmp', 'memcpy' => '_memcpy',
        'remove' => '_remove', 'access' => '_access',
        'getrusage' => '_getrusage', 'open' => '_open'
      }
      undefined = %w[remove access getrusage open].include?(stem) ? ['cerror'] : []
      if ARGV.include?('--defined-only')
        symbol = definitions.fetch(stem)
        print "00000000 T #{symbol}\n" unless ENV['FAKE_OMIT_DEFINED'] == symbol
      elsif ARGV.include?('--undefined-only')
        undefined << ENV['FAKE_EXTRA_UNDEFINED'] if ENV['FAKE_EXTRA_UNDEFINED']
        undefined.each { |symbol| puts "         U #{symbol}" }
      else
        abort 'unexpected llvm-nm invocation'
      end
    FAKE_NM
    File.chmod(0o755, fake_nm)
    [object_json, fake_nm]
  end
end
