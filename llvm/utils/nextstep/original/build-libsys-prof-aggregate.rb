#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Reconstruct the archived ordered libsys-44.5 PROF archive in an output tree.

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'tmpdir'

require_relative 'build-libc-static'
require_relative 'build-libc-prof-pool'

module LibsysProfAggregate
  class Failure < StandardError; end

  MANIFEST_FORMAT = 'NeXT original libsys PROF aggregate manifest v1'.freeze
  PROJECT_ORDER = %w[libc libm libsound libobjc libstreams libdb librld].freeze
  PROJECT_SOURCES = %w[pool archive pool archive pool archive pool].freeze
  PROJECT_COMPONENTS = %w[libc libm sound objc streams db rld].freeze
  OBJECT_COUNTS = [546, 31, 9, 18, 10, 12, 17].freeze
  OUTPUT_ROOT = '/mnt/build/llvm'.freeze
  ALIAS_MEMBER_PREFIX = 'INDR'.freeze

  def self.inside?(path, parent)
    path == parent || path.start_with?(parent + File::SEPARATOR)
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

  def self.safe_file!(path, label)
    reject_symlink_components!(path, label)
    real = File.realpath(path)
    raise Failure, "#{label} is not a regular file: #{path}" unless File.file?(real)
    real
  rescue Errno::ENOENT => error
    raise Failure, "missing #{label}: #{error.message}"
  end

  def self.safe_directory!(path, label)
    reject_symlink_components!(path, label)
    real = File.realpath(path)
    raise Failure, "#{label} is not a directory: #{path}" unless File.directory?(real)
    real
  rescue Errno::ENOENT => error
    raise Failure, "missing #{label}: #{error.message}"
  end

  def self.safe_build_file!(path, build_root, label)
    real = safe_file!(path, label)
    root = File.realpath(build_root)
    raise Failure, "#{label} is outside its component build tree: #{real}" unless
      inside?(real, root) && real != root
    real
  end

  def self.safe_build_directory!(path, build_root, label)
    real = safe_directory!(path, label)
    root = File.realpath(build_root)
    raise Failure, "#{label} is outside its component build tree: #{real}" unless
      inside?(real, root) && real != root
    real
  end

  def self.safe_tool!(path, label)
    invocation = File.expand_path(path)
    reject_symlink_components!(File.dirname(invocation), label)
    raise Failure, "missing #{label}: #{invocation}" unless
      File.file?(invocation) || File.symlink?(invocation)
    real = File.realpath(invocation)
    safe_file!(real, label)
    output_root = File.realpath(OUTPUT_ROOT)
    raise Failure, "#{label} resolves outside #{output_root}: #{real}" unless
      inside?(real, output_root) && real != output_root
    raise Failure, "#{label} is not executable: #{invocation}" unless
      File.executable?(real)
    invocation
  rescue Errno::ENOENT => error
    raise Failure, "missing #{label}: #{error.message}"
  end

  def self.require_profile_flag!(flags, label)
    normalized = flags.is_a?(String) ? flags.split : Array(flags)
    raise Failure, "#{label} does not record the original -pg profile flag" unless
      normalized.include?('-pg')
    normalized
  end

  def self.validate_pool_profile_sets!(receipt, project, expected_count)
    members = receipt.fetch('members')
    raise Failure, "#{project} PROF receipt member count is inconsistent" unless
      receipt.fetch('member_count') == expected_count && members.length == expected_count
    names = members.map { |record| record.fetch('member') }
    raise Failure, "#{project} PROF receipt has duplicate members" unless
      names.uniq == names

    profiled = receipt.fetch('profiled_code_members')
    data_only = receipt.fetch('data_only_members')
    actual_profiled = members.select { |record| record.fetch('profiled_code') }
      .map { |record| record.fetch('member') }
    actual_data_only = members.reject { |record| record.fetch('profiled_code') }
      .map { |record| record.fetch('member') }
    raise Failure, "#{project} PROF code-member summary differs from member evidence" unless
      profiled.sort == actual_profiled.sort
    raise Failure, "#{project} PROF data-only summary differs from member evidence" unless
      data_only.sort == actual_data_only.sort
    raise Failure, "#{project} PROF member summaries overlap" unless
      (profiled & data_only).empty? && profiled.length + data_only.length == expected_count

    members.each do |record|
      has_mcount = if record.key?('mcount_undefined')
                     record.fetch('mcount_undefined')
                   elsif record.fetch('symbol_names', nil).is_a?(Array)
                     record.fetch('symbol_names').include?('mcount')
                   else
                     raise Failure, "#{project} member lacks mcount symbol evidence: #{record.fetch('member')}"
                   end
      if record.fetch('profiled_code')
        unless has_mcount && record.fetch('mcount_relocation_count').positive?
          raise Failure, "#{project} profiled member lacks mcount evidence: #{record.fetch('member')}"
        end
      else
        if record.fetch('defined_function_symbol_count', 0).positive? || has_mcount ||
           record.fetch('mcount_relocation_count').positive?
          raise Failure, "#{project} data-only member contains profiled code: #{record.fetch('member')}"
        end
      end
    end
    members
  rescue KeyError => error
    raise Failure, "invalid #{project} PROF member evidence: #{error.message}"
  end

  def self.expected_manifest_sources(manifest_path, group)
    rows = File.readlines(manifest_path, chomp: true).filter_map do |line|
      fields = line.split('|', -1)
      fields if fields[0] == 'source' && fields[1] == group
    end
    raise Failure, "component manifest has no pinned source rows for #{group}" if rows.empty?
    rows.to_h do |fields|
      [fields[2], {'language' => fields[3], 'sha256' => fields[4]}]
    end
  end

  def self.sha256(path)
    Digest::SHA256.file(path).hexdigest
  end

  def self.load_manifest(path)
    manifest_path = safe_file!(path, 'aggregate manifest')
    parsed = {
      'path' => manifest_path,
      'sha256' => sha256(manifest_path),
      'format' => nil,
      'recipe' => nil,
      'ind_list' => nil,
      'indr_source' => nil,
      'component_manifests' => {},
      'projects' => []
    }
    File.readlines(manifest_path, chomp: true).each_with_index do |line, index|
      next if line.empty? || line.start_with?('#')

      fields = line.split('|', -1)
      case fields[0]
      when 'format'
        raise Failure, 'duplicate aggregate manifest format row' if parsed['format']
        raise Failure, "invalid aggregate manifest format at line #{index + 1}" unless
          fields.length == 2 && fields[1] == MANIFEST_FORMAT
        parsed['format'] = fields[1]
      when 'recipe', 'indr-source'
        raise Failure, "malformed #{fields[0]} row at line #{index + 1}" unless
          fields.length == 3 && valid_relative_path?(fields[1]) && valid_sha256?(fields[2])
        key = fields[0] == 'recipe' ? 'recipe' : 'indr_source'
        raise Failure, "duplicate #{fields[0]} row" if parsed[key]
        parsed[key] = {'path' => fields[1], 'sha256' => fields[2]}
      when 'ind-list'
        raise Failure, "malformed ind-list row at line #{index + 1}" unless
          fields.length == 4 && valid_relative_path?(fields[1]) &&
          valid_sha256?(fields[2]) && fields[3].match?(/\A[1-9][0-9]*\z/)
        raise Failure, 'duplicate ind-list row' if parsed['ind_list']
        parsed['ind_list'] = {'path' => fields[1], 'sha256' => fields[2],
                              'count' => fields[3].to_i}
      when 'component-manifest'
        raise Failure, "malformed component-manifest row at line #{index + 1}" unless
          fields.length == 4 && fields[1].match?(/\A[a-z][a-z0-9-]*\z/) &&
          valid_relative_path?(fields[2]) && valid_sha256?(fields[3])
        raise Failure, "duplicate component manifest #{fields[1]}" if
          parsed['component_manifests'].key?(fields[1])
        parsed['component_manifests'][fields[1]] = {
          'path' => fields[2], 'sha256' => fields[3]
        }
      when 'project'
        raise Failure, "malformed project row at line #{index + 1}" unless
          fields.length == 5 && fields[1].match?(/\A[a-z]+\z/) &&
          fields[2].match?(/\A[1-9][0-9]*\z/) &&
          %w[pool archive].include?(fields[3]) && fields[4].match?(/\A[a-z]+\z/)
        parsed['projects'] << {
          'name' => fields[1], 'member_count' => fields[2].to_i,
          'input_kind' => fields[3], 'component' => fields[4]
        }
      else
        raise Failure, "unknown aggregate manifest row at line #{index + 1}"
      end
    end

    raise Failure, 'aggregate manifest is missing its format/recipe/IND_LIST rows' unless
      parsed['format'] && parsed['recipe'] && parsed['ind_list'] && parsed['indr_source']
    raise Failure, 'aggregate component manifest set is incomplete' unless
      parsed['component_manifests'].keys.sort == %w[existing libc rld sound-streams]
    raise Failure, 'aggregate project order differs from the archived libsys Makefile' unless
      parsed['projects'].map { |project| project.fetch('name') } == PROJECT_ORDER
    raise Failure, 'aggregate project source mapping differs from the maintained targets' unless
      parsed['projects'].map { |project| project.fetch('input_kind') } == PROJECT_SOURCES &&
      parsed['projects'].map { |project| project.fetch('component') } == PROJECT_COMPONENTS
    raise Failure, 'aggregate profile member counts differ from the reviewed component recipes' unless
      parsed['projects'].map { |project| project.fetch('member_count') } == OBJECT_COUNTS
    raise Failure, 'aggregate manifest must pin the original 219-name IND_LIST' unless
      parsed['ind_list'].fetch('count') == 219
    parsed['ind_list_count'] = parsed['ind_list'].fetch('count')
    parsed
  rescue Errno::ENOENT => error
    raise Failure, "could not read aggregate manifest: #{error.message}"
  end

  def self.valid_relative_path?(path)
    path && !path.empty? && !Pathname.new(path).absolute? &&
      path.split(File::SEPARATOR).none? { |part| part.empty? || part == '.' || part == '..' }
  end
  private_class_method :valid_relative_path?

  def self.valid_sha256?(value)
    value && value.match?(/\A[0-9a-f]{64}\z/)
  end
  private_class_method :valid_sha256?

  def self.validate_pinned_inputs!(manifest, archive_root, component_manifest_root)
    archive_root = safe_directory!(archive_root, 'original archive root')
    component_manifest_root = safe_directory!(component_manifest_root,
      'component manifest root')
    %w[recipe ind_list indr_source].each do |key|
      record = manifest.fetch(key)
      path = safe_file!(File.join(archive_root, record.fetch('path')), key)
      raise Failure, "pinned #{key} hash changed: #{record.fetch('path')}" unless
        sha256(path) == record.fetch('sha256')
    end
    component_paths = manifest.fetch('component_manifests').to_h do |key, record|
      path = safe_file!(File.join(component_manifest_root, record.fetch('path')),
        "#{key} component manifest")
      raise Failure, "pinned #{key} component manifest changed" unless
        sha256(path) == record.fetch('sha256')
      [key, path]
    end
    [archive_root, component_manifest_root, component_paths]
  end

  def self.validate_recipe_contract!(archive_root, manifest)
    makefile = File.join(archive_root, manifest.fetch('recipe').fetch('path'))
    source = File.binread(makefile)
    project_line = source.lines.find { |line| line.match?(/^PROJDIRS\s*=/) }
    raise Failure, 'archived PROJDIRS line is missing or not unique' unless
      source.lines.count { |line| line.match?(/^PROJDIRS\s*=/) } == 1 && project_line
    projects = project_line.sub(/^PROJDIRS\s*=\s*/, '').split
    raise Failure, 'archived PROJDIRS order differs from the original profile recipe' unless
      projects == PROJECT_ORDER
    profile_start = source.index(/^profile:\s*$/)
    raise Failure, 'archived profile target is missing' unless profile_start
    profile_body = source.byteslice(profile_start, source.bytesize - profile_start)
    required_lines = [
      'rm -f libsys_p_INDR.a libsys_p.a',
      'ar cq libsys_p_INDR.a $$i/profile_obj/*.o',
      'indr libc/IND_LIST libsys_p_INDR.a libsys_p.a',
      'ranlib libsys_p.a'
    ]
    required_lines.each do |line|
      raise Failure, "archived profile recipe no longer contains #{line.inspect}" unless
        profile_body.include?(line)
    end
    true
  end

  def self.parse_ind_list(bytes)
    names = bytes.to_s.b.lines(chomp: true)
    raise Failure, 'original IND_LIST contains no aliases' if names.empty?
    invalid = names.reject { |name| name.match?(/\A_[A-Za-z0-9_]+\z/) }
    raise Failure, "original IND_LIST contains invalid names: #{invalid.inspect}" unless
      invalid.empty?
    raise Failure, 'original IND_LIST is not unique and sorted' unless
      names == names.uniq.sort
    names
  end

  def self.ordered_project_members(project_members)
    unless project_members.keys == PROJECT_ORDER
      raise Failure, 'project pool map does not follow the archived libsys order'
    end
    PROJECT_ORDER.flat_map do |project|
      members = project_members.fetch(project)
      raise Failure, "duplicate pool member inside #{project}" unless members.uniq == members
      members.sort_by(&:b).map do |member|
        unless member.is_a?(String) && member == File.basename(member) &&
               member.match?(/\A[A-Za-z0-9_+.-]+\.o\z/)
          raise Failure, "invalid profile_obj basename for #{project}: #{member.inspect}"
        end
        [project, member]
      end
    end
  end

  def self.rld_pool_member(member)
    unless member.is_a?(String) && member == File.basename(member) &&
           member.match?(/\A[A-Za-z0-9_+.-]+\.(?:c|s)\.obj\z|\A[A-Za-z0-9_+.-]+\.o\z/)
      raise Failure, "invalid profile pool member name: #{member.inspect}"
    end
    member.sub(/\.(?:c|s)\.obj\z/, '.o')
  end

  def self.expected_final_members(project_members, aliases)
    aliases.each_with_index.map do |_name, index|
      format('%s%05d.o', ALIAS_MEMBER_PREFIX, index)
    end + project_members.map { |_project, member| member }
  end

  def self.translate_object(bytes, aliases)
    MachOIndr.translate(bytes, aliases)
  rescue MachOIndr::Failure => error
    raise Failure, "historical indr object translation failed: #{error.message}"
  end

  def self.validate_output_paths!(build_root, output_dir, input_archive, archive,
                                  receipt, forbidden_inputs)
    [build_root, output_dir, input_archive, archive, receipt].each do |path|
      raise Failure, "output path must be absolute: #{path}" unless
        Pathname.new(path).absolute?
      reject_symlink_components!(path, 'aggregate output')
    end
    build = File.realpath(build_root)
    output = File.expand_path(output_dir)
    raise Failure, "aggregate output must be below #{build}" unless
      inside?(output, build) && output != build
    allowed = File.realpath(OUTPUT_ROOT)
    raise Failure, "build root must be below #{allowed}" unless inside?(build, allowed)
    raise Failure, 'aggregate output directory overlaps the build root' if
      inside?(build, output)
    [input_archive, archive, receipt].each do |path|
      expanded = File.expand_path(path)
      raise Failure, "aggregate output is outside its output directory: #{expanded}" unless
        inside?(expanded, output)
    end
    raise Failure, 'aggregate archive/receipt paths overlap' if
      [input_archive, archive, receipt].combination(2).any? do |left, right|
        left = File.expand_path(left)
        right = File.expand_path(right)
        left == right || inside?(left, right) || inside?(right, left)
      end
    [input_archive, archive, receipt].each do |path|
      expanded = File.expand_path(path)
      if File.exist?(expanded)
        stat = File.lstat(expanded)
        raise Failure, "aggregate output is not a regular file: #{expanded}" unless stat.file?
        raise Failure, "aggregate output has multiple hard links: #{expanded}" unless stat.nlink == 1
      end
    end
    forbidden_inputs.each do |input|
      reject_symlink_components!(input, 'aggregate input')
      resolved = File.realpath(input)
      if inside?(output, resolved) || inside?(resolved, output)
        raise Failure, "aggregate output overlaps input: #{resolved}"
      end
    end
    true
  rescue Errno::ENOENT => error
    raise Failure, "cannot resolve aggregate output/input path: #{error.message}"
  end

  def self.read_json(path, label)
    JSON.parse(File.binread(safe_file!(path, label)))
  rescue JSON::ParserError => error
    raise Failure, "invalid #{label}: #{error.message}"
  end

  def self.validate_manifest_reference!(receipt, manifest_path, expected_sha, label)
    actual = receipt['manifest_sha256'] || receipt.dig('recipe', 'manifest_sha256') ||
      receipt.dig('makefile_manifest', 'sha256')
    raise Failure, "#{label} receipt does not bind the pinned component manifest" unless
      actual == expected_sha && sha256(manifest_path) == expected_sha
  end

  def self.tool_record(path, label)
    tool = safe_tool!(path, label)
    real = File.realpath(tool)
    stdout, stderr, status = Open3.capture3({'LC_ALL' => 'C'}, tool, '--version')
    raise Failure, "could not query #{label}: #{stderr}#{stdout}" unless status.success?
    {'path' => real, 'sha256' => sha256(real), 'version' => stdout.lines.first.to_s.strip}
  end

  def self.run_tool(command, purpose, binary: false)
    stdout, stderr, status = Open3.capture3({'LC_ALL' => 'C'}, *command)
    raise Failure, "#{purpose} failed: #{stderr}#{stdout}" unless status.success?
    binary ? stdout.b : [stdout, stderr]
  end

  def self.archive_members(ar, archive)
    stdout, = run_tool([ar, 't', archive], "list archive #{archive}")
    stdout.lines.map(&:strip).reject(&:empty?)
  end

  def self.libc_pool_output_member(source_member)
    case source_member
    when /\A[A-Za-z0-9_.+-]+\.(?:c|s)\.obj\z/
      source_member.sub(/\.(?:c|s)\.obj\z/, '.o')
    when /\A[A-Za-z0-9_.+-]+\.o\z/
      source_member
    else
      raise Failure, "invalid libc PROF source archive member: #{source_member.inspect}"
    end
  end

  def self.validate_libc_pool_object_provenance!(receipt, archive_objects)
    objects = receipt.fetch('objects')
    archive_projection = archive_objects.map do |record|
      %w[group kind member sha256].map { |key| record.fetch(key) }
    end
    object_projection = objects.reject do |record|
      record.fetch('kind') == 'unprofiled-runtime'
    end.map do |record|
      %w[group kind].map { |key| record.fetch(key) } +
        [record.fetch('source_member'), record.fetch('sha256')]
    end
    raise Failure, 'libc pool object records differ from ordered PROF group archives' unless
      object_projection == archive_projection

    owners = {}
    final_objects = {}
    overwrites = []
    objects.each do |record|
      output_member = record.fetch('output_member')
      expected_output = if record.fetch('kind') == 'unprofiled-runtime'
                          record.fetch('source_member') == 'gmon.ex(profiled-entry object)' ?
                            'gmon.o' : nil
                        else
                          libc_pool_output_member(record.fetch('source_member'))
                        end
      raise Failure, "libc pool output name differs for #{record.fetch('source_member')}" unless
        output_member == expected_output

      previous_group = owners[output_member]
      raise Failure, "libc pool overwrite history differs for #{output_member}" unless
        record.fetch('overwrote_group') == previous_group
      if previous_group
        overwrites << {
          'member' => output_member,
          'replaced_group' => previous_group,
          'winning_group' => record.fetch('group'),
          'sha256' => record.fetch('sha256')
        }
      end
      owners[output_member] = record.fetch('group')
      final_objects[output_member] = record.fetch('sha256')
    end

    version_object = receipt.fetch('version_object')
    version_member = version_object.fetch('source')
    raise Failure, 'libc PROF version object member differs from the original recipe' unless
      version_member == 'libc_vers.o' && !owners.key?(version_member)
    final_objects[version_member] = version_object.fetch('sha256')

    raise Failure, 'libc final pool does not reflect ordered last-wins object records' unless
      final_objects == receipt.fetch('final_objects')
    raise Failure, 'libc basename-overwrite summary differs from ordered object records' unless
      overwrites == receipt.fetch('basename_overwrites')
    true
  rescue KeyError => error
    raise Failure, "invalid libc PROF object provenance: #{error.message}"
  end

  def self.validate_libc_prof_receipt!(receipt, receipt_path, manifest_path,
                                       build_root, ar)
    raise Failure, 'libc pool receipt is not for PROF objects' unless
      receipt.fetch('profile') == 'PROF'
    contract = receipt.fetch('recipe_contract')
    unless contract.fetch('pool_recipe').include?('SHLIB PROF') &&
           contract.fetch('pool_recipe').include?('STD')
      raise Failure, 'libc pool receipt does not identify the original PROF_OBJS recipe'
    end
    raise Failure, 'libc pool receipt lacks the reviewed uninstrumented gmon exception' unless
      contract.fetch('next_gen_gmon').include?('uninstrumented')

    libc_manifest = LibcProfPool.parse_manifest(manifest_path)
    expected_groups = LibcProfPool::GROUP_ORDER
    raise Failure, 'libc pool receipt historical group order differs from the manifest' unless
      receipt.fetch('historical_group_order') == expected_groups
    archives = receipt.fetch('archives')
    expected_archive_keys = expected_groups.flat_map do |group|
      LibcProfPool.expected_kinds(group, libc_manifest.fetch('groups').fetch(group)).map do |kind|
        [group, kind]
      end
    end
    actual_archive_keys = archives.map do |record|
      [record.fetch('group'), record.fetch('kind')]
    end
    raise Failure, 'libc PROF archive group/kind order differs from the original recipe' unless
      actual_archive_keys == expected_archive_keys

    archive_objects = []
    archives.each do |record|
      group = record.fetch('group')
      kind = record.fetch('kind')
      group_receipt_path = safe_build_file!(record.fetch('receipt'), build_root,
        "libc #{group} PROF group receipt")
      raise Failure, "libc #{group} group receipt checksum mismatch" unless
        sha256(group_receipt_path) == record.fetch('receipt_sha256')
      group_receipt = read_json(group_receipt_path, "libc #{group} PROF group receipt")
      if group_receipt['format'] == 'NeXT libc PROF C group archive receipt v1' &&
         group_receipt.dig('recipe', 'manifest_sha256') != sha256(manifest_path)
        raise Failure, "libc #{group} receipt is not the pinned PROF group recipe"
      end
      group_archive_path = safe_build_file!(record.fetch('archive'), build_root,
        "libc #{group} PROF group archive")
      expected_members = LibcProfPool.expected_members(group, kind,
        libc_manifest.fetch('groups').fetch(group))
      checked_archive = LibcProfPool.read_archive_record(
        {'archive' => group_archive_path, 'receipt' => group_receipt_path},
        ar, expected_members, group, kind)
      unless checked_archive.fetch('archive_sha256') == record.fetch('archive_sha256') &&
             checked_archive.fetch('receipt_sha256') == record.fetch('receipt_sha256') &&
             checked_archive.fetch('members') == record.fetch('members')
        raise Failure, "libc #{group} PROF archive pool receipt differs from its source receipt"
      end
      checked_archive.fetch('members').each do |member|
        bytes = run_tool([ar, 'p', group_archive_path, member],
          "extract libc #{group} PROF group member #{member}", binary: true)
        archive_objects << {
          'group' => group,
          'kind' => kind,
          'member' => member,
          'sha256' => Digest::SHA256.hexdigest(bytes)
        }
      end
    end

    validate_libc_pool_object_provenance!(receipt, archive_objects)
    final_objects = receipt.fetch('final_objects')

    version = receipt.fetch('version_object')
    version_receipt_path = safe_build_file!(version.fetch('receipt'), build_root,
      'libc PROF version object receipt')
    raise Failure, 'libc PROF version receipt checksum mismatch' unless
      sha256(version_receipt_path) == version.fetch('receipt_sha256')
    version_receipt = read_json(version_receipt_path, 'libc PROF version object receipt')
    version_source_path = safe_build_file!(version.fetch('source_path'), build_root,
      'libc PROF version source')
    raise Failure, 'libc PROF version source checksum mismatch' unless
      sha256(version_source_path) == version.fetch('source_sha256') &&
      version_receipt.fetch('source_path') == version_source_path &&
      version_receipt.fetch('source_sha256') == version.fetch('source_sha256')
    version_script_path = safe_file!(version.fetch('script_path'),
      'original libc version script')
    expected_script_sha = libc_manifest.fetch('tool_sources').fetch(
      'sgcmds-18/usr.bin/vers_string/vers_string.csh')
    unless version.fetch('script_sha256') == expected_script_sha &&
           version_receipt.fetch('script_path') == version_script_path &&
           version_receipt.fetch('script_sha256') == expected_script_sha &&
           sha256(version_script_path) == expected_script_sha &&
           version_receipt.fetch('format') == 'NeXT vers_string -l output receipt v1' &&
           version_receipt.fetch('command') == 'vers_string -l libc' &&
           version_receipt.fetch('project') == 'libc-34.1' &&
           final_objects.fetch('libc_vers.o') == version.fetch('sha256')
      raise Failure, 'libc PROF version object differs from the pinned vers_string recipe'
    end

    runtime = receipt.fetch('unprofiled_runtime_object')
    unless runtime.fetch('mode') == 'gmon PROF runtime' &&
           runtime.fetch('output_member') == 'gmon.o' &&
           final_objects.fetch('gmon.o') == runtime.fetch('sha256')
      raise Failure, 'libc pool receipt does not preserve the uninstrumented gmon PROF object'
    end
    runtime_path = safe_build_file!(runtime.fetch('path'), build_root,
      'libc uninstrumented gmon PROF object')
    raise Failure, 'libc uninstrumented gmon object checksum mismatch' unless
      sha256(runtime_path) == runtime.fetch('sha256')
    runtime_receipt = safe_build_file!(runtime.fetch('receipt'), build_root,
      'libc gmon PROF runtime receipt')
    raise Failure, 'libc gmon PROF runtime receipt checksum mismatch' unless
      sha256(runtime_receipt) == runtime.fetch('receipt_sha256')
    runtime_data = read_json(runtime_receipt, 'libc gmon PROF runtime receipt')
    raise Failure, 'libc gmon receipt does not declare the expected PROF runtime mode' unless
      runtime_data.fetch('format') == 'NeXT libc-34.1 profiling object gate v1' &&
      runtime_data.fetch('mode') == runtime.fetch('mode')
    true
  rescue LibcProfPool::Failure => error
    raise Failure, "invalid libc PROF group archive evidence: #{error.message}"
  rescue KeyError => error
    raise Failure, "invalid libc PROF pool evidence: #{error.message}"
  end

  def self.validate_existing_profile_evidence!(receipt, project, manifest_path,
                                               build_root)
    group = {'libm' => 'libm', 'libobjc' => 'objc', 'libdb' => 'db'}.fetch(project)
    project_row = File.readlines(manifest_path, chomp: true).map do |line|
      line.split('|', -1)
    end.find { |fields| fields[0] == 'project' && fields[1] == group }
    raise Failure, "#{project} component manifest lacks its project recipe" unless project_row
    expected_archive_name = project_row.fetch(3)
    expected_version_flag = project_row.fetch(4)
    expected_profile_flags = project_row.fetch(5)
    recipe = receipt.fetch('recipe')
    raise Failure, "#{project} PROF flags differ from its pinned recipe" unless
      recipe.fetch('profile_flags') == expected_profile_flags
    require_profile_flag!(recipe.fetch('profile_flags'), "#{project} PROF recipe")
    raise Failure, "#{project} generated version flags differ from its pinned recipe" unless
      recipe.fetch('version_flags') == expected_version_flag &&
      receipt.dig('version', 'version_flags') == expected_version_flag &&
      receipt.dig('version', 'command') ==
        "vers_string #{expected_version_flag} #{expected_archive_name}"

    expected_sources = expected_manifest_sources(manifest_path, group)
    recipe_sources = recipe.fetch('sources').to_h do |record|
      [record.fetch('path'), record.fetch('sha256')]
    end
    expected_hashes = expected_sources.transform_values { |record| record.fetch('sha256') }
    raise Failure, "#{project} PROF source recipe differs from its pinned source manifest" unless
      recipe_sources == expected_hashes

    compile = receipt.fetch('compile')
    compile_path = safe_build_file!(compile.fetch('path'), build_root,
      "#{project} PROF compile command receipt")
    raise Failure, "#{project} PROF compile command receipt checksum mismatch" unless
      sha256(compile_path) == compile.fetch('sha256')
    commands = compile.fetch('commands')
    raise Failure, "#{project} PROF receipt has no compiler commands" if commands.empty?
    command_by_source = commands.group_by { |command| File.basename(command.fetch('source')) }

    archive_members = receipt.dig('archive', 'member_objects')
    raise Failure, "#{project} PROF receipt has no archive member provenance" unless
      archive_members.is_a?(Array)
    member_sources = archive_members.select do |record|
      %w[source assembly].include?(record.fetch('kind'))
    end
    actual_source_names = member_sources.map { |record| File.basename(record.fetch('source')) }
    raise Failure, "#{project} PROF archive membership differs from its source manifest" unless
      actual_source_names.sort == expected_sources.keys.map { |source| File.basename(source) }.sort
    version_source = receipt.dig('version', 'source')
    version_source_path = safe_build_file!(version_source.fetch('path'), build_root,
      "#{project} generated PROF version source")
    raise Failure, "#{project} generated version source checksum mismatch" unless
      sha256(version_source_path) == version_source.fetch('sha256')
    version_source_name = File.basename(version_source_path)
    expected_command_names = expected_sources.keys.map { |source| File.basename(source) } +
      [version_source_name]
    raise Failure, "#{project} PROF compiler command set differs from its source manifest" unless
      command_by_source.keys.sort == expected_command_names.sort

    member_sources.each do |record|
      source_name = File.basename(record.fetch('source'))
      expected = expected_sources.find { |path, _| File.basename(path) == source_name }&.last
      raise Failure, "#{project} PROF member has no pinned source: #{source_name}" unless expected
      if record.fetch('kind') == 'source'
        source_record = recipe.fetch('sources').find do |candidate|
          File.basename(candidate.fetch('path')) == source_name
        end
        raise Failure, "#{project} PROF source fingerprint mismatch: #{source_name}" unless
          source_record && source_record.fetch('sha256') == expected.fetch('sha256')
        source_commands = command_by_source.fetch(source_name, [])
        raise Failure, "#{project} PROF source has no compile command: #{source_name}" unless
          source_commands.length == 1
        require_profile_flag!(source_commands.first.fetch('flags'),
          "#{project} PROF compile command for #{source_name}")
      elsif record.fetch('instrumented')
        raise Failure, "#{project} PROF assembly member is unexpectedly instrumented: #{source_name}"
      end
      expected_pool_name = "#{File.basename(source_name, File.extname(source_name))}.o"
      raise Failure, "#{project} PROF member mapping changed for #{source_name}" unless
        record.fetch('profile_pool_member') == expected_pool_name
      raise Failure, "#{project} PROF member lacks instrumentation evidence: #{source_name}" unless
        record.key?('instrumented')
    end

    versions = archive_members.select { |record| record.fetch('kind') == 'version' }
    expected_version_member = "#{group}_vers.o"
    unless versions.length == 1 && versions.first.fetch('profile_pool_member') == expected_version_member &&
           !versions.first.fetch('instrumented')
      raise Failure, "#{project} PROF archive has unexpected version-object instrumentation evidence"
    end
    version_commands = command_by_source.fetch(version_source_name, [])
    raise Failure, "#{project} PROF version source must be compiled exactly once" unless
      version_commands.length == 1
    require_profile_flag!(version_commands.first.fetch('flags'),
      "#{project} PROF version command for #{version_source_name}")
    true
  rescue KeyError => error
    raise Failure, "invalid #{project} PROF recipe evidence: #{error.message}"
  end

  def self.collect_libc_pool(pool_dir, receipt_path, manifest_path, build_root,
                            ar, expected_count)
    root = safe_build_directory!(pool_dir, build_root, 'libc PROF object pool')
    receipt_path = safe_build_file!(receipt_path, build_root, 'libc PROF pool receipt')
    receipt = read_json(receipt_path, 'libc PROF pool receipt')
    raise Failure, 'unexpected libc PROF pool receipt format' unless
      receipt['format'] == 'NeXT libc-34.1 PROF_OBJS pool receipt v1'
    expected_manifest_sha = sha256(manifest_path)
    raise Failure, 'libc PROF receipt does not bind the original pool manifest' unless
      receipt.dig('makefile_manifest', 'sha256') == expected_manifest_sha
    validate_libc_prof_receipt!(receipt, receipt_path, manifest_path, build_root,
      ar)
    final_objects = receipt.fetch('final_objects')
    raise Failure, 'libc PROF final object count differs from the aggregate manifest' unless
      final_objects.length == expected_count && receipt.fetch('object_count') == expected_count
    names = final_objects.keys
    raise Failure, 'libc PROF pool contains a duplicate member name' unless names.uniq == names
    actual = Dir.children(root).sort
    raise Failure, 'libc PROF pool files differ from its receipt' unless actual == names.sort
    names.map do |name|
      unless name == File.basename(name) && name.match?(/\A[A-Za-z0-9_+.-]+\.o\z/)
        raise Failure, "invalid libc PROF member name: #{name.inspect}"
      end
      path = safe_file!(File.join(root, name), 'libc PROF pool object')
      raise Failure, "libc PROF pool object checksum mismatch: #{name}" unless
        sha256(path) == final_objects.fetch(name)
      {'project' => 'libc', 'member' => name, 'bytes' => File.binread(path),
       'sha256' => sha256(path), 'receipt_path' => File.realpath(receipt_path),
       'receipt_sha256' => sha256(receipt_path)}
    end
  rescue KeyError => error
    raise Failure, "invalid libc PROF pool receipt: #{error.message}"
  end

  def self.collect_existing_archive(project, archive_path, receipt_path,
                                    manifest_path, ar, build_root, expected_count)
    archive_path = safe_build_file!(archive_path, build_root, "#{project} PROF archive")
    receipt_path = safe_build_file!(receipt_path, build_root,
      "#{project} PROF archive receipt")
    receipt = read_json(receipt_path, "#{project} PROF archive receipt")
    expected_group = {'libm' => 'libm', 'libobjc' => 'objc', 'libdb' => 'db'}.fetch(project)
    raise Failure, "unexpected #{project} PROF archive receipt format/group" unless
      receipt['format'] == 'NeXT libsys existing PROF archive receipt v1' &&
      receipt['group'] == expected_group
    validate_manifest_reference!(receipt, manifest_path, sha256(manifest_path),
      "#{project} PROF archive")
    validate_existing_profile_evidence!(receipt, project, manifest_path, build_root)
    archive = receipt.fetch('archive')
    receipt_archive_path = safe_build_file!(archive.fetch('path'), build_root,
      "#{project} PROF receipt archive")
    raise Failure, "#{project} archive path differs from its receipt" unless
      receipt_archive_path == archive_path
    raise Failure, "#{project} archive checksum differs from its receipt" unless
      sha256(archive_path) == archive.fetch('sha256')
    actual_members = archive_members(ar, archive_path)
    raise Failure, "#{project} archive member order differs from its receipt" unless
      actual_members == archive.fetch('members')
    member_records = archive.fetch('member_objects')
    raise Failure, "#{project} archive object records differ from its members" unless
      member_records.map { |record| record.fetch('member') } == actual_members
    raise Failure, "#{project} PROF member count differs from the aggregate manifest" unless
      actual_members.length == expected_count
    pool_names = member_records.map { |record| record.fetch('profile_pool_member') }
    raise Failure, "#{project} profile_obj names are not unique within the project" unless
      pool_names.uniq == pool_names
    member_records.map do |record|
      member = record.fetch('member')
      pool_member = record.fetch('profile_pool_member')
      unless pool_member == File.basename(pool_member) &&
             pool_member.match?(/\A[A-Za-z0-9_+.-]+\.o\z/)
        raise Failure, "invalid #{project} profile_obj member: #{pool_member.inspect}"
      end
      bytes = run_tool([ar, 'p', archive_path, member],
        "extract #{project} archive member #{member}", binary: true)
      raise Failure, "#{project} archive member checksum mismatch: #{member}" unless
        Digest::SHA256.hexdigest(bytes) == record.fetch('sha256')
      {'project' => project, 'member' => pool_member, 'bytes' => bytes,
       'sha256' => Digest::SHA256.hexdigest(bytes),
       'archive_member' => member,
       'receipt_path' => File.realpath(receipt_path),
       'receipt_sha256' => sha256(receipt_path)}
    end
  rescue KeyError => error
    raise Failure, "invalid #{project} PROF archive receipt: #{error.message}"
  end

  def self.collect_pool_receipt(project, pool_dir, receipt_path, manifest_path,
                                expected_format, build_root, expected_count)
    root = safe_build_directory!(pool_dir, build_root, "#{project} PROF object pool")
    receipt_path = safe_build_file!(receipt_path, build_root, "#{project} PROF pool receipt")
    receipt = read_json(receipt_path, "#{project} PROF pool receipt")
    raise Failure, "unexpected #{project} PROF pool receipt format" unless
      receipt['format'] == expected_format
    validate_manifest_reference!(receipt, manifest_path, sha256(manifest_path),
      "#{project} PROF pool")
    validate_pool_recipe_manifest!(receipt, project, manifest_path)
    members = receipt.fetch('members')
    validate_pool_profile_sets!(receipt, project, expected_count)
    names = members.map { |record| record.fetch('member') }
    raise Failure, "#{project} PROF pool contains duplicate member names" unless
      names.uniq == names
    actual = Dir.children(root).sort - ['profile-pool-receipt.json']
    raise Failure, "#{project} PROF pool files differ from its receipt" unless
      actual == names.sort
    members.map do |record|
      name = record.fetch('member')
      unless name == File.basename(name) && name.match?(/\A[A-Za-z0-9_+.-]+\.o\z/)
        raise Failure, "invalid #{project} profile_obj member: #{name.inspect}"
      end
      path = safe_file!(File.join(root, name), "#{project} PROF pool object")
      receipt_path = safe_file!(record.fetch('path'), "#{project} PROF receipt object")
      raise Failure, "#{project} PROF object path differs from its receipt: #{name}" unless
        receipt_path == path
      expected_sha = record.fetch('pool_object_sha256')
      raise Failure, "#{project} pool object checksum mismatch: #{name}" unless
        sha256(path) == expected_sha
      {'project' => project, 'member' => name, 'bytes' => File.binread(path),
       'sha256' => expected_sha, 'source' => record['source'],
       'receipt_path' => File.realpath(receipt_path),
       'receipt_sha256' => sha256(receipt_path)}
    end
  rescue KeyError => error
    raise Failure, "invalid #{project} PROF pool receipt: #{error.message}"
  end

  def self.validate_pool_recipe_manifest!(receipt, project, manifest_path)
    if %w[sound streams].include?(project)
      manifest = JSON.parse(File.binread(manifest_path))
      recipe = manifest.fetch('projects').fetch(project)
      raise Failure, "#{project} pool receipt identifies the wrong project" unless
        receipt.fetch('project') == project
      profile_flags = recipe.fetch('profile_flags')
      raise Failure, "#{project} PROF flags differ from the pinned component recipe" unless
        receipt.dig('recipe_context', 'historical_profile_flags') == profile_flags
      require_profile_flag!(profile_flags, "#{project} PROF recipe")
      expected = recipe.fetch('members').map do |source|
        "#{File.basename(source, File.extname(source))}.o"
      end + [recipe.fetch('version_member')]
      expected_source_hashes = recipe.fetch('inputs').to_h do |record|
        [File.basename(record.fetch('path')), record.fetch('sha256')]
      end
      members = receipt.fetch('members')
      raise Failure, "#{project} profile_obj membership differs from its pinned recipe" unless
        members.map { |record| record.fetch('member') }.sort == expected.sort
      members.each do |record|
        source = File.basename(record.fetch('source'))
        next if record.fetch('member') == recipe.fetch('version_member')
        expected_sha = expected_source_hashes[source]
        raise Failure, "#{project} source fingerprint differs from its pinned recipe: #{source}" unless
          expected_sha && record.fetch('source_sha256') == expected_sha
      end
    elsif project == 'rld'
      rows = File.readlines(manifest_path, chomp: true).map { |line| line.split('|', -1) }
      profile_flags = rows.find { |fields| fields[0] == 'profile-flags' }&.fetch(1, '')&.split
      require_profile_flag!(profile_flags, 'RLD PROF recipe')
      raise Failure, 'RLD PROF flags differ from the pinned component recipe' unless
        receipt.dig('recipe', 'profile_flags') == profile_flags
      makefile = rows.find { |fields| fields[0] == 'recipe' }
      unless makefile && receipt.dig('recipe', 'makefile', 'sha256') == makefile.fetch(2)
        raise Failure, 'RLD PROF Makefile fingerprint differs from its pinned recipe'
      end
      expected_sources = rows.filter_map do |fields|
        next unless %w[source generated].include?(fields[0])
        [fields[1], fields[0] == 'source' ? fields[3] : nil]
      end
      expected_names = expected_sources.map do |source, _|
        "#{File.basename(source, File.extname(source))}.o"
      end
      members = receipt.fetch('members')
      raise Failure, 'RLD profile_obj membership differs from its pinned recipe' unless
        members.map { |record| record.fetch('member') }.sort == expected_names.sort
      expected_hashes = expected_sources.to_h do |source, hash|
        [File.basename(source), hash]
      end
      members.each do |record|
        source = File.basename(record.fetch('source'))
        next if source == 'ld_vers.c'
        raise Failure, "RLD source fingerprint differs from its pinned recipe: #{source}" unless
          expected_hashes[source] == record.fetch('source_sha256')
      end
    else
      raise Failure, "unsupported PROF pool project #{project}"
    end
    true
  rescue JSON::ParserError, KeyError => error
    raise Failure, "invalid #{project} PROF recipe evidence: #{error.message}"
  end

  def self.collect_inputs(options, manifest, component_paths, ar, component_build_root)
    existing_manifest = component_paths.fetch('existing')
    sound_manifest = component_paths.fetch('sound-streams')
    rld_manifest = component_paths.fetch('rld')
    libc_manifest = component_paths.fetch('libc')
    records = {}
    manifest.fetch('projects').each do |project|
      name = project.fetch('name')
      count = project.fetch('member_count')
      records[name] = case name
                      when 'libc'
                        collect_libc_pool(options.fetch(:libc_pool_dir),
                          options.fetch(:libc_receipt), libc_manifest,
                          options.fetch(:component_build_root), ar, count)
                      when 'libsound'
                        collect_pool_receipt('sound', options.fetch(:sound_pool_dir),
                          options.fetch(:sound_receipt), sound_manifest,
                          'NeXT libsys sound/streams PROF pool receipt v1', component_build_root, count)
                      when 'libstreams'
                        collect_pool_receipt('streams', options.fetch(:streams_pool_dir),
                          options.fetch(:streams_receipt), sound_manifest,
                          'NeXT libsys sound/streams PROF pool receipt v1', component_build_root, count)
                      when 'librld'
                        collect_pool_receipt('rld', options.fetch(:rld_pool_dir),
                          options.fetch(:rld_receipt), rld_manifest,
                          'NeXT libsys RLD PROF pool receipt v1', component_build_root, count)
                      when 'libm'
                        collect_existing_archive('libm', options.fetch(:libm_archive),
                          options.fetch(:libm_receipt), existing_manifest, ar, component_build_root, count)
                      when 'libobjc'
                        collect_existing_archive('libobjc', options.fetch(:objc_archive),
                          options.fetch(:objc_receipt), existing_manifest, ar, component_build_root, count)
                      when 'libdb'
                        collect_existing_archive('libdb', options.fetch(:db_archive),
                          options.fetch(:db_receipt), existing_manifest, ar, component_build_root, count)
                      else
                        raise Failure, "unsupported aggregate project: #{name}"
                      end
      raise Failure, "#{name} pool count differs from its manifest" unless records[name].length == count
    end
    records
  end

  def self.archive_project_objects(ar, archive_path, records, output_dir, temporary)
    object_paths = records.each_with_index.map do |record, index|
      directory = File.join(temporary, format('%05d', index))
      FileUtils.mkdir_p(directory)
      path = File.join(directory, record.fetch('member'))
      File.binwrite(path, record.fetch('bytes'))
      path
    end
    FileUtils.rm_f(archive_path)
    run_tool([ar, 'qc', archive_path, *object_paths], 'create ordered libsys_p_INDR.a')
    actual = archive_members(ar, archive_path)
    expected = records.map { |record| record.fetch('member') }
    raise Failure, 'libsys_p_INDR.a member order or duplicate basenames changed' unless
      actual == expected
    {'path' => archive_path, 'sha256' => sha256(archive_path), 'members' => actual}
  end

  def self.build_alias_object_list(aliases, alias_map, ordered, output_dir, temporary)
    alias_dir = File.join(temporary, 'aliases')
    FileUtils.mkdir_p(alias_dir)
    alias_paths = aliases.each_with_index.map do |name, index|
      path = File.join(alias_dir, format('%s%05d.o', ALIAS_MEMBER_PREFIX, index))
      File.binwrite(path, MachOIndr.alias_object(name, alias_map.fetch(name)))
      path
    end
    translated_dir = File.join(temporary, 'translated')
    FileUtils.mkdir_p(translated_dir)
    object_records = ordered.each_with_index.map do |record, index|
      directory = File.join(translated_dir, format('%05d', index))
      FileUtils.mkdir_p(directory)
      path = File.join(directory, record.fetch('member'))
      input_bytes = record.fetch('bytes')
      parsed_input = MachOIndr.parse(input_bytes)
      translation_mode = if parsed_input.symtab_offset.nil?
                           'no LC_SYMTAB; byte-preserved compatibility case'
                         else
                           'N_EXT symbol names translated per historical indr behavior'
                         end
      bytes = translate_object(input_bytes, alias_map)
      File.binwrite(path, bytes)
      {
        'project' => record.fetch('project'),
        'member' => record.fetch('member'),
        'archive_index' => aliases.length + index,
        'input_sha256' => record.fetch('sha256'),
        'translated_sha256' => Digest::SHA256.hexdigest(bytes),
        'input_archive_member' => record['archive_member'],
        'symbol_translation' => translation_mode,
        'component_receipt' => record.fetch('receipt_path'),
        'component_receipt_sha256' => record.fetch('receipt_sha256'),
        'path' => path
      }
    end
    [alias_paths, object_records]
  end

  def self.record_tool(path, label)
    tool_record(path, label)
  end

  def self.build!(options)
    manifest = load_manifest(options.fetch(:manifest))
    source_root = safe_directory!(options.fetch(:source_root), 'NeXTSrc root')
    archive_root = safe_directory!(options.fetch(:archive_root), 'original archive root')
    build_root = safe_directory!(options.fetch(:build_root), 'aggregate build root')
    component_build_root = safe_directory!(options.fetch(:component_build_root),
      'component build root')
    component_root = File.dirname(manifest.fetch('path'))
    archive_root, component_root, component_paths = validate_pinned_inputs!(
      manifest, archive_root, component_root)
    validate_recipe_contract!(archive_root, manifest)
    ind_list_path = File.join(archive_root, manifest.fetch('ind_list').fetch('path'))
    ind_list_bytes = File.binread(ind_list_path)
    aliases = parse_ind_list(ind_list_bytes)
    raise Failure, 'checked-in IND_LIST count differs from aggregate manifest' unless
      aliases.length == manifest.fetch('ind_list').fetch('count')

    output_dir = File.expand_path(options.fetch(:output_dir))
    input_archive = File.expand_path(options.fetch(:input_archive))
    archive = File.expand_path(options.fetch(:archive))
    receipt_path = File.expand_path(options.fetch(:receipt))
    ar = safe_tool!(options.fetch(:ar), 'llvm-ar')
    ranlib = safe_tool!(options.fetch(:ranlib), 'llvm-ranlib')

    input_dirs = %i[libc_pool_dir sound_pool_dir streams_pool_dir rld_pool_dir].map do |key|
      safe_directory!(options.fetch(key), "#{key.to_s.tr('_', ' ')}")
    end
    input_files = %i[libc_receipt sound_receipt streams_receipt rld_receipt
                     libm_archive libm_receipt objc_archive objc_receipt
                     db_archive db_receipt].map do |key|
      safe_file!(options.fetch(key), key.to_s.tr('_', ' '))
    end + component_paths.values + [manifest.fetch('path'), ind_list_path,
                                     File.join(archive_root, manifest.fetch('recipe').fetch('path')),
                                     File.join(archive_root, manifest.fetch('indr_source').fetch('path'))]
    validate_output_paths!(build_root, output_dir, input_archive, archive,
      receipt_path, input_dirs + input_files + [source_root, archive_root])
    tool_ar = record_tool(ar, 'llvm-ar')
    tool_ranlib = record_tool(ranlib, 'llvm-ranlib')
    input_records = collect_inputs(options, manifest, component_paths, ar,
      component_build_root)
    member_map = input_records.transform_values do |records|
      records.map { |record| record.fetch('member') }
    end
    ordered_keys = ordered_project_members(member_map)
    records_by_key = input_records.to_h do |project, records|
      [project, records.to_h { |record| [record.fetch('member'), record] }]
    end
    ordered = ordered_keys.map { |project, member| records_by_key.fetch(project).fetch(member) }
    total_expected = manifest.fetch('projects').sum { |project| project.fetch('member_count') }
    raise Failure, 'aggregate profile member count differs from component manifests' unless
      ordered.length == total_expected
    alias_map = aliases.to_h { |name| [name, "_#{name}"] }
    expected_members = expected_final_members(ordered_keys, aliases)
    if (collision = expected_members.take(aliases.length) & ordered.map { |record| record.fetch('member') }).any?
      raise Failure, "generated indr alias member collides with source profile object: #{collision.first}"
    end

    FileUtils.mkdir_p(output_dir)
    temporary = Dir.mktmpdir('libsys-prof-aggregate-', output_dir)
    begin
      input_receipt = archive_project_objects(ar, input_archive, ordered, output_dir,
        File.join(temporary, 'input'))
      alias_paths, object_records = build_alias_object_list(aliases, alias_map,
        ordered, output_dir, temporary)
      final_inputs = alias_paths + object_records.map { |record| record.fetch('path') }
      FileUtils.rm_f(archive)
      run_tool([ar, 'qc', archive, *final_inputs], 'create ordered libsys_p.a')
      actual_members = archive_members(ar, archive)
      raise Failure, 'libsys_p.a member order differs from original indr recipe' unless
        actual_members == expected_members
      run_tool([ranlib, archive], 'index original libsys_p.a')
      actual_members = archive_members(ar, archive)
      raise Failure, 'ranlib changed libsys_p.a member order' unless actual_members == expected_members

      alias_records = aliases.each_with_index.map do |name, index|
        path = alias_paths.fetch(index)
        parsed = MachOIndr.parse(File.binread(path))
        target = alias_map.fetch(name)
        unless parsed.symbols.map(&:name) == [name, target] &&
               parsed.symbols.map(&:type) == [MachOIndr::N_INDR | MachOIndr::N_EXT,
                                               MachOIndr::N_UNDF | MachOIndr::N_EXT]
          raise Failure, "generated historical indr object is malformed for #{name}"
        end
        {'member' => File.basename(path), 'alias' => name, 'target' => target,
         'sha256' => sha256(path), 'archive_index' => index}
      end
      receipt = {
        'format' => 'NeXT ordered libsys-44.5 PROF archive receipt v1',
        'scope' => 'original libsys-44.5 profile recipe: ordered profile_obj pool and libc/IND_LIST indr aliases; no runtime claim',
        'indr_compatibility' => 'symbol-table-free objects are byte-preserved; historical indr.c rejects those objects',
        'source_root' => source_root,
        'archive_root' => archive_root,
        'manifest' => {'path' => manifest.fetch('path'), 'sha256' => manifest.fetch('sha256')},
        'recipe' => {
          'path' => File.join(archive_root, manifest.fetch('recipe').fetch('path')),
          'sha256' => manifest.fetch('recipe').fetch('sha256'),
          'project_order' => PROJECT_ORDER,
          'member_glob' => 'profile_obj/*.o sorted bytewise within each project',
          'intermediate_command' => 'ar cq libsys_p_INDR.a <project>/profile_obj/*.o',
          'indr_command' => 'indr libc/IND_LIST libsys_p_INDR.a libsys_p.a',
          'index_command' => 'ranlib libsys_p.a'
        },
        'ind_list' => {
          'path' => ind_list_path,
          'sha256' => Digest::SHA256.hexdigest(ind_list_bytes),
          'count' => aliases.length,
          'source' => 'checked-in original libc/IND_LIST; distinct from libc static archive derived 204-name list'
        },
        'indr_source' => {
          'path' => File.join(archive_root, manifest.fetch('indr_source').fetch('path')),
          'sha256' => manifest.fetch('indr_source').fetch('sha256'),
          'semantics' => 'N_EXT-only alias translation and historical N_INDR objects'
        },
        'component_manifests' => manifest.fetch('component_manifests').map do |name, entry|
          {'name' => name, 'path' => component_paths.fetch(name), 'sha256' => entry.fetch('sha256')}
        end,
        'projects' => manifest.fetch('projects').map do |project|
          name = project.fetch('name')
          {'name' => name, 'expected_member_count' => project.fetch('member_count'),
           'member_count' => input_records.fetch(name).length,
           'component_receipts' => input_records.fetch(name).map do |record|
             {'path' => record.fetch('receipt_path'),
              'sha256' => record.fetch('receipt_sha256')}
           end.uniq}
        end,
        'input_archive' => input_receipt,
        'alias_objects' => alias_records,
        'objects' => object_records.map { |record| record.reject { |key, _| key == 'path' } },
        'symbol_table_free_objects' => object_records.select do |record|
          record.fetch('symbol_translation').start_with?('no LC_SYMTAB')
        end.map { |record| record.slice('project', 'member', 'input_sha256') },
        'archive' => {
          'path' => archive,
          'sha256' => sha256(archive),
          'members' => actual_members,
          'member_count' => actual_members.length,
          'source_object_count' => ordered.length,
          'alias_object_count' => aliases.length
        },
        'tools' => {'llvm_ar' => tool_ar, 'llvm_ranlib' => tool_ranlib}
      }
      write_receipt(receipt_path, receipt)
      puts "Built ordered original libsys PROF archive: projects=#{PROJECT_ORDER.length} " \
           "objects=#{ordered.length} aliases=#{aliases.length} " \
           "archive_members=#{actual_members.length}"
      puts "Archive: #{archive}"
      puts "Receipt: #{receipt_path}"
    ensure
      FileUtils.remove_entry(temporary) if File.directory?(temporary)
    end
  rescue KeyError => error
    raise Failure, "invalid aggregate input: #{error.message}"
  end

  def self.write_receipt(path, receipt)
    temporary = "#{path}.tmp-#{Process.pid}"
    File.open(temporary, 'wb', 0o600) do |file|
      file.write(JSON.pretty_generate(receipt))
      file.write("\n")
      file.flush
      file.fsync
    end
    File.rename(temporary, path)
  ensure
    FileUtils.rm_f(temporary) if temporary
  end

  def self.self_test!
    raise 'alias member naming self-test failed' unless
      expected_final_members([['libc', 'a.o']], ['_alpha']) ==
        %w[INDR00000.o a.o]
    raise 'RLD profile object basename self-test failed' unless
      rld_pool_member('ld.c.obj') == 'ld.o'
    puts 'libsys PROF aggregate helper self-test passed'
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    options = {}
    OptionParser.new do |parser|
      parser.banner = 'build-libsys-prof-aggregate.rb --source-root DIR --archive-root DIR --build-root DIR --component-build-root DIR --manifest FILE --output-dir DIR [inputs]'
      parser.on('--source-root DIR') { |value| options[:source_root] = value }
      parser.on('--archive-root DIR') { |value| options[:archive_root] = value }
      parser.on('--build-root DIR') { |value| options[:build_root] = value }
      parser.on('--component-build-root DIR') { |value| options[:component_build_root] = value }
      parser.on('--manifest FILE') { |value| options[:manifest] = value }
      parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
      parser.on('--input-archive FILE') { |value| options[:input_archive] = value }
      parser.on('--archive FILE') { |value| options[:archive] = value }
      parser.on('--receipt FILE') { |value| options[:receipt] = value }
      parser.on('--ar FILE') { |value| options[:ar] = value }
      parser.on('--ranlib FILE') { |value| options[:ranlib] = value }
      parser.on('--libc-pool-dir DIR') { |value| options[:libc_pool_dir] = value }
      parser.on('--libc-receipt FILE') { |value| options[:libc_receipt] = value }
      parser.on('--libm-archive FILE') { |value| options[:libm_archive] = value }
      parser.on('--libm-receipt FILE') { |value| options[:libm_receipt] = value }
      parser.on('--objc-archive FILE') { |value| options[:objc_archive] = value }
      parser.on('--objc-receipt FILE') { |value| options[:objc_receipt] = value }
      parser.on('--db-archive FILE') { |value| options[:db_archive] = value }
      parser.on('--db-receipt FILE') { |value| options[:db_receipt] = value }
      parser.on('--sound-pool-dir DIR') { |value| options[:sound_pool_dir] = value }
      parser.on('--sound-receipt FILE') { |value| options[:sound_receipt] = value }
      parser.on('--streams-pool-dir DIR') { |value| options[:streams_pool_dir] = value }
      parser.on('--streams-receipt FILE') { |value| options[:streams_receipt] = value }
      parser.on('--rld-pool-dir DIR') { |value| options[:rld_pool_dir] = value }
      parser.on('--rld-receipt FILE') { |value| options[:rld_receipt] = value }
      parser.on('--self-test') { options[:self_test] = true }
    end.parse!
    abort 'unexpected arguments' unless ARGV.empty?
    if options[:self_test]
      LibsysProfAggregate.self_test!
    else
      required = %i[source_root archive_root build_root component_build_root manifest output_dir
                    input_archive archive receipt ar ranlib libc_pool_dir libc_receipt
                    libm_archive libm_receipt objc_archive objc_receipt db_archive db_receipt
                    sound_pool_dir sound_receipt streams_pool_dir streams_receipt
                    rld_pool_dir rld_receipt]
      missing = required.reject { |key| options.key?(key) }
      abort "missing required options: #{missing.join(', ')}" unless missing.empty?
      LibsysProfAggregate.build!(options)
    end
  rescue StandardError => error
    warn "original libsys PROF aggregate failed: #{error.message}"
    exit 1
  end
end
