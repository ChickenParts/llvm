#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

require 'minitest/autorun'
require 'tmpdir'
require_relative 'build-libsys-prof-aggregate'

class LibsysProfAggregateTest < Minitest::Test
  Aggregate = LibsysProfAggregate

  def test_manifest_pins_original_libsys_order_and_component_counts
    manifest = Aggregate.load_manifest(
      File.join(__dir__, 'libsys-prof-aggregate-manifest.txt'))

    assert_equal %w[libc libm libsound libobjc libstreams libdb librld],
      manifest.fetch('projects').map { |project| project.fetch('name') }
    assert_equal [546, 31, 9, 18, 10, 12, 17],
      manifest.fetch('projects').map { |project| project.fetch('member_count') }
    assert_equal 219, manifest.fetch('ind_list_count')
  end

  def test_project_glob_order_is_sorted_per_project_and_keeps_duplicate_basenames
    input = {
      'libc' => %w[z.o duplicate.o a.o],
      'libm' => %w[duplicate.o m.o],
      'libsound' => %w[sound.o],
      'libobjc' => %w[objc.o duplicate.o],
      'libstreams' => %w[stream.o],
      'libdb' => %w[db.o],
      'librld' => %w[rld.o]
    }

    expected = [
      ['libc', 'a.o'], ['libc', 'duplicate.o'], ['libc', 'z.o'],
      ['libm', 'duplicate.o'], ['libm', 'm.o'],
      ['libsound', 'sound.o'],
      ['libobjc', 'duplicate.o'], ['libobjc', 'objc.o'],
      ['libstreams', 'stream.o'], ['libdb', 'db.o'], ['librld', 'rld.o']
    ]
    assert_equal expected, Aggregate.ordered_project_members(input)
  end

  def test_alias_list_requires_unique_sorted_external_names
    names = Aggregate.parse_ind_list("_alpha\n_beta\n_gamma\n")
    assert_equal %w[_alpha _beta _gamma], names

    assert_raises(Aggregate::Failure) do
      Aggregate.parse_ind_list("_beta\n_alpha\n")
    end
    assert_raises(Aggregate::Failure) do
      Aggregate.parse_ind_list("_alpha\n_alpha\n")
    end
    assert_raises(Aggregate::Failure) do
      Aggregate.parse_ind_list("not-a-symbol\n")
    end
  end

  def test_indr_rewrites_only_matching_external_symbols
    bytes = object_with_symbols([
      ['_alias', 0x0f, 1, 0x1234, 0x11223344],
      ['_alias', 0x0e, 1, 0x5678, 0x55667788],
      ['_unrelated', 0x0f, 2, 0x9abc, 0x99aabbcc]
    ])
    aliases = {'_alias' => '__alias'}

    translated = Aggregate.translate_object(bytes, aliases)
    parsed = MachOIndr.parse(translated)

    assert_equal ['__alias', '_alias', '_unrelated'], parsed.symbols.map(&:name)
    assert_equal [[0x0f, 1, 0x1234, 0x11223344],
                  [0x0e, 1, 0x5678, 0x55667788],
                  [0x0f, 2, 0x9abc, 0x99aabbcc]],
      parsed.symbols.map { |symbol| [symbol.type, symbol.section,
        symbol.description, symbol.value] }
  end

  def test_final_member_plan_puts_aliases_first_then_preserves_ordered_duplicates
    project_members = [
      ['libc', 'a.o'], ['libc', 'same.o'],
      ['libm', 'same.o'], ['libm', 'z.o']
    ]

    assert_equal %w[INDR00000.o INDR00001.o a.o same.o same.o z.o],
      Aggregate.expected_final_members(project_members, %w[_alpha _beta])
  end

  def test_component_member_names_are_bare_pool_object_basenames
    assert_equal 'ld.o', Aggregate.rld_pool_member('ld.c.obj')
    assert_equal 'objc-msg.o', Aggregate.rld_pool_member('objc-msg.s.obj')
    assert_raises(Aggregate::Failure) do
      Aggregate.rld_pool_member('../ld.c.obj')
    end
  end

  def test_libc_pool_objects_are_bound_to_ordered_group_archive_members
    objects = [
      {'group' => 'ansi', 'kind' => 'c', 'source_member' => 'shared.c.obj',
       'output_member' => 'shared.o', 'sha256' => 'a' * 64,
       'overwrote_group' => nil},
      {'group' => 'compat-4.1', 'kind' => 'c', 'source_member' => 'shared.c.obj',
       'output_member' => 'shared.o', 'sha256' => 'b' * 64,
       'overwrote_group' => 'ansi'},
      {'group' => 'next/gen', 'kind' => 'unprofiled-runtime',
       'source_member' => 'gmon.ex(profiled-entry object)',
       'output_member' => 'gmon.o', 'sha256' => 'c' * 64,
       'overwrote_group' => nil}
    ]
    receipt = {
      'objects' => objects,
      'version_object' => {'source' => 'libc_vers.o', 'sha256' => 'd' * 64},
      'final_objects' => {
        'shared.o' => 'b' * 64, 'gmon.o' => 'c' * 64,
        'libc_vers.o' => 'd' * 64
      },
      'basename_overwrites' => [
        {'member' => 'shared.o', 'replaced_group' => 'ansi',
         'winning_group' => 'compat-4.1', 'sha256' => 'b' * 64}
      ]
    }
    archive_objects = [
      {'group' => 'ansi', 'kind' => 'c', 'member' => 'shared.c.obj',
       'sha256' => 'a' * 64},
      {'group' => 'compat-4.1', 'kind' => 'c', 'member' => 'shared.c.obj',
       'sha256' => 'b' * 64}
    ]

    assert Aggregate.validate_libc_pool_object_provenance!(receipt,
      archive_objects)

    archive_objects.last['sha256'] = 'd' * 64
    assert_raises(Aggregate::Failure) do
      Aggregate.validate_libc_pool_object_provenance!(receipt, archive_objects)
    end
  end

  def test_rld_profile_pool_uses_its_recorded_mcount_symbol_evidence
    receipt = {
      'member_count' => 2,
      'profiled_code_members' => ['ld.o'],
      'data_only_members' => ['ld_vers.o'],
      'members' => [
        {'member' => 'ld.o', 'profiled_code' => true,
         'symbol_names' => ['mcount'], 'mcount_relocation_count' => 3},
        {'member' => 'ld_vers.o', 'profiled_code' => false,
         'symbol_names' => [], 'mcount_relocation_count' => 0}
      ]
    }

    assert_equal receipt.fetch('members'),
      Aggregate.validate_pool_profile_sets!(receipt, 'rld', 2)

    receipt.fetch('members').first['symbol_names'] = []
    assert_raises(Aggregate::Failure) do
      Aggregate.validate_pool_profile_sets!(receipt, 'rld', 2)
    end
  end

  def test_output_paths_reject_source_overlap_and_symlinks
    Dir.mktmpdir('libsys-prof-aggregate-', '/mnt/build/llvm') do |root|
      source = File.join(root, 'source')
      output = File.join(root, 'output')
      FileUtils.mkdir_p([source, output])
      input_archive = File.join(output, 'libsys_p_INDR.a')
      archive = File.join(output, 'libsys_p.a')
      receipt = File.join(output, 'receipt.json')

      assert Aggregate.validate_output_paths!(root, output, input_archive, archive,
        receipt, [source])
      assert_raises(Aggregate::Failure) do
        Aggregate.validate_output_paths!(root, source,
          File.join(source, 'libsys_p_INDR.a'), File.join(source, 'libsys_p.a'),
          File.join(source, 'receipt.json'), [source])
      end

      File.symlink(source, File.join(root, 'linked-output'))
      assert_raises(Aggregate::Failure) do
        Aggregate.validate_output_paths!(root, File.join(root, 'linked-output'),
          File.join(root, 'linked-output', 'libsys_p_INDR.a'),
          File.join(root, 'linked-output', 'libsys_p.a'),
          File.join(root, 'linked-output', 'receipt.json'), [source])
      end
    end
  end

  def test_tool_record_accepts_toolchain_symlink_and_hashes_real_binary
    Dir.mktmpdir('libsys-prof-tools-', '/mnt/build/llvm') do |root|
      tools = File.join(root, 'bin')
      FileUtils.mkdir_p(tools)
      binary = File.join(tools, 'llvm-ar-real')
      link = File.join(tools, 'llvm-ranlib')
      File.write(binary, "#!/bin/sh\nprintf 'llvm-ranlib test\\n'\n")
      File.chmod(0o755, binary)
      File.symlink(File.basename(binary), link)

      record = Aggregate.tool_record(link, 'llvm-ranlib')

      assert_equal File.realpath(binary), record.fetch('path')
      assert_equal Digest::SHA256.file(binary).hexdigest, record.fetch('sha256')
      assert_equal 'llvm-ranlib test', record.fetch('version')

      external = File.join(tools, 'external-tool')
      File.symlink('/bin/sh', external)
      assert_raises(Aggregate::Failure) do
        Aggregate.tool_record(external, 'external tool')
      end
    end
  end

  private

  def object_with_symbols(symbols)
    strings = "\0".b * 4
    nlists = String.new(encoding: Encoding::BINARY)
    symbols.each do |name, type, section, description, value|
      strx = strings.bytesize
      strings << name.b << "\0"
      nlists << [strx, type, section, description, value].pack('NCCnN')
    end
    strings << "\0" * ((4 - (strings.bytesize % 4)) % 4)
    strings[0, 4] = [strings.bytesize].pack('N')

    header = [0xfeedface, 6, 1, 1, 1, 24, 0].pack('N7')
    symoff = 28 + 24
    stroff = symoff + nlists.bytesize
    command = [2, 24, symoff, symbols.length, stroff, strings.bytesize].pack('N6')
    header + command + nlists + strings
  end
end
