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
HELPER = File.join(__dir__, 'prepare-libc-runtime-archive.rb')
CommandResult = Struct.new(:stdout, :stderr, :status) do
  def success?
    status.success?
  end
end

class RuntimeArchivePrepareTest < Minitest::Test
  def setup
    @tmp = Dir.mktmpdir('next-runtime-prepare-test-')
    @source_root = File.join(@tmp, 'source')
    @mig_dir = File.join(@tmp, 'mig')
    @output_dir = File.join(@tmp, 'prepared')
    FileUtils.mkdir_p(@source_root)
    FileUtils.mkdir_p(@mig_dir)
    @groups = (0...9).map { |index| "group#{index}" }
    @archives, @entries = fixture_rows
    write_fixture_sources_and_makefiles(@entries)
    @archive_paths = make_archives(@archives, @entries)
    @manifest_path = File.join(@tmp, 'manifest.json')
    write_manifest(@manifest_path, @archives, @entries)
  end

  def teardown
    FileUtils.remove_entry(@tmp) if @tmp && File.directory?(@tmp)
  end

  def test_stages_exact_bytes_and_records_normalized_coverage
    result = run_helper
    assert result.success?, result.stderr

    receipt = JSON.parse(File.read(File.join(@output_dir, 'receipt.json')))
    assert_equal 9, receipt.fetch('archive_count')
    assert_equal 9, receipt.fetch('member_count')
    assert_equal @groups, receipt.fetch('group_coverage').map { |row| row.fetch('group') }

    first = @entries.first
    staged = File.join(@output_dir, 'objects', first.fetch('historical_archive_member'))
    assert_equal first.fetch(:object_bytes), File.binread(staged)
    assert_equal Digest::SHA256.hexdigest(first.fetch(:object_bytes)),
      receipt.fetch('objects').find { |row| row.fetch('member') == first.fetch('historical_archive_member') }.fetch('sha256')
    assert File.zero?(File.join(@output_dir, 'objects', @entries.last.fetch('historical_archive_member'))),
      'empty archive members must remain present as zero-byte staged files'
  end

  def test_accepts_ninja_precreated_empty_output_and_objects_directories
    FileUtils.mkdir_p(File.join(@output_dir, 'objects'))

    result = run_helper
    assert result.success?, result.stderr
    assert File.file?(File.join(@output_dir, 'receipt.json'))
    assert_equal 9, JSON.parse(File.read(File.join(@output_dir, 'receipt.json')))
      .fetch('member_count')
  end

  def test_rejects_missing_archive_member_even_when_archive_hash_is_pinned
    archive = @archive_paths.fetch('archive0')
    member = @archives.fetch('archive0').fetch(:members).first
    _stdout, stderr, status = Open3.capture3(LLVM_AR, 'd', archive, member)
    assert status.success?, stderr
    refresh_archive_hashes

    result = run_helper
    refute result.success?
    assert_match(/member set|membership/i, result.stderr)
    refute File.exist?(File.join(@output_dir, 'receipt.json'))
  end

  def test_rejects_unexpected_archive_member_even_when_archive_hash_is_pinned
    archive = @archive_paths.fetch('archive0')
    extra = File.join(@tmp, 'unexpected.o')
    File.binwrite(extra, "extra\0bytes".b)
    _stdout, stderr, status = Open3.capture3(LLVM_AR, 'r', archive, extra)
    assert status.success?, stderr
    refresh_archive_hashes

    result = run_helper
    refute result.success?
    assert_match(/member set|membership/i, result.stderr)
    refute File.exist?(File.join(@output_dir, 'receipt.json'))
  end

  def test_rejects_source_bytes_that_no_longer_match_the_manifest
    source = source_path(@entries.first)
    File.binwrite(source, "mutated original source\n")

    result = run_helper
    refute result.success?
    assert_match(/source.*SHA-256|source.*hash/i, result.stderr)
    refute File.exist?(File.join(@output_dir, 'receipt.json'))
  end

  def test_rejects_stale_makefile_identity_before_staging
    makefile = File.join(@source_root, @archives.fetch('archive0').fetch(:makefile_path))
    File.open(makefile, 'ab') { |file| file.write("# stale\n") }

    result = run_helper
    refute result.success?
    assert_match(/Makefile.*SHA-256|Makefile.*hash/i, result.stderr)
    refute File.exist?(File.join(@output_dir, 'receipt.json'))
  end

  def test_allows_later_group_override_and_records_winner
    @entries[1]['source'] = 'libc-34.1/libc/group1/source0.c'
    @entries[1]['makefile_source_basename'] = 'source0.c'
    @entries[1]['current_archive_member'] = 'source0.c.obj'
    @entries[1]['historical_archive_member'] = @entries[0]['historical_archive_member']
    File.binwrite(source_path(@entries[1]), "second group source\n")
    write_fixture_sources_and_makefiles(@entries)
    @archives.fetch('archive1')[:members] = ['source0.c.obj']
    @archive_paths = make_archives(@archives, @entries, replace: true)
    write_manifest(@manifest_path, @archives, @entries)

    result = run_helper
    assert result.success?, result.stderr
    receipt = JSON.parse(File.read(File.join(@output_dir, 'receipt.json')))
    winner = receipt.fetch('objects').find do |row|
      row.fetch('member') == @entries[0].fetch('historical_archive_member')
    end
    assert_equal @groups.fetch(1), winner.fetch('source_group')
    assert_equal Digest::SHA256.hexdigest(@entries[1].fetch(:object_bytes)), winner.fetch('sha256')
    overridden = receipt.fetch('archives').flat_map { |row| row.fetch('members') }
      .find { |row| row.fetch('historical_archive_member') == winner.fetch('member') && !row.fetch('selected_for_stage') }
    assert_equal @groups.fetch(0), overridden.fetch('source_group')
  end

  def test_rejects_unexplained_same_group_basename_collision
    duplicate = @entries[0].dup
    duplicate['current_archive_member'] = 'source0.s.o'
    duplicate['source'] = 'libc-34.1/libc/group0/source0.s'
    duplicate['makefile_source_basename'] = 'source0.s'
    duplicate['makefile_category'] = 'SFILES'
    duplicate[:object_bytes] = "different object\0".b
    @entries << duplicate
    @archives.fetch('archive0')[:members] << duplicate.fetch('current_archive_member')
    write_fixture_sources_and_makefiles(@entries)
    @archive_paths = make_archives(@archives, @entries, replace: true)
    write_manifest(@manifest_path, @archives, @entries)
    @entries.last['historical_archive_member'] = @entries.first.fetch('historical_archive_member')
    write_manifest(@manifest_path, @archives, @entries)

    result = run_helper
    refute result.success?
    assert_match(/same-group.*duplicate|duplicate.*same group/i, result.stderr)
    refute File.exist?(File.join(@output_dir, 'receipt.json'))
  end

  def test_rejects_stale_archive_hash
    File.open(@archive_paths.fetch('archive0'), 'ab') { |file| file.write('stale') }

    result = run_helper
    refute result.success?
    assert_match(/archive.*SHA-256|archive.*hash/i, result.stderr)
    refute File.exist?(File.join(@output_dir, 'receipt.json'))
  end

  private

  def fixture_rows
    archives = {}
    entries = []
    @groups.each_with_index do |group, index|
      id = "archive#{index}"
      source_name = "source#{index}.c"
      current = index.zero? ? "prefix-#{source_name}.obj" : "#{source_name}.obj"
      historical = "source#{index}.o"
      bytes = index == 8 ? ''.b : "object-#{index}\0binary\n".b
      archive = { members: [current], makefile_path: "libc-34.1/libc/#{group}/Makefile" }
      archives[id] = archive
      entries << {
        'archive' => id,
        'source_group' => group,
        'makefile_category' => 'CFILES',
        'makefile_source_basename' => source_name,
        'source' => "libc-34.1/libc/#{group}/#{source_name}",
        'source_origin' => 'original_source',
        'current_archive_member' => current,
        'historical_archive_member' => historical,
        'subdir_index' => index,
        'file_group_index' => 0,
        :object_bytes => bytes
      }
    end
    [archives, entries]
  end

  def write_fixture_sources_and_makefiles(entries)
    FileUtils.mkdir_p(File.join(@source_root, 'libc-34.1', 'libc'))
    top = File.join(@source_root, 'libc-34.1', 'libc', 'Makefile')
    File.binwrite(top, "SUBDIR=\t#{@groups.join(' ')}\n")
    entries.each do |entry|
      path = source_path(entry)
      FileUtils.mkdir_p(File.dirname(path))
      File.binwrite(path, "source fixture: #{entry.fetch('source')}\n") unless File.file?(path)
    end
    @groups.each do |group|
      rows = entries.select { |entry| entry.fetch('source_group') == group }
      cfiles = rows.select { |entry| entry.fetch('makefile_category') == 'CFILES' }
        .map { |entry| entry.fetch('makefile_source_basename') }
      sfiles = rows.select { |entry| entry.fetch('makefile_category') == 'SFILES' }
        .map { |entry| entry.fetch('makefile_source_basename') }
      path = File.join(@source_root, 'libc-34.1', 'libc', group, 'Makefile')
      FileUtils.mkdir_p(File.dirname(path))
      File.binwrite(path, "CFILES = #{cfiles.join(' ')}\nSFILES = #{sfiles.join(' ')}\n")
    end
  end

  def make_archives(archives, entries, replace: false)
    paths = {}
    archives.each do |id, archive|
      path = File.join(@tmp, "#{id}.a")
      FileUtils.rm_f(path) if replace || File.exist?(path)
      members = entries.select { |entry| entry.fetch('archive') == id }
      object_paths = members.map do |entry|
        object = File.join(@tmp, id, File.basename(entry.fetch('current_archive_member')))
        FileUtils.mkdir_p(File.dirname(object))
        File.binwrite(object, entry.fetch(:object_bytes))
        object
      end
      _stdout, stderr, status = Open3.capture3(LLVM_AR, 'rcs', path, *object_paths)
      assert status.success?, stderr
      paths[id] = path
    end
    paths
  end

  def write_manifest(path, archives, entries)
    makefiles = [{ 'path' => 'libc-34.1/libc/Makefile',
      'sha256' => Digest::SHA256.file(File.join(@source_root, 'libc-34.1/libc/Makefile')).hexdigest }]
    @groups.each do |group|
      relative = "libc-34.1/libc/#{group}/Makefile"
      makefiles << { 'group' => group, 'path' => relative,
        'sha256' => Digest::SHA256.file(File.join(@source_root, relative)).hexdigest }
    end
    archive_records = archives.map do |id, archive|
      { 'id' => id, 'sha256' => Digest::SHA256.file(@archive_paths.fetch(id)).hexdigest,
        'members_in_archive_order' => archive.fetch(:members) }
    end
    clean_entries = entries.map do |entry|
      entry.reject { |key, _| key == :object_bytes }.merge(
        'source_sha256' => Digest::SHA256.file(source_path(entry)).hexdigest)
    end
    manifest = {
      'format' => 'nextstep-original-libc-runtime-prepare-v1',
      'scope' => 'Synthetic unit fixture only.',
      'qualification_note' => 'Synthetic fixture only.',
      'source_count' => clean_entries.length,
      'libc_makefile' => makefiles.shift,
      'subdir_order' => @groups,
      'group_makefiles' => makefiles,
      'archives' => archive_records,
      'members' => clean_entries
    }
    File.write(path, JSON.pretty_generate(manifest) + "\n")
  end

  def refresh_archive_hashes
    write_manifest(@manifest_path, @archives, @entries)
  end

  def source_path(entry)
    base = entry.fetch('source_origin') == 'qualified_mig_output' ? @mig_dir : @source_root
    File.join(base, entry.fetch('source'))
  end

  def run_helper
    command = [
      'ruby', HELPER,
      '--manifest', @manifest_path,
      '--source-root', @source_root,
      '--mig-dir', @mig_dir,
      '--ar', LLVM_AR,
      '--output-dir', @output_dir
    ]
    @archive_paths.each { |id, path| command.concat(['--archive', "#{id}=#{path}"]) }
    stdout, stderr, status = Open3.capture3(*command)
    CommandResult.new(stdout, stderr, status)
  end
end
