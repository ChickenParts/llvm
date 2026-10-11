#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'minitest/autorun'
require_relative 'translate-libc-csu-indr'

class LibcCsuIndrTest < Minitest::Test
  def test_indr_n_renames_only_matching_external_symbols
    input = MachOIndr.self_test_object
    result = LibcCsuIndr.translate_object(input, ind_list: ['_rename_me'])
    parsed = MachOIndr.parse(result.bytes)

    assert_equal %w[__rename_me _rename_me _rename_me _keep_me].map(&:b),
                 parsed.symbols.map(&:name)
    assert_equal [['_rename_me', '__rename_me']], result.external_renames
    input_attributes = MachOIndr.parse(input).symbols.map do |symbol|
      [symbol.type, symbol.section, symbol.description, symbol.value]
    end
    output_attributes = parsed.symbols.map do |symbol|
      [symbol.type, symbol.section, symbol.description, symbol.value]
    end
    assert_equal input_attributes, output_attributes
    assert_equal input.byteslice(184, 16), result.bytes.byteslice(184, 16)
  end

  def test_indr_n_renames_external_undefined_references_without_creating_alias_objects
    input = MachOIndr.self_test_object
    result = LibcCsuIndr.translate_object(input,
                                          ind_list: %w[_keep_me _rename_me])

    assert_equal [['_keep_me', '__keep_me'], ['_rename_me', '__rename_me']],
                 result.external_renames
  end

  def test_indr_n_rejects_external_target_collision
    input = MachOIndr.self_test_object

    error = assert_raises(LibcCsuIndr::Failure) do
      LibcCsuIndr.translate_object(input,
                                    ind_list: %w[_rename_me __rename_me].sort)
    end
    assert_match(/target\/source conflict/, error.message)
  end

  def test_ind_list_receipt_must_have_matching_canonical_hash
    names = %w[_environ _exit]
    receipt = {
      'ind_list' => names,
      'ind_list_sha256' => Digest::SHA256.hexdigest("#{names.join("\n")}\n")
    }

    assert_equal names, LibcCsuIndr.validate_ind_list_receipt(receipt)
    receipt['ind_list_sha256'] = '0' * 64
    assert_raises(LibcCsuIndr::Failure) do
      LibcCsuIndr.validate_ind_list_receipt(receipt)
    end
  end

  def test_checked_in_ind_list_difference_is_reported_without_overriding_derived_names
    comparison = StaticLibcBuild.compare_ind_lists(
      %w[_alpha _derived], %w[_alpha _checked]
    )

    assert_equal %w[_alpha _derived], comparison.fetch('derived_names')
    assert_equal %w[_alpha _checked], comparison.fetch('checked_in_names')
    assert_equal ['_checked'], comparison.fetch('checked_in_only')
    assert_equal ['_derived'], comparison.fetch('derived_only')
  end

  def test_static_receipt_binds_raw_crt0_and_archive_bytes
    Dir.mktmpdir('libc-csu-indr-receipt-test-') do |directory|
      archive = File.join(directory, 'libc_static.a')
      archive_bytes = 'archive fixture'.b
      raw_bytes = MachOIndr.self_test_object
      File.binwrite(archive, archive_bytes)
      receipt = {
        'crt0_object_sha256' => Digest::SHA256.hexdigest(raw_bytes),
        'archive' => archive,
        'archive_sha256' => Digest::SHA256.hexdigest(archive_bytes)
      }

      assert_equal File.realpath(archive),
                   LibcCsuIndr.validate_static_receipt!(receipt,
                                                       raw_object_bytes: raw_bytes)
      assert_raises(LibcCsuIndr::Failure) do
        LibcCsuIndr.validate_static_receipt!(receipt,
                                            raw_object_bytes: raw_bytes + 'stale')
      end
      File.binwrite(archive, 'changed archive')
      assert_raises(LibcCsuIndr::Failure) do
        LibcCsuIndr.validate_static_receipt!(receipt,
                                            raw_object_bytes: raw_bytes)
      end
    end
  end

  def test_shared_ind_list_can_be_verified_against_its_crt0_derivation_object
    Dir.mktmpdir('libc-csu-indr-derived-list-test-') do |directory|
      archive = File.join(directory, 'libc_static.a')
      archive_bytes = 'archive fixture'.b
      derivation_bytes = MachOIndr.self_test_object
      profiled_startup_bytes = derivation_bytes + 'profile startup'.b
      File.binwrite(archive, archive_bytes)
      receipt = {
        'crt0_object_sha256' => Digest::SHA256.hexdigest(derivation_bytes),
        'archive' => archive,
        'archive_sha256' => Digest::SHA256.hexdigest(archive_bytes)
      }

      assert_equal File.realpath(archive),
                   LibcCsuIndr.validate_static_receipt!(
                     receipt, raw_object_bytes: profiled_startup_bytes,
                     ind_list_source_bytes: derivation_bytes
                   )
      assert_raises(LibcCsuIndr::Failure) do
        LibcCsuIndr.validate_static_receipt!(
          receipt, raw_object_bytes: profiled_startup_bytes,
          ind_list_source_bytes: profiled_startup_bytes
        )
      end
    end
  end
end
