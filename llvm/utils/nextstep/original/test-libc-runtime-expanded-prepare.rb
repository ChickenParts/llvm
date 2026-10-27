#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'minitest/autorun'
require 'open3'
require 'optparse'
require 'tmpdir'

options = {}
OptionParser.new do |parser|
  parser.on('--ar PATH') { |value| options[:ar] = value }
end.parse!
abort 'unexpected arguments' unless ARGV.empty?
LLVM_AR = options[:ar] || ENV['LLVM_AR'] || 'llvm-ar'
HELPER = File.join(__dir__, 'prepare-libc-runtime-expanded.rb')
INVENTORY_NAMES = %w[
  ansi_group ansi_providers defaults_syscalls defaults_gen defaults_strings
  defaults_residual atof passwd
].freeze
ARCHIVE_NAMES = %w[
  startup_providers syscall_providers threads_o1 mach_c mach_traps memory_core
  allocator_subset stdio_group next_stdio_machine
].freeze
CommandResult = Struct.new(:stdout, :stderr, :status) do
  def success?
    status.success?
  end
end

class ExpandedRuntimePrepareTest < Minitest::Test
  def setup
    @tmp = Dir.mktmpdir('next-expanded-runtime-prepare-')
    @source_root = File.join(@tmp, 'source')
    @mig_dir = File.join(@tmp, 'mig')
    @netinfo_dir = File.join(@tmp, 'netinfo')
    @build_root = File.join(@tmp, 'build')
    @output_dir = File.join(@build_root, 'libc-runtime-expanded-prepare')
    FileUtils.mkdir_p([@source_root, @mig_dir, @netinfo_dir, @build_root])
    @groups = %w[g0 next/g1]
    @members = [
      source_member('alpha.o', 'g0', 'CFILES', 'source', 'libc/g0/alpha.c',
        'inventory', 'ansi_group', 'alpha.c.obj', "inventory alpha\0".b),
      source_member('beta.o', 'g0', 'SFILES', 'source', 'libc/g0/beta.s',
        'archive', 'mach_c', 'beta-current.o', "archive beta\0".b),
      source_member('gamma.o', 'next/g1', 'CFILES', 'mig', 'gamma.c',
        'inventory', 'defaults_gen', 'gamma.c.obj', "MIG gamma\0".b),
      source_member('delta.o', 'next/g1', 'CFILES', 'netinfo', 'delta.c',
        'inventory', 'passwd', 'delta.o', "netinfo delta\0".b),
      {
        'name' => 'libc_vers.o', 'source_group' => nil,
        'makefile_category' => 'top_level_generated_version_member',
        'source_root' => nil, 'source_path' => nil, 'source_sha256' => nil,
        'provider' => { 'kind' => 'version', 'id' => 'version', 'member' => nil }
      }
    ]
    write_sources_and_makefiles
    write_provider_files
    @manifest_path = File.join(@tmp, 'manifest.json')
    @bindings_path = File.join(@build_root, 'libc-runtime-expanded-prepare-inputs', 'bindings.json')
    FileUtils.mkdir_p(File.dirname(@bindings_path))
    write_manifest
    write_bindings
  end

  def teardown
    FileUtils.remove_entry(@tmp) if @tmp && File.directory?(@tmp)
  end

  def test_stages_selected_bytes_and_records_limited_scope_and_provenance
    result = run_helper
    assert result.success?, result.stderr

    receipt = read_receipt
    assert_equal '1', receipt.fetch('profile')
    assert_equal 5, receipt.fetch('source_count')
    assert_equal 5, receipt.fetch('staged_count')
    refute receipt.fetch('combined_archive')
    refute receipt.fetch('runtime_acceptance')
    refute receipt.fetch('full_source_coverage')
    assert_equal @members.map { |row| row.fetch('name') },
      receipt.fetch('objects').map { |row| row.fetch('member') }

    @members.each do |member|
      staged = File.join(@output_dir, 'objects', member.fetch('name'))
      assert_equal provider_bytes(member), File.binread(staged), member.fetch('name')
      receipt_row = receipt.fetch('objects').find do |row|
        row.fetch('member') == member.fetch('name')
      end
      assert_equal Digest::SHA256.hexdigest(File.binread(staged)),
        receipt_row.fetch('object_sha256')
    end
    version = receipt.fetch('objects').find { |row| row.fetch('member') == 'libc_vers.o' }
    assert_equal 'version', version.fetch('provider').fetch('kind')
    assert_equal @version_receipt, version.fetch('version_receipt')
  end

  def test_accepts_nested_original_group_names
    result = run_helper
    assert result.success?, result.stderr
    assert_equal @groups, read_receipt.fetch('subdir_order')
  end

  def test_rejects_unsafe_original_group_names
    manifest = JSON.parse(File.read(@manifest_path))
    manifest['subdir_order'][1] = '../outside'
    manifest['group_makefiles'][1]['group'] = '../outside'
    File.write(@manifest_path, JSON.pretty_generate(manifest))

    result = run_helper
    refute result.success?
    assert_match(/unsafe original group|invalid original group/i, result.stderr)
  end

  def test_real_llvm_ar_extraction_preserves_exact_member_bytes
    result = run_helper
    assert result.success?, result.stderr
    assert_equal "archive beta\0".b,
      File.binread(File.join(@output_dir, 'objects', 'beta.o'))
  end

  def test_writes_a_depfile_with_selected_provider_paths
    depfile = File.join(@build_root, 'libc-runtime-expanded-prepare-inputs', 'prepare.d')
    FileUtils.mkdir_p(File.dirname(depfile))

    result = run_helper(depfile: depfile)
    assert result.success?, result.stderr
    content = File.read(depfile)
    assert_includes content, File.join(@output_dir, 'receipt.json')
    assert_includes content, @inventory_objects.fetch('ansi_group').fetch('alpha.c.obj')
    assert_includes content, archive_path('mach_c')
    assert_includes content, @version_object
  end

  def test_accepts_fresh_object_bytes_without_a_frozen_object_hash
    first = run_helper
    assert first.success?, first.stderr
    new_bytes = "recompiled alpha object\0".b
    File.binwrite(@inventory_objects.fetch('ansi_group').fetch('alpha.c.obj'), new_bytes)

    second = run_helper
    assert second.success?, second.stderr
    assert_equal new_bytes,
      File.binread(File.join(@output_dir, 'objects', 'alpha.o'))
    row = read_receipt.fetch('objects').find { |item| item.fetch('member') == 'alpha.o' }
    assert_equal Digest::SHA256.hexdigest(new_bytes), row.fetch('object_sha256')
  end

  def test_rejects_changed_source_without_replacing_an_existing_stage
    first = run_helper
    assert first.success?, first.stderr
    receipt_before = File.binread(File.join(@output_dir, 'receipt.json'))
    object_before = File.binread(File.join(@output_dir, 'objects', 'alpha.o'))
    File.binwrite(source_path(@members.first), 'changed source')

    result = run_helper
    refute result.success?
    assert_match(/source.*SHA-256|source.*hash/i, result.stderr)
    assert_equal receipt_before, File.binread(File.join(@output_dir, 'receipt.json'))
    assert_equal object_before, File.binread(File.join(@output_dir, 'objects', 'alpha.o'))
  end

  def test_rejects_changed_top_or_group_makefile
    File.open(File.join(@source_root, 'libc/Makefile'), 'ab') { |file| file.write("# changed\n") }

    result = run_helper
    refute result.success?
    assert_match(/Makefile.*SHA-256|Makefile.*hash/i, result.stderr)
    refute File.exist?(File.join(@output_dir, 'receipt.json'))
  end

  def test_rejects_source_outside_its_claimed_group_makefile
    manifest = JSON.parse(File.read(@manifest_path))
    row = manifest.fetch('members').first
    wrong_path = 'libc/next/g1/alpha.c'
    absolute = File.join(@source_root, wrong_path)
    File.write(absolute, 'source in another group')
    row['source_group'] = 'next/g1'
    row['source_path'] = wrong_path
    row['source_root'] = 'source'
    row['source_sha256'] = Digest::SHA256.file(absolute).hexdigest
    File.write(@manifest_path, JSON.pretty_generate(manifest))

    result = run_helper
    refute result.success?
    assert_match(/claimed group|group Makefile|CFILES/i, result.stderr)
    refute File.exist?(File.join(@output_dir, 'receipt.json'))
  end

  def test_rejects_source_absent_from_its_claimed_makefile_category
    manifest = JSON.parse(File.read(@manifest_path))
    row = manifest.fetch('members').first
    wrong_path = 'libc/g0/alpha.s'
    absolute = File.join(@source_root, wrong_path)
    File.write(absolute, 'assembly source absent from SFILES')
    row['makefile_category'] = 'SFILES'
    row['source_path'] = wrong_path
    row['source_sha256'] = Digest::SHA256.file(absolute).hexdigest
    File.write(@manifest_path, JSON.pretty_generate(manifest))

    result = run_helper
    refute result.success?
    assert_match(/SFILES.*(?:Makefile|selected|member)|source.*SFILES/i, result.stderr)
    refute File.exist?(File.join(@output_dir, 'receipt.json'))
  end

  def test_rejects_missing_inventory_selector
    inventory = JSON.parse(File.read(inventory_path('ansi_group')))
    inventory['object_paths'].reject! { |path| File.basename(path) == 'alpha.c.obj' }
    File.write(inventory_path('ansi_group'), JSON.pretty_generate(inventory))

    result = run_helper
    refute result.success?
    assert_match(/no exact inventory match|missing.*alpha[.]c[.]obj/i, result.stderr)
  end

  def test_rejects_ambiguous_inventory_selector
    duplicate = File.join(@build_root, 'ambiguous', 'alpha.c.obj')
    FileUtils.mkdir_p(File.dirname(duplicate))
    File.binwrite(duplicate, 'second compiled alpha')
    inventory = JSON.parse(File.read(inventory_path('ansi_group')))
    inventory['object_paths'] << duplicate
    File.write(inventory_path('ansi_group'), JSON.pretty_generate(inventory))

    result = run_helper
    refute result.success?
    assert_match(/ambiguous.*alpha[.]c[.]obj|exactly one/i, result.stderr)
  end

  def test_rejects_duplicate_historical_output_names
    manifest = JSON.parse(File.read(@manifest_path))
    manifest.fetch('members')[1]['name'] = manifest.fetch('members')[0].fetch('name')
    File.write(@manifest_path, JSON.pretty_generate(manifest))

    result = run_helper
    refute result.success?
    assert_match(/duplicate.*output|unique.*name/i, result.stderr)
  end

  def test_rejects_missing_archive_member
    archive = archive_path('mach_c')
    _stdout, stderr, status = Open3.capture3(LLVM_AR, 'd', archive, 'beta-current.o')
    assert status.success?, stderr

    result = run_helper
    refute result.success?
    assert_match(/archive.*member.*(?:missing|exactly once)|missing.*archive member/i,
      result.stderr)
  end

  def test_rejects_duplicate_archive_member_name
    duplicate_dir = File.join(@tmp, 'duplicate-archive')
    FileUtils.mkdir_p(duplicate_dir)
    first = File.join(duplicate_dir, 'beta-current.o')
    second_dir = File.join(@tmp, 'duplicate-archive-second')
    FileUtils.mkdir_p(second_dir)
    second = File.join(second_dir, 'beta-current.o')
    File.binwrite(first, 'first')
    File.binwrite(second, 'second')
    _stdout, stderr, status = Open3.capture3(LLVM_AR, 'q', archive_path('mach_c'), first, second)
    assert status.success?, stderr

    result = run_helper
    refute result.success?
    assert_match(/archive.*member.*exactly once|duplicate.*archive member/i, result.stderr)
  end

  def test_rejects_invalid_version_object_receipt
    @version_receipt['object_sha256'] = '0' * 64
    File.write(version_receipt_path, JSON.pretty_generate(@version_receipt))

    result = run_helper
    refute result.success?
    assert_match(/version.*object.*(?:SHA-256|hash)|object.*receipt/i, result.stderr)
  end

  def test_rejects_missing_inventory_binding_without_replacing_an_existing_stage
    first = run_helper
    assert first.success?, first.stderr
    receipt_before = File.binread(File.join(@output_dir, 'receipt.json'))
    bindings = JSON.parse(File.read(@bindings_path))
    bindings.fetch('inventories').delete('defaults_gen')
    File.write(@bindings_path, JSON.pretty_generate(bindings))

    result = run_helper
    refute result.success?
    assert_match(/all object inventories/i, result.stderr)
    assert_equal receipt_before, File.binread(File.join(@output_dir, 'receipt.json'))
  end

  def test_rejects_foreign_output_contents_without_removing_them
    FileUtils.mkdir_p(@output_dir)
    foreign = File.join(@output_dir, 'do-not-remove')
    File.write(foreign, 'foreign')

    result = run_helper
    refute result.success?
    assert_match(/not owned|unexpected contents/i, result.stderr)
    assert_equal 'foreign', File.read(foreign)
  end

  def test_accepts_ninja_precreated_empty_output_and_objects_directories
    FileUtils.mkdir_p(File.join(@output_dir, 'objects'))

    result = run_helper
    assert result.success?, result.stderr
    assert File.file?(File.join(@output_dir, 'receipt.json'))
    assert_equal 5, read_receipt.fetch('staged_count')
  end

  def test_rejects_symlink_and_hardlink_output_data
    outside_directory = File.join(@tmp, 'outside-directory')
    FileUtils.mkdir_p(outside_directory)
    output_symlink = File.join(@tmp, 'output-symlink')
    File.symlink(outside_directory, output_symlink)
    result = run_helper(output: output_symlink)
    refute result.success?
    assert_match(/symlink/i, result.stderr)

    FileUtils.mkdir_p(@output_dir)
    outside = File.join(@tmp, 'outside')
    File.write(outside, 'outside')
    File.symlink(outside, File.join(@output_dir, 'foreign-link'))
    result = run_helper
    refute result.success?
    assert_match(/symlink/i, result.stderr)

    FileUtils.rm_f(File.join(@output_dir, 'foreign-link'))
    File.write(File.join(@output_dir, '.nextstep-expanded-runtime-prepare-owner'),
      "Prepared by prepare-libc-runtime-expanded.rb\n")
    FileUtils.mkdir_p(File.join(@output_dir, 'objects'))
    linked = File.join(@output_dir, 'objects', 'alpha.o')
    File.link(outside, linked)
    File.write(File.join(@output_dir, 'receipt.json'), '{}\n')
    result = run_helper
    refute result.success?
    assert_match(/hard.?link|link count/i, result.stderr)
    assert_equal 'outside', File.read(outside)
  end

  def test_rejects_output_overlapping_an_input_root
    result = run_helper(output: @source_root)
    refute result.success?
    assert_match(/output.*overlap|overlap.*input/i, result.stderr)
  end

  private

  def source_member(name, group, category, root, path, kind, id, provider_member, bytes)
    root_path = { 'source' => @source_root, 'mig' => @mig_dir,
      'netinfo' => @netinfo_dir }.fetch(root)
    absolute = File.join(root_path, path)
    FileUtils.mkdir_p(File.dirname(absolute))
    File.binwrite(absolute, "original source: #{name}\n")
    object_path = File.join(@build_root, 'objects', provider_member)
    FileUtils.mkdir_p(File.dirname(object_path))
    File.binwrite(object_path, bytes)
    {
      'name' => name, 'source_group' => group, 'makefile_category' => category,
      'source_root' => root, 'source_path' => path,
      'source_sha256' => Digest::SHA256.file(absolute).hexdigest,
      'provider' => { 'kind' => kind, 'id' => id, 'member' => provider_member },
      :fixture_object_path => object_path, :fixture_bytes => bytes
    }
  end

  def source_path(member)
    roots = { 'source' => @source_root, 'mig' => @mig_dir, 'netinfo' => @netinfo_dir }
    File.join(roots.fetch(member.fetch('source_root')), member.fetch('source_path'))
  end

  def write_sources_and_makefiles
    top = File.join(@source_root, 'libc/Makefile')
    FileUtils.mkdir_p(File.dirname(top))
    File.write(top, "SUBDIR = #{@groups.join(' ')}\n")
    @groups.each do |group|
      rows = @members.select { |row| row['source_group'] == group }
      cfiles = rows.select { |row| row['makefile_category'] == 'CFILES' }
        .map { |row| File.basename(row.fetch('source_path')) }
      sfiles = rows.select { |row| row['makefile_category'] == 'SFILES' }
        .map { |row| File.basename(row.fetch('source_path')) }
      path = File.join(@source_root, "libc/#{group}/Makefile")
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, "CFILES = #{cfiles.join(' ')}\nSFILES = #{sfiles.join(' ')}\n")
    end
  end

  def write_provider_files
    @inventory_objects = {}
    INVENTORY_NAMES.each do |name|
      inventory_file = inventory_path(name)
      FileUtils.mkdir_p(File.dirname(inventory_file))
      rows = @members.select do |member|
        member['provider']['kind'] == 'inventory' && member['provider']['id'] == name
      end
      object_paths = rows.map { |member| member.fetch(:fixture_object_path) }
      @inventory_objects[name] = rows.to_h do |member|
        [member.fetch('provider').fetch('member'), member.fetch(:fixture_object_path)]
      end
      File.write(inventory_file, JSON.pretty_generate('object_paths' => object_paths))
    end

    @archive_members = {}
    ARCHIVE_NAMES.each do |name|
      path = archive_path(name)
      FileUtils.mkdir_p(File.dirname(path))
      rows = @members.select do |member|
        member['provider']['kind'] == 'archive' && member['provider']['id'] == name
      end
      paths = rows.map { |member| member.fetch(:fixture_object_path) }
      unless paths.empty?
        paths = paths.map do |object|
          archive_object = File.join(@tmp, 'archive-members', member_basename(object))
          FileUtils.mkdir_p(File.dirname(archive_object))
          FileUtils.cp(object, archive_object)
          archive_object
        end
      end
      _stdout, stderr, status = Open3.capture3(LLVM_AR, 'rcs', path, *paths)
      assert status.success?, stderr
      @archive_members[name] = rows.map { |member| member.fetch('provider').fetch('member') }
    end

    version = @members.find { |member| member['provider']['kind'] == 'version' }
    @version_object = File.join(@build_root, 'version/libc_vers.o')
    @version_source = File.join(@build_root, 'version/libc_vers.c')
    FileUtils.mkdir_p(File.dirname(@version_object))
    File.binwrite(@version_object, "version object\0".b)
    File.write(@version_source, 'generated source\n')
    @version_receipt = {
      'format' => 'nextstep-original-libc-runtime-version-receipt-v1',
      'generated_source_path' => @version_source,
      'generated_source_sha256' => Digest::SHA256.file(@version_source).hexdigest,
      'object_path' => @version_object,
      'object_sha256' => Digest::SHA256.file(@version_object).hexdigest,
      'llvm_git_hash' => 'a' * 40,
      'overlay_git_hash' => 'b' * 40,
      'build_metadata_provenance' => 'fixture original receipt metadata'
    }
    File.write(version_receipt_path, JSON.pretty_generate(@version_receipt))
  end

  def member_basename(path)
    File.basename(path)
  end

  def provider_bytes(member)
    return File.binread(@version_object) if member.fetch('provider').fetch('kind') == 'version'
    File.binread(member.fetch(:fixture_object_path))
  end

  def inventory_path(name)
    File.join(@build_root, "libc-#{name.tr('_', '-')}", 'objects.json')
  end

  def archive_path(name)
    File.join(@build_root, 'lib', "lib#{name}.a")
  end

  def version_receipt_path
    File.join(@build_root, 'version', 'receipt.json')
  end

  def write_manifest
    rows = @members.map do |member|
      member.reject { |key, _| key.to_s.start_with?('fixture_') || key == :fixture_bytes }
    end
    group_makefiles = @groups.map do |group|
      relative = "libc/#{group}/Makefile"
      { 'group' => group, 'path' => relative,
        'sha256' => Digest::SHA256.file(File.join(@source_root, relative)).hexdigest }
    end
    manifest = {
      'format' => 'nextstep-original-libc-expanded-prepare-v1',
      'source_count' => rows.length,
      'scope' => 'synthetic unit fixture; preparation only',
      'libc_makefile' => { 'path' => 'libc/Makefile',
        'sha256' => Digest::SHA256.file(File.join(@source_root, 'libc/Makefile')).hexdigest },
      'subdir_order' => @groups,
      'group_makefiles' => group_makefiles,
      'members' => rows
    }
    File.write(@manifest_path, JSON.pretty_generate(manifest))
  end

  def write_bindings
    inventories = INVENTORY_NAMES.to_h { |name| [name, inventory_path(name)] }
    archives = ARCHIVE_NAMES.to_h { |name| [name, archive_path(name)] }
    bindings = {
      'profile' => '1', 'inventories' => inventories, 'archives' => archives,
      'version' => { 'object' => @version_object, 'receipt' => version_receipt_path }
    }
    File.write(@bindings_path, JSON.pretty_generate(bindings))
  end

  def run_helper(output: @output_dir, depfile: nil)
    arguments = [
      '--manifest', @manifest_path,
      '--bindings', @bindings_path,
      '--source-root', @source_root,
      '--mig-dir', @mig_dir,
      '--netinfo-dir', @netinfo_dir,
      '--build-root', @build_root,
      '--ar', LLVM_AR,
      '--output-dir', output
    ]
    arguments.concat(['--depfile', depfile]) if depfile
    stdout, stderr, status = Open3.capture3('ruby', HELPER, *arguments)
    CommandResult.new(stdout, stderr, status)
  end

  def read_receipt
    JSON.parse(File.read(File.join(@output_dir, 'receipt.json')))
  end
end
