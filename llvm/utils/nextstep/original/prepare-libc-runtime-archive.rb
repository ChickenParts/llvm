#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'pathname'
require 'tmpdir'

FORMAT = 'nextstep-original-libc-runtime-prepare-v1'
RECEIPT_FORMAT = 'nextstep-original-libc-runtime-prepare-receipt-v1'
PREPARED_MARKER = "Prepared by #{File.basename(__FILE__)}\n"
ARCHIVE_COUNT = 9
CATEGORY_ORDER = { 'CFILES' => 0, 'YFILES' => 1, 'SFILES' => 2 }.freeze
ORIGINS = %w[original_source qualified_mig_output original_makefile_machine_override].freeze

def fail_check(message)
  raise RuntimeError, message
end

def sha256(path)
  Digest::SHA256.file(path).hexdigest
end

def safe_relative_path(value, label)
  fail_check("invalid #{label} path: #{value.inspect}") unless
    value.is_a?(String) && !value.empty? && !Pathname.new(value).absolute? &&
      value.split(/[\\\/]/).none? { |part| part == '..' || part.empty? }
  value
end

def contained_path(root, relative, label)
  safe_relative_path(relative, label)
  root_real = File.realpath(root)
  path = File.realpath(File.join(root_real, relative))
  prefix = root_real.end_with?(File::SEPARATOR) ? root_real : "#{root_real}#{File::SEPARATOR}"
  fail_check("#{label} escapes its qualified root: #{relative}") unless path.start_with?(prefix)
  fail_check("#{label} is not a regular file: #{relative}") unless File.file?(path)
  path
end

def path_overlap?(left, right)
  a = File.expand_path(left)
  b = File.expand_path(right)
  a == b || a.start_with?("#{b}#{File::SEPARATOR}") || b.start_with?("#{a}#{File::SEPARATOR}")
end

def digest_field!(record, field, label)
  value = record[field]
  fail_check("invalid #{label} SHA-256") unless value.is_a?(String) && value.match?(/\A[0-9a-f]{64}\z/)
  value
end

def run_capture!(*command, binmode: false)
  stdout, stderr, status = Open3.capture3(*command, binmode: binmode)
  fail_check("command failed (#{command.join(' ')}): #{stderr}#{stdout}") unless status.success?
  stdout
end

def load_manifest(path)
  manifest = JSON.parse(File.read(path))
  fail_check("unsupported runtime archive preparation manifest format") unless manifest['format'] == FORMAT
  fail_check('runtime archive preparation source count mismatch') unless
    manifest['source_count'].is_a?(Integer) && manifest['source_count'] == manifest['members']&.length
  fail_check('runtime archive preparation manifest must pin exactly nine archives') unless
    manifest['archives'].is_a?(Array) && manifest['archives'].length == ARCHIVE_COUNT
  fail_check('runtime archive preparation manifest has no SUBDIR order') unless
    manifest['subdir_order'].is_a?(Array) && !manifest['subdir_order'].empty? &&
      manifest['subdir_order'].uniq == manifest['subdir_order']
  fail_check('runtime archive preparation manifest must pin each original group Makefile') unless
    manifest['group_makefiles'].is_a?(Array) &&
      manifest['group_makefiles'].map { |row| row['group'] } == manifest['subdir_order']
  fail_check('runtime archive preparation manifest needs member mappings') unless
    manifest['members'].is_a?(Array) && !manifest['members'].empty?
  manifest
rescue JSON::ParserError => error
  fail_check("invalid runtime archive preparation manifest: #{error.message}")
end

def validate_makefile!(record, source_root, label)
  relative = safe_relative_path(record.fetch('path'), label)
  expected = digest_field!(record, 'sha256', label)
  path = contained_path(source_root, relative, label)
  actual = sha256(path)
  fail_check("#{label} Makefile SHA-256 differs from the pinned original: #{relative}") unless actual == expected
  path
end

def makefile_variables(path)
  text = File.binread(path).gsub(/\\[ \t]*\r?\n/, ' ')
  variables = {}
  text.each_line do |raw_line|
    line = raw_line.sub(/#.*/, '').strip
    next if line.empty?
    match = line.match(/\A([A-Za-z_][A-Za-z0-9_]*)\s*(\+?=)\s*(.*?)\s*\z/)
    next unless match
    name, operator, value = match.captures
    if operator == '+='
      variables[name] = [variables[name], value].compact.reject(&:empty?).join(' ')
    else
      variables[name] = value
    end
  end
  variables
end

def expand_make_variable(name, variables, active = [])
  return '' unless variables.key?(name)
  fail_check("recursive make variable in pinned original Makefile: #{name}") if active.include?(name)
  variables.fetch(name).gsub(/\$\(([^)]+)\)|\$\{([^}]+)\}/) do
    expand_make_variable(Regexp.last_match(1) || Regexp.last_match(2), variables, active + [name])
  end
end

def validate_manifest_sources!(manifest, source_root, mig_dir)
  group_order = manifest.fetch('subdir_order')
  top_path = validate_makefile!(manifest.fetch('libc_makefile'), source_root, 'libc top-level')
  group_makefiles = {}
  group_variables = {}
  manifest.fetch('group_makefiles').each do |record|
    group = record.fetch('group')
    fail_check("duplicate original group Makefile pin: #{group}") if group_makefiles.key?(group)
    path = validate_makefile!(record, source_root, "libc/#{group}")
    group_makefiles[group] = path
    group_variables[group] = makefile_variables(path)
  end
  fail_check('original group Makefiles do not match the pinned SUBDIR order') unless
    group_makefiles.keys == group_order

  rows = manifest.fetch('members')
  seen_sources = {}
  rows.each do |row|
    group = row.fetch('source_group')
    fail_check("member references an unpinned source group: #{group}") unless group_makefiles.key?(group)
    expected_index = group_order.index(group)
    fail_check("member source group index differs from SUBDIR order: #{group}") unless
      row.fetch('subdir_index') == expected_index
    category = row.fetch('makefile_category')
    fail_check("unsupported original Makefile category: #{category}") unless CATEGORY_ORDER.key?(category)
    basename = row.fetch('makefile_source_basename')
    extension = { 'CFILES' => '.c', 'YFILES' => '.y', 'SFILES' => '.s' }.fetch(category)
    fail_check("invalid #{category} source basename: #{basename.inspect}") unless
      basename.is_a?(String) && basename.match?(/\A[A-Za-z0-9_.+-]+#{Regexp.escape(extension)}\z/)
    origin = row.fetch('source_origin')
    fail_check("unsupported source origin: #{origin.inspect}") unless ORIGINS.include?(origin)
    relative_source = safe_relative_path(row.fetch('source'), 'original source')
    source_root_for_row = origin == 'qualified_mig_output' ? mig_dir : source_root
    source_path = contained_path(source_root_for_row, relative_source, "#{origin} source")
    expected_source_sha = digest_field!(row, 'source_sha256', "#{origin} source")
    fail_check("source SHA-256 differs from the pinned original: #{relative_source}") unless
      sha256(source_path) == expected_source_sha
    source_basename = File.basename(relative_source)
    if origin == 'original_makefile_machine_override'
      fail_check("machine override source does not match its Makefile group: #{relative_source}") unless
        relative_source.start_with?("libc-34.1/libc/#{group}/")
    else
      fail_check("source path basename differs from original Makefile entry: #{relative_source}") unless
        source_basename == basename
    end
    source_list = expand_make_variable(category, group_variables.fetch(group)).split
    fail_check("#{category} source is absent from pinned libc/#{group}/Makefile: #{basename}") unless
      source_list.include?(basename)
    member = row.fetch('historical_archive_member')
    expected_member = basename.sub(/\.(?:c|y|s)\z/, '.o')
    fail_check("historical object basename is not a filename normalization: #{member.inspect}") unless
      member == expected_member
    current = row.fetch('current_archive_member')
    fail_check("invalid component archive member name: #{current.inspect}") unless
      current.is_a?(String) && current.match?(/\A[A-Za-z0-9_.+-]+\z/)
    fail_check("invalid historical object member name: #{member.inspect}") unless
      member.match?(/\A[A-Za-z0-9_.+-]+\.o\z/)
    file_index = row.fetch('file_group_index')
    fail_check("invalid file group index for #{group}/#{basename}") unless file_index.is_a?(Integer) && file_index >= 0
    source_key = [group, category, basename]
    fail_check("duplicate original Makefile source mapping: #{group}/#{basename}") if seen_sources[source_key]
    seen_sources[source_key] = true
  end
  [top_path, group_makefiles]
end

def archive_arguments(values, archive_records)
  provided = {}
  values.each do |value|
    id, path = value.split('=', 2)
    fail_check("invalid --archive input: #{value.inspect}") unless id && path && !path.empty?
    fail_check("duplicate --archive input: #{id}") if provided.key?(id)
    provided[id] = path
  end
  expected = archive_records.map { |record| record.fetch('id') }
  fail_check('archive IDs must be unique and safe') unless expected.uniq == expected &&
    expected.all? { |id| id.match?(/\A[a-z0-9_]+\z/) }
  fail_check("expected exactly nine archive inputs; got #{provided.length}") unless provided.length == ARCHIVE_COUNT
  fail_check('provided archive IDs do not match the pinned manifest') unless provided.keys.sort == expected.sort
  provided
end

def validate_archives!(archive_records, archive_paths, ar)
  archive_records.each do |record|
    id = record.fetch('id')
    path = archive_paths.fetch(id)
    fail_check("archive input must be absolute: #{id}=#{path}") unless Pathname.new(path).absolute?
    fail_check("missing component archive #{id}: #{path}") unless File.file?(path)
    expected_sha = digest_field!(record, 'sha256', "#{id} archive")
    fail_check("#{id} archive SHA-256 differs from the pinned qualified archive") unless sha256(path) == expected_sha
    expected_members = record.fetch('members_in_archive_order')
    fail_check("invalid expected member list for #{id}") unless
      expected_members.is_a?(Array) && expected_members.all? { |member| member.is_a?(String) && member.match?(/\A[A-Za-z0-9_.+-]+\z/) } &&
      expected_members.uniq == expected_members
    actual_members = run_capture!(ar, 't', path).lines.map(&:strip)
    fail_check("#{id} archive member set/order differs from the pinned accepted archive") unless
      actual_members == expected_members
  end
end

def validate_member_coverage!(manifest)
  archives = manifest.fetch('archives')
  archive_by_id = archives.to_h { |record| [record.fetch('id'), record] }
  rows_by_archive = manifest.fetch('members').group_by { |row| row.fetch('archive') }
  fail_check('source manifest references an unpinned archive') unless
    (rows_by_archive.keys - archive_by_id.keys).empty?
  archives.each do |record|
    id = record.fetch('id')
    expected = record.fetch('members_in_archive_order')
    rows = rows_by_archive.fetch(id, [])
    mapping = rows.to_h { |row| [row.fetch('current_archive_member'), row] }
    fail_check("duplicate source mapping for a current archive member in #{id}") unless mapping.length == rows.length
    fail_check("#{id} archive member coverage differs from source manifest") unless
      mapping.keys.sort == expected.sort
  end
  rows = manifest.fetch('members').sort_by do |row|
    [row.fetch('subdir_index'), CATEGORY_ORDER.fetch(row.fetch('makefile_category')),
      row.fetch('file_group_index')]
  end
  rows.group_by { |row| [row.fetch('source_group'), row.fetch('makefile_category')] }.each do |(group, category), group_rows|
    indices = group_rows.map { |row| row.fetch('file_group_index') }
    fail_check("duplicate/out-of-order #{category} file group indexes in #{group}") unless
      indices == indices.sort && indices.uniq == indices
  end
  duplicate_rows = rows.group_by { |row| [row.fetch('source_group'), row.fetch('historical_archive_member')] }
    .find { |_key, records| records.length > 1 }
  fail_check("unexplained same-group duplicate historical member #{duplicate_rows.first.join('/')}") if duplicate_rows
  rows
end

def extract_objects!(archive_records, archive_paths, rows_by_archive, ar)
  extracted = {}
  archive_records.each do |record|
    id = record.fetch('id')
    rows = rows_by_archive.fetch(id, []).to_h { |row| [row.fetch('current_archive_member'), row] }
    record.fetch('members_in_archive_order').each do |member|
      bytes = run_capture!(ar, 'p', archive_paths.fetch(id), member, binmode: true)
      row = rows.fetch(member)
      extracted[[id, member]] = { bytes: bytes, sha256: Digest::SHA256.hexdigest(bytes), row: row }
    end
  end
  extracted
end

def output_location(path)
  absolute = File.expand_path(path)
  parent = File.realpath(File.dirname(absolute))
  File.join(parent, File.basename(absolute))
rescue Errno::ENOENT
  fail_check("output parent directory must already exist: #{File.dirname(path)}")
end

def validate_output!(output_dir, input_paths)
  output = output_location(output_dir)
  input_paths.each do |input|
    fail_check("preparation output overlaps read-only input: #{input}") if path_overlap?(output, input)
  end
  return output unless File.exist?(output)
  fail_check("preparation output cannot be a symlink: #{output}") if File.symlink?(output)
  fail_check("existing preparation output is not a directory: #{output}") unless File.directory?(output)
  return output if Dir.empty?(output)
  marker = File.join(output, '.nextstep-runtime-prepare-owner')
  objects = File.join(output, 'objects')
  receipt = File.join(output, 'receipt.json')
  fail_check("existing preparation output contains a symlink: #{output}") if
    [marker, objects, receipt].any? { |path| File.symlink?(path) }
  return output if Dir.children(output) == ['objects'] &&
    File.directory?(objects) && Dir.empty?(objects)
  fail_check("existing preparation output is not owned by this helper: #{output}") unless
    File.file?(marker) && File.binread(marker) == PREPARED_MARKER
  fail_check("existing preparation objects path is not a directory: #{objects}") if
    File.exist?(objects) && !File.directory?(objects)
  fail_check("existing preparation receipt path is not a file: #{receipt}") if
    File.exist?(receipt) && !File.file?(receipt)
  unknown = Dir.children(output) - %w[objects receipt.json .nextstep-runtime-prepare-owner]
  fail_check("existing preparation output has unexpected contents: #{unknown.join(', ')}") unless unknown.empty?
  output
end

def write_stage!(output, manifest, manifest_path, archive_records, archive_paths, profile_rows, extracted)
  FileUtils.mkdir_p(File.dirname(output))
  stage = Dir.mktmpdir('.nextstep-runtime-prepare-', File.dirname(output))
  objects_dir = File.join(stage, 'objects')
  FileUtils.mkdir_p(objects_dir)
  selected = {}
  overrides = []
  profile_rows.each do |row|
    key = row.fetch('historical_archive_member')
    item = extracted.fetch([row.fetch('archive'), row.fetch('current_archive_member')])
    if previous = selected[key]
      overrides << {
        'member' => key,
        'previous_archive' => previous.fetch('archive'),
        'previous_source_group' => previous.fetch('source_group'),
        'replacement_archive' => row.fetch('archive'),
        'replacement_source_group' => row.fetch('source_group')
      }
    end
    File.binwrite(File.join(objects_dir, key), item.fetch(:bytes))
    selected[key] = row.merge('object_sha256' => item.fetch(:sha256))
  end

  group_coverage = manifest.fetch('subdir_order').map do |group|
    group_rows = profile_rows.select { |row| row.fetch('source_group') == group }
    { 'group' => group, 'member_count' => group_rows.length,
      'archives' => group_rows.map { |row| row.fetch('archive') }.uniq }
  end
  receipt_archives = archive_records.map do |archive|
    members = archive.fetch('members_in_archive_order').map do |archive_member|
      row = profile_rows.find do |candidate|
        candidate.fetch('archive') == archive.fetch('id') &&
          candidate.fetch('current_archive_member') == archive_member
      end
      item = extracted.fetch([archive.fetch('id'), archive_member])
      winner = selected.fetch(row.fetch('historical_archive_member'))
      row_output = {
        'archive_member' => archive_member,
        'historical_archive_member' => row.fetch('historical_archive_member'),
        'source_group' => row.fetch('source_group'),
        'source_origin' => row.fetch('source_origin'),
        'source' => row.fetch('source'),
        'source_sha256' => row.fetch('source_sha256'),
        'object_sha256' => item.fetch(:sha256),
        'selected_for_stage' => winner.equal?(row) || winner == row.merge('object_sha256' => item.fetch(:sha256))
      }
      row_output
    end
    { 'id' => archive.fetch('id'), 'path' => File.expand_path(archive_paths.fetch(archive.fetch('id'))),
      'archive_sha256' => sha256(archive_paths.fetch(archive.fetch('id'))), 'members' => members }
  end
  objects = selected.map do |member, row|
    { 'member' => member, 'source_group' => row.fetch('source_group'),
      'archive' => row.fetch('archive'), 'source' => row.fetch('source'),
      'sha256' => row.fetch('object_sha256') }
  end
  receipt = {
    'format' => RECEIPT_FORMAT,
    'scope' => manifest.fetch('scope'),
    'qualification_note' => manifest.fetch('qualification_note'),
    'manifest_sha256' => sha256(manifest_path),
    'subdir_order' => manifest.fetch('subdir_order'),
    'group_coverage' => group_coverage,
    'archive_count' => archive_records.length,
    'member_count' => profile_rows.length,
    'archives' => receipt_archives,
    'overrides' => overrides,
    'objects' => objects
  }
  File.write(File.join(stage, 'receipt.json'), JSON.pretty_generate(receipt) + "\n")
  File.write(File.join(stage, '.nextstep-runtime-prepare-owner'), PREPARED_MARKER)

  backup = nil
  if File.exist?(output)
    backup = "#{output}.old-#{Process.pid}"
    fail_check("preparation output backup already exists: #{backup}") if File.exist?(backup)
    File.rename(output, backup)
  end
  begin
    File.rename(stage, output)
    stage = nil
    FileUtils.rm_rf(backup) if backup
  rescue StandardError
    File.rename(backup, output) if backup && File.exist?(backup) && !File.exist?(output)
    raise
  end
ensure
  FileUtils.remove_entry(stage) if stage && File.directory?(stage)
end

begin
options = { archives: [] }
OptionParser.new do |parser|
  parser.banner = 'Usage: prepare-libc-runtime-archive.rb --manifest FILE --source-root DIR --mig-dir DIR --ar TOOL --output-dir DIR --archive ID=PATH (nine times)'
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--mig-dir DIR') { |value| options[:mig_dir] = value }
  parser.on('--ar PATH') { |value| options[:ar] = value }
  parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
  parser.on('--archive ID=PATH') { |value| options[:archives] << value }
end.parse!
fail_check('unexpected arguments') unless ARGV.empty?
%i[manifest source_root mig_dir ar output_dir].each do |key|
  fail_check("missing --#{key.to_s.tr('_', '-')}") unless options[key]
end
%i[manifest source_root mig_dir ar output_dir].each do |key|
  fail_check("--#{key.to_s.tr('_', '-')} path must be absolute") unless Pathname.new(options.fetch(key)).absolute?
end
fail_check("missing original source root: #{options.fetch(:source_root)}") unless File.directory?(options.fetch(:source_root))
fail_check("missing qualified MIG output directory: #{options.fetch(:mig_dir)}") unless File.directory?(options.fetch(:mig_dir))
fail_check("missing native llvm-ar: #{options.fetch(:ar)}") unless File.file?(options.fetch(:ar))

manifest = load_manifest(options.fetch(:manifest))
archive_paths = archive_arguments(options.fetch(:archives), manifest.fetch('archives'))
source_root = File.realpath(options.fetch(:source_root))
mig_dir = File.realpath(options.fetch(:mig_dir))
top_makefile, group_makefiles = validate_manifest_sources!(manifest, source_root, mig_dir)
profile_rows = validate_member_coverage!(manifest)
archive_paths.each do |id, path|
  fail_check("archive path must be absolute: #{id}=#{path}") unless Pathname.new(path).absolute?
end
input_paths = [options.fetch(:manifest), source_root, mig_dir, options.fetch(:ar),
  top_makefile, *group_makefiles.values, *archive_paths.values].map do |path|
  File.realpath(path)
end
output = validate_output!(options.fetch(:output_dir), input_paths)
validate_archives!(manifest.fetch('archives'), archive_paths, options.fetch(:ar))
rows_by_archive = manifest.fetch('members').group_by { |row| row.fetch('archive') }
extracted = extract_objects!(manifest.fetch('archives'), archive_paths, rows_by_archive, options.fetch(:ar))
write_stage!(output, manifest, options.fetch(:manifest), manifest.fetch('archives'), archive_paths,
  profile_rows, extracted)
puts "Prepared original libc runtime subset: archives=#{ARCHIVE_COUNT} members=#{profile_rows.length} staged_objects=#{JSON.parse(File.read(File.join(output, 'receipt.json'))).fetch('objects').length}"
rescue StandardError => error
  warn "runtime archive preparation failed: #{error.message}"
  exit 1
end
