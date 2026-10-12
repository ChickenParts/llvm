#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Validate the source-derived NeXT libsys PROF install and normal-driver gate.

require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'tempfile'
require 'find'

module LibsysProfInstallCheck
  class Failure < StandardError; end

  AGGREGATE_FORMAT = 'NeXT ordered libsys-44.5 PROF archive receipt v1'
  COMPATIBLE_AGGREGATE_FORMATS = [
    AGGREGATE_FORMAT,
    'NeXT original libsys PROF aggregate archive receipt v1'
  ].freeze
  STAGE_FORMAT = 'NeXT original libsys PROF staged install receipt v1'
  DRIVER_FORMAT = 'NeXT original libsys PROF normal driver acceptance receipt v1'
  GCRT0_FORMAT = 'NeXT libc-34.1 profiling object gate v1'
  FORBIDDEN_LIBRARY_NAMES = %w[
    libsys_s.a libc.a libc_static.a libc_p.a libc.dylib
  ].freeze

  module_function

  def inside?(path, parent)
    path == parent || path.start_with?(parent + File::SEPARATOR)
  end

  def sha256(path)
    Digest::SHA256.file(path).hexdigest
  end

  def validate_sha!(value, label)
    raise Failure, "invalid SHA-256 for #{label}" unless
      value.is_a?(String) && value.match?(/\A[0-9a-f]{64}\z/)
  end

  def reject_symlink_components!(path, label)
    expanded = File.expand_path(path)
    current = File::SEPARATOR
    expanded.split(File::SEPARATOR).reject(&:empty?).each do |part|
      current = File.join(current, part)
      next unless File.exist?(current) || File.symlink?(current)

      if File.lstat(current).symlink?
        raise Failure, "#{label} path contains symlink: #{current}"
      end
    end
  end

  def canonical_file(path, label)
    reject_symlink_components!(path, label)
    raise Failure, "missing #{label}: #{path}" unless File.file?(path)

    real = File.realpath(path)
    raise Failure, "#{label} is a symlink: #{path}" if File.lstat(real).symlink?
    raise Failure, "#{label} has multiple hard links: #{path}" unless File.lstat(real).nlink == 1

    real
  rescue Errno::ENOENT => error
    raise Failure, "cannot resolve #{label}: #{error.message}"
  end

  # Installed toolchains commonly expose versioned executables through a
  # final symlink (for example, bin/clang -> clang-24).  Accept that final
  # name while keeping parent-directory traversal and the resolved executable
  # subject to the same checks as other immutable inputs.
  def canonical_tool(path, label)
    expanded = File.expand_path(path)
    reject_symlink_components!(File.dirname(expanded), label)
    raise Failure, "missing #{label}: #{path}" unless File.file?(expanded)

    real = File.realpath(expanded)
    raise Failure, "#{label} is not a regular file: #{path}" unless File.file?(real)
    raise Failure, "#{label} has multiple hard links: #{path}" unless File.lstat(real).nlink == 1
    real
  rescue Errno::ENOENT => error
    raise Failure, "cannot resolve #{label}: #{error.message}"
  end

  def canonical_directory(path, label)
    reject_symlink_components!(path, label)
    raise Failure, "missing #{label}: #{path}" unless File.directory?(path)

    real = File.realpath(path)
    raise Failure, "#{label} is a symlink: #{path}" if File.lstat(real).symlink?
    real
  rescue Errno::ENOENT => error
    raise Failure, "cannot resolve #{label}: #{error.message}"
  end

  def parse_json(path, label)
    real = canonical_file(path, label)
    JSON.parse(File.binread(real))
  rescue JSON::ParserError, KeyError => error
    raise Failure, "invalid #{label}: #{error.message}"
  end

  def safe_relative_path(path, label)
    raise Failure, "invalid #{label}: #{path.inspect}" unless
      path.is_a?(String) && !path.empty? && !File.absolute_path?(path)
    parts = path.split(File::SEPARATOR)
    raise Failure, "invalid #{label}: #{path.inspect}" if parts.include?('..') || parts.include?('.')

    path
  end

  def validate_build_path!(path, build_root, protected_roots, label)
    build = canonical_directory(build_root, 'install build root')
    expanded = File.expand_path(path)
    reject_symlink_components!(expanded, label)
    raise Failure, "#{label} is not a directory" if
      File.exist?(expanded) && !File.directory?(expanded)
    raise Failure, "#{label} must be a child of the build root: #{expanded}" unless
      inside?(expanded, build) && expanded != build
    protected_roots.each do |protected|
      protected_real = canonical_file(protected, 'protected install input') if File.file?(protected)
      protected_real = canonical_directory(protected, 'protected install input') if File.directory?(protected)
      next unless protected_real
      if inside?(expanded, protected_real) || inside?(protected_real, expanded)
        raise Failure, "#{label} overlaps protected input tree: #{protected_real}"
      end
    end
    expanded
  end

  def validate_output_file!(path, build_root, protected_roots, label)
    build = canonical_directory(build_root, 'install build root')
    expanded = File.expand_path(path)
    reject_symlink_components!(expanded, label)
    raise Failure, "#{label} is not a regular file" if
      File.exist?(expanded) && !File.file?(expanded)
    raise Failure, "#{label} must be a child of the build root: #{expanded}" unless
      inside?(expanded, build) && expanded != build
    protected_roots.each do |protected|
      protected_real = canonical_file(protected, 'protected install input') if File.file?(protected)
      protected_real = canonical_directory(protected, 'protected install input') if File.directory?(protected)
      next unless protected_real
      if inside?(expanded, protected_real) || inside?(protected_real, expanded)
        raise Failure, "#{label} overlaps protected input tree: #{protected_real}"
      end
    end
    expanded
  end

  def safe_write(path, bytes)
    reject_symlink_components!(path, 'install receipt output')
    if File.exist?(path)
      stat = File.lstat(path)
      raise Failure, "install receipt output is a symlink: #{path}" if stat.symlink?
      raise Failure, "install receipt output is not a regular file: #{path}" unless stat.file?
      raise Failure, "install receipt output has multiple hard links: #{path}" unless stat.nlink == 1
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

  def validate_output_file_path!(path, label)
    reject_symlink_components!(path, label)
    return true unless File.exist?(path)

    stat = File.lstat(path)
    raise Failure, "#{label} is a symlink: #{path}" if stat.symlink?
    raise Failure, "#{label} is not a regular file: #{path}" unless stat.file?
    raise Failure, "#{label} has multiple hard links: #{path}" unless stat.nlink == 1
    true
  end

  def forbidden_library?(value)
    text = value.to_s
    FORBIDDEN_LIBRARY_NAMES.any? { |name| text.include?(name) } ||
      text.match?(%r{(?:\A|\s)-lc(?:\s|\z)})
  end

  def aggregate_members(receipt)
    members = receipt['members']
    members = receipt.dig('archive', 'members') if members.nil?
    members = receipt['archive_members'] if members.nil?
    raise Failure, 'aggregate receipt has no ordered member list' unless members.is_a?(Array)
    raise Failure, 'aggregate receipt has an empty member list' if members.empty?

    members
  end

  def validate_aggregate_receipt!(archive:, receipt:)
    archive_real = canonical_file(archive, 'libsys PROF aggregate archive')
    receipt_real = canonical_file(receipt, 'libsys PROF aggregate receipt')
    data = parse_json(receipt_real, 'libsys PROF aggregate receipt')
    raise Failure, 'aggregate receipt format changed' unless
      COMPATIBLE_AGGREGATE_FORMATS.include?(data['format'])
    raise Failure, 'aggregate receipt is not PROF' if
      data.key?('profile') && data['profile'] != 'PROF'
    scope = data['scope'].to_s
    raise Failure, 'aggregate receipt does not identify the original PROF recipe' unless
      scope.match?(/original libsys-44\.5.*profile recipe/) ||
      scope.match?(/source-derived original libsys_p\.a/)

    archive_record = data['archive']
    raise Failure, 'aggregate receipt has no archive record' unless archive_record.is_a?(Hash)
    validate_sha!(archive_record['sha256'], 'aggregate archive')
    raise Failure, 'aggregate receipt archive path differs' unless
      File.realpath(archive_record.fetch('path')) == archive_real
    raise Failure, 'aggregate archive hash differs from its receipt' unless
      archive_record.fetch('sha256') == sha256(archive_real)
    if archive_record.key?('member_count')
      raise Failure, 'aggregate archive member count differs from its receipt' unless
        archive_record.fetch('member_count') == aggregate_members(data).length
    end

    aggregate_members(data).each do |member|
      member_profile = member['profile'] if member.is_a?(Hash)
      raise Failure, 'aggregate member is not marked PROF' if member_profile && member_profile != 'PROF'
      raise Failure, "aggregate receipt names forbidden library #{member}" if
        forbidden_library?(member.is_a?(Hash) ? member.values.join(' ') : member)
    end
    data
  rescue KeyError, Errno::ENOENT => error
    raise Failure, "invalid libsys PROF aggregate receipt: #{error.message}"
  end

  def validate_gcrt0_receipt!(object:, receipt:)
    object_real = canonical_file(object, 'staged libc PROF GCRT0 input')
    receipt_real = canonical_file(receipt, 'libc PROF GCRT0 validation receipt')
    data = parse_json(receipt_real, 'libc PROF GCRT0 validation receipt')
    raise Failure, 'GCRT0 validation receipt format changed' unless data['format'] == GCRT0_FORMAT
    raise Failure, 'GCRT0 validation receipt is not for gcrt0' unless data['mode'] == 'gcrt0'
    translated = data.dig('result', 'translated_object')
    raise Failure, 'GCRT0 validation receipt has no translated object' unless translated.is_a?(Hash)
    validate_sha!(translated['sha256'], 'validated GCRT0')
    raise Failure, 'GCRT0 validation object path differs' unless
      File.realpath(translated.fetch('path')) == object_real
    raise Failure, 'GCRT0 validation object hash differs' unless
      translated.fetch('sha256') == sha256(object_real)
    data
  rescue KeyError, Errno::ENOENT => error
    raise Failure, "invalid GCRT0 validation receipt: #{error.message}"
  end

  def tree_records(root)
    root_real = canonical_directory(root, 'SDK include tree')
    records = []
    Find.find(root_real) do |path|
      next if path == root_real
      relative = path.delete_prefix(root_real + File::SEPARATOR)
      stat = File.lstat(path)
      raise Failure, "SDK include tree contains a symlink: #{relative}" if stat.symlink?
      next if stat.directory?
      raise Failure, "SDK include tree contains a non-file: #{relative}" unless stat.file?

      records << { 'path' => relative, 'sha256' => sha256(path) }
    end
    records.sort_by! { |record| record.fetch('path') }
    records
  end

  def tree_digest(records)
    Digest::SHA256.hexdigest(records.map { |record| "#{record.fetch('path')}\0#{record.fetch('sha256')}\n" }.join)
  end

  def validate_stage_paths!(stage_root, build_root, protected_roots)
    validate_build_path!(stage_root, build_root, protected_roots, 'install stage root')
    true
  end

  def validate_stage_receipt!(stage_receipt:, stage_root:, aggregate_archive:, gcrt0_object:)
    stage_real = canonical_directory(stage_root, 'libsys PROF stage root')
    receipt_real = canonical_file(stage_receipt, 'libsys PROF stage receipt')
    raise Failure, 'stage receipt is outside the stage root' unless inside?(receipt_real, stage_real)
    data = parse_json(receipt_real, 'libsys PROF stage receipt')
    raise Failure, 'stage receipt format changed' unless data['format'] == STAGE_FORMAT
    raise Failure, 'stage receipt is not PROF' unless data['profile'] == 'PROF'
    raise Failure, 'stage receipt root differs' unless File.realpath(data.fetch('stage_root')) == stage_real
    archive_real = canonical_file(aggregate_archive, 'libsys PROF aggregate archive')
    gcrt0_real = canonical_file(gcrt0_object, 'libc PROF GCRT0 object')
    archive = data.fetch('aggregate')
    raise Failure, 'stage receipt aggregate record is malformed' unless archive.is_a?(Hash)
    raise Failure, 'stage receipt aggregate path differs' unless
      File.realpath(archive.fetch('archive_path')) == archive_real
    raise Failure, 'stage receipt aggregate hash differs' unless
      archive.fetch('archive_sha256') == sha256(archive_real)
    aggregate_receipt = canonical_file(archive.fetch('receipt_path'),
                                       'libsys PROF aggregate receipt from stage')
    raise Failure, 'stage receipt aggregate receipt hash differs' unless
      archive.fetch('receipt_sha256') == sha256(aggregate_receipt)
    validate_aggregate_receipt!(archive: archive_real, receipt: aggregate_receipt)
    gcrt0 = data.fetch('gcrt0')
    raise Failure, 'stage receipt GCRT0 record is malformed' unless gcrt0.is_a?(Hash)
    raise Failure, 'stage receipt GCRT0 path differs' unless
      File.realpath(gcrt0.fetch('object_path')) == gcrt0_real
    raise Failure, 'stage receipt GCRT0 hash differs' unless
      gcrt0.fetch('object_sha256') == sha256(gcrt0_real)
    gcrt0_validation = canonical_file(gcrt0.fetch('validation_path'),
                                       'libc PROF GCRT0 validation receipt from stage')
    raise Failure, 'stage receipt GCRT0 validation receipt hash differs' unless
      gcrt0.fetch('validation_sha256') == sha256(gcrt0_validation)
    validate_gcrt0_receipt!(object: gcrt0_real, receipt: gcrt0_validation)

    expected = {
      'usr/lib/libsys_p.a' => archive_real,
      'usr/lib/gcrt0.o' => gcrt0_real
    }
    staged_files = data.fetch('staged_files')
    raise Failure, 'stage receipt staged file list is malformed' unless staged_files.is_a?(Array)
    expected.each do |relative, source|
      record = staged_files.find { |item| item.is_a?(Hash) && item['path'] == relative }
      raise Failure, "stage receipt is missing #{relative}" unless record
      staged = canonical_file(File.join(stage_real, safe_relative_path(relative, 'staged install file')),
                              "staged #{relative}")
      raise Failure, "staged #{relative} hash differs" unless
        record['sha256'] == sha256(staged) && record['sha256'] == sha256(source)
    end
    sdk = data.fetch('sdk_include')
    raise Failure, 'stage receipt SDK include record is malformed' unless sdk.is_a?(Hash)
    include_root = File.join(stage_real, 'usr/include')
    records = tree_records(include_root)
    raise Failure, 'staged SDK include tree digest differs' unless
      sdk.fetch('tree_sha256') == tree_digest(records)
    raise Failure, 'staged SDK include file list differs' unless sdk.fetch('files') == records
    sdk_source = canonical_directory(sdk.fetch('source_path'), 'SDK include source from stage')
    source_records = tree_records(sdk_source)
    raise Failure, 'stage receipt SDK source tree digest differs' unless
      sdk.fetch('tree_sha256') == tree_digest(source_records)
    raise Failure, 'stage receipt SDK source file list differs' unless
      sdk.fetch('files') == source_records

    Find.find(stage_real) do |path|
      next if path == stage_real
      stat = File.lstat(path)
      raise Failure, "staged install contains a symlink: #{path}" if stat.symlink?
      raise Failure, "staged install contains forbidden library #{path}" if
        forbidden_library?(File.basename(path))
    end
    data
  rescue KeyError, Errno::ENOENT => error
    raise Failure, "invalid libsys PROF stage receipt: #{error.message}"
  end

  def require_trace!(trace, needle, label)
    raise Failure, "normal driver trace is missing #{label}: #{needle}" unless trace.include?(needle)
  end

  def validate_driver_trace!(trace:, stage_root:, gcrt0_object:, aggregate_archive:, builtins_archive:)
    stage = File.expand_path(stage_root)
    gcrt0 = File.expand_path(gcrt0_object)
    aggregate = File.expand_path(aggregate_archive)
    builtins = File.expand_path(builtins_archive)
    require_trace!(trace, '-pg', 'the -pg option')
    require_trace!(trace, gcrt0, 'staged gcrt0.o')
    require_trace!(trace, builtins, 'compiler builtins archive')
    raise Failure, 'normal driver trace does not use the staged sysroot' unless trace.include?(stage)
    raise Failure, 'normal driver trace names a forbidden STD/FVMLIB library' if forbidden_library?(trace)
    require_trace!(trace, '-lsys_p', 'the PROF libsys archive')
    raise Failure, 'normal driver trace names a non-staged libsys_p archive' if
      trace.include?('libsys_p.a') && !trace.include?(aggregate)
    true
  end

  def validate_link_map!(map:, stage_root:, gcrt0_object:, aggregate_archive:, builtins_archive:)
    stage = File.expand_path(stage_root)
    gcrt0 = File.expand_path(gcrt0_object)
    aggregate = File.expand_path(aggregate_archive)
    builtins = File.expand_path(builtins_archive)
    require_trace!(map, gcrt0, 'staged gcrt0.o')
    require_trace!(map, aggregate, 'staged PROF archive')
    require_trace!(map, builtins, 'compiler builtins archive')
    raise Failure, 'link map does not identify the staged sysroot' unless map.include?(stage)
    raise Failure, 'link map names a forbidden STD/FVMLIB library' if forbidden_library?(map)
    true
  end

  def undefined_symbols?(nm_output)
    nm_output.lines.any? do |line|
      fields = line.strip.split
      fields.include?('U') || fields.first == 'U'
    end
  end

  def validate_no_undefined_symbols!(nm_output)
    raise Failure, 'normal PROF executable has undefined symbols' if undefined_symbols?(nm_output)
    true
  end

  def validate_no_fvmlib!(objdump_output)
    if objdump_output.match?(/\bLC_(?:LOADFVMLIB|LOAD_DYLIB|LOAD_WEAK_DYLIB|REEXPORT_DYLIB|LOAD_UPWARD_DYLIB|LAZY_LOAD_DYLIB)\b/i)
      raise Failure, 'normal PROF executable contains a dynamic/FVMLIB load command'
    end
    true
  end

  def self_test!
    raise 'aggregate format changed' unless AGGREGATE_FORMAT.include?('libsys-44.5 PROF')
    raise 'forbidden STD libraries changed' unless FORBIDDEN_LIBRARY_NAMES.include?('libsys_s.a')
    trace = '-pg /stage/usr/lib/gcrt0.o /tool/builtins.a -lsys_p'
    validate_driver_trace!(trace: trace, stage_root: '/stage',
      gcrt0_object: '/stage/usr/lib/gcrt0.o', aggregate_archive: '/stage/usr/lib/libsys_p.a',
      builtins_archive: '/tool/builtins.a')
    begin
      validate_driver_trace!(trace: trace.sub('-lsys_p', 'libsys_s.a'), stage_root: '/stage',
        gcrt0_object: '/stage/usr/lib/gcrt0.o', aggregate_archive: '/stage/usr/lib/libsys_p.a',
        builtins_archive: '/tool/builtins.a')
      raise 'forbidden STD library passed the trace check'
    rescue Failure => error
      raise unless error.message.include?('forbidden')
    end
    puts 'original libsys PROF install checker self-test passed'
  end
end

if $PROGRAM_NAME == __FILE__
  options = {}
  OptionParser.new do |parser|
    parser.on('--self-test') { options[:self_test] = true }
  end.parse!
  begin
    raise LibsysProfInstallCheck::Failure, 'unexpected arguments' unless ARGV.empty?
    if options.delete(:self_test)
      LibsysProfInstallCheck.self_test!
    else
      raise LibsysProfInstallCheck::Failure, 'select --self-test'
    end
  rescue LibsysProfInstallCheck::Failure => error
    warn "check-libsys-prof-install.rb: #{error.message}"
    exit 1
  end
end
