#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Read-only source/recipe manifest utilities for the archived PROF recipes.
require 'digest'
require 'fileutils'
require 'pathname'
require 'tempfile'

module LibsysProfManifest
  class Failure < StandardError; end
  OUTPUT_ROOT = '/mnt/build/llvm'
  SOURCE_VERSION_SCRIPT = 'sgcmds-18/usr.bin/vers_string/vers_string.csh'
  VERSION_SCRIPT_SHA256 = '60dc0be4d5983fc3aa80bc5619e7b55ae4acd9656a58ab43f2a18e5b02380106'
  PROJECT_ORDER = %w[libm objc db].freeze
  module_function

  def inside?(path, parent)
    path == parent || path.start_with?(parent + File::SEPARATOR)
  end

  def reject_symlink_components!(path, label)
    current = File::SEPARATOR
    File.expand_path(path).split(File::SEPARATOR).reject(&:empty?).each do |part|
      current = File.join(current, part)
      next unless File.exist?(current) || File.symlink?(current)
      raise Failure, "#{label} path contains symlink: #{current}" if File.lstat(current).symlink?
    end
  end

  def validate_output_paths!(output_root, archive, receipt, forbidden_roots)
    [output_root, archive, receipt].each do |path|
      raise Failure, "path must be absolute: #{path}" unless Pathname.new(path).absolute?
      reject_symlink_components!(path, 'output')
    end
    output_root, archive, receipt = [output_root, archive, receipt].map { |path| File.expand_path(path) }
    allowed_root = File.realpath(OUTPUT_ROOT)
    raise Failure, "output root must be below #{allowed_root}" unless inside?(output_root, allowed_root)
    raise Failure, 'output root must not be the shared output root' if output_root == allowed_root
    [archive, receipt].each do |path|
      raise Failure, "output path is outside output root: #{path}" unless inside?(path, output_root)
      next unless File.exist?(path)
      stat = File.lstat(path)
      raise Failure, "output path is a symlink: #{path}" if stat.symlink?
      raise Failure, "output path is not a regular file: #{path}" unless stat.file?
      raise Failure, "output path has multiple hard links: #{path}" unless stat.nlink == 1
    end
    raise Failure, 'archive and receipt paths overlap' if
      archive == receipt || inside?(archive, receipt) || inside?(receipt, archive)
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

  def validate_sha!(sha, label)
    raise Failure, "invalid SHA-256 for #{label}" unless sha.match?(/\A[0-9a-f]{64}\z/)
  end

  def parse_manifest(path)
    reject_symlink_components!(path, 'PROF manifest')
    manifest = { 'projects' => {}, 'version_script' => nil,
      'manifest_path' => File.realpath(path), 'manifest_sha256' => Digest::SHA256.file(path).hexdigest }
    File.readlines(path, chomp: true).each_with_index do |line, index|
      next if line.empty? || line.start_with?('#')
      fields = line.split('|', -1)
      case fields[0]
      when 'version-script'
        raise Failure, "malformed version-script row #{index + 1}" unless fields.length == 3
        raise Failure, 'duplicate version-script row' if manifest['version_script']
        manifest['version_script'] = { 'path' => fields[1], 'sha256' => fields[2] }
      when 'project'
        raise Failure, "malformed project row #{index + 1}" unless fields.length == 6
        _, key, directory, program, version_flags, profile_flags = fields
        raise Failure, "unknown or duplicate project #{key}" unless
          PROJECT_ORDER.include?(key) && !manifest['projects'].key?(key)
        raise Failure, "unsupported version flags for #{key}" unless version_flags == '-l'
        manifest['projects'][key] = { 'directory' => directory, 'program' => program,
          'version_flags' => version_flags, 'profile_flags' => profile_flags,
          'recipes' => [], 'sources' => [] }
      when 'recipe', 'source'
        project = manifest['projects'][fields[1]]
        raise Failure, "#{fields[0]} row precedes project row" unless project
        if fields[0] == 'recipe'
          raise Failure, "malformed recipe row #{index + 1}" unless fields.length == 4
          _, _, relative, sha = fields
          validate_sha!(sha, "recipe #{relative}")
          project['recipes'] << { 'path' => relative, 'sha256' => sha }
        else
          raise Failure, "malformed source row #{index + 1}" unless fields.length == 5
          _, _, relative, language, sha = fields
          raise Failure, "unsupported source language #{language}" unless %w[C OBJC ASM].include?(language)
          validate_sha!(sha, "source #{relative}")
          project['sources'] << { 'path' => relative, 'language' => language, 'sha256' => sha }
        end
      else
        raise Failure, "unsupported manifest row #{fields[0].inspect} at line #{index + 1}"
      end
    end
    raise Failure, 'manifest project order differs from target order' unless manifest['projects'].keys == PROJECT_ORDER
    raise Failure, 'missing version-script row' unless manifest['version_script']
    manifest['projects'].each do |key, project|
      raise Failure, "#{key} has no recipe records" if project['recipes'].empty?
      raise Failure, "#{key} has no source records" if project['sources'].empty?
      paths = project['sources'].map { |entry| entry['path'] }
      raise Failure, "#{key} source membership contains duplicates" unless paths.uniq == paths
    end
    version = manifest.fetch('version_script')
    raise Failure, 'version-script pin differs from archived vers_string -l source' unless
      version['path'] == SOURCE_VERSION_SCRIPT && version['sha256'] == VERSION_SCRIPT_SHA256
    manifest
  rescue Errno::ENOENT => error
    raise Failure, "cannot read PROF manifest: #{error.message}"
  end

  def expected_members(group, manifest = nil)
    manifest ||= parse_manifest(File.join(__dir__, 'libsys-existing-prof-manifest.txt'))
    project = manifest.fetch('projects').fetch(group)
    members = project.fetch('sources').map do |source|
      suffix = source.fetch('language') == 'OBJC' ? '.o' : '.obj'
      "#{File.basename(source.fetch('path'))}#{suffix}"
    end
    version_member = "#{ { 'libm' => 'libm', 'objc' => 'objc', 'db' => 'db' }.fetch(group) }_vers.c.obj"
    group == 'libm' ? members.insert(23, version_member) : members << version_member
    members
  end

  def validate_profile_pool_members!(records, group)
    members = records.map { |record| record.fetch('profile_pool_member') }
    return true if members.uniq.length == members.length
    raise Failure, "#{group} PROF archive maps multiple inputs to one original pool member"
  end

  def undefined_symbol?(output, name)
    output.lines.any? { |line| line.strip.split.last == name }
  end

  def text_definition?(output)
    output.lines.any? { |line| line.match?(/\A\s*[0-9a-fA-F]+\s+[Tt]\s+/) }
  end

  def validate_profile_symbols!(group, member, undefined_symbols, all_symbols,
                                 assembly: false, version: false)
    raise Failure, "#{group}/#{member} references _mcount; use bare mcount" if undefined_symbol?(undefined_symbols, '_mcount')
    if assembly
      raise Failure, "#{group}/#{member} assembly unexpectedly references mcount" if undefined_symbol?(undefined_symbols, 'mcount')
      return false
    end
    if version
      raise Failure, "#{group}/#{member} version unexpectedly references mcount" if undefined_symbol?(undefined_symbols, 'mcount')
      raise Failure, "#{group}/#{member} version object contains code" if text_definition?(all_symbols)
      return false
    end
    has_code = text_definition?(all_symbols)
    has_mcount = undefined_symbol?(undefined_symbols, 'mcount')
    raise Failure, "#{group}/#{member} has no undefined bare mcount profiling hook" if has_code && !has_mcount
    raise Failure, "#{group}/#{member} has mcount but no text code" if !has_code && has_mcount
    has_code
  end

  def validate_libm_float_policy!(args)
    soft_float = args.include?('-msoft-float')
    native_fpu = args.each_cons(4).any? { |window| window == ['-Xclang', '-target-feature', '-Xclang', '+native-fpu'] }
    fpu_emulation = args.each_cons(4).any? { |window| window == ['-Xclang', '-target-feature', '-Xclang', '+fpu-emulation'] }
    raise Failure, 'libm command must select exactly one soft/native FPU policy' if soft_float == native_fpu
    raise Failure, 'libm FPU emulation requires native FPU policy' if fpu_emulation && !native_fpu
    { 'mode' => native_fpu ? 'native-fpu' : 'soft-float', 'fpu_emulation' => fpu_emulation }
  end

  def render_version_source(project:, program:, user:, date:, flags: '-l')
    raise Failure, "unsupported vers_string flags #{flags.inspect}; libraries require -l" unless flags == '-l'
    revision = project.split('-').last
    raise Failure, "project name has no version suffix: #{project}" if revision == project
    "static const char SGS_VERS[160] = \"@(#)LIBRARY:#{program}  PROJECT:#{project}  " \
      "DEVELOPER:#{user}  BUILT:#{date}\\n\";\n"
  end

  def safe_write(path, bytes)
    reject_symlink_components!(path, 'generated version source')
    if File.exist?(path)
      stat = File.lstat(path)
      raise Failure, "output path is a symlink: #{path}" if stat.symlink?
      raise Failure, "output path is not a regular file: #{path}" unless stat.file?
      raise Failure, "output path has multiple hard links: #{path}" unless stat.nlink == 1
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
end
