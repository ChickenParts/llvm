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
  LEGACY_GUEST_BINARIES = %w[
    archive-startup archive-allocation archive-port
  ].freeze
  EXPANDED_GUEST_BINARIES = %w[
    archive-startup archive-allocation archive-port archive-passwd
  ].freeze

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

  def test_legacy_profile_without_guest_binaries_preserves_three_receipt_names
    refute @profile.key?('guest_binaries')
    assert_equal LEGACY_GUEST_BINARIES.sort, @receipt.fetch('binaries').keys.sort

    assert importer.verify_inputs!(receipt_path: @receipt_path, input_dir: @input,
      guest_dir: @guest)
    assert_equal 3, importer.guest_binary_count
  end

  def test_expanded_profile_accepts_four_pinned_guest_binaries
    add_expanded_guest_binary

    assert_equal EXPANDED_GUEST_BINARIES, importer.guest_binary_names
    assert importer.verify_inputs!(receipt_path: @receipt_path, input_dir: @input,
      guest_dir: @guest)
    assert_equal 4, importer.guest_binary_count
  end

  def test_expanded_profile_requires_the_exact_guest_binary_receipt_set
    add_expanded_guest_binary
    @receipt.fetch('binaries').delete('archive-passwd')
    repin_receipt!

    error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
      importer.verify_inputs!(receipt_path: @receipt_path, input_dir: @input,
        guest_dir: @guest)
    end
    assert_match(/guest binary map is invalid/i, error.message)
  end

  def test_expanded_profile_rejects_a_corrupted_fourth_guest_binary
    add_expanded_guest_binary
    File.open(File.join(@guest, 'archive-passwd'), 'ab') { |file| file.write('changed') }

    error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
      importer.verify_inputs!(receipt_path: @receipt_path, input_dir: @input,
        guest_dir: @guest)
    end
    assert_match(/guest runtime artifact SHA-256 mismatch for archive-passwd/i,
      error.message)
  end

  def test_current_profile_selectors_resolve_to_distinct_checked_in_profiles
    paths = %w[current-o0 current-o1].map do |name|
      NextstepRuntimeArchiveImport.profile_path_for_name(name)
    end
    assert_equal 2, paths.uniq.length
    paths.each { |path| assert File.file?(path), path }
  end

  def test_postscript_startup_name_selects_only_pscrt0_output
    @profile["startup_object_name"] = "pscrt0.o"
    @artifacts["pscrt0.o"] = @artifacts.delete(CSU)
    File.rename(File.join(@input, CSU), File.join(@input, "pscrt0.o"))
    @profile["artifact_sha256"]["pscrt0.o"] = @profile["artifact_sha256"].delete(CSU)
    importer.import!(receipt_path: @receipt_path, input_dir: @input,
      guest_dir: @guest, output_dir: @output, build_root: @build_root)
    assert_equal @artifacts.fetch("pscrt0.o"), File.binread(File.join(@output, "pscrt0.o"))
    refute File.exist?(File.join(@output, CSU))
    assert importer.check!(receipt_path: @receipt_path, input_dir: @input,
      guest_dir: @guest, output_dir: @output, build_root: @build_root)
  end

  def test_rejects_invalid_startup_object_names
    [nil, "", "../crt0.o", "other.o", 4].each do |name|
      error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
        NextstepRuntimeArchiveImport::Importer.new(profile: @profile.merge("startup_object_name" => name))
      end
      assert_match(/startup_object_name/, error.message)
    end
  end

  def test_postscript_profile_selectors_are_checked_in
    %w[current-ps-o0 current-ps-o1].each do |name|
      assert File.file?(NextstepRuntimeArchiveImport.profile_path_for_name(name))
    end
  end

  def test_rejects_unknown_profile_name_before_creating_package
    _stdout, stderr = capture_io do
      @cli_status = NextstepRuntimeArchiveImport.run_cli([
        '--mode', 'import', '--profile-name', 'expanded-o2',
        '--receipt', @receipt_path, '--input-dir', @input,
        '--guest-dir', @guest, '--output-dir', @output,
        '--build-root', @build_root
      ])
    end

    assert_equal 1, @cli_status
    assert_match(/unknown runtime import profile name.*expanded-o2/i, stderr)
    refute File.exist?(@output)
  end

  def test_rejects_malformed_expanded_guest_binary_lists
    malformed_lists = [
      nil,
      [],
      [*LEGACY_GUEST_BINARIES, 'archive-passwd', 'archive-passwd'],
      [*LEGACY_GUEST_BINARIES, '../archive-passwd'],
      [*LEGACY_GUEST_BINARIES, 4]
    ]

    malformed_lists.each do |guest_binaries|
      profile = @profile.merge('guest_binaries' => guest_binaries)
      error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
        NextstepRuntimeArchiveImport::Importer.new(profile: profile)
      end
      assert_match(/profile guest_binaries/i, error.message)
    end
  end

  def test_profile_requires_a_pin_for_every_selected_guest_binary
    profile = @profile.merge('guest_binaries' => EXPANDED_GUEST_BINARIES)

    error = assert_raises(NextstepRuntimeArchiveImport::Failure) do
      NextstepRuntimeArchiveImport::Importer.new(profile: profile)
    end
    assert_match(/profile omits guest runtime binary archive-passwd/i, error.message)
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

  def add_expanded_guest_binary
    @profile['guest_binaries'] = EXPANDED_GUEST_BINARIES
    passwd_bytes = "passwd executable\0".b
    @guest_artifacts['archive-passwd'] = passwd_bytes
    @guest_artifacts['runtime-results.txt'] += "PASSWD-STATUS=0\n"
    @guest_artifacts.each do |name, bytes|
      File.binwrite(File.join(@guest, name), bytes)
    end
    @profile['guest_artifact_sha256'] = @guest_artifacts.to_h do |name, bytes|
      [name, Digest::SHA256.hexdigest(bytes)]
    end
    @receipt['runtime_receipt'] = @guest_artifacts.fetch('runtime-results.txt')
    @receipt['binaries']['archive-passwd'] = {
      'sha256' => Digest::SHA256.hexdigest(passwd_bytes),
      'guest_exit_status' => 0,
      'retained_shared_library_load_commands' => false
    }
    repin_receipt!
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
