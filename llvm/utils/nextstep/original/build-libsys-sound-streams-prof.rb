#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage and collect recipe-checked NeXT libsound/libstreams PROF object pools.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'

module LibsysSoundStreamsProf
  ARCHIVE_ROOT = '/home/blanham/projects/NeXT/references/original-source'
  SDK_ROOT = '/mnt/build/llvm/nextstep-bringup/sdk-nextstep31'
  VERS_STRING_SHA256 =
    '60dc0be4d5983fc3aa80bc5619e7b55ae4acd9656a58ab43f2a18e5b02380106'
  VERSION_KEEP_FLAG = '-fkeep-static-consts'

  EXPECTED = {
    'sound' => {
      'source_subdir' => 'NeXTDSP/sound-33',
      'members' => %w[
        sounderror.c utilsound.c filesound.c editsound.c sounddriver.c
        accesssound.c convertsound.c performsound.c
      ],
      'profile_flags' => %w[-O -pg -Wall],
      'version_command' => 'vers_string -l sound',
      'version_member' => 'sound_vers.o',
      'version_source' => 'sound_vers.c',
      'version_project' => 'sound-33',
      'source_compatibility_flags' => {
        'editsound.c' => ['-Wno-incompatible-pointer-types']
      },
      'source_adapters' => [
        { 'source' => 'snddriver_client.c', 'staged_path' => 'snddriver_client.c',
          'replacements' => [
            { 'match' => '((char *)data_ptr) += data_size*nread;',
              'replacement' => 'data_ptr = (char *)data_ptr + data_size*nread;',
              'expected_count' => 1 },
            { 'match' => '(pointer_t *) s_dmaout.data = data;',
              'replacement' => 's_dmaout.data = data;', 'expected_count' => 1 }
          ] }
      ],
      'staged_headers' => [],
      'sdk_input_paths' => %w[
        usr/include/mach/mach_types.h usr/include/mach/time_stamp.h
      ],
      'compatibility_adapters' => [
        { 'source_sdk_path' => 'usr/include/mach/mach_types.h',
          'staged_path' => 'compat-include/kern/mach_types.h',
          'contents' => "#include <mach/mach_types.h>\n" },
        { 'source_sdk_path' => 'usr/include/mach/time_stamp.h',
          'staged_path' => 'compat-include/sys/time_stamp.h',
          'contents' => "#include <mach/time_stamp.h>\n" }
      ],
      'recipe_file_paths' => %w[
        NeXTDSP/sound-33/Makefile
        NeXTSrc/sgcmds-18/usr.bin/vers_string/vers_string.csh
      ],
      'included_c_sources' => %w[
        snddriver_client.c upsamplecodec.c squelch.c compress.c resample.c
        downby2.c
      ],
      'not_members' => %w[
        snddriver_client.c upsamplecodec.c squelch.c compress.c resample.c
        downby2.c convertlod.c
      ],
      'external_input_paths' => %w[
        NeXTMach/mk-108.1/nextdev/snd_msgs.h
        NeXTMach/mk-108.1/sys/time_stamp.h
      ],
      'input_paths' => %w[
        sounderror.c utilsound.c filesound.c editsound.c sounddriver.c
        accesssound.c convertsound.c performsound.c snddriver_client.c
        upsamplecodec.c squelch.c compress.c resample.c downby2.c convertlod.c
        sound.h soundstruct.h sounderror.h utilsound.h filesound.h editsound.h
        sounddriver.h accesssound.h convertsound.h performsound.h
        snddriver_client.h
      ]
    },
    'streams' => {
      'source_subdir' => 'NeXTMach/streams-21',
      'members' => %w[
        streams.c streams_internal.c indir_ops.c file_funcs.c ipc_funcs.c
        memory_funcs.c streams_doscan.c streams_doprnt.c globals.c
      ],
      'profile_flags' => %w[-O -pg -I. -Wall],
      'version_command' => 'vers_string -l libstreams_p.a',
      'version_member' => 'streams_vers.o',
      'version_source' => 'streams_vers.c',
      'version_project' => 'streams-21',
      'source_compatibility_flags' => {},
      'source_adapters' => [
        { 'source' => 'file_funcs.c', 'staged_path' => 'file_funcs.c',
          'replacements' => [
            { 'match' => 'extern int write( int fd, void *buf, int size );',
              'replacement' => '#include <errno.h>', 'expected_count' => 1 }
          ] }
      ],
      'staged_headers' => [
        { 'source_archive_path' => 'NeXTSrc/libc-34.1/usr.include/zone.h',
          'staged_path' => 'compat-include/zone.h' }
      ],
      'sdk_input_paths' => %w[
        usr/include/mach/port.h usr/include/ansi/errno.h
        usr/include/ansi/standards.h usr/include/bsd/sys/errno.h
      ],
      'compatibility_adapters' => [
        { 'source_sdk_path' => 'usr/include/mach/port.h',
          'staged_path' => 'compat-include/sys/port.h',
          'contents' => "#include <mach/port.h>\n" }
      ],
      'recipe_file_paths' => %w[
        NeXTMach/streams-21/Makefile
        NeXTSrc/build_files-15.0.1/Makefile.lib
        NeXTSrc/build_files-15.0.1/Makefile.common
        NeXTSrc/sgcmds-18/usr.bin/vers_string/vers_string.csh
      ],
      'included_c_sources' => [],
      'not_members' => [],
      'external_input_paths' => %w[
        NeXTMach/mk-108.1/sys/port.h
        NeXTSrc/libc-34.1/usr.include/zone.h
      ],
      'input_paths' => %w[
        streams.c streams_internal.c indir_ops.c file_funcs.c ipc_funcs.c
        memory_funcs.c streams_doscan.c streams_doprnt.c globals.c defs.h
        streams.h streamsimpl.h
      ]
    }
  }.freeze

  class Failure < StandardError; end

  module_function

  def require_condition(condition, message)
    raise Failure, message unless condition
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end

  def canonical_file(path, description)
    require_condition(File.file?(path), "missing #{description}: #{path}")
    require_condition(!File.lstat(path).symlink?, "refusing symlinked #{description}: #{path}")
    real = File.realpath(path)
    require_condition(real == File.expand_path(path), "noncanonical #{description}: #{path}")
    real
  end

  def canonical_directory(path, description)
    require_condition(File.directory?(path), "missing #{description}: #{path}")
    real = File.realpath(path)
    require_condition(real == File.expand_path(path), "noncanonical #{description}: #{path}")
    real
  end

  def reject_symlink_components!(path)
    expanded = File.expand_path(path)
    current = File::SEPARATOR
    expanded.split(File::SEPARATOR).reject(&:empty?).each do |component|
      current = File.join(current, component)
      next unless File.exist?(current) || File.symlink?(current)

      require_condition(!File.lstat(current).symlink?, "refusing symlinked output path component: #{current}")
    end
    expanded
  end

  def path_within?(path, root)
    path == root || path.start_with?(root + File::SEPARATOR)
  end

  def validate_output_path!(path, build_root:, source_roots:)
    build_root = canonical_directory(build_root, 'build directory')
    expanded = File.expand_path(path)
    reject_symlink_components!(expanded)
    require_condition(path_within?(expanded, build_root) && expanded != build_root,
      "output path must be a child of the build directory: #{expanded}")

    canonical_sources = source_roots.map do |source_root|
      canonical_directory(source_root, 'pinned source root')
    end
    canonical_sources.each do |source_root|
      overlap = path_within?(expanded, source_root) || path_within?(source_root, expanded)
      require_condition(!overlap, "output path overlaps original source: #{expanded} and #{source_root}")
    end
    expanded
  end

  def safe_relative_path(path, description)
    require_condition(path.is_a?(String) && !path.empty? && !Pathname.new(path).absolute?,
      "#{description} must be a nonempty relative path")
    parts = path.split(/[\\\/]/)
    require_condition(!parts.include?('..') && !parts.include?('.'),
      "unsafe #{description}: #{path}")
    path
  end

  def load_manifest(manifest_path)
    manifest_path = canonical_file(manifest_path, 'PROF manifest')
    manifest = JSON.parse(File.read(manifest_path))
    require_condition(manifest.fetch('format') == 'NeXT libsys sound/streams PROF pool manifest v1',
      'unexpected sound/streams PROF manifest format')
    archive_root = canonical_directory(manifest.fetch('archive_root'), 'source archive root')
    require_condition(archive_root == ARCHIVE_ROOT,
      "manifest source archive is not the pinned original tree: #{archive_root}")
    projects = manifest.fetch('projects')
    require_condition(projects.keys.sort == EXPECTED.keys.sort,
      'manifest must describe exactly the sound and streams PROF groups')

    EXPECTED.each do |name, expected|
      project = projects.fetch(name)
      expected.reject do |key, _value|
        %w[recipe_file_paths input_paths external_input_paths sdk_input_paths].include?(key)
      end.each do |key, value|
        require_condition(project.fetch(key) == value,
          "#{name} manifest #{key} differs from the archived PROF recipe")
      end
      recipe_files = project.fetch('recipe_files')
      require_condition(recipe_files.map { |item| item.fetch('path') } == expected.fetch('recipe_file_paths'),
        "#{name} recipe file list changed")
      require_condition(project.fetch('inputs').map { |item| item.fetch('path') } == expected.fetch('input_paths'),
        "#{name} input file list changed")
      require_condition(project.fetch('external_inputs').map { |item| item.fetch('path') } ==
        expected.fetch('external_input_paths'), "#{name} external input file list changed")
      require_condition(project.fetch('sdk_inputs').map { |item| item.fetch('path') } ==
        expected.fetch('sdk_input_paths'), "#{name} SDK input file list changed")
      require_condition(project.fetch('compatibility_adapters') == expected.fetch('compatibility_adapters'),
        "#{name} SDK include adapters changed")
      require_condition(project.fetch('source_adapters') == expected.fetch('source_adapters'),
        "#{name} source adapters changed")
      require_condition(project.fetch('staged_headers') == expected.fetch('staged_headers'),
        "#{name} staged header set changed")
      require_condition(project.fetch('profile_flags').include?('-pg'),
        "#{name} PROF recipe is missing -pg")
      require_condition(project.fetch('profile_flags').first == '-O',
        "#{name} PROF recipe no longer selects archived -O")
    end
    [manifest, archive_root]
  rescue JSON::ParserError, KeyError => error
    raise Failure, "invalid sound/streams PROF manifest: #{error.message}"
  end

  def validate_project_inputs!(manifest, archive_root, name)
    expected = EXPECTED.fetch(name) { raise Failure, "unknown PROF project #{name}" }
    project = manifest.fetch('projects').fetch(name)
    root_path = File.join(archive_root, expected.fetch('source_subdir'))
    source_root = canonical_directory(root_path, "pinned #{name} source root")
    require_condition(source_root == File.expand_path(root_path),
      "#{name} source root resolves outside its pinned archive path")

    recipe_files = project.fetch('recipe_files').map do |recipe|
      relative = safe_relative_path(recipe.fetch('path'), "#{name} recipe path")
      recipe_path = File.join(archive_root, relative)
      canonical_file(recipe_path, "#{name} recipe input")
      require_condition(sha256(recipe_path) == recipe.fetch('sha256'),
        "#{name} recipe input hash mismatch: #{relative}")
      recipe_path
    end
    require_condition(sha256(File.join(archive_root, 'NeXTSrc/sgcmds-18/usr.bin/vers_string/vers_string.csh')) ==
      VERS_STRING_SHA256, 'archived vers_string source hash changed')

    input_files = project.fetch('inputs').map do |input|
      relative = safe_relative_path(input.fetch('path'), "#{name} input path")
      input_path = File.join(source_root, relative)
      canonical_file(input_path, "#{name} source input")
      require_condition(sha256(input_path) == input.fetch('sha256'),
        "#{name} source input hash mismatch: #{relative}")
      input_path
    end
    external_inputs = project.fetch('external_inputs').map do |input|
      relative = safe_relative_path(input.fetch('path'), "#{name} external input path")
      input_path = File.join(archive_root, relative)
      canonical_file(input_path, "#{name} external source input")
      require_condition(sha256(input_path) == input.fetch('sha256'),
        "#{name} external input hash mismatch: #{relative}")
      input_path
    end
    sdk_root = canonical_directory(SDK_ROOT, 'pinned NeXT SDK root')
    sdk_inputs = project.fetch('sdk_inputs').map do |input|
      relative = safe_relative_path(input.fetch('path'), "#{name} SDK input path")
      input_path = File.join(sdk_root, relative)
      canonical_file(input_path, "#{name} SDK input")
      require_condition(sha256(input_path) == input.fetch('sha256'),
        "#{name} SDK input hash mismatch: #{relative}")
      input_path
    end
    [source_root, recipe_files + input_files + external_inputs + sdk_inputs]
  rescue KeyError => error
    raise Failure, "invalid #{name} PROF inputs: #{error.message}"
  end

  def all_input_paths(manifest, archive_root)
    EXPECTED.keys.flat_map do |name|
      _source_root, inputs = validate_project_inputs!(manifest, archive_root, name)
      inputs
    end.uniq
  end

  def render_version_source(program:, project:, user:, date:)
    [program, project, user, date].each do |value|
      require_condition(value.is_a?(String) && !value.empty? && !value.match?(/["\\\n\r]/),
        'vers_string fields contain an unsupported character')
    end
    revision = project.split('-').last
    require_condition(revision && revision != project, "version project has no hyphenated revision: #{project}")
    "static const char SGS_VERS[160] = \"@(#)LIBRARY:#{program}  PROJECT:#{project}  " \
      "DEVELOPER:#{user}  BUILT:#{date}\\n\";\n"
  end

  def validate_stage_receipt!(receipt, manifest_path:, project_name:, project:,
                              archive_root:, source_root:, stage_dir:)
    require_condition(receipt.fetch('format') ==
      'NeXT libsys sound/streams staged PROF source receipt v1',
      "#{project_name} source-stage receipt has an unexpected format")
    require_condition(receipt.fetch('project') == project_name &&
      receipt.fetch('source_root') == File.realpath(source_root) &&
      receipt.fetch('manifest_path') == File.realpath(manifest_path) &&
      receipt.fetch('manifest_sha256') == sha256(manifest_path) &&
      receipt.fetch('recipe_files') == project.fetch('recipe_files') &&
      receipt.fetch('external_inputs') == project.fetch('external_inputs') &&
      receipt.fetch('sdk_inputs') == project.fetch('sdk_inputs') &&
      receipt.fetch('profile_recipe_flags') == project.fetch('profile_flags'),
      "#{project_name} source-stage receipt is stale for its pinned inputs")

    recorded_members = receipt.fetch('staged_members')
    expected_members = project.fetch('members')
    require_condition(recorded_members.map { |item| item.fetch('source') } == expected_members,
      "#{project_name} staged member receipt differs from the PROF recipe")
    expected_members.each_with_index do |relative, index|
      recorded = recorded_members.fetch(index)
      source = File.join(source_root, safe_relative_path(relative,
        "#{project_name} staged member source"))
      canonical_file(source, "#{project_name} staged member source")
      pinned = project.fetch('inputs').find { |item| item.fetch('path') == relative }
      destination = File.join(stage_dir, relative)
      require_condition(pinned && recorded.fetch('staged_path') == destination,
        "#{project_name} staged member receipt has an invalid path: #{relative}")
      canonical_file(destination, "#{project_name} staged member")
      adapter = project.fetch('source_adapters').find do |item|
        item.fetch('source') == relative
      end
      original = File.binread(source)
      expected_bytes = adapter ? apply_source_adapters(original,
        adapter.fetch('replacements'), description: "#{project_name}/#{relative}") : original
      expected_hash = Digest::SHA256.hexdigest(expected_bytes)
      require_condition(recorded.fetch('source_sha256') == pinned.fetch('sha256') &&
        sha256(source) == pinned.fetch('sha256') &&
        recorded.fetch('staged_sha256') == expected_hash &&
        sha256(destination) == expected_hash &&
        recorded.fetch('adapter') == adapter,
        "#{project_name} staged member receipt is stale: #{relative}")
    end

    version = receipt.fetch('version')
    version_script = project.fetch('recipe_files').find do |item|
      item.fetch('path').end_with?('/vers_string/vers_string.csh')
    end
    require_condition(version_script,
      "#{project_name} version source recipe is not pinned to its archive")
    expected_script = File.join(archive_root, version_script.fetch('path'))
    canonical_file(expected_script, "#{project_name} vers_string recipe")
    expected_version_path = File.join(stage_dir, project.fetch('version_source'))
    canonical_file(expected_version_path, "#{project_name} staged version source")
    expected_command = project.fetch('version_command')
    expected_project = project.fetch('version_project')
    expected_version = render_version_source(
      program: expected_command.split.last, project: expected_project,
      user: version.fetch('user'), date: version.fetch('build_date'))
    require_condition(version.fetch('command') == expected_command &&
      version.fetch('project') == expected_project &&
      version.fetch('member') == project.fetch('version_member') &&
      version.fetch('source_path') == expected_version_path &&
      version.fetch('source_sha256') == Digest::SHA256.hexdigest(expected_version) &&
      sha256(expected_version_path) == Digest::SHA256.hexdigest(expected_version) &&
      version.fetch('script_path') == expected_script &&
      version.fetch('script_sha256') == sha256(expected_script) &&
      version.fetch('script_sha256') == version_script.fetch('sha256') &&
      version.fetch('compiler_compatibility_flags') == [VERSION_KEEP_FLAG],
      "#{project_name} version source receipt is stale")
    receipt
  rescue KeyError => error
    raise Failure, "invalid #{project_name} source-stage receipt: #{error.message}"
  end

  def apply_source_adapters(contents, adapters, description:)
    adapters.each do |adapter|
      needle = adapter.fetch('match')
      replacement = adapter.fetch('replacement')
      expected_count = adapter.fetch('expected_count')
      require_condition(expected_count.is_a?(Integer) && expected_count.positive?,
        "#{description} has an invalid source adapter replacement count")
      pattern = Regexp.new(Regexp.escape(needle))
      actual_count = contents.scan(pattern).length
      require_condition(actual_count == expected_count,
        "#{description} adapter match count changed (wanted #{expected_count}, got #{actual_count}): #{needle}")
      contents = contents.gsub(pattern, replacement)
    end
    contents
  rescue KeyError => error
    raise Failure, "invalid #{description} source adapter: #{error.message}"
  end

  def user_name
    user = ENV['USER']
    return user unless user.nil? || user.empty?

    stdout, stderr, status = Open3.capture3({ 'LC_ALL' => 'C' }, 'whoami')
    require_condition(status.success?, "whoami failed: #{stderr.strip}")
    stdout.strip
  end

  def build_date
    stdout, stderr, status = Open3.capture3('date')
    require_condition(status.success?, "date failed: #{stderr.strip}")
    stdout.strip
  end

  def overlay_provenance(overlay_root)
    root = canonical_directory(overlay_root, 'overlay git root')
    head, error, status = Open3.capture3('git', '-C', root, 'rev-parse', 'HEAD')
    require_condition(status.success?, "could not query overlay git hash: #{error.strip}")
    state, error, status = Open3.capture3('git', '-C', root, 'status', '--porcelain', '--untracked-files=all')
    require_condition(status.success?, "could not query overlay git state: #{error.strip}")
    { 'head' => head.strip, 'dirty' => !state.empty?,
      'status_sha256' => Digest::SHA256.hexdigest(state) }
  end

  def write_if_changed(path, contents)
    reject_symlink_components!(path)
    FileUtils.mkdir_p(File.dirname(path))
    reject_symlink_components!(path)
    require_condition(!File.symlink?(path), "refusing symlinked generated file: #{path}")
    return if File.file?(path) && File.binread(path) == contents

    File.binwrite(path, contents)
  end

  def stage_project(manifest_path:, project_name:, build_root:, output_dir:, overlay_root:)
    manifest, archive_root = load_manifest(manifest_path)
    project = manifest.fetch('projects').fetch(project_name)
    source_root, _inputs = validate_project_inputs!(manifest, archive_root, project_name)
    output_dir = validate_output_path!(output_dir, build_root: build_root,
      source_roots: [source_root, archive_root])
    FileUtils.mkdir_p(output_dir)
    require_condition(File.realpath(output_dir) == output_dir,
      "staged source directory resolved through a symlink: #{output_dir}")

    staged_members = project.fetch('members').map do |relative|
      source = File.join(source_root, relative)
      destination = File.join(output_dir, relative)
      reject_symlink_components!(destination)
      require_condition(File.dirname(destination) == output_dir,
        "nested member source is unsupported: #{relative}")
      write_if_changed(destination, File.binread(source))
      { 'source' => relative, 'staged_path' => destination,
        'source_sha256' => sha256(source), 'staged_sha256' => sha256(destination),
        'adapter' => nil }
    end

    staged_source_adapters = project.fetch('source_adapters').map do |adapter|
      source_relative = safe_relative_path(adapter.fetch('source'),
        "#{project_name} source adapter input")
      is_member = project.fetch('members').include?(source_relative)
      is_included_source = project.fetch('included_c_sources').include?(source_relative)
      pinned_input = project.fetch('inputs').any? do |input|
        input.fetch('path') == source_relative
      end
      require_condition((is_member || is_included_source) && pinned_input,
        "#{project_name} source adapter must target a pinned C member or included source")
      source = File.join(source_root, source_relative)
      canonical_file(source, "#{project_name} source adapter input")
      destination_relative = safe_relative_path(adapter.fetch('staged_path'),
        "#{project_name} staged source adapter path")
      if is_member
        require_condition(destination_relative == source_relative,
          "#{project_name} member source adapter must stage over its member path")
      else
        require_condition(!project.fetch('members').include?(destination_relative),
          "#{project_name} non-member source adapter cannot overwrite a C member")
      end
      destination = File.join(output_dir, destination_relative)
      require_condition(path_within?(destination, output_dir),
        "#{project_name} source adapter destination escapes staging directory")
      reject_symlink_components!(destination)
      original = File.binread(source)
      transformed = apply_source_adapters(original, adapter.fetch('replacements'),
        description: "#{project_name}/#{source_relative}")
      write_if_changed(destination, transformed)
      { 'source' => source_relative, 'source_sha256' => sha256(source),
        'staged_path' => destination,
        'staged_sha256' => sha256(destination),
        'replacements' => adapter.fetch('replacements') }
    end
    staged_source_adapters.each do |adapter_record|
      member = staged_members.find do |item|
        item.fetch('source') == adapter_record.fetch('source')
      end
      next unless member

      member['staged_sha256'] = adapter_record.fetch('staged_sha256')
      member['adapter'] = project.fetch('source_adapters').find do |adapter|
        adapter.fetch('source') == member.fetch('source')
      end
    end

    staged_headers = project.fetch('staged_headers').map do |header|
      source_relative = safe_relative_path(header.fetch('source_archive_path'),
        "#{project_name} staged header input")
      source = File.join(archive_root, source_relative)
      canonical_file(source, "#{project_name} staged header input")
      pinned = project.fetch('external_inputs').find do |input|
        input.fetch('path') == source_relative
      end
      require_condition(pinned && sha256(source) == pinned.fetch('sha256'),
        "#{project_name} staged header input is not pinned: #{source_relative}")
      destination_relative = safe_relative_path(header.fetch('staged_path'),
        "#{project_name} staged header path")
      destination = File.join(output_dir, destination_relative)
      require_condition(path_within?(destination, output_dir),
        "#{project_name} staged header destination escapes staging directory")
      reject_symlink_components!(destination)
      write_if_changed(destination, File.binread(source))
      { 'source_archive_path' => source_relative, 'source_sha256' => sha256(source),
        'staged_path' => destination, 'staged_sha256' => sha256(destination) }
    end

    compatibility_adapters = project.fetch('compatibility_adapters').map do |adapter|
      source_relative = safe_relative_path(adapter.fetch('source_sdk_path'),
        "#{project_name} SDK adapter input")
      source = File.join(SDK_ROOT, source_relative)
      canonical_file(source, "#{project_name} SDK adapter input")
      sdk_input = project.fetch('sdk_inputs').find do |item|
        item.fetch('path') == source_relative
      end
      require_condition(sdk_input && sha256(source) == sdk_input.fetch('sha256'),
        "#{project_name} SDK adapter source hash is not pinned")
      destination_relative = safe_relative_path(adapter.fetch('staged_path'),
        "#{project_name} staged SDK adapter path")
      destination = File.join(output_dir, destination_relative)
      require_condition(path_within?(destination, output_dir),
        "#{project_name} SDK adapter destination escapes staging directory")
      reject_symlink_components!(destination)
      contents = adapter.fetch('contents')
      write_if_changed(destination, contents)
      { 'source_sdk_path' => source, 'source_sdk_sha256' => sha256(source),
        'staged_path' => destination, 'staged_sha256' => sha256(destination),
        'adapter_contents' => contents }
    end

    date = build_date
    user = user_name
    version_source = render_version_source(program: project.fetch('version_command').split.last,
      project: project.fetch('version_project'), user: user, date: date)
    version_path = File.join(output_dir, project.fetch('version_source'))
    write_if_changed(version_path, version_source)
    version_script = File.join(archive_root,
      'NeXTSrc/sgcmds-18/usr.bin/vers_string/vers_string.csh')
    recipe_file = project.fetch('recipe_files').find do |item|
      item.fetch('path').end_with?('/vers_string/vers_string.csh')
    end
    require_condition(recipe_file && recipe_file.fetch('sha256') == sha256(version_script),
      "#{project_name} version source is not tied to the archived vers_string recipe")

    stage_receipt = {
      'format' => 'NeXT libsys sound/streams staged PROF source receipt v1',
      'project' => project_name,
      'source_root' => source_root,
      'source_root_relative' => project.fetch('source_subdir'),
      'manifest_path' => File.realpath(manifest_path),
      'manifest_sha256' => sha256(manifest_path),
      'recipe_files' => project.fetch('recipe_files'),
      'external_inputs' => project.fetch('external_inputs'),
      'sdk_inputs' => project.fetch('sdk_inputs'),
      'compatibility_adapters' => compatibility_adapters,
      'staged_source_adapters' => staged_source_adapters,
      'staged_headers' => staged_headers,
      'profile_recipe_flags' => project.fetch('profile_flags'),
      'overlay_source_compatibility_flags' => project.fetch('source_compatibility_flags', {}),
      'profile_target' => 'profile_ofiles',
      'staged_members' => staged_members,
      'version' => {
        'command' => project.fetch('version_command'),
        'project' => project.fetch('version_project'),
        'member' => project.fetch('version_member'),
        'source_path' => version_path,
        'source_sha256' => Digest::SHA256.hexdigest(version_source),
        'script_path' => version_script,
        'script_sha256' => sha256(version_script),
        'user' => user,
        'build_date' => date,
        'compiler_compatibility_flags' => [VERSION_KEEP_FLAG]
      },
      'overlay_git' => overlay_provenance(overlay_root)
    }
    receipt_path = File.join(output_dir, 'source-stage-receipt.json')
    write_if_changed(receipt_path, JSON.pretty_generate(stage_receipt) + "\n")
    puts "Staged original #{project_name} PROF sources: #{output_dir}"
    puts "Receipt: #{receipt_path}"
  rescue KeyError => error
    raise Failure, "invalid #{project_name} PROF stage request: #{error.message}"
  end

  def tool_record(path, name)
    real = File.realpath(path)
    require_condition(File.file?(real), "missing #{name}: #{path}")
    version, stderr, status = Open3.capture3(real, '--version')
    require_condition(status.success?, "could not query #{name} version: #{stderr.strip}")
    { 'path' => real, 'sha256' => sha256(real),
      'version' => (version.lines.first || stderr.lines.first || '').strip }
  end

  def run_tool(arguments, description)
    stdout, stderr, status = Open3.capture3(*arguments)
    require_condition(status.success?, "#{description} failed: #{stderr.strip}")
    [stdout, stderr]
  end

  def nm_symbols(nm, object)
    stdout, = run_tool([nm, '--format=posix', object], "llvm-nm #{object}")
    stdout.lines.filter_map do |line|
      fields = line.split
      next if fields.length < 2

      { 'name' => fields[0], 'type' => fields[1] }
    end
  end

  def object_profile_info(nm:, objdump:, object:, member:)
    symbols = nm_symbols(nm, object)
    function_symbols = symbols.select { |symbol| %w[T t W w].include?(symbol.fetch('type')) }
    undefined = symbols.select { |symbol| symbol.fetch('type') == 'U' }.map { |symbol| symbol.fetch('name') }
    require_condition(!undefined.include?('_mcount'),
      "#{member} uses underscored _mcount instead of NeXT's mcount ABI")
    relocations, = run_tool([objdump, '--macho', '--reloc', object], "llvm-objdump relocations for #{member}")
    hook_relocations = relocations.lines.count { |line| line.match?(/\bmcount\b/) }
    if function_symbols.any?
      require_condition(undefined.include?('mcount'),
        "#{member} contains code but no undefined NeXT mcount reference; PROF flags were not applied")
      require_condition(hook_relocations.positive?,
        "#{member} contains code but no mcount relocation")
    end
    { 'defined_function_symbol_count' => function_symbols.length,
      'mcount_undefined' => undefined.include?('mcount'),
      'mcount_relocation_count' => hook_relocations,
      'profiled_code' => function_symbols.any? && hook_relocations.positive? }
  end

  def object_member_name(path)
    basename = File.basename(path)
    basename.sub(/\.c\.(?:o|obj)\z/, '.o')

  end

  def collect_project(manifest_path:, project_name:, build_root:, stage_dir:, output_dir:,
                      object_list:, overlay_root:, compiler:, compiler_target:, sysroot:,
                      optimization_level:, llvm_nm:, llvm_objdump:)
    manifest, archive_root = load_manifest(manifest_path)
    project = manifest.fetch('projects').fetch(project_name)
    source_root, _inputs = validate_project_inputs!(manifest, archive_root, project_name)
    stage_dir = validate_output_path!(stage_dir, build_root: build_root,
      source_roots: [source_root, archive_root])
    output_dir = validate_output_path!(output_dir, build_root: build_root,
      source_roots: [source_root, archive_root])
    require_condition(File.directory?(stage_dir), "missing staged source directory: #{stage_dir}")
    require_condition(!File.symlink?(stage_dir), "refusing symlinked staged source directory: #{stage_dir}")
    stage_receipt_path = File.join(stage_dir, 'source-stage-receipt.json')
    canonical_file(stage_receipt_path, "#{project_name} source-stage receipt")
    stage_receipt = JSON.parse(File.read(stage_receipt_path))
    require_condition(stage_receipt.fetch('manifest_sha256') == sha256(manifest_path),
      "#{project_name} stage receipt is stale for the manifest")
    require_condition(stage_receipt.fetch('profile_recipe_flags') == project.fetch('profile_flags'),
      "#{project_name} stage receipt records incorrect PROF flags")
    validate_stage_receipt!(stage_receipt, manifest_path: manifest_path,
      project_name: project_name, project: project, archive_root: archive_root,
      source_root: source_root, stage_dir: stage_dir)
    expected_adapters = project.fetch('compatibility_adapters')
    recorded_adapters = stage_receipt.fetch('compatibility_adapters')
    require_condition(recorded_adapters.map { |item| item.fetch('staged_path') } ==
      expected_adapters.map { |item| File.join(stage_dir, item.fetch('staged_path')) },
      "#{project_name} staged SDK adapter set is stale")
    recorded_adapters.zip(expected_adapters).each do |recorded, expected|
      source = File.join(File.realpath(sysroot), safe_relative_path(
        expected.fetch('source_sdk_path'), "#{project_name} SDK adapter input"))
      canonical_file(source, "#{project_name} SDK adapter input")
      sdk_input = project.fetch('sdk_inputs').find do |item|
        item.fetch('path') == expected.fetch('source_sdk_path')
      end
      require_condition(sdk_input && recorded.fetch('source_sdk_sha256') == sha256(source) &&
        sha256(source) == sdk_input.fetch('sha256'),
        "#{project_name} stage receipt is stale for SDK adapter input #{source}")
      require_condition(recorded.fetch('staged_sha256') ==
        Digest::SHA256.hexdigest(expected.fetch('contents')),
        "#{project_name} staged SDK adapter content changed")
    end
    expected_source_adapters = project.fetch('source_adapters')
    recorded_source_adapters = stage_receipt.fetch('staged_source_adapters')
    require_condition(recorded_source_adapters.map { |item| item.fetch('source') } ==
      expected_source_adapters.map { |item| item.fetch('source') },
      "#{project_name} staged source adapter set is stale")
    recorded_source_adapters.zip(expected_source_adapters).each do |recorded, expected|
      source = File.join(source_root, safe_relative_path(expected.fetch('source'),
        "#{project_name} source adapter input"))
      canonical_file(source, "#{project_name} source adapter input")
      pinned = project.fetch('inputs').find { |item| item.fetch('path') == expected.fetch('source') }
      require_condition(pinned && recorded.fetch('source_sha256') == sha256(source) &&
        sha256(source) == pinned.fetch('sha256'),
        "#{project_name} staged source adapter input is stale: #{source}")
      destination = File.join(stage_dir, safe_relative_path(expected.fetch('staged_path'),
        "#{project_name} staged source adapter path"))
      canonical_file(destination, "#{project_name} staged source adapter")
      transformed = apply_source_adapters(File.binread(source), expected.fetch('replacements'),
        description: "#{project_name}/#{expected.fetch('source')}")
      require_condition(recorded.fetch('staged_sha256') == sha256(destination) &&
        sha256(destination) == Digest::SHA256.hexdigest(transformed),
        "#{project_name} staged source adapter output is stale: #{destination}")
    end
    expected_headers = project.fetch('staged_headers')
    recorded_headers = stage_receipt.fetch('staged_headers')
    require_condition(recorded_headers.map { |item| item.fetch('source_archive_path') } ==
      expected_headers.map { |item| item.fetch('source_archive_path') },
      "#{project_name} staged header set is stale")
    recorded_headers.zip(expected_headers).each do |recorded, expected|
      source_relative = safe_relative_path(expected.fetch('source_archive_path'),
        "#{project_name} staged header input")
      source = File.join(archive_root, source_relative)
      canonical_file(source, "#{project_name} staged header input")
      pinned = project.fetch('external_inputs').find do |input|
        input.fetch('path') == source_relative
      end
      destination = File.join(stage_dir, safe_relative_path(expected.fetch('staged_path'),
        "#{project_name} staged header path"))
      canonical_file(destination, "#{project_name} staged header")
      require_condition(pinned && sha256(source) == pinned.fetch('sha256') &&
        recorded.fetch('source_sha256') == sha256(source) &&
        sha256(destination) == sha256(source) &&
        recorded.fetch('staged_sha256') == sha256(destination),
        "#{project_name} staged header is stale: #{source_relative}")
    end

    require_condition(optimization_level.to_s.match?(/\A[0-3sSzZ]\z/),
      "invalid CMake optimization level: #{optimization_level}")
    compiler_record = tool_record(compiler, 'Clang')
    nm_record = tool_record(llvm_nm, 'llvm-nm')
    objdump_record = tool_record(llvm_objdump, 'llvm-objdump')

    object_files = File.read(object_list).lines.map(&:strip).reject(&:empty?)
    require_condition(object_files.length == project.fetch('members').length + 1,
      "#{project_name} CMake object count differs from exact PROF recipe membership")
    objects_by_member = {}
    object_files.each do |object_path|
      object_real = canonical_file(object_path, "#{project_name} compiler object")
      require_condition(path_within?(object_real, canonical_directory(build_root, 'build directory')),
        "#{project_name} object was produced outside the build tree: #{object_real}")
      member = object_member_name(object_real)
      require_condition(!objects_by_member.key?(member),
        "duplicate #{project_name} object basename: #{member}")
      objects_by_member[member] = object_real
    end
    expected_members = project.fetch('members').map { |source| source.sub(/\.c\z/, '.o') } +
      [project.fetch('version_member')]
    require_condition(objects_by_member.keys.sort == expected_members.sort,
      "#{project_name} compiled object set differs from the source-derived PROF manifest")

    FileUtils.mkdir_p(output_dir)
    require_condition(File.realpath(output_dir) == output_dir,
      "PROF pool output directory resolved through a symlink: #{output_dir}")
    final_members = expected_members.map do |member|
      object = objects_by_member.fetch(member)
      destination = File.join(output_dir, member)
      write_if_changed(destination, File.binread(object))
      info = object_profile_info(nm: llvm_nm, objdump: llvm_objdump,
        object: destination, member: member)
      if member == project.fetch('version_member')
        all_symbols = nm_symbols(llvm_nm, destination)
        require_condition(all_symbols.any? { |symbol| symbol.fetch('name').match?(/\A_?SGS_VERS\z/) },
          "#{member} lost the vers_string SGS_VERS data symbol")
        require_condition(!info.fetch('profiled_code'),
          "#{member} unexpectedly has instrumented code")
      end
      source = member == project.fetch('version_member') ?
        project.fetch('version_source') : member.sub(/\.o\z/, '.c')
      { 'member' => member, 'source' => source,
        'source_sha256' => member == project.fetch('version_member') ?
          stage_receipt.fetch('version').fetch('source_sha256') :
          project.fetch('inputs').find { |input| input.fetch('path') == source }.fetch('sha256'),
        'cmake_object_sha256' => sha256(object),
        'pool_object_sha256' => sha256(destination),
        'path' => destination }.merge(info)
    end

    recipe_context = {
      'compiler_target' => compiler_target,
      'sysroot' => File.realpath(sysroot),
      'cmake_optimization_level' => optimization_level.to_s,
      'historical_profile_flags' => project.fetch('profile_flags'),
      'common_abi_flags' => %w[-mcpu=M68040 -std=gnu89 -fcommon -fwritable-strings
        -fno-builtin -fno-stack-protector -fno-pic -fno-unwind-tables
        -fno-asynchronous-unwind-tables -msoft-float],
      'version_compatibility_flag' => VERSION_KEEP_FLAG
    }
    receipt = {
      'format' => 'NeXT libsys sound/streams PROF pool receipt v1',
      'scope' => 'source-derived profile_obj pool; no project archive or combined libsys_p.a',
      'project' => project_name,
      'source_root' => source_root,
      'manifest_path' => File.realpath(manifest_path),
      'manifest_sha256' => sha256(manifest_path),
      'stage_receipt_path' => stage_receipt_path,
      'stage_receipt_sha256' => sha256(stage_receipt_path),
      'recipe_files' => project.fetch('recipe_files'),
      'recipe_context' => recipe_context,
      'version' => stage_receipt.fetch('version'),
      'overlay_git' => overlay_provenance(overlay_root),
      'tools' => { 'clang' => compiler_record, 'llvm_nm' => nm_record,
                   'llvm_objdump' => objdump_record },
      'member_count' => final_members.length,
      'profiled_code_members' => final_members.select { |member| member.fetch('profiled_code') }.map { |member| member.fetch('member') },
      'data_only_members' => final_members.reject { |member| member.fetch('profiled_code') }.map { |member| member.fetch('member') },
      'members' => final_members
    }
    receipt_path = File.join(output_dir, 'profile-pool-receipt.json')
    write_if_changed(receipt_path, JSON.pretty_generate(receipt) + "\n")
    puts "Built original #{project_name} PROF profile_obj pool: objects=#{final_members.length} " \
      "instrumented=#{receipt.fetch('profiled_code_members').length}"
    puts "Receipt: #{receipt_path}"
  rescue KeyError, JSON::ParserError => error
    raise Failure, "invalid #{project_name} PROF collection: #{error.message}"
  end

  def self_test!
    expected_sound = "static const char SGS_VERS[160] = \"@(#)LIBRARY:sound  PROJECT:sound-33  " \
      "DEVELOPER:builder  BUILT:Tue Oct 11 12:00:00 UTC 2026\\n\";\n"
    actual_sound = render_version_source(program: 'sound', project: 'sound-33',
      user: 'builder', date: 'Tue Oct 11 12:00:00 UTC 2026')
    require_condition(actual_sound == expected_sound, 'sound vers_string -l rendering mismatch')
    streams = render_version_source(program: 'libstreams_p.a', project: 'streams-21',
      user: 'builder', date: 'Tue Oct 11 12:00:00 UTC 2026')
    require_condition(streams.include?('LIBRARY:libstreams_p.a  PROJECT:streams-21'),
      'streams vers_string -l product rendering mismatch')
    adapter_output = apply_source_adapters(
      "((char *)data_ptr) += data_size*nread;\n(pointer_t *) s_dmaout.data = data;\n",
      EXPECTED.fetch('sound').fetch('source_adapters').first.fetch('replacements'),
      description: 'self-test')
    require_condition(adapter_output ==
      "data_ptr = (char *)data_ptr + data_size*nread;\ns_dmaout.data = data;\n",
      'sound text-included C adapter changed')
    puts 'sound/streams vers_string helper checks passed'
  end

  def project_option_path(options, key)
    value = options.fetch(key)
    return value unless value.is_a?(Hash)

    value.fetch(options.fetch(:project))
  end

  def cli(options)
    if options[:self_test]
      self_test!
      return
    end
    manifest_path = options.fetch(:manifest) { raise Failure, 'missing --manifest' }
    manifest, archive_root = load_manifest(manifest_path)

    if options[:list_inputs]
      all_input_paths(manifest, archive_root).each { |path| puts path }
    elsif options[:validate]
      names = options[:project] ? [options[:project]] : EXPECTED.keys
      names.each { |name| validate_project_inputs!(manifest, archive_root, name) }
      if options[:build_root]
        names.each do |name|
          source_root, = validate_project_inputs!(manifest, archive_root, name)
          validate_output_path!(options.fetch(:stage_dir).fetch(name),
            build_root: options.fetch(:build_root), source_roots: [source_root, archive_root]) if options[:stage_dir]
          validate_output_path!(options.fetch(:profile_dir).fetch(name),
            build_root: options.fetch(:build_root), source_roots: [source_root, archive_root]) if options[:profile_dir]
        end
      end
      puts "Validated original sound/streams PROF recipes and source roots"
    elsif options[:stage]
      stage_project(manifest_path: manifest_path, project_name: options.fetch(:project),
        build_root: options.fetch(:build_root), output_dir: options.fetch(:output_dir),
        overlay_root: options.fetch(:overlay_root))
    elsif options[:collect]
      collect_project(manifest_path: manifest_path, project_name: options.fetch(:project),
        build_root: options.fetch(:build_root),
        stage_dir: project_option_path(options, :stage_dir),
        output_dir: options.fetch(:output_dir), object_list: options.fetch(:object_list),
        overlay_root: options.fetch(:overlay_root), compiler: options.fetch(:compiler),
        compiler_target: options.fetch(:compiler_target), sysroot: options.fetch(:sysroot),
        optimization_level: options.fetch(:optimization_level), llvm_nm: options.fetch(:llvm_nm),
        llvm_objdump: options.fetch(:llvm_objdump))
    else
      raise Failure, 'select --self-test, --list-inputs, --validate, --stage, or --collect'
    end
  rescue KeyError => error
    raise Failure, "missing PROF helper option: #{error.message}"
  end
end

if $PROGRAM_NAME == __FILE__
  options = {}
  OptionParser.new do |parser|
    parser.on('--manifest PATH') { |value| options[:manifest] = value }
    parser.on('--project NAME') { |value| options[:project] = value }
    parser.on('--build-root PATH') { |value| options[:build_root] = value }
    parser.on('--stage-dir PATH') do |value|
      (options[:stage_dir] ||= {})[options.fetch(:project)] = value
    end
    parser.on('--profile-dir PATH') do |value|
      (options[:profile_dir] ||= {})[options.fetch(:project)] = value
    end
    parser.on('--output-dir PATH') { |value| options[:output_dir] = value }
    parser.on('--object-list PATH') { |value| options[:object_list] = value }
    parser.on('--overlay-root PATH') { |value| options[:overlay_root] = value }
    parser.on('--compiler PATH') { |value| options[:compiler] = value }
    parser.on('--compiler-target TRIPLE') { |value| options[:compiler_target] = value }
    parser.on('--sysroot PATH') { |value| options[:sysroot] = value }
    parser.on('--optimization-level LEVEL') { |value| options[:optimization_level] = value }
    parser.on('--llvm-nm PATH') { |value| options[:llvm_nm] = value }
    parser.on('--llvm-objdump PATH') { |value| options[:llvm_objdump] = value }
    parser.on('--list-inputs') { options[:list_inputs] = true }
    parser.on('--validate') { options[:validate] = true }
    parser.on('--stage') { options[:stage] = true }
    parser.on('--collect') { options[:collect] = true }
    parser.on('--self-test') { options[:self_test] = true }
  end.parse!
  begin
    LibsysSoundStreamsProf.cli(options)
  rescue LibsysSoundStreamsProf::Failure => error
    warn "build-libsys-sound-streams-prof.rb: #{error.message}"
    exit 1
  end
end
