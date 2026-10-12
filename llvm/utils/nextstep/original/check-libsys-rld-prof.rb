#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Verify the archived cc-31.1/ld PROF recipe and the NeXT bare-mcount ABI.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'tempfile'
require 'tmpdir'

class LibsysRldProfCheck
  class Failure < StandardError; end

  SOURCE_ROOT_RELATIVE = 'cc-31.1/ld'
  VERSION_SCRIPT_RELATIVE = 'sgcmds-18/usr.bin/vers_string/vers_string.csh'
  VERSION_SCRIPT_SHA256 =
    '60dc0be4d5983fc3aa80bc5619e7b55ae4acd9656a58ab43f2a18e5b02380106'
  RECIPE_SHA256 =
    'bf3e487808d8dc1420ad4acb4196f74ed366964505a0a410308b9d84a7baae7f'
  PROFILE_FLAGS = %w[-DRLD -pg].freeze
  CFLAGS = %w[-g -O -Wall -DTARGET_PAGESIZE=8192 -I.. -I../../include].freeze
  SOURCE_ORDER = %w[
    ld.c pass1.c objects.c sections.c cstring_literals.c symbols.c
    fvmlibs.c layout.c specs.c pass2.c generic_reloc.c rld.c sets.c
    4byte_literals.c 8byte_literals.c literal_pointers.c
  ].freeze
  EXCLUDED_SOURCES = %w[alias.s pointers.s].freeze
  SDK_HEADER_ALIASES = [
    { 'path' => 'mach.h', 'target' => 'mach/mach.h',
      'sha256' => '18275815dd842903346f0215d3307edc14f6dbf48163e3c747117668385003dd' },
    { 'path' => 'mach_error.h', 'target' => 'mach/mach_error.h',
      'sha256' => '8e3a7be50014f4ff3646b2cbb7aba61ef241c20a2cd88faa50c19ff123f4e973' },
    { 'path' => 'libc.h', 'target' => 'bsd/libc.h',
      'sha256' => '2061300567c93b233b1933ebe277ae821857dc8f1b56ef8501fb3a8346f1cb4a' },
    { 'path' => 'nlist.h', 'target' => 'mach-o/nlist.h',
      'sha256' => '89464cffa5533914b867656fa269b8767fd9767bf0b6d2a13877bae50d04260c' },
    { 'path' => 'sys/machine.h', 'target' => 'mach/machine.h',
      'sha256' => 'd43910000a6c3d0456fed41e6f93eda300b9bd92f4cb2d9d0bfc2ea7821d76ea' },
    { 'path' => 'vm/vm_prot.h', 'target' => 'mach/vm_prot.h',
      'sha256' => '6a5238dc6ccd3821f4689c1dab431202b29b24ee488d8628734e7966b04baaa7' },
    { 'path' => 'machine/thread_status.h', 'target' => 'mach/machine/thread_status.h',
      'sha256' => 'b4eed84e6844b88e8530012b6f84b2b307ae55dd27ddc8f1aab3bbdba12ee65d' }
  ].freeze

  def self.inside?(path, parent)
    path == parent || path.start_with?(parent + File::SEPARATOR)
  end

  def self.reject_symlink_components!(path, label)
    expanded = File.expand_path(path)
    current = File::SEPARATOR
    expanded.split(File::SEPARATOR).reject(&:empty?).each do |part|
      current = File.join(current, part)
      next unless File.exist?(current) || File.symlink?(current)

      raise Failure, "#{label} path contains symlink: #{current}" if
        File.lstat(current).symlink?
    end
  end

  def self.validate_sha!(sha, label)
    raise Failure, "invalid SHA-256 for #{label}" unless sha&.match?(/\A[0-9a-f]{64}\z/)
  end

  def self.parse_manifest(path)
    reject_symlink_components!(path, 'RLD PROF manifest')
    manifest = {
      'manifest_path' => File.realpath(path),
      'manifest_sha256' => Digest::SHA256.file(path).hexdigest,
      'recipe' => nil,
      'version_script' => nil,
      'profile_flags' => nil,
      'cflags' => nil,
      'sources' => [],
      'generated' => nil,
      'excluded_shared_library_sources' => [],
      'sdk_headers' => [],
      'source_git' => nil
    }
    File.readlines(path, chomp: true).each_with_index do |line, index|
      next if line.empty? || line.start_with?('#')

      fields = line.split('|', -1)
      case fields[0]
      when 'recipe'
        raise Failure, "malformed recipe row #{index + 1}" unless fields.length == 3
        raise Failure, 'duplicate RLD recipe row' if manifest['recipe']
        _tag, relative, sha = fields
        validate_sha!(sha, "recipe #{relative}")
        manifest['recipe'] = { 'path' => relative, 'sha256' => sha }
      when 'version-script'
        raise Failure, "malformed version-script row #{index + 1}" unless fields.length == 3
        raise Failure, 'duplicate RLD version-script row' if manifest['version_script']
        _tag, relative, sha = fields
        validate_sha!(sha, "version script #{relative}")
        manifest['version_script'] = { 'path' => relative, 'sha256' => sha }
      when 'profile-flags'
        raise Failure, "malformed profile-flags row #{index + 1}" unless fields.length == 2
        raise Failure, 'duplicate RLD profile-flags row' if manifest['profile_flags']
        manifest['profile_flags'] = fields[1].split
      when 'cflags'
        raise Failure, "malformed cflags row #{index + 1}" unless fields.length == 2
        raise Failure, 'duplicate RLD cflags row' if manifest['cflags']
        manifest['cflags'] = fields[1].split
      when 'source'
        raise Failure, "malformed source row #{index + 1}" unless fields.length == 4
        _tag, relative, language, sha = fields
        raise Failure, "unsupported RLD source language #{language}" unless language == 'C'
        validate_sha!(sha, "source #{relative}")
        manifest['sources'] << { 'path' => relative, 'language' => language, 'sha256' => sha }
      when 'generated'
        raise Failure, "malformed generated row #{index + 1}" unless fields.length == 4
        raise Failure, 'duplicate generated RLD source row' if manifest['generated']
        _tag, relative, language, command = fields
        raise Failure, 'generated RLD source must be C' unless language == 'C'
        manifest['generated'] = {
          'path' => relative, 'language' => language, 'command' => command
        }
      when 'exclude'
        raise Failure, "malformed exclude row #{index + 1}" unless fields.length == 4
        _tag, relative, language, reason = fields
        raise Failure, "unsupported excluded RLD source language #{language}" unless
          language == 'ASM'
        manifest['excluded_shared_library_sources'] << relative
      when 'source-git'
        raise Failure, "malformed source-git row #{index + 1}" unless fields.length == 2
        raise Failure, 'duplicate RLD source-git row' if manifest['source_git']
        manifest['source_git'] = fields[1]
      when 'sdk-header'
        raise Failure, "malformed SDK header row #{index + 1}" unless fields.length == 4
        _tag, path, target, sha = fields
        validate_sha!(sha, "SDK header #{target}")
        manifest['sdk_headers'] << { 'path' => path, 'target' => target, 'sha256' => sha }
      else
        raise Failure, "unknown RLD manifest row #{fields[0].inspect} at line #{index + 1}"
      end
    end

    raise Failure, 'RLD Makefile recipe pin is missing' unless manifest['recipe']
    raise Failure, 'RLD version-script pin is missing' unless manifest['version_script']
    raise Failure, 'RLD profile-flags row is missing' unless manifest['profile_flags']
    raise Failure, 'RLD cflags row is missing' unless manifest['cflags']
    raise Failure, 'RLD generated version source row is missing' unless manifest['generated']
    raise Failure, 'RLD source-git row is missing' unless manifest['source_git']
    raise Failure, 'invalid source-git revision' unless
      manifest['source_git'].match?(/\A[0-9a-f]{40}\z/)
    raise Failure, 'RLD recipe pin differs from the reviewed Makefile' unless
      manifest['recipe'] == { 'path' => 'Makefile', 'sha256' => RECIPE_SHA256 }
    raise Failure, 'RLD version-script pin differs from the reviewed vers_string source' unless
      manifest['version_script'] == {
        'path' => VERSION_SCRIPT_RELATIVE, 'sha256' => VERSION_SCRIPT_SHA256
      }
    raise Failure, 'RLD profile flags differ from the archived profile_ofiles recipe' unless
      manifest['profile_flags'] == PROFILE_FLAGS
    raise Failure, 'RLD CFLAGS differ from the archived profile_ofiles recipe' unless
      manifest['cflags'] == CFLAGS
    raise Failure, 'RLD C source order differs from the archived CFILES recipe' unless
      manifest['sources'].map { |source| source.fetch('path') } == SOURCE_ORDER
    raise Failure, 'RLD source membership contains a duplicate' unless
      manifest['sources'].map { |source| source.fetch('path') }.uniq == SOURCE_ORDER
    raise Failure, 'RLD generated source differs from ld_vers.c recipe' unless
      manifest['generated'] == {
        'path' => 'ld_vers.c', 'language' => 'C', 'command' => 'vers_string -c ld'
      }
    expected_excluded = EXCLUDED_SOURCES
    raise Failure, 'RLD shared-library-only source set changed' unless
      manifest['excluded_shared_library_sources'] == expected_excluded
    raise Failure, 'RLD SDK header compatibility set changed' unless
      manifest['sdk_headers'] == SDK_HEADER_ALIASES
    manifest
  rescue Errno::ENOENT => error
    raise Failure, "cannot read RLD PROF manifest: #{error.message}"
  end

  def self.expected_members(manifest = nil)
    manifest ||= parse_manifest(File.join(__dir__, 'libsys-rld-prof-manifest.txt'))
    sources = manifest.fetch('sources').map do |source|
      source_member_name(source.fetch('path'))
    end
    sources << source_member_name(manifest.fetch('generated').fetch('path'))
    sources
  end

  def self.source_member_name(path)
    path.sub(/\.c\z/, '.o')
  end

  def self.validate_manifest_inputs!(manifest, source_root, sysroot = nil)
    reject_symlink_components!(source_root, 'RLD source root')
    root = File.realpath(source_root)
    ld_root = File.realpath(File.join(root, SOURCE_ROOT_RELATIVE))
    recipe = manifest.fetch('recipe')
    recipe_path = File.join(ld_root, recipe.fetch('path'))
    reject_symlink_components!(recipe_path, 'RLD archived recipe')
    raise Failure, "missing RLD archived recipe #{recipe_path}" unless File.file?(recipe_path)
    raise Failure, 'RLD Makefile recipe hash changed' unless
      Digest::SHA256.file(recipe_path).hexdigest == recipe.fetch('sha256')

    version_script = manifest.fetch('version_script')
    version_path = File.join(root, version_script.fetch('path'))
    reject_symlink_components!(version_path, 'RLD version script')
    raise Failure, "missing RLD version script #{version_path}" unless File.file?(version_path)
    raise Failure, 'RLD version script hash changed' unless
      Digest::SHA256.file(version_path).hexdigest == version_script.fetch('sha256')

    sources = manifest.fetch('sources').map do |source|
      path = File.join(ld_root, source.fetch('path'))
      reject_symlink_components!(path, 'RLD source')
      raise Failure, "missing RLD source #{path}" unless File.file?(path)
      actual = Digest::SHA256.file(path).hexdigest
      raise Failure, "RLD source hash changed: #{source.fetch('path')}" unless
        actual == source.fetch('sha256')
      source.merge('absolute_path' => File.realpath(path))
    end
    excluded = manifest.fetch('excluded_shared_library_sources').map do |relative|
      path = File.join(ld_root, relative)
      record = { 'path' => relative, 'language' => 'ASM',
                 'reason' => 'shared-library-only' }
      if File.exist?(path)
        reject_symlink_components!(path, 'RLD excluded source')
        record.merge('absolute_path' => File.realpath(path),
                     'sha256' => Digest::SHA256.file(path).hexdigest)
      else
        record.merge('present' => false)
      end
    end
    sdk_headers = if manifest.fetch('sdk_headers').empty?
                    []
                  else
                    raise Failure, 'RLD SDK root is required for compatibility headers' unless sysroot
                    reject_symlink_components!(sysroot, 'RLD SDK root')
                    raise Failure, "missing RLD SDK root #{sysroot}" unless File.directory?(sysroot)
                    sdk_root = File.realpath(sysroot)
                    manifest.fetch('sdk_headers').map do |header|
                      relative = header.fetch('target')
                      path = File.join(sdk_root, 'usr/include', relative)
                      reject_symlink_components!(path, 'RLD SDK header')
                      raise Failure, "missing RLD SDK header #{path}" unless File.file?(path)
                      actual = Digest::SHA256.file(path).hexdigest
                      raise Failure, "RLD SDK header hash changed: #{relative}" unless
                        actual == header.fetch('sha256')
                      header.merge('absolute_path' => File.realpath(path))
                    end
                  end
    {
      'source_root' => ld_root,
      'recipe' => { 'path' => File.realpath(recipe_path),
                    'sha256' => Digest::SHA256.file(recipe_path).hexdigest },
      'version_script' => { 'path' => File.realpath(version_path),
                            'sha256' => Digest::SHA256.file(version_path).hexdigest },
      'sources' => sources,
      'excluded' => excluded,
      'sdk_headers' => sdk_headers,
      'sysroot' => (File.realpath(sysroot) if sysroot)
    }
  rescue Errno::ENOENT => error
    raise Failure, "cannot resolve RLD PROF input: #{error.message}"
  end

  def self.undefined_symbol?(output, name)
    output.lines.any? do |line|
      fields = line.strip.split
      next false if fields.empty?

      return true if fields.length == 1 && fields[0] == name

      (fields[0] == 'U' && fields[1] == name) ||
        (fields[1] == 'U' && fields[0] == name) ||
        (fields[-2] == 'U' && fields[-1] == name)
    end
  end

  def self.text_definition?(output)
    output.lines.any? do |line|
      fields = line.strip.split
      fields.each_with_index.any? do |field, index|
        %w[T t W w].include?(field) && index.positive? && index < fields.length - 1
      end
    end
  end

  def self.validate_profile_symbols!(member, undefined_symbols, all_symbols, version: false)
    if undefined_symbol?(undefined_symbols, '_mcount')
      raise Failure, "#{member} references _mcount; NeXT gmon.ex requires bare mcount"
    end
    if version
      raise Failure, "#{member} version object unexpectedly references mcount" if
        undefined_symbol?(undefined_symbols, 'mcount')
      raise Failure, "#{member} version object contains code" if text_definition?(all_symbols)
      return false
    end
    has_text_code = text_definition?(all_symbols)
    has_mcount = undefined_symbol?(undefined_symbols, 'mcount')
    if has_text_code
      raise Failure, "#{member} has no undefined bare mcount profiling hook" unless has_mcount
      true
    else
      raise Failure, "#{member} has mcount but no text code" if has_mcount
      false
    end
  end

  def self.render_version_source(user:, date:)
    "const char SGS_VERS[160] = \"@(#)PROGRAM:ld  PROJECT:cc-31.1  " \
      "DEVELOPER:#{user}  BUILT:#{date}\\n\";\n" \
      "const char VERS_NUM[10] = \"31\";\n"
  end

  def self.object_member_name(path)
    basename = File.basename(path)
    return basename.sub(/\.c\.(?:o|obj)\z/, '.o') if basename.match?(/\.c\.(?:o|obj)\z/)

    basename
  end

  def self.validate_output_paths!(output_root, archive, receipt, forbidden_roots)
    paths = [output_root, archive, receipt]
    paths.each do |path|
      raise Failure, "path must be absolute: #{path}" unless File.absolute_path?(path)
      reject_symlink_components!(path, 'RLD PROF output')
    end
    output_root = File.expand_path(output_root)
    archive = File.expand_path(archive)
    receipt = File.expand_path(receipt)
    raise Failure, 'RLD PROF output root is not a directory' if
      File.exist?(output_root) && !File.directory?(output_root)
    [archive, receipt].each do |path|
      raise Failure, "RLD PROF output path is outside output root: #{path}" unless
        inside?(path, output_root)
    end
    raise Failure, 'RLD PROF archive and receipt paths overlap' if
      archive == receipt || inside?(archive, receipt) || inside?(receipt, archive)
    forbidden_roots.each do |forbidden|
      reject_symlink_components!(forbidden, 'RLD PROF source')
      resolved = File.realpath(forbidden)
      if inside?(output_root, resolved) || inside?(resolved, output_root) ||
         inside?(archive, resolved) || inside?(resolved, archive) ||
         inside?(receipt, resolved) || inside?(resolved, receipt)
        raise Failure, "RLD PROF output overlaps protected source/input tree: #{resolved}"
      end
    end
    true
  rescue Errno::ENOENT => error
    raise Failure, "cannot resolve RLD PROF output/source path: #{error.message}"
  end

  def self.safe_write(path, bytes)
    reject_symlink_components!(path, 'RLD PROF output')
    if File.exist?(path)
      stat = File.lstat(path)
      raise Failure, "RLD PROF output is a symlink: #{path}" if stat.symlink?
      raise Failure, "RLD PROF output is not a regular file: #{path}" unless stat.file?
      raise Failure, "RLD PROF output has multiple hard links: #{path}" unless stat.nlink == 1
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

  def self.self_test!
    manifest = parse_manifest(File.join(__dir__, 'libsys-rld-prof-manifest.txt'))
    raise 'RLD source count changed' unless manifest.fetch('sources').length == 16
    raise 'RLD member order changed' unless expected_members(manifest).last == 'ld_vers.o'
    validate_profile_symbols!('ld.o', "         U mcount\n", "00000000 T main\n")
    validate_profile_symbols!('ld_vers.o', '', "00000000 d SGS_VERS\n", version: true)
    begin
      validate_profile_symbols!('ld.o', "         U _mcount\n", "00000000 T main\n")
      raise 'prefixed mcount passed'
    rescue Failure => error
      raise unless error.message.include?('bare mcount')
    end
    begin
      validate_profile_symbols!('ld.o', "         U _malloc\n", "00000000 T main\n")
      raise 'unprofiled code passed'
    rescue Failure => error
      raise unless error.message.include?('no undefined bare mcount')
    end
    raise 'CMake object suffix mapping changed' unless
      object_member_name('/build/CMakeFiles/rld.dir/ld.c.o') == 'ld.o'
    raise 'CMake object suffix mapping changed' unless
      object_member_name('/build/CMakeFiles/rld.dir/ld.c.obj') == 'ld.o'
    puts 'original RLD PROF checker self-test passed'
  end
end

if $PROGRAM_NAME == __FILE__
  options = {}
  OptionParser.new do |parser|
    parser.on('--self-test') { options[:self_test] = true }
    parser.on('--manifest PATH') { |value| options[:manifest] = value }
    parser.on('--source-root DIR') { |value| options[:source_root] = value }
    parser.on('--sysroot DIR') { |value| options[:sysroot] = value }
    parser.on('--validate-manifest') { options[:validate_manifest] = true }
    parser.on('--output-root DIR') { |value| options[:output_root] = value }
    parser.on('--archive FILE') { |value| options[:archive] = value }
    parser.on('--receipt FILE') { |value| options[:receipt] = value }
    parser.on('--validate-paths') { options[:validate_paths] = true }
  end.parse!
  begin
    raise LibsysRldProfCheck::Failure, 'unexpected arguments' unless ARGV.empty?
    if options.delete(:self_test)
      LibsysRldProfCheck.self_test!
    elsif options.delete(:validate_manifest)
      manifest = LibsysRldProfCheck.parse_manifest(options.fetch(:manifest))
      LibsysRldProfCheck.validate_manifest_inputs!(manifest, options.fetch(:source_root),
                                                   options.fetch(:sysroot))
      puts 'original RLD PROF manifest and source fingerprints are valid'
    elsif options.delete(:validate_paths)
      LibsysRldProfCheck.validate_output_paths!(options.fetch(:output_root),
        options.fetch(:archive), options.fetch(:receipt), [options.fetch(:source_root)])
      puts 'original RLD PROF output paths are disjoint and symlink-free'
    else
      raise LibsysRldProfCheck::Failure,
        'select --self-test, --validate-manifest, or --validate-paths'
    end
  rescue KeyError => error
    warn "check-libsys-rld-prof.rb: missing option #{error.message}"
    exit 1
  rescue LibsysRldProfCheck::Failure => error
    warn "check-libsys-rld-prof.rb: #{error.message}"
    exit 1
  end
end
