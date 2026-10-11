#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Reconstruct the archived libc-34.1 PROF_OBJS pool in an output-only tree.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'

require_relative 'build-libc-static'

module LibcProfPool
  class Failure < StandardError; end

  GROUP_ORDER = HISTORICAL_GROUP_ORDER.freeze

  def self.record_member!(owners, group, member)
    previous = owners[member]
    owners[member] = group
    previous
  end

  def self.inside?(path, root)
    path == root || path.start_with?(root + File::SEPARATOR)
  end

  def self.reject_symlink_components!(path, label)
    expanded = File.expand_path(path)
    cursor = File::SEPARATOR
    expanded.split(File::SEPARATOR).reject(&:empty?).each do |component|
      cursor = File.join(cursor, component)
      next unless File.exist?(cursor) || File.symlink?(cursor)

      raise Failure, "#{label} path contains symlink: #{cursor}" if File.symlink?(cursor)
    end
  end

  def self.validate_output_paths!(source_root, libc_root, output_dir, receipt_path)
    output = File.expand_path(output_dir)
    receipt = File.expand_path(receipt_path)
    reject_symlink_components!(output, 'PROF pool output')
    reject_symlink_components!(receipt, 'PROF pool receipt')
    raise Failure, "PROF pool output parent is missing: #{File.dirname(output)}" unless
      File.directory?(File.dirname(output))
    raise Failure, "PROF pool receipt parent is missing: #{File.dirname(receipt)}" unless
      File.directory?(File.dirname(receipt))
    raise Failure, "PROF pool output is not a directory: #{output}" if
      File.exist?(output) && !File.directory?(output)

    source = File.realpath(source_root)
    libc = File.realpath(libc_root)
    [ ['output', output], ['receipt', receipt] ].each do |label, path|
      if inside?(path, source) || inside?(source, path) ||
         inside?(path, libc) || inside?(libc, path)
        raise Failure, "PROF pool #{label} overlaps immutable libc source: #{path}"
      end
    end
  end

  def self.validate_prof_receipt!(receipt, archive_path, group, kind)
    if receipt['format'] == 'NeXT libc PROF C group archive receipt v1'
      raise Failure, "PROF C receipt has unexpected archive kind #{kind}" unless
        %w[c mixed].include?(kind)
      raise Failure, "PROF receipt group differs from libc/#{group}" unless
        receipt['group'] == group
      raise Failure, 'PROF C receipt does not record PROF compile flags' unless
        receipt.dig('recipe', 'profile_compile_flags') == %w[-pg -fno-omit-frame-pointer]
      return
    end

    if receipt['archives'].is_a?(Hash)
      raise Failure, "PROF assembly receipt has unexpected archive kind #{kind}" unless
        kind == 's'
      key = "PROF/#{group}"
      selected = receipt['archives'][key]
      raise Failure, "PROF receipt is missing selected archive #{key}" unless selected
      raise Failure, "PROF receipt #{key} does not select #{archive_path}" unless
        File.expand_path(selected.fetch('archive')) == archive_path
      return
    end

    if receipt['profiles'].is_a?(Hash)
      raise Failure, "PROF assembly receipt has unexpected archive kind #{kind}" unless
        kind == 's'
      selected = receipt['profiles']['PROF']
      raise Failure, "PROF receipt is missing selected profile for libc/#{group}" unless selected
      selected_path = selected.dig('archive', 'path')
      raise Failure, "PROF receipt libc/#{group} does not select #{archive_path}" unless
        selected_path && File.expand_path(selected_path) == archive_path
      return
    end

    if receipt['profile'] == 'PROF'
      raise Failure, "PROF receipt component differs from libc/#{group}" unless
        group == 'mach' && kind == 's'
      return
    end

    raise Failure, "receipt is not a PROF archive for libc/#{group}"
  end

  def self.expected_kinds(group, record)
    return %w[mixed] if group == 'threads'

    kinds = []
    kinds << 'c' unless record.fetch(:cfiles).empty?
    kinds << 's' unless record.fetch(:sfiles).empty?
    kinds
  end

  def self.expected_members(group, kind, record)
    case kind
    when 'c'
      sources = record.fetch(:cfiles).uniq
      if group == 'gen'
        sources = sources.reject { |source| source == 'debug_malloc.c' }
      elsif group == 'next/gen'
        # Archived next/gen builds gmon.o separately with gmon.ex and appends
        # that uninstrumented runtime object at its CFILES position below.
        sources = sources.reject { |source| source == 'gmon.c' }
      end
      sources.map { |source| "#{source}.obj" }
    when 's'
      record.fetch(:sfiles).map { |source| "#{File.basename(source, '.s')}.o" }
    when 'mixed'
      (record.fetch(:cfiles).uniq.map { |source| "#{File.basename(source, '.c')}.o" } +
       record.fetch(:sfiles).map { |source| "#{File.basename(source, '.s')}.o" })
    else
      raise Failure, "invalid PROF archive kind #{kind.inspect}"
    end
  end

  def self.parse_manifest(path)
    lines = File.readlines(path, chomp: true)
    root_lines = lines.select { |line| line.start_with?('root|') }
    raise Failure, 'PROF pool manifest must have exactly one root recipe row' unless
      root_lines.length == 1
    _tag, root_sha, group_text, extra = root_lines.fetch(0).split('|', -1)
    raise Failure, 'invalid PROF pool root recipe row' unless
      root_sha&.match?(/\A[0-9a-f]{64}\z/) && extra == ''
    raise Failure, 'PROF pool group order differs from archived SUBDIR' unless
      group_text.split == GROUP_ORDER

    groups = {}
    tool_sources = {}
    archive_rules = []
    lines.each do |line|
      next if line.empty? || line.start_with?('#', 'root|')
      if line.start_with?('tool|')
        fields = line.split('|', -1)
        _tag, relative, tool_sha = fields
        raise Failure, "invalid tool row in PROF pool manifest: #{line}" unless
          fields.length == 3 && relative && tool_sha&.match?(/\A[0-9a-f]{64}\z/)
        raise Failure, "duplicate tool row in PROF pool manifest: #{relative}" if
          tool_sources.key?(relative)
        tool_sources[relative] = tool_sha
        next
      end
      if line.start_with?('archive-rule|')
        fields = line.split('|', -1)
        _tag, group, profile, target, source_member, archive_member, recipe_sha = fields
        raise Failure, "invalid archive rule in PROF pool manifest: #{line}" unless
          fields.length == 7 && group && profile && target && source_member && archive_member &&
          recipe_sha&.match?(/\A[0-9a-f]{64}\z/)
        archive_rules << {
          'group' => group, 'profile' => profile, 'target' => target,
          'source_member' => source_member, 'archive_member' => archive_member,
          'recipe_sha256' => recipe_sha
        }
        next
      end
      fields = line.split('|', -1)
      group, recipe_sha, cfiles, sfiles = fields
      raise Failure, "invalid group row in PROF pool manifest: #{line}" unless
        fields.length == 4 && group &&
        recipe_sha&.match?(/\A[0-9a-f]{64}\z/) && cfiles && sfiles
      raise Failure, "duplicate PROF pool group row: #{group}" if groups.key?(group)
      groups[group] = {
        sha256: recipe_sha,
        cfiles: cfiles.split,
        sfiles: sfiles.split
      }
    end
    raise Failure, 'PROF pool manifest group set differs from archived SUBDIR' unless
      groups.keys == GROUP_ORDER
    prof_rules = archive_rules.select { |rule| rule.fetch('profile') == 'PROF' }
    expected = [{
      'group' => 'gen', 'profile' => 'PROF', 'target' => 'genlib_p',
      'source_member' => 'debug_malloc.o', 'archive_member' => 'debug_malloc.c.obj'
    }]
    actual = prof_rules.map do |rule|
      %w[group profile target source_member archive_member].to_h do |key|
        [key, rule.fetch(key)]
      end
    end
    raise Failure, 'PROF archive-rule rows differ from the archived genlib_p omission' unless
      actual == expected
    {
      'root_sha256' => root_sha,
      'groups' => groups,
      'tool_sources' => tool_sources,
      'archive_rules' => archive_rules,
      'sha256' => Digest::SHA256.file(path).hexdigest
    }
  end

  def self.parse_archives(values)
    result = {}
    values.each do |value|
      group, kind, archive_path, receipt_path = value.split('|', 4)
      raise Failure, "invalid --group-archive argument #{value.inspect}" unless
        group && kind && archive_path && receipt_path && GROUP_ORDER.include?(group) &&
        %w[c s mixed].include?(kind)
      raise Failure, "duplicate #{kind} PROF archive for libc/#{group}" if
        (result[group] ||= {}).key?(kind)
      archive = File.realpath(archive_path)
      receipt = File.realpath(receipt_path)
      raise Failure, "PROF component archive is missing: #{archive}" unless File.file?(archive)
      raise Failure, "PROF component receipt is missing: #{receipt}" unless File.file?(receipt)
      result.fetch(group)[kind] = { 'archive' => archive, 'receipt' => receipt }
    end
    result
  end

  def self.archive_receipt_record(value, archive_path, found = [])
    case value
    when Hash
      path = value['path']
      if path && File.expand_path(path) == archive_path && value['sha256']
        found << { 'sha256' => value['sha256'], 'members' => value['members'] }
      end
      archive = value['archive']
      if archive.is_a?(String) && File.expand_path(archive) == archive_path &&
         value['archive_sha256']
        found << { 'sha256' => value['archive_sha256'], 'members' => value['members'] }
      end
      value.each_value { |child| archive_receipt_record(child, archive_path, found) }
    when Array
      value.each { |child| archive_receipt_record(child, archive_path, found) }
    end
    found
  end

  def self.read_archive_record(input, ar, expected_members, group, kind)
    archive = input.fetch('archive')
    receipt_path = input.fetch('receipt')
    receipt = JSON.parse(File.binread(receipt_path))
    matches = archive_receipt_record(receipt, archive)
    raise Failure, "receipt does not attest exactly one archive record: #{receipt_path}" unless
      matches.length == 1
    record = matches.fetch(0)
    validate_prof_receipt!(receipt, archive, group, kind)
    receipt_members = record.fetch('members')
    if receipt_members.nil? && receipt['archive_members'].is_a?(Array)
      receipt_members = receipt.fetch('archive_members')
    end
    raise Failure, "receipt has no ordered member list for #{archive}" unless
      receipt_members.is_a?(Array)
    raise Failure, "archive receipt path/hash mismatch: #{archive}" unless
      record.fetch('sha256') == Digest::SHA256.file(archive).hexdigest
    members, stderr, status = Open3.capture3(ar, 't', archive)
    raise Failure, "llvm-ar could not list #{archive}: #{stderr}" unless status.success?
    actual_members = members.lines.map(&:strip).reject(&:empty?)
    raise Failure, "archive has duplicate member names: #{archive}" unless
      actual_members.uniq == actual_members
    raise Failure, "receipt member list differs from archive bytes: #{archive}" unless
      receipt_members == actual_members
    raise Failure, "#{archive} members differ from archived PROF Makefile recipe" unless
      actual_members == expected_members
    { 'receipt' => receipt_path, 'receipt_sha256' => Digest::SHA256.file(receipt_path).hexdigest,
      'archive' => archive, 'archive_sha256' => record.fetch('sha256'),
      'members' => actual_members }
  end

  def self.read_special_object(path, receipt_path, mode, member_name)
    object = File.realpath(path)
    receipt = File.realpath(receipt_path)
    data = JSON.parse(File.binread(receipt))
    actual = data.dig('result', 'object')
    raise Failure, "special object receipt does not describe #{object}" unless
      actual && actual.fetch('path') == object &&
      actual.fetch('sha256') == Digest::SHA256.file(object).hexdigest
    raise Failure, "special object receipt has an unexpected mode: #{receipt}" unless
      data.fetch('mode') == mode
    if mode == 'gmon PROF runtime'
      symbols = data.dig('result', 'symbols') || {}
      raise Failure, 'PROF gmon runtime does not define the archived bare mcount symbol' unless
        symbols['mcount'] == 'T' && !symbols.key?('_mcount')
      raise Failure, 'PROF gmon runtime frame contract differs from archived gmon.c' unless
        data.dig('result', 'mcount_frame_contract') ==
          'link %a6; read saved A6 and caller return PC'
    end
    raise Failure, "invalid special object member name #{member_name.inspect}" unless
      member_name.match?(/\A[A-Za-z0-9_.+-]+\.o\z/)
    {
      'path' => object,
      'sha256' => actual.fetch('sha256'),
      'receipt' => receipt,
      'receipt_sha256' => Digest::SHA256.file(receipt).hexdigest,
      'mode' => mode,
      'output_member' => member_name
    }
  end

  def self.gmon_assembly_record(path, libc_root, manifest)
    receipt_path = File.realpath(path)
    data = JSON.parse(File.binread(receipt_path))
    expected_inputs = %w[
      next/gen/Makefile next/gen/gmon.c next/gen/gmon.h next/gen/gmon.ex
    ]
    original_inputs = data.fetch('original_inputs')
    raise Failure, 'gmon runtime receipt input set differs from archived recipe' unless
      original_inputs.keys.sort == expected_inputs.sort
    verified_inputs = expected_inputs.to_h do |relative|
      record = original_inputs.fetch(relative)
      source_path = File.realpath(record.fetch('path'))
      expected_path = File.realpath(File.join(libc_root, relative))
      raise Failure, "gmon runtime receipt names the wrong source #{relative}" unless
        source_path == expected_path
      source_sha = Digest::SHA256.file(source_path).hexdigest
      raise Failure, "gmon runtime source changed since receipt: #{relative}" unless
        source_sha == record.fetch('sha256')
      [relative, { 'path' => source_path, 'sha256' => source_sha }]
    end
    raise Failure, 'gmon runtime Makefile recipe hash differs from libc manifest' unless
      data.fetch('makefile_recipe_sha256') ==
        manifest.fetch('groups').fetch('next/gen').fetch(:sha256)
    raise Failure, 'gmon runtime is not the archived uninstrumented PROF variant' unless
      data.fetch('profile') == 'PROF runtime, intentionally uninstrumented' &&
      data.fetch('compile_flags_include_pg') == false
    raise Failure, 'gmon runtime recipe differs from archived gmon.ex path' unless
      data.fetch('historical_recipe') ==
        'cc -MD -O -S $(CFLAGS) -O ../gmon.c; ex - gmon.s < ../gmon.ex; as; ld -X -r'
    ex = data.fetch('gmon_ex')
    raise Failure, 'gmon.ex rewrite provenance differs from the archived recipe' unless
      File.realpath(ex.fetch('path')) == verified_inputs.fetch('next/gen/gmon.ex').fetch('path') &&
      ex.fetch('sha256') == verified_inputs.fetch('next/gen/gmon.ex').fetch('sha256') &&
      ex.fetch('replacement_count') == 2

    staged = data.fetch('staged_source')
    staged_path = File.realpath(staged.fetch('path'))
    raise Failure, 'staged PROF gmon.c differs from its adapter receipt' unless
      Digest::SHA256.file(staged_path).hexdigest == staged.fetch('output_sha256')
    adapter_receipt = File.realpath(staged.fetch('adapter_receipt'))
    raise Failure, 'staged gmon.c adapter receipt changed after compilation' unless
      Digest::SHA256.file(adapter_receipt).hexdigest == staged.fetch('adapter_receipt_sha256')

    assembly = data.fetch('assembly')
    raw_path = File.realpath(assembly.fetch('raw_path'))
    translated_path = File.realpath(assembly.fetch('translated_path'))
    raise Failure, 'raw gmon assembly changed since compile receipt' unless
      Digest::SHA256.file(raw_path).hexdigest == assembly.fetch('raw_sha256')
    raise Failure, 'gmon.ex translated assembly changed since compile receipt' unless
      Digest::SHA256.file(translated_path).hexdigest == assembly.fetch('translated_sha256')
    adapter = data.fetch('adapter')
    adapter_path = File.realpath(adapter.fetch('path'))
    raise Failure, 'gmon adapter helper changed since compile receipt' unless
      Digest::SHA256.file(adapter_path).hexdigest == adapter.fetch('sha256')

    {
      'path' => receipt_path,
      'sha256' => Digest::SHA256.file(receipt_path).hexdigest,
      'profile' => data.fetch('profile'),
      'historical_recipe' => data.fetch('historical_recipe'),
      'original_inputs' => verified_inputs,
      'staged_source' => staged.merge('path' => staged_path),
      'adapter_receipt' => {
        'path' => adapter_receipt,
        'sha256' => Digest::SHA256.file(adapter_receipt).hexdigest
      },
      'gmon_ex_replacements' => ex.fetch('replacement_count'),
      'assembly' => {
        'raw_path' => raw_path,
        'raw_sha256' => assembly.fetch('raw_sha256'),
        'translated_path' => translated_path,
        'translated_sha256' => assembly.fetch('translated_sha256')
      },
      'compiler' => data.fetch('compiler')
    }
  end

  def self.version_object(path, receipt_path, expected_script_sha)
    object = File.realpath(path)
    receipt = File.realpath(receipt_path)
    data = JSON.parse(File.binread(receipt))
    source = File.realpath(data.fetch('source_path'))
    raise Failure, 'libc_vers.c source hash differs from its vers_string receipt' unless
      Digest::SHA256.file(source).hexdigest == data.fetch('source_sha256')
    raise Failure, 'version receipt is not for the original libc version command' unless
      data.fetch('command') == 'vers_string -l libc' && data.fetch('project') == 'libc-34.1'
    script = File.realpath(data.fetch('script_path'))
    raise Failure, 'version receipt script hash differs from the pinned libc recipe' unless
      data.fetch('script_sha256') == expected_script_sha &&
      Digest::SHA256.file(script).hexdigest == expected_script_sha
    {
      'path' => object,
      'sha256' => Digest::SHA256.file(object).hexdigest,
      'receipt' => receipt,
      'receipt_sha256' => Digest::SHA256.file(receipt).hexdigest,
      'source' => source,
      'source_sha256' => data.fetch('source_sha256'),
      'script_path' => script,
      'script_sha256' => data.fetch('script_sha256')
    }
  end

  def self.stage_object!(data, member, group, kind, source_member, output_dir,
                         owners, records, collisions)
    raise Failure, "unsafe PROF pool member name #{member.inspect}" unless
      member.match?(/\A[A-Za-z0-9_.+-]+\.o\z/)
    previous = record_member!(owners, group, member)
    object_hash = Digest::SHA256.hexdigest(data)
    if previous
      collisions << {
        'member' => member, 'replaced_group' => previous,
        'winning_group' => group, 'sha256' => object_hash
      }
    end
    File.binwrite(File.join(output_dir, member), data)
    records << {
      'group' => group, 'kind' => kind, 'source_member' => source_member,
      'output_member' => member, 'sha256' => object_hash,
      'overwrote_group' => previous
    }
  end

  def self.extract_members!(ar, archive_record, group, kind, output_dir,
                            owners, records, collisions)
    archive = archive_record.fetch('archive')
    archive_record.fetch('members').each do |member|
      data, stderr, status = Open3.capture3(ar, 'p', archive, member)
      raise Failure, "llvm-ar could not extract #{archive}(#{member}): #{stderr}" unless
        status.success?
      object_name = kind == 'c' ? member.sub(/\.c\.obj\z/, '.o') : member
      raise Failure, "unexpected C PROF archive member suffix #{member}" if
        kind == 'c' && object_name == member
      stage_object!(data, object_name, group, kind, member, output_dir,
                    owners, records, collisions)
    end
  end

  def self.build!(options)
    source_root = File.realpath(options.fetch(:source_root))
    libc_root = File.realpath(options.fetch(:libc_root))
    manifest_path = File.realpath(options.fetch(:manifest))
    output_dir = File.expand_path(options.fetch(:output_dir))
    receipt_path = File.expand_path(options.fetch(:receipt))
    ar = File.realpath(options.fetch(:ar))
    manifest = parse_manifest(manifest_path)

    # Reuse the STD builder's complete Makefile expansion/hash gate. PROF
    # member selection below applies only the archived genlib_p omission and
    # the special next/gen gmon.o recipe.
    StaticLibcBuild.verify_manifest(source_root, libc_root, manifest_path)
    archives = parse_archives(options.fetch(:group_archives))
    expected_map = manifest.fetch('groups').to_h do |group, record|
      [group, expected_kinds(group, record)]
    end
    raise Failure, 'PROF archive map does not cover every archived libc group' unless
      archives.keys.sort == GROUP_ORDER.sort
    expected_map.each do |group, expected_kinds|
      actual_kinds = archives.fetch(group).keys
      raise Failure, "libc/#{group} PROF archive kinds differ from recipe" unless
        actual_kinds.sort == expected_kinds.sort
    end

    gmon = read_special_object(options.fetch(:gmon_object),
      options.fetch(:gmon_receipt), 'gmon PROF runtime', 'gmon.o')
    gmon_assembly = gmon_assembly_record(options.fetch(:gmon_assembly_receipt),
                                         libc_root, manifest)
    version = version_object(options.fetch(:version_object),
      options.fetch(:version_receipt),
      manifest.fetch('tool_sources').fetch(
        'sgcmds-18/usr.bin/vers_string/vers_string.csh'))
    gmon_name = 'gmon.o'
    next_gen_sources = manifest.fetch('groups').fetch('next/gen').fetch(:cfiles)
    raise Failure, 'archived next/gen CFILES no longer places gmon.c after get_end.c' unless
      next_gen_sources.index('gmon.c') == next_gen_sources.index('get_end.c') + 1

    owners = {}
    member_records = []
    archive_records = []
    collisions = []
    gmon_inserted = false
    validated_archives = []
    GROUP_ORDER.each do |group|
      record = manifest.fetch('groups').fetch(group)
      expected_map.fetch(group).each do |kind|
        input = archives.fetch(group).fetch(kind)
        expected = expected_members(group, kind, record)
        archive_record = read_archive_record(input, ar, expected, group, kind)
        archive_records << archive_record.merge('group' => group, 'kind' => kind)
        validated_archives << [group, kind, archive_record]
      end
    end

    validate_output_paths!(source_root, libc_root, output_dir, receipt_path)
    FileUtils.mkdir_p(output_dir)
    Dir.glob(File.join(output_dir, '*.o')).each { |path| FileUtils.rm_f(path) }
    validated_archives.each do |group, kind, archive_record|
      if group == 'next/gen' && kind == 'c'
        archive_record.fetch('members').each do |member|
          data, stderr, status = Open3.capture3(ar, 'p', archive_record.fetch('archive'), member)
          raise Failure, "llvm-ar could not extract #{member}: #{stderr}" unless status.success?
          stage_object!(data, member.sub(/\.c\.obj\z/, '.o'), group, kind,
            member, output_dir, owners, member_records, collisions)
          if member == 'get_end.c.obj'
            stage_object!(File.binread(gmon.fetch('path')), gmon_name,
              group, 'unprofiled-runtime', 'gmon.ex(profiled-entry object)',
              output_dir, owners, member_records, collisions)
            gmon_inserted = true
          end
        end
      else
        extract_members!(ar, archive_record, group, kind, output_dir,
          owners, member_records, collisions)
      end
    end
    raise Failure, 'next/gen PROF pool omitted the separately built gmon.o member' unless
      gmon_inserted
    raise Failure, 'libc_vers.o collides with an archived PROF member' if owners.key?('libc_vers.o')
    FileUtils.cp(version.fetch('path'), File.join(output_dir, 'libc_vers.o'))
    version_record = {
      'source' => 'libc_vers.o', 'sha256' => version.fetch('sha256'),
      'receipt' => version.fetch('receipt'),
      'receipt_sha256' => version.fetch('receipt_sha256'),
      'source_path' => version.fetch('source'),
      'source_sha256' => version.fetch('source_sha256'),
      'script_path' => version.fetch('script_path'),
      'script_sha256' => version.fetch('script_sha256')
    }
    profile_link = File.join(File.dirname(output_dir), 'profile_obj')
    if File.exist?(profile_link) || File.symlink?(profile_link)
      raise Failure, "refusing to replace non-symlink profile_obj: #{profile_link}" unless
        File.symlink?(profile_link)
      FileUtils.rm_f(profile_link)
    end
    File.symlink(File.basename(output_dir), profile_link)

    output_members = Dir.children(output_dir).select { |name| name.end_with?('.o') }.sort
    output_hashes = output_members.to_h do |name|
      [name, Digest::SHA256.file(File.join(output_dir, name)).hexdigest]
    end
    expected_count = owners.length + 1
    raise Failure, "PROF pool object count mismatch: #{output_members.length} vs #{expected_count}" unless
      output_members.length == expected_count

    receipt = {
      'format' => 'NeXT libc-34.1 PROF_OBJS pool receipt v1',
      'scope' => 'source-derived original PROF_OBJS extraction pool; no combined libc_p.a',
      'source_root' => source_root,
      'libc_root' => libc_root,
      'profile' => 'PROF',
      'historical_group_order' => GROUP_ORDER,
      'makefile_manifest' => {
        'path' => manifest_path,
        'sha256' => manifest.fetch('sha256'),
        'root_makefile_sha256' => manifest.fetch('root_sha256'),
        'group_makefile_sha256' => manifest.fetch('groups').transform_values { |item| item.fetch(:sha256) }
      },
      'recipe_contract' => {
        'root_makefile' => File.join(libc_root, 'Makefile'),
        'root_subdir_order' => GROUP_ORDER,
        'pool_recipe' => 'SHLIB PROF STD target unarchives each group archive into PROF_OBJS in SUBDIR order; profile_ofiles then copies libc_vers.o',
        'genlib_p_omission' => 'debug_malloc.o is removed before lorder|tsort and is therefore absent from gen PROF archive',
        'next_gen_gmon' => 'gmon.o is built uninstrumented through the archived gmon.ex rule and remains in the next/gen PROF archive; inserted at its CFILES position'
      },
      'archives' => archive_records,
      'unprofiled_runtime_object' => gmon,
      'unprofiled_runtime_recipe' => gmon_assembly,
      'profile_object_link' => {
        'path' => profile_link,
        'target' => File.basename(output_dir)
      },
      'version_object' => version_record,
      'objects' => member_records,
      'basename_overwrites' => collisions,
      'final_objects' => output_hashes,
      'object_count' => output_members.length,
      'tools' => {
        'llvm_ar' => { 'path' => ar, 'sha256' => Digest::SHA256.file(ar).hexdigest }
      }
    }
    File.write(receipt_path, JSON.pretty_generate(receipt) + "\n")
    puts "Built original libc PROF_OBJS pool: objects=#{output_members.length} overwrites=#{collisions.length}"
    puts "Receipt: #{receipt_path}"
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    options = { group_archives: [] }
    OptionParser.new do |parser|
      parser.banner = 'build-libc-prof-pool.rb --source-root DIR --libc-root DIR --manifest FILE --output-dir DIR --receipt FILE [options]'
      parser.on('--source-root DIR') { |value| options[:source_root] = value }
      parser.on('--libc-root DIR') { |value| options[:libc_root] = value }
      parser.on('--manifest FILE') { |value| options[:manifest] = value }
      parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
      parser.on('--receipt FILE') { |value| options[:receipt] = value }
      parser.on('--ar FILE') { |value| options[:ar] = value }
      parser.on('--group-archive GROUP|KIND|ARCHIVE|RECEIPT') do |value|
        options[:group_archives] << value
      end
      parser.on('--gmon-object FILE') { |value| options[:gmon_object] = value }
      parser.on('--gmon-receipt FILE') { |value| options[:gmon_receipt] = value }
      parser.on('--gmon-assembly-receipt FILE') do |value|
        options[:gmon_assembly_receipt] = value
      end
      parser.on('--version-object FILE') { |value| options[:version_object] = value }
      parser.on('--version-receipt FILE') { |value| options[:version_receipt] = value }
    end.parse!
    abort 'unexpected arguments' unless ARGV.empty?
    required = %i[source_root libc_root manifest output_dir receipt ar gmon_object
                  gmon_receipt gmon_assembly_receipt version_object version_receipt]
    missing = required.reject { |key| options[key] }
    abort "missing required options: #{missing.join(', ')}" unless missing.empty?
    LibcProfPool.build!(options)
  rescue StandardError => error
    warn "original libc PROF pool build failed: #{error.message}"
    exit 1
  end
end
