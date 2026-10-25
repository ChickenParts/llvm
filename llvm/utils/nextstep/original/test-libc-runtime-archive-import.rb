#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'minitest/autorun'
require 'tmpdir'
require_relative 'libc-runtime-archive-import'

class RuntimeArchiveImportTest < Minitest::Test
  RAW = 'libc.tmp'
  FINAL = 'libnext-original-libc-runtime.a'
  CSU = 'crt0.o'
  IND_LIST = 'IND_LIST'
  ORDER = 'order.txt'
  ORDER_RECEIPT = 'order-results.txt'
  INDR_RECEIPT = 'indr-results.txt'
  ANSI_SYMBOLS = 'ansi-symbols.txt'
  PARTIAL_SYMBOLS = 'partial-symbols.txt'

  def setup
    @tmp = Dir.mktmpdir('next-runtime-import-test-')
    @input = File.join(@tmp, 'accepted-input')
    FileUtils.mkdir_p(File.join(@input, 'objects'))
    @receipt_path = File.join(@tmp, 'acceptance.json')
    @guest = File.join(@tmp, 'guest-runtime')
    FileUtils.mkdir_p(@guest)
    @output = File.join(@tmp, 'build', 'runtime-import')
    @build_root = File.join(@tmp, 'build')
    FileUtils.mkdir_p(@build_root)

    @objects = {
      'libc_vers.o' => "version object\0bytes".b,
      'alpha.o' => "alpha object\0bytes".b,
      'beta.o' => "beta object\0bytes".b,
      'unused.o' => "symbol free\0bytes".b
    }
    @objects.each do |name, bytes|
      File.binwrite(File.join(@input, 'objects', name), bytes)
    end

    @order = %w[libc_vers.o alpha.o beta.o]
    @ind_list = "_alpha\n_beta\n"
    @raw = make_archive(
      @order.map { |name| [name, @objects.fetch(name)] },
      [['_alpha', 'alpha.o'], ['_beta', 'beta.o'], ['_version', 'libc_vers.o']])
    @final = make_archive(
      [['INDR00000.o', "alias alpha\0".b], ['INDR00001.o', "alias beta\0".b]] +
        @order.map { |name| [name, @objects.fetch(name)] },
      [['__alpha', 'INDR00000.o'], ['__beta', 'INDR00001.o'],
        ['_alpha', 'alpha.o'], ['_beta', 'beta.o'], ['_version', 'libc_vers.o']])
    @artifacts = {
      RAW => @raw,
      FINAL => @final,
      CSU => "matching original CSU\0bytes".b,
      IND_LIST => @ind_list,
      ORDER => "#{@order.join("\n")}\n",
      ORDER_RECEIPT => "lorder=0\ntsort=0\n",
      INDR_RECEIPT => "indr=0\ncsu-indr=0\n",
      ANSI_SYMBOLS => "00000000 T _alpha\n00000010 T _beta\n00000020 T _shared\n",
      PARTIAL_SYMBOLS => "00000000 T _shared\n"
    }
    @artifacts.each { |name, bytes| File.binwrite(File.join(@input, name), bytes) }
    @guest_artifacts = {
      'archive-startup' => "startup executable\0".b,
      'archive-allocation' => "allocation executable\0".b,
      'archive-port' => "port executable\0".b,
      'startup.stdout' => "STARTUP-PASS\n",
      'startup.stderr' => ''.b,
      'allocation.stdout' => "ALLOCATION-PASS\n",
      'allocation.stderr' => ''.b,
      'port.stdout' => "PORT-PASS\n",
      'port.stderr' => ''.b,
      'run.sh' => "#!/bin/sh\n# Recorded guest recipe; never executed by import.\n",
      'runtime-results.txt' => "STARTUP-STATUS=0\nALLOCATION-STATUS=0\nPORT-STATUS=0\n"
    }
    @guest_artifacts.each do |name, bytes|
      File.binwrite(File.join(@guest, name), bytes)
    end
    @input_hashes = @objects.to_h do |name, bytes|
      ["objects/#{name}", Digest::SHA256.hexdigest(bytes)]
    end
    @input_hashes['original-recipe.sh'] = Digest::SHA256.hexdigest("recipe\n")
    File.binwrite(File.join(@input, 'original-recipe.sh'), "recipe\n")

    @receipt = {
      'scope' => 'Synthetic fixture only.',
      'component_members_staged' => 3,
      'version_members_staged' => 1,
      'ordered_members' => @order.length,
      'original_lorder_omitted_symbol_free_objects' => {
        'unused.o' => Digest::SHA256.hexdigest(@objects.fetch('unused.o'))
      },
      'input_sha256' => @input_hashes,
      'raw_archive_sha256' => Digest::SHA256.hexdigest(@raw),
      'raw_member_byte_identity_verified' => true,
      'tsort_cycle_diagnostics_preserved' => true,
      'ind_list_count' => 2,
      'ind_list_sha256' => Digest::SHA256.hexdigest(@ind_list),
      'final_archive_sha256' => Digest::SHA256.hexdigest(@final),
      'final_csu_sha256' => Digest::SHA256.hexdigest(@artifacts.fetch(CSU)),
      'order_receipt' => @artifacts.fetch(ORDER_RECEIPT),
      'indr_receipt' => @artifacts.fetch(INDR_RECEIPT),
      'version_receipt' => { 'object_sha256' => @input_hashes.fetch('objects/libc_vers.o') },
      'runtime_receipt' => @guest_artifacts.fetch('runtime-results.txt'),
      'binaries' => %w[archive-startup archive-allocation archive-port].to_h do |name|
        [name, { 'sha256' => Digest::SHA256.hexdigest(@guest_artifacts.fetch(name)),
          'guest_exit_status' => 0, 'retained_shared_library_load_commands' => false }]
      end
    }
    File.write(@receipt_path, JSON.pretty_generate(@receipt) + "\n")
    @profile = {
      'format' => 'nextstep-original-libc-runtime-import-profile-v1',
      'acceptance_scope' => @receipt.fetch('scope'),
      'receipt_sha256' => Digest::SHA256.file(@receipt_path).hexdigest,
      'input_file_count' => @input_hashes.length,
      'component_members_staged' => 3,
      'version_members_staged' => 1,
      'ordered_member_count' => @order.length,
      'raw_member_count' => @order.length,
      'final_member_count' => 5,
      'ind_list_count' => 2,
      'raw_index_entry_count' => 3,
      'final_index_entry_count' => 5,
      'omitted_members' => {
        'unused.o' => Digest::SHA256.hexdigest(@objects.fetch('unused.o'))
      },
      'artifact_sha256' => @artifacts.to_h do |name, bytes|
        [name, Digest::SHA256.hexdigest(bytes)]
      end,
      'guest_artifact_sha256' => @guest_artifacts.to_h do |name, bytes|
        [name, Digest::SHA256.hexdigest(bytes)]
      end
    }
  end

  def teardown
    FileUtils.remove_entry(@tmp) if @tmp && File.directory?(@tmp)
  end

  def test_import_copies_the_accepted_archive_csu_and_ind_list_byte_for_byte
    importer.import!(receipt_path: @receipt_path, input_dir: @input,
      guest_dir: @guest, output_dir: @output, build_root: @build_root)

    assert_equal @final, File.binread(File.join(@output, FINAL))
    assert_equal @artifacts.fetch(CSU), File.binread(File.join(@output, CSU))
    assert_equal @ind_list, File.binread(File.join(@output, IND_LIST))
    provenance = JSON.parse(File.read(File.join(@output, 'provenance.json')))
    assert_equal 'nextstep-original-libc-runtime-import-v1', provenance.fetch('format')
    assert_equal false, provenance.fetch('fresh_full_runtime_rebuild')
    assert_equal false, provenance.fetch('complete_source_coverage')
    assert_equal false, provenance.fetch('final_system_libc_install')
    assert_equal false, provenance.fetch('desktop_acceptance')
    assert importer.check!(receipt_path: @receipt_path, input_dir: @input,
      guest_dir: @guest, output_dir: @output, build_root: @build_root)
  end

  def test_rejects_stale_original_input_before_creating_package
    File.open(File.join(@input, 'objects', 'alpha.o'), 'ab') { |file| file.write('stale') }

    error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
      importer.verify_inputs!(receipt_path: @receipt_path, input_dir: @input,
        guest_dir: @guest)
    end
    assert_match(/input.*SHA-256|input.*hash/i, error.message)
    refute File.exist?(@output)
  end

  def test_rejects_a_changed_acceptance_receipt_before_reading_artifacts
    File.open(@receipt_path, 'ab') { |file| file.write("\n") }

    error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
      importer.verify_inputs!(receipt_path: @receipt_path, input_dir: @input,
        guest_dir: @guest)
    end
    assert_match(/receipt SHA-256/i, error.message)
  end

  def test_rejects_package_output_inside_read_only_inputs_without_touching_them
    before = file_snapshot(@input)
    overlapping_output = File.join(@input, 'runtime-package')

    error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
      importer.import!(receipt_path: @receipt_path, input_dir: @input,
        guest_dir: @guest, output_dir: overlapping_output, build_root: @tmp)
    end

    assert_match(/overlaps a read-only archive input/i, error.message)
    assert_equal before, file_snapshot(@input)
    refute File.exist?(overlapping_output)
  end

  def test_rejects_symlink_output_redirection_without_touching_the_destination
    before = file_snapshot(@input)
    redirected_directory = File.join(@build_root, 'redirected-output')
    FileUtils.mkdir_p(redirected_directory)
    symlink_output = File.join(@build_root, 'runtime-package-link')
    File.symlink(redirected_directory, symlink_output)

    error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
      importer.import!(receipt_path: @receipt_path, input_dir: @input,
        guest_dir: @guest, output_dir: symlink_output, build_root: @build_root)
    end

    assert_match(/symlink/i, error.message)
    assert File.symlink?(symlink_output)
    assert_empty Dir.children(redirected_directory)
    assert_equal before, file_snapshot(@input)
  end

  def test_rejects_a_swapped_final_archive_even_when_receipt_is_unchanged
    File.binwrite(File.join(@input, FINAL), @raw)

    error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
      importer.verify_inputs!(receipt_path: @receipt_path, input_dir: @input,
        guest_dir: @guest)
    end
    assert_match(/final archive|artifact.*SHA-256|artifact.*hash/i, error.message)
  end

  def test_rejects_a_swapped_raw_member_even_when_synthetic_pins_are_updated
    mutated = @raw.dup
    original = @objects.fetch('alpha.o')
    replacement = original.dup
    replacement.setbyte(0, replacement.getbyte(0) ^ 1)
    offset = mutated.index(original)
    refute_nil offset
    mutated[offset, original.bytesize] = replacement
    File.binwrite(File.join(@input, RAW), mutated)
    @artifacts[RAW] = mutated
    @profile.fetch('artifact_sha256')[RAW] = Digest::SHA256.hexdigest(mutated)
    @receipt['raw_archive_sha256'] = Digest::SHA256.hexdigest(mutated)
    repin_receipt!

    error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
      importer.verify_inputs!(receipt_path: @receipt_path, input_dir: @input,
        guest_dir: @guest)
    end
    assert_match(/raw archive member bytes differ/i, error.message)
  end

  def test_rejects_a_swapped_matching_csu
    File.binwrite(File.join(@input, CSU), "different CSU\n")

    error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
      importer.verify_inputs!(receipt_path: @receipt_path, input_dir: @input,
        guest_dir: @guest)
    end
    assert_match(/CSU|artifact.*SHA-256|artifact.*hash/i, error.message)
  end

  def test_rejects_a_changed_guest_runtime_binary
    File.open(File.join(@guest, 'archive-port'), 'ab') { |file| file.write('changed') }

    error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
      importer.verify_inputs!(receipt_path: @receipt_path, input_dir: @input,
        guest_dir: @guest)
    end
    assert_match(/guest.*SHA-256|guest.*binary|runtime.*binary/i, error.message)
  end

  def test_rederives_ind_list_from_the_recorded_ansi_symbol_sets
    File.binwrite(File.join(@input, IND_LIST), "_alpha\n_gamma\n")
    @artifacts[IND_LIST] = "_alpha\n_gamma\n"
    @profile.fetch('artifact_sha256')[IND_LIST] =
      Digest::SHA256.hexdigest(@artifacts.fetch(IND_LIST))
    @receipt['ind_list_sha256'] = @profile.fetch('artifact_sha256').fetch(IND_LIST)
    repin_receipt!

    error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
      importer.verify_inputs!(receipt_path: @receipt_path, input_dir: @input,
        guest_dir: @guest)
    end
    assert_match(/IND_LIST.*deriv|indirection.*list/i, error.message)
  end

  def test_rejects_an_archive_index_offset_that_does_not_name_a_member_header
    malformed = @raw.dup
    first_index_entry_offset = 8 + 60 + 4 + 4
    malformed[first_index_entry_offset, 4] = [1].pack('N')

    error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
      NextstepRuntimeArchiveImport::Archive.parse(malformed,
        expected_index_entries: 3, expected_member_count: 3)
    end
    assert_match(/index.*offset|member.*offset/i, error.message)
  end

  def test_rejects_unsorted_index_symbol_names
    malformed = make_archive(
      @order.map { |name| [name, @objects.fetch(name)] },
      [['_version', 'libc_vers.o'], ['_alpha', 'alpha.o'], ['_beta', 'beta.o']],
      sort_index: false)

    error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
      NextstepRuntimeArchiveImport::Archive.parse(malformed,
        expected_index_entries: 3, expected_member_count: 3)
    end
    assert_match(/sorted|order/i, error.message)
  end

  def test_rejects_modified_imported_output_during_repeatable_check
    importer.import!(receipt_path: @receipt_path, input_dir: @input,
      guest_dir: @guest, output_dir: @output, build_root: @build_root)
    File.open(File.join(@output, FINAL), 'ab') { |file| file.write('changed') }

    error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
      importer.check!(receipt_path: @receipt_path, input_dir: @input,
        guest_dir: @guest, output_dir: @output, build_root: @build_root)
    end
    assert_match(/output.*SHA-256|output.*hash|package/i, error.message)
  end

  private

  def importer
    NextstepRuntimeArchiveImport::Importer.new(profile: @profile)
  end

  def repin_receipt!
    File.write(@receipt_path, JSON.pretty_generate(@receipt) + "\n")
    @profile['receipt_sha256'] = Digest::SHA256.file(@receipt_path).hexdigest
  end

  def file_snapshot(root)
    Dir.glob(File.join(root, '**', '*')).select { |path| File.file?(path) }
      .sort.to_h do |path|
        [path.delete_prefix(root + File::SEPARATOR), Digest::SHA256.file(path).hexdigest]
      end
  end

  def make_archive(members, symbol_records, sort_index: true)
    records = symbol_records.dup
    records.sort_by!(&:first) if sort_index
    strings = ''.b
    ranlib = records.map do |symbol, member_name|
      string_offset = strings.bytesize
      strings << symbol.b << "\0"
      [string_offset, member_name]
    end
    ranlib_bytes = ranlib.length * 8
    payload_size = 4 + ranlib_bytes + 4 + strings.bytesize
    index_size = 60 + payload_size + (payload_size.odd? ? 1 : 0)
    member_offsets = {}
    offset = 8 + index_size
    members.each do |name, bytes|
      member_offsets[name] = offset
      offset += 60 + bytes.bytesize + (bytes.bytesize.odd? ? 1 : 0)
    end
    payload = [ranlib_bytes].pack('N')
    ranlib.each do |string_offset, member_name|
      payload << [string_offset, member_offsets.fetch(member_name)].pack('N2')
    end
    payload << [strings.bytesize].pack('N') << strings
    archive = "!<arch>\n".b
    archive << archive_member('__.SYMDEF SORTED', payload)
    members.each { |name, bytes| archive << archive_member(name, bytes) }
    archive
  end

  def archive_member(name, bytes)
    header = name.ljust(16) + '0'.ljust(12) + '0'.ljust(6) + '0'.ljust(6) +
      '100644'.ljust(8) + bytes.bytesize.to_s.ljust(10) + "`\n"
    raise 'fixture archive header must be 60 bytes' unless header.bytesize == 60
    header.b + bytes.b + (bytes.bytesize.odd? ? "\n".b : ''.b)
  end
end
