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
    tool = safe_file!(path, label)
    raise Failure, "#{label} is not executable: #{tool}" unless File.executable?(tool)
    stdout, stderr, status = Open3.capture3({'LC_ALL' => 'C'}, tool, '--version')
    raise Failure, "could not query #{label}: #{stderr}#{stdout}" unless status.success?
    {'path' => tool, 'sha256' => sha256(tool), 'version' => stdout.lines.first.to_s.strip}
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

  def self.collect_libc_pool(pool_dir, receipt_path, manifest_path, build_root,
                            expected_count)
    receipt = read_json(receipt_path, 'libc PROF pool receipt')
    raise Failure, 'unexpected libc PROF pool receipt format' unless
      receipt['format'] == 'NeXT libc-34.1 PROF_OBJS pool receipt v1'
    expected_manifest_sha = sha256(manifest_path)
    raise Failure, 'libc PROF receipt does not bind the original pool manifest' unless
      receipt.dig('makefile_manifest', 'sha256') == expected_manifest_sha
    root = safe_directory!(pool_dir, 'libc PROF object pool')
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
    receipt = read_json(receipt_path, "#{project} PROF archive receipt")
    expected_group = project == 'libobjc' ? 'objc' : project
    raise Failure, "unexpected #{project} PROF archive receipt format/group" unless
      receipt['format'] == 'NeXT libsys existing PROF archive receipt v1' &&
      receipt['group'] == expected_group
    validate_manifest_reference!(receipt, manifest_path, sha256(manifest_path),
      "#{project} PROF archive")
    archive_path = safe_file!(archive_path, "#{project} PROF archive")
    archive = receipt.fetch('archive')
    raise Failure, "#{project} archive path differs from its receipt" unless
      File.realpath(archive.fetch('path')) == archive_path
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
    receipt = read_json(receipt_path, "#{project} PROF pool receipt")
    raise Failure, "unexpected #{project} PROF pool receipt format" unless
      receipt['format'] == expected_format
    validate_manifest_reference!(receipt, manifest_path, sha256(manifest_path),
      "#{project} PROF pool")
    root = safe_directory!(pool_dir, "#{project} PROF object pool")
    members = receipt.fetch('members')
    raise Failure, "#{project} PROF member count differs from the aggregate manifest" unless
      members.length == expected_count
    names = members.map { |record| record.fetch('member') }
    if project == 'rld'
      expected_names = members.map do |record|
        rld_pool_member(record.fetch('member'))
      end
      raise Failure, 'RLD pool receipt members do not use original profile_obj basenames' unless
        names == expected_names
    end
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

  def self.collect_inputs(options, manifest, component_paths, ar, build_root)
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
                          options.fetch(:libc_receipt), libc_manifest, build_root, count)
                      when 'libsound'
                        collect_pool_receipt('sound', options.fetch(:sound_pool_dir),
                          options.fetch(:sound_receipt), sound_manifest,
                          'NeXT libsys sound/streams PROF pool receipt v1', build_root, count)
                      when 'libstreams'
                        collect_pool_receipt('streams', options.fetch(:streams_pool_dir),
                          options.fetch(:streams_receipt), sound_manifest,
                          'NeXT libsys sound/streams PROF pool receipt v1', build_root, count)
                      when 'librld'
                        collect_pool_receipt('rld', options.fetch(:rld_pool_dir),
                          options.fetch(:rld_receipt), rld_manifest,
                          'NeXT libsys RLD PROF pool receipt v1', build_root, count)
                      when 'libm'
                        collect_existing_archive('libm', options.fetch(:libm_archive),
                          options.fetch(:libm_receipt), existing_manifest, ar, build_root, count)
                      when 'libobjc'
                        collect_existing_archive('libobjc', options.fetch(:objc_archive),
                          options.fetch(:objc_receipt), existing_manifest, ar, build_root, count)
                      when 'libdb'
                        collect_existing_archive('libdb', options.fetch(:db_archive),
                          options.fetch(:db_receipt), existing_manifest, ar, build_root, count)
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
      bytes = translate_object(record.fetch('bytes'), alias_map)
      File.binwrite(path, bytes)
      {
        'project' => record.fetch('project'),
        'member' => record.fetch('member'),
        'archive_index' => aliases.length + index,
        'input_sha256' => record.fetch('sha256'),
        'translated_sha256' => Digest::SHA256.hexdigest(bytes),
        'input_archive_member' => record['archive_member'],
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
    ar = safe_file!(options.fetch(:ar), 'llvm-ar')
    ranlib = safe_file!(options.fetch(:ranlib), 'llvm-ranlib')
    raise Failure, 'llvm-ar is not executable' unless File.executable?(ar)
    raise Failure, 'llvm-ranlib is not executable' unless File.executable?(ranlib)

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
    FileUtils.mkdir_p(output_dir)

    tool_ar = record_tool(ar, 'llvm-ar')
    tool_ranlib = record_tool(ranlib, 'llvm-ranlib')
    input_records = collect_inputs(options, manifest, component_paths, ar, build_root)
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
      parser.banner = 'build-libsys-prof-aggregate.rb --source-root DIR --archive-root DIR --build-root DIR --manifest FILE --output-dir DIR [inputs]'
      parser.on('--source-root DIR') { |value| options[:source_root] = value }
      parser.on('--archive-root DIR') { |value| options[:archive_root] = value }
      parser.on('--build-root DIR') { |value| options[:build_root] = value }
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
      required = %i[source_root archive_root build_root manifest output_dir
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
