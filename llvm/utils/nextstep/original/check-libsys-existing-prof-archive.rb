#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Verify source-derived PROF archives for the maintained libm/objc/libdb sets.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'shellwords'
require 'tempfile'

class LibsysExistingProfileArchiveCheck
  class Failure < StandardError; end

  OUTPUT_ROOT = '/mnt/build/llvm'
  SOURCE_VERSION_SCRIPT = 'sgcmds-18/usr.bin/vers_string/vers_string.csh'
  VERSION_SCRIPT_SHA256 =
    '60dc0be4d5983fc3aa80bc5619e7b55ae4acd9656a58ab43f2a18e5b02380106'
  PROJECT_ORDER = %w[libm objc db].freeze

  def self.inside?(path, parent)
    path == parent || path.start_with?(parent + File::SEPARATOR)
  end

  def self.reject_symlink_components!(path, label)
    expanded = File.expand_path(path)
    current = File::SEPARATOR
    expanded.split(File::SEPARATOR).reject(&:empty?).each do |part|
      current = File.join(current, part)
      next unless File.exist?(current) || File.symlink?(current)
      raise Failure, "#{label} path contains symlink: #{current}" if File.lstat(current).symlink?
    end
  end

  def self.validate_output_paths!(output_root, archive, receipt, forbidden_roots)
    [output_root, archive, receipt].each do |path|
      raise Failure, "path must be absolute: #{path}" unless Pathname.new(path).absolute?
      reject_symlink_components!(path, 'output')
    end
    output_root = File.expand_path(output_root)
    archive = File.expand_path(archive)
    receipt = File.expand_path(receipt)
    allowed_root = File.realpath(OUTPUT_ROOT)
    raise Failure, "output root must be below #{allowed_root}" unless inside?(output_root, allowed_root)
    raise Failure, 'output root must not be the shared output root' if output_root == allowed_root
    [archive, receipt].each do |path|
      raise Failure, "output path is outside output root: #{path}" unless inside?(path, output_root)
      if File.exist?(path)
        stat = File.lstat(path)
        raise Failure, "output path is a symlink: #{path}" if stat.symlink?
        raise Failure, "output path is not a regular file: #{path}" unless stat.file?
        raise Failure, "output path has multiple hard links: #{path}" unless stat.nlink == 1
      end
    end
    raise Failure, 'archive and receipt paths overlap' if archive == receipt || inside?(archive, receipt) || inside?(receipt, archive)

    forbidden_roots.each do |forbidden|
      reject_symlink_components!(forbidden, 'source')
      resolved = File.realpath(forbidden)
      if inside?(output_root, resolved) || inside?(resolved, output_root)
        raise Failure, "output root overlaps protected source/input tree: #{resolved}"
      end
    end
    true
  rescue Errno::ENOENT => error
    raise Failure, "cannot resolve output/source path: #{error.message}"
  end

  def self.parse_manifest(path)
    reject_symlink_components!(path, 'PROF manifest')
    manifest = {
      'projects' => {}, 'version_script' => nil,
      'manifest_path' => File.realpath(path),
      'manifest_sha256' => Digest::SHA256.file(path).hexdigest
    }
    File.readlines(path, chomp: true).each_with_index do |line, index|
      next if line.empty? || line.start_with?('#')
      fields = line.split('|', -1)
      case fields[0]
      when 'version-script'
        raise Failure, "malformed version-script manifest row #{index + 1}" unless fields.length == 3
        raise Failure, 'duplicate version-script manifest row' if manifest['version_script']
        manifest['version_script'] = { 'path' => fields[1], 'sha256' => fields[2] }
      when 'project'
        raise Failure, "malformed project manifest row #{index + 1}" unless fields.length == 6
        _, key, directory, program, version_flags, profile_flags = fields
        raise Failure, "unknown or duplicate project #{key}" unless PROJECT_ORDER.include?(key) && !manifest['projects'].key?(key)
        raise Failure, "unsupported version flags for #{key}" unless version_flags == '-l'
        manifest['projects'][key] = {
          'directory' => directory, 'program' => program,
          'version_flags' => version_flags, 'profile_flags' => profile_flags,
          'recipes' => [], 'sources' => [], 'adapters' => []
        }
      when 'recipe', 'source', 'adapter'
        key = fields[1]
        project = manifest['projects'][key]
        raise Failure, "#{fields[0]} row precedes project row for #{key}" unless project
        case fields[0]
        when 'recipe'
          raise Failure, "malformed recipe manifest row #{index + 1}" unless fields.length == 4
          _, _, relative, sha = fields
          validate_sha!(sha, "recipe #{relative}")
          project['recipes'] << { 'path' => relative, 'sha256' => sha }
        when 'source'
          raise Failure, "malformed source manifest row #{index + 1}" unless fields.length == 5
          _, _, relative, language, sha = fields
          raise Failure, "unsupported source language #{language}" unless %w[C OBJC ASM].include?(language)
          validate_sha!(sha, "source #{relative}")
          project['sources'] << { 'path' => relative, 'language' => language, 'sha256' => sha }
        when 'adapter'
          raise Failure, "malformed adapter manifest row #{index + 1}" unless fields.length == 4
          _, _, relative, sha = fields
          validate_sha!(sha, "adapter #{relative}")
          project['adapters'] << { 'path' => relative, 'sha256' => sha }
        end
      else
        raise Failure, "unknown manifest row #{fields[0].inspect} at line #{index + 1}"
      end
    end
    raise Failure, 'manifest project order differs from libsys target order' unless
      manifest['projects'].keys == PROJECT_ORDER
    raise Failure, 'missing version-script manifest row' unless manifest['version_script']
    manifest['projects'].each do |key, project|
      raise Failure, "#{key} has no recipe records" if project['recipes'].empty?
      raise Failure, "#{key} has no source records" if project['sources'].empty?
      raise Failure, "#{key} has no adapter records" if project['adapters'].empty?
      paths = project['sources'].map { |entry| entry['path'] }
      raise Failure, "#{key} source membership contains duplicates" unless paths.uniq == paths
    end
    unless manifest['version_script']['path'] == SOURCE_VERSION_SCRIPT &&
           manifest['version_script']['sha256'] == VERSION_SCRIPT_SHA256
      raise Failure, 'version script manifest pin differs from the reviewed vers_string -l source'
    end
    manifest
  rescue Errno::ENOENT => error
    raise Failure, "cannot read PROF manifest: #{error.message}"
  end

  def self.validate_sha!(sha, label)
    raise Failure, "invalid SHA-256 for #{label}" unless sha.match?(/\A[0-9a-f]{64}\z/)
  end

  def self.expected_members(group, manifest = nil)
    manifest ||= parse_manifest(File.join(__dir__, 'libsys-existing-prof-manifest.txt'))
    project = manifest.fetch('projects').fetch(group)
    members = project.fetch('sources').map do |source|
      suffix = source.fetch('language') == 'OBJC' ? '.o' : '.obj'
      "#{File.basename(source.fetch('path'))}#{suffix}"
    end
    version_name = { 'libm' => 'libm', 'objc' => 'objc', 'db' => 'db' }.fetch(group)
    version_member = "#{version_name}_vers.c.obj"
    if group == 'libm'
      members.insert(23, version_member)
    else
      members << version_member
    end
    members
  end

  def self.validate_members!(actual, expected, group)
    return if actual == expected

    missing = expected - actual
    extra = actual - expected
    detail = []
    detail << "missing=#{missing.inspect}" unless missing.empty?
    detail << "extra=#{extra.inspect}" unless extra.empty?
    detail << 'member order differs' if missing.empty? && extra.empty?
    raise Failure, "#{group} PROF archive membership differs: #{detail.join('; ')}"
  end

  def self.validate_profile_pool_members!(records, group)
    members = records.map { |record| record.fetch('profile_pool_member') }
    return true if members.uniq.length == members.length

    raise Failure, "#{group} PROF archive maps multiple inputs to one original pool member"
  end

  def self.undefined_symbol?(output, name)
    output.lines.any? { |line| line.strip.split.last == name }
  end

  def self.text_definition?(output)
    output.lines.any? { |line| line.match?(/\A\s*[0-9a-fA-F]+\s+[Tt]\s+/) }
  end

  def self.validate_profile_symbols!(group, member, undefined_symbols, all_symbols,
                                     assembly: false, version: false)
    if undefined_symbol?(undefined_symbols, '_mcount')
      raise Failure, "#{group}/#{member} references _mcount; NeXT gmon.ex requires bare mcount"
    end
    if assembly
      raise Failure, "#{group}/#{member} assembly unexpectedly references mcount" if
        undefined_symbol?(undefined_symbols, 'mcount')
      return false
    end
    if version
      raise Failure, "#{group}/#{member} version object unexpectedly references mcount" if
        undefined_symbol?(undefined_symbols, 'mcount')
      raise Failure, "#{group}/#{member} version object contains code" if text_definition?(all_symbols)
      return false
    end
    has_text_code = text_definition?(all_symbols)
    has_mcount = undefined_symbol?(undefined_symbols, 'mcount')
    if has_text_code
      raise Failure, "#{group}/#{member} has no undefined bare mcount profiling hook" unless has_mcount
      true
    else
      raise Failure, "#{group}/#{member} has mcount but no text code" if has_mcount
      false
    end
  end

  def self.validate_libm_float_policy!(args)
    soft_float = args.include?('-msoft-float')
    native_fpu = args.each_cons(4).any? do |window|
      window == ['-Xclang', '-target-feature', '-Xclang', '+native-fpu']
    end
    fpu_emulation = args.each_cons(4).any? do |window|
      window == ['-Xclang', '-target-feature', '-Xclang', '+fpu-emulation']
    end
    raise Failure, 'libm compile command must select exactly one soft/native FPU policy' if
      soft_float == native_fpu
    raise Failure, 'libm FPU emulation requires the native FPU policy' if
      fpu_emulation && !native_fpu
    { 'mode' => native_fpu ? 'native-fpu' : 'soft-float',
      'fpu_emulation' => fpu_emulation }
  end

  def self.render_version_source(project:, program:, user:, date:, flags: '-l')
    raise Failure, "unsupported original vers_string flags #{flags.inspect}; libraries require -l" unless flags == '-l'
    revision = project.split('-').last
    raise Failure, "project name has no version suffix: #{project}" if revision == project
    "static const char SGS_VERS[160] = \"@(#)LIBRARY:#{program}  PROJECT:#{project}  " \
      "DEVELOPER:#{user}  BUILT:#{date}\\n\";\n"
  end

  def self.expected_libdb_internal_header(original)
    lines = original.lines
    set_indices = lines.each_index.select { |index| lines[index].start_with?('#define _dbSetLen(x,y)') }
    get_indices = lines.each_index.select { |index| lines[index].start_with?('#define _dbGetLen(y,x)') }
    raise Failure, 'expected exactly one historical _dbSetLen definition' unless set_indices.length == 1
    raise Failure, 'expected exactly one historical _dbGetLen definition' unless get_indices.length == 1
    set_index = set_indices.first
    get_index = get_indices.first
    raise Failure, 'unexpected _dbSetLen assignment' unless lines[set_index].include?('*((u_short *) (x)) = ((u_short) y)')
    raise Failure, 'unexpected _dbGetLen assignment' unless lines[get_index].include?('(((u_short) (y)) = *((u_short *) (x))')
    [set_index + 1, get_index + 1].each do |index|
      raise Failure, 'unexpected historical length pointer cast' unless
        lines[index].match?(/\A\s+\(\(u_char \*\) \(x\)\) \+= SS\)\s*\z/)
    end
    raise Failure, 'unexpected _dbSetLen continuation' unless lines[set_index].end_with?("\\\n")
    raise Failure, 'unexpected _dbGetLen continuation' unless lines[get_index].end_with?("\\\n")
    lines[set_index + 1] = lines[set_index + 1].sub('((u_char *) (x)) += SS', '(x) += SS')
    lines[get_index] = lines[get_index].sub('(((u_short) (y)) =', '((y) =')
    lines[get_index + 1] = lines[get_index + 1].sub('((u_char *) (x)) += SS', '(x) += SS')
    lines.join
  end

  def self.safe_write(path, bytes)
    reject_symlink_components!(path, 'receipt output')
    if File.exist?(path)
      stat = File.lstat(path)
      raise Failure, "receipt output is a symlink: #{path}" if stat.symlink?
      raise Failure, "receipt output is not a regular file: #{path}" unless stat.file?
      raise Failure, "receipt output has multiple hard links: #{path}" unless stat.nlink == 1
    end
    FileUtils.mkdir_p(File.dirname(path))
    Tempfile.create([".#{File.basename(path)}.", '.tmp'], File.dirname(path)) do |temporary|
      temporary.binmode
      temporary.write(bytes)
      temporary.flush
      File.chmod(0o644, temporary.path)
      File.rename(temporary.path, path)
    end
  end

  def self.tool_record(path, args)
    reject_symlink_components!(path, 'tool')
    real = File.realpath(path)
    stdout, stderr, status = Open3.capture3(real, *args)
    raise Failure, "could not query #{real}: #{stderr}#{stdout}" unless status.success?
    { 'path' => real, 'sha256' => Digest::SHA256.file(real).hexdigest,
      'version' => stdout.lines.first.to_s.strip }
  end

  def self.verify_recipe!(group, project, source_root, manifest)
    recipes = project.fetch('recipes').map do |recipe|
      path = File.join(source_root, recipe.fetch('path'))
      reject_symlink_components!(path, 'archived recipe')
      raise Failure, "missing archived recipe #{path}" unless File.file?(path)
      actual = Digest::SHA256.file(path).hexdigest
      raise Failure, "#{group} archived recipe changed: #{path}" unless actual == recipe.fetch('sha256')
      { 'path' => File.realpath(path), 'sha256' => actual }
    end
    source_records = project.fetch('sources').map do |source|
      path = File.join(source_root, project.fetch('directory'), source.fetch('path'))
      reject_symlink_components!(path, 'archived source')
      raise Failure, "missing archived source #{path}" unless File.file?(path)
      actual = Digest::SHA256.file(path).hexdigest
      raise Failure, "#{group} source changed: #{path}" unless actual == source.fetch('sha256')
      source.merge('absolute_path' => File.realpath(path))
    end
    adapters = project.fetch('adapters').map do |adapter|
      path = File.join(__dir__, adapter.fetch('path'))
      reject_symlink_components!(path, 'adapter')
      raise Failure, "missing adapter input #{path}" unless File.file?(path)
      actual = Digest::SHA256.file(path).hexdigest
      raise Failure, "#{group} adapter input changed: #{path}" unless actual == adapter.fetch('sha256')
      { 'path' => File.realpath(path), 'sha256' => actual }
    end
    version_path = File.join(source_root, manifest.fetch('version_script').fetch('path'))
    actual_version_sha = Digest::SHA256.file(version_path).hexdigest
    raise Failure, 'archived vers_string -l recipe changed' unless
      actual_version_sha == manifest.fetch('version_script').fetch('sha256')
    { 'recipes' => recipes, 'sources' => source_records, 'adapters' => adapters,
      'version_script' => { 'path' => File.realpath(version_path), 'sha256' => actual_version_sha },
      'profile_flags' => project.fetch('profile_flags'),
      'version_flags' => project.fetch('version_flags'),
      'version_program' => project.fetch('program') }
  end

  def self.validate_compile_commands!(group, project, options, recipe)
    reject_symlink_components!(options.fetch(:compile_commands), 'compile commands')
    commands_path = File.realpath(options.fetch(:compile_commands))
    raise Failure, 'compile commands are outside the build root' unless
      inside?(commands_path, File.realpath(options.fetch(:build_root)))
    commands = JSON.parse(File.read(commands_path))
    target = options.fetch(:target)
    object_dir = File.expand_path(options.fetch(:object_dir), options.fetch(:build_root))
    selected = commands.filter_map do |entry|
      args = Shellwords.split(entry.fetch('command'))
      output_index = args.index('-o')
      next unless output_index && args[output_index + 1]
      output_path = File.expand_path(args[output_index + 1], entry.fetch('directory'))
      next unless inside?(output_path, object_dir)
      [entry, args, output_path]
    end
    expected_sources = project.fetch('sources').map do |source|
      base = case group
             when 'libm' then File.join(options.fetch(:source_root), project.fetch('directory'), source.fetch('path'))
             else File.join(options.fetch(:stage_root), source.fetch('path'))
             end
      File.realpath(base)
    end
    expected_sources << File.realpath(options.fetch(:version_source))
    by_source = selected.group_by { |entry, _, _| File.realpath(File.expand_path(entry.fetch('file'), entry.fetch('directory'))) }
    duplicate_sources = by_source.select { |_, entries| entries.length != 1 }.keys
    raise Failure, "#{group} PROF compile database has duplicate source commands: #{duplicate_sources.inspect}" unless duplicate_sources.empty?
    actual_sources = by_source.keys
    raise Failure, "#{group} PROF compile database sources differ: missing=#{(expected_sources - actual_sources).inspect} extra=#{(actual_sources - expected_sources).inspect}" unless
      actual_sources.sort == expected_sources.sort

    compiler = File.realpath(options.fetch(:compiler))
    expected_original_flags = case group
                              when 'libm' then %w[-DIEEE -DNeXT_MOD -DINLINE_MATH]
                              when 'objc' then %w[-Wimplicit]
                              when 'db' then %w[-g]
                              end
    entries = selected.map do |entry, args, output_path|
      source_path = File.realpath(File.expand_path(entry.fetch('file'), entry.fetch('directory')))
      source = project.fetch('sources').find do |candidate|
        candidate_path = if group == 'libm'
                           File.join(options.fetch(:source_root), project.fetch('directory'), candidate.fetch('path'))
                         else
                           File.join(options.fetch(:stage_root), candidate.fetch('path'))
                         end
        File.realpath(candidate_path) == source_path
      end
      is_assembly = source && source.fetch('language') == 'ASM'
      raise Failure, "#{group} PROF command uses unexpected compiler #{args.first}" unless File.realpath(args.first) == compiler
      float_policy = group == 'libm' ? validate_libm_float_policy!(args) : nil
      if is_assembly
        raise Failure, "#{group} assembly command was profiled: #{source.fetch('path')}" if args.include?('-pg') || args.include?('-fno-omit-frame-pointer')
      else
        %w[-pg -fno-omit-frame-pointer].each do |flag|
          raise Failure, "#{group} source command lacks #{flag}: #{source_path}" unless args.include?(flag)
        end
        expected_original_flags.each do |flag|
          raise Failure, "#{group} source command lacks archived flag #{flag}: #{source_path}" unless args.include?(flag)
        end
        required_include = case group
                           when 'libm' then options.fetch(:adapter_root)
                           when 'objc', 'db' then options.fetch(:stage_root)
                           end
        required_include = File.realpath(required_include)
        has_required_include = args.any? { |arg| arg == "-I#{required_include}" } ||
          args.each_cons(2).any? { |left, right| left == '-I' && File.realpath(right) == required_include }
        raise Failure, "#{group} source command lacks required staged include directory #{required_include}: #{source_path}" unless has_required_include
        unless args.any? { |flag| flag.match?(/\A-O(?:[0-3sz])?\z/) }
          raise Failure, "#{group} source command lacks the original optimized profile mode: #{source_path}"
        end
      end
      { 'source' => source_path, 'output' => output_path,
        'command_sha256' => Digest::SHA256.hexdigest(args.join("\0")),
        'flags' => args.select { |arg| arg.start_with?('-') &&
          (arg == '-pg' || arg == '-fno-omit-frame-pointer' || expected_original_flags.include?(arg) || arg.match?(/\A-O/)) },
        'float_policy' => float_policy }.compact
    end
    float_policies = entries.filter_map { |entry| entry['float_policy'] }.uniq
    raise Failure, 'libm PROF commands use inconsistent native/soft FPU policies' if float_policies.length > 1
    { 'path' => commands_path, 'sha256' => Digest::SHA256.file(commands_path).hexdigest,
      'target' => target, 'object_dir' => object_dir, 'compiler' => tool_record(compiler, ['--version']),
      'float_policy' => float_policies.first,
      'commands' => entries.sort_by { |entry| entry.fetch('source') } }
  rescue JSON::ParserError, KeyError, Errno::ENOENT => error
    raise Failure, "could not validate #{group} PROF compile commands: #{error.message}"
  end

  def self.verify_version!(group, project, version_source, version_receipt, source_root, build_root, manifest)
    reject_symlink_components!(version_source, 'version source')
    reject_symlink_components!(version_receipt, 'version receipt')
    real_build_root = File.realpath(build_root)
    raise Failure, "#{group} version source is outside the build tree" unless
      inside?(File.realpath(version_source), real_build_root)
    raise Failure, "#{group} version receipt is outside the build tree" unless
      inside?(File.realpath(version_receipt), real_build_root)
    expected_source = File.realpath(version_source)
    receipt = JSON.parse(File.read(version_receipt))
    script = File.join(source_root, manifest.fetch('version_script').fetch('path'))
    script_sha = Digest::SHA256.file(script).hexdigest
    helper = File.join(__dir__, 'prepare-libsys-prof-version.rb')
    helper_sha = Digest::SHA256.file(helper).hexdigest
    raise Failure, "#{group} version receipt format differs" unless
      receipt.fetch('format') == 'NeXT vers_string -l library output receipt v1'
    raise Failure, "#{group} version recipe must use vers_string -l" unless
      receipt.fetch('command') == "vers_string -l #{project.fetch('program')}"
    raise Failure, "#{group} version project metadata differs" unless
      receipt.fetch('project') == project.fetch('directory') &&
      receipt.fetch('program') == project.fetch('program') &&
      receipt.fetch('version_flags') == project.fetch('version_flags')
    raise Failure, "#{group} version script provenance differs" unless
      receipt.fetch('script_sha256') == script_sha && script_sha == VERSION_SCRIPT_SHA256
    raise Failure, "#{group} version helper provenance differs" unless
      File.realpath(receipt.fetch('helper_path')) == File.realpath(helper) &&
      receipt.fetch('helper_sha256') == helper_sha
    raise Failure, "#{group} version manifest provenance differs" unless
      File.realpath(receipt.fetch('manifest_path')) == manifest.fetch('manifest_path') &&
      receipt.fetch('manifest_sha256') == manifest.fetch('manifest_sha256')
    raise Failure, "#{group} version source path differs" unless File.realpath(receipt.fetch('source_path')) == expected_source
    source_bytes = File.binread(expected_source)
    expected_bytes = render_version_source(project: project.fetch('directory'),
      program: project.fetch('program'), user: receipt.fetch('user'),
      date: receipt.fetch('build_date'), flags: project.fetch('version_flags'))
    raise Failure, "#{group} version source is not original -l output" unless source_bytes == expected_bytes
    raise Failure, "#{group} version source hash differs from receipt" unless
      Digest::SHA256.hexdigest(source_bytes) == receipt.fetch('source_sha256')
    { 'command' => receipt.fetch('command'), 'version_flags' => project.fetch('version_flags'),
      'script' => { 'path' => File.realpath(script), 'sha256' => script_sha },
      'source' => { 'path' => expected_source, 'sha256' => Digest::SHA256.hexdigest(source_bytes) },
      'receipt_sha256' => Digest::SHA256.file(version_receipt).hexdigest }
  rescue JSON::ParserError, KeyError, Errno::ENOENT => error
    raise Failure, "could not validate #{group} version receipt: #{error.message}"
  end

  def self.validate_adapter!(group, project, options, recipe)
    case group
    when 'libm'
      reject_symlink_components!(options.fetch(:adapter_root), 'libm SDK adapter root')
      receipt_path = File.realpath(options.fetch(:adapter_receipt))
      raise Failure, 'libm SDK adapter receipt is outside the build tree' unless
        inside?(receipt_path, File.realpath(options.fetch(:build_root)))
      adapter = JSON.parse(File.read(receipt_path))
      raise Failure, 'libm SDK adapter schema changed' unless adapter.fetch('schema') == 'llvm-nextstep-libm-sdk-adapter-v1'
      expected_sysroot = File.realpath(options.fetch(:sysroot))
      raise Failure, 'libm SDK adapter used another sysroot' unless File.realpath(adapter.fetch('sysroot')) == expected_sysroot
      helper = File.join(__dir__, 'prepare-libm-sdk.rb')
      helper_sha = Digest::SHA256.file(helper).hexdigest
      pinned_helper = project.fetch('adapters').find { |entry| entry.fetch('path') == 'prepare-libm-sdk.rb' }
      raise Failure, 'libm SDK adapter helper provenance differs' unless pinned_helper && helper_sha == pinned_helper.fetch('sha256')
      %w[math.h ansi/m68k/math.h].each do |relative|
        file = adapter.fetch('files').fetch(relative)
        input_rel = relative == 'math.h' ? 'usr/include/ansi/math.h' : 'usr/include/ansi/m68k/math.h'
        input_path = File.join(expected_sysroot, input_rel)
        raise Failure, "libm SDK adapter input changed: #{relative}" unless
          Digest::SHA256.file(input_path).hexdigest == file.fetch('input_sha256')
        output_path = File.join(options.fetch(:adapter_root), relative)
        reject_symlink_components!(output_path, 'libm SDK adapter output')
        actual = Digest::SHA256.file(output_path).hexdigest
        raise Failure, "libm SDK adapter output changed: #{relative}" unless actual == file.fetch('adapter_sha256')
      end
      { 'path' => receipt_path, 'sha256' => Digest::SHA256.file(receipt_path).hexdigest,
        'adapter_sha256' => helper_sha, 'inputs' => adapter.fetch('files') }
    when 'objc'
      reject_symlink_components!(options.fetch(:stage_root), 'objc stage root')
      raise Failure, 'objc stage root is outside the build tree' unless
        inside?(File.realpath(options.fetch(:stage_root)), File.realpath(options.fetch(:build_root)))
      stage_receipt = File.join(options.fetch(:stage_root), 'inputs.json')
      reject_symlink_components!(stage_receipt, 'objc adapter receipt')
      adapter = JSON.parse(File.read(stage_receipt))
      expected_source_root = File.realpath(File.join(options.fetch(:source_root), project.fetch('directory')))
      raise Failure, 'objc adapter source root differs' unless File.realpath(adapter.fetch('source_dir')) == expected_source_root
      helper = File.join(__dir__, 'prepare-objc.rb')
      helper_sha = Digest::SHA256.file(helper).hexdigest
      raise Failure, 'objc adapter helper provenance differs' unless adapter.fetch('adapter_sha256') == helper_sha
      project.fetch('sources').each do |source|
        rel = source.fetch('path')
        input_sha = adapter.fetch('inputs').fetch(rel)
        raise Failure, "objc adapter source hash differs: #{rel}" unless input_sha == source.fetch('sha256')
        output_sha = adapter.fetch('outputs').fetch(rel)
        actual = Digest::SHA256.file(File.join(options.fetch(:stage_root), rel)).hexdigest
        raise Failure, "objc staged PROF input differs: #{rel}" unless output_sha == actual
      end
      actual_names = Dir.children(options.fetch(:stage_root)).sort
      expected_names = adapter.fetch('outputs').keys + %w[inputs.json .prepare-objc-fingerprint]
      raise Failure, 'objc staging file set differs from adapter receipt' unless actual_names == expected_names.sort
      { 'path' => File.realpath(stage_receipt), 'sha256' => Digest::SHA256.file(stage_receipt).hexdigest,
        'adapter_sha256' => helper_sha, 'inputs' => adapter.fetch('inputs'), 'outputs' => adapter.fetch('outputs') }
    when 'db'
      helper = File.join(__dir__, 'prepare-libdb.rb')
      patch = File.join(__dir__, 'libdb-compat.patch')
      stage_root = File.realpath(options.fetch(:stage_root))
      reject_symlink_components!(stage_root, 'libdb stage root')
      raise Failure, 'libdb stage root is outside the build tree' unless
        inside?(stage_root, File.realpath(options.fetch(:build_root)))
      expected_files = project.fetch('sources').map { |source| source.fetch('path') } + %w[db.h defaults.h internal.h]
      stamp = File.join(stage_root, '.prepare-libdb-fingerprint')
      actual_names = Dir.children(stage_root).sort
      raise Failure, 'libdb staging file set differs from the guarded adapter recipe' unless
        actual_names == (expected_files + ['.prepare-libdb-fingerprint']).sort
      expected_files.each do |rel|
        path = File.join(stage_root, rel)
        stat = File.lstat(path)
        raise Failure, "libdb stage file is a symlink: #{rel}" if stat.symlink?
        raise Failure, "libdb stage file has multiple hard links: #{rel}" unless stat.nlink == 1
      end
      source_root = File.join(options.fetch(:source_root), project.fetch('directory'))
      digest = Digest::SHA256.new
      (project.fetch('sources').map { |source| source.fetch('path') } + %w[db.h defaults.h internal.h]).sort.each do |rel|
        input_sha = Digest::SHA256.file(File.join(source_root, rel)).hexdigest
        digest.update("file\0#{rel}\0#{input_sha}\0")
      end
      patch_sha = Digest::SHA256.file(patch).hexdigest
      digest.update("patch\0#{patch_sha}\0")
      raise Failure, 'libdb staging fingerprint differs from original source/patch inputs' unless File.read(stamp).strip == digest.hexdigest
      project.fetch('sources').each do |source|
        rel = source.fetch('path')
        raise Failure, "libdb staged source changed: #{rel}" unless
          Digest::SHA256.file(File.join(stage_root, rel)).hexdigest == source.fetch('sha256')
      end
      %w[db.h defaults.h].each do |rel|
        raise Failure, "libdb staged header changed: #{rel}" unless
          Digest::SHA256.file(File.join(stage_root, rel)).hexdigest == Digest::SHA256.file(File.join(source_root, rel)).hexdigest
      end
      original_header = File.binread(File.join(source_root, 'internal.h'))
      expected_header = expected_libdb_internal_header(original_header)
      raise Failure, 'libdb staged internal.h differs from the guarded compatibility patch' unless
        File.binread(File.join(stage_root, 'internal.h')) == expected_header
      { 'path' => stage_root, 'fingerprint' => digest.hexdigest,
        'helper' => { 'path' => File.realpath(helper), 'sha256' => Digest::SHA256.file(helper).hexdigest },
        'patch' => { 'path' => File.realpath(patch), 'sha256' => patch_sha },
        'internal_header_sha256' => Digest::SHA256.file(File.join(stage_root, 'internal.h')).hexdigest }
    end
  rescue JSON::ParserError, KeyError, Errno::ENOENT => error
    raise Failure, "could not validate #{group} adapter provenance: #{error.message}"
  end

  def self.run!(options)
    %i[group archive ar nm source_root build_root output_root receipt manifest
       compile_commands object_dir target compiler version_source version_receipt
       stage_root].each do |key|
      raise Failure, "missing --#{key.to_s.tr('_', '-')}" unless options[key]
    end
    group = options.fetch(:group)
    manifest = parse_manifest(options.fetch(:manifest))
    project = manifest.fetch('projects').fetch(group)
    source_root = File.realpath(options.fetch(:source_root))
    build_root = File.realpath(options.fetch(:build_root))
    validate_output_paths!(options.fetch(:output_root), options.fetch(:archive),
      options.fetch(:receipt), [source_root, __dir__])
    recipe = verify_recipe!(group, project, source_root, manifest)
    version = verify_version!(group, project, options.fetch(:version_source),
      options.fetch(:version_receipt), source_root, build_root, manifest)
    adapter = validate_adapter!(group, project, options, recipe)
    compile = validate_compile_commands!(group, project,
      options.merge(source_root: source_root, build_root: build_root), recipe)

    ar = File.realpath(options.fetch(:ar))
    nm = File.realpath(options.fetch(:nm))
    archive = File.realpath(options.fetch(:archive))
    archive_members, ar_error, ar_status = Open3.capture3(ar, 't', archive)
    raise Failure, "could not list #{archive}: #{ar_error}" unless ar_status.success?
    actual = archive_members.lines.map(&:strip)
    expected = expected_members(group, manifest)
    validate_members!(actual, expected, group)
    member_records = actual.each_with_index.map do |member, member_index|
      bytes, extract_error, extract_status = Open3.capture3(ar, 'p', archive, member)
      raise Failure, "could not extract #{archive}(#{member}): #{extract_error}" unless extract_status.success?
      Tempfile.create(['next-libsys-prof-', '.o']) do |object|
        object.binmode
        object.write(bytes)
        object.flush
        undefined, nm_error, nm_status = Open3.capture3(nm, '-u', object.path)
        raise Failure, "llvm-nm -u failed for #{member}: #{nm_error}" unless nm_status.success?
        symbols, symbols_error, symbols_status = Open3.capture3(nm, '-a', object.path)
        raise Failure, "llvm-nm -a failed for #{member}: #{symbols_error}" unless symbols_status.success?
        is_assembly = member.end_with?('.s.obj')
        is_version = member.end_with?('_vers.c.obj')
        instrumented = validate_profile_symbols!(group, member, undefined, symbols,
          assembly: is_assembly, version: is_version)
        source_index = if is_version
                         nil
                       elsif group == 'libm' && member_index > 23
                         member_index - 1
                       else
                         member_index
                       end
        source = source_index && project.fetch('sources').fetch(source_index)
        pool_member = if is_version
                        member.sub(/\.c\.obj\z/, '.o')
                      else
                        File.basename(source.fetch('path')).sub(/\.(?:c|m|s)\z/, '.o')
                      end
        source_path = if is_version
                        File.realpath(options.fetch(:version_source))
                      else
                        File.realpath(File.join(source_root, project.fetch('directory'), source.fetch('path')))
                      end
        { 'member' => member, 'sha256' => Digest::SHA256.hexdigest(bytes),
          'undefined_symbols_sha256' => Digest::SHA256.hexdigest(undefined),
          'profile_pool_member' => pool_member, 'source' => source_path,
          'kind' => is_assembly ? 'assembly' : (is_version ? 'version' : 'source'),
          'instrumented' => instrumented }
      end
    end
    validate_profile_pool_members!(member_records, group)
    receipt = {
      'format' => 'NeXT libsys existing PROF archive receipt v1',
      'group' => group,
      'recipe' => recipe.merge('manifest_path' => manifest.fetch('manifest_path'),
        'manifest_sha256' => manifest.fetch('manifest_sha256')),
      'adapter' => adapter,
      'version' => version,
      'compile' => compile,
      'archive' => { 'path' => archive, 'sha256' => Digest::SHA256.file(archive).hexdigest,
        'members' => actual, 'member_objects' => member_records },
      'tools' => { 'llvm-ar' => tool_record(ar, ['--version']),
        'llvm-nm' => tool_record(nm, ['--version']) }
    }
    safe_write(options.fetch(:receipt), JSON.pretty_generate(receipt) + "\n")
    puts "Verified libsys #{group} PROF archive: #{actual.length} exact members, instrumented source hooks, version -l"
  end

  def self.self_test!
    manifest = parse_manifest(File.join(__dir__, 'libsys-existing-prof-manifest.txt'))
    raise 'source membership changed' unless manifest.fetch('projects').values.map { |entry| entry.fetch('sources').length } == [30, 17, 11]
    raise 'libm version object order changed' unless expected_members('libm', manifest)[23] == 'libm_vers.c.obj'
    raise 'objc assembly ordering changed' unless expected_members('objc', manifest)[16, 2] == %w[objc-msg.s.obj objc_vers.c.obj]
    raise 'database version object order changed' unless expected_members('db', manifest).last == 'db_vers.c.obj'
    validate_profile_symbols!('libm', 'x.c.obj', "         U mcount\n", "00000000 T x\n")
    validate_profile_symbols!('objc', 'objc-msg.s.obj', "         U _objc_msgSend\n", "00000000 T _objc_msgSend\n", assembly: true)
    validate_profile_symbols!('db', 'db_vers.c.obj', '', "00000000 d SGS_VERS\n", version: true)
    begin
      validate_profile_symbols!('db', 'bad.c.obj', "         U _mcount\n", "00000000 T f\n")
      raise 'prefixed mcount passed'
    rescue Failure => error
      raise unless error.message.include?('bare mcount')
    end
    begin
      validate_version_flags = render_version_source(project: 'libdb-25', program: 'libdb_p.a',
        user: 'builder', date: 'now', flags: '-c')
      raise 'program version mode passed'
    rescue Failure => error
      raise unless error.message.include?('require -l')
    end
    puts 'libsys existing PROF archive checker self-test passed'
  end
end

if $PROGRAM_NAME == __FILE__
  options = {}
  OptionParser.new do |parser|
    parser.on('--self-test') { options[:self_test] = true }
    parser.on('--validate-paths') { options[:validate_paths] = true }
    parser.on('--group NAME') { |value| options[:group] = value }
    parser.on('--archive FILE') { |value| options[:archive] = value }
    parser.on('--ar FILE') { |value| options[:ar] = value }
    parser.on('--nm FILE') { |value| options[:nm] = value }
    parser.on('--source-root DIR') { |value| options[:source_root] = value }
    parser.on('--stage-root DIR') { |value| options[:stage_root] = value }
    parser.on('--adapter-receipt FILE') { |value| options[:adapter_receipt] = value }
    parser.on('--adapter-root DIR') { |value| options[:adapter_root] = value }
    parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
    parser.on('--build-root DIR') { |value| options[:build_root] = value }
    parser.on('--output-root DIR') { |value| options[:output_root] = value }
    parser.on('--receipt FILE') { |value| options[:receipt] = value }
    parser.on('--manifest FILE') { |value| options[:manifest] = value }
    parser.on('--compile-commands FILE') { |value| options[:compile_commands] = value }
    parser.on('--object-dir DIR') { |value| options[:object_dir] = value }
    parser.on('--target NAME') { |value| options[:target] = value }
    parser.on('--compiler FILE') { |value| options[:compiler] = value }
    parser.on('--version-source FILE') { |value| options[:version_source] = value }
    parser.on('--version-receipt FILE') { |value| options[:version_receipt] = value }
  end.parse!

  begin
    if options.delete(:self_test)
      raise LibsysExistingProfileArchiveCheck::Failure, 'unexpected arguments' unless ARGV.empty?
      LibsysExistingProfileArchiveCheck.self_test!
    elsif options.delete(:validate_paths)
      raise LibsysExistingProfileArchiveCheck::Failure, 'unexpected arguments' unless ARGV.empty?
      required = %i[output_root archive receipt source_root]
      required.each do |key|
        raise LibsysExistingProfileArchiveCheck::Failure,
          "missing --#{key.to_s.tr('_', '-')}" unless options[key]
      end
      LibsysExistingProfileArchiveCheck.validate_output_paths!(options.fetch(:output_root),
        options.fetch(:archive), options.fetch(:receipt), [options.fetch(:source_root), __dir__])
      puts 'libsys PROF output paths are disjoint and symlink-free'
    else
      raise LibsysExistingProfileArchiveCheck::Failure, 'unexpected arguments' unless ARGV.empty?
      LibsysExistingProfileArchiveCheck.run!(options)
    end
  rescue LibsysExistingProfileArchiveCheck::Failure => error
    warn "libsys PROF archive check failed: #{error.message}"
    exit 1
  end
end
