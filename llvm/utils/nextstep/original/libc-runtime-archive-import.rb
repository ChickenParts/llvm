#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'pathname'
require 'set'
require 'tmpdir'

module NextstepRuntimeArchiveImport
  PROFILE_PATHS = {
    'legacy' => File.join(__dir__, 'libc-runtime-archive-import-profile.json'),
    'expanded-o0' => File.join(__dir__, 'libc-runtime-archive-import-expanded-o0-profile.json'),
    'expanded-o1' => File.join(__dir__, 'libc-runtime-archive-import-expanded-o1-profile.json'),
    'current-o0' => File.join(__dir__, 'libc-runtime-archive-import-current-o0-profile.json'),
    'current-o1' => File.join(__dir__, 'libc-runtime-archive-import-current-o1-profile.json'),
    'current-ps-o0' => File.join(__dir__, 'libc-runtime-archive-import-current-ps-o0-profile.json'),
    'current-ps-o1' => File.join(__dir__, 'libc-runtime-archive-import-current-ps-o1-profile.json')
  }.freeze
  DEFAULT_PROFILE_NAME = 'legacy'
  PROFILE_FORMAT = 'nextstep-original-libc-runtime-import-profile-v1'
  IMPORT_FORMAT = 'nextstep-original-libc-runtime-import-v1'
  IMPORT_MARKER = "nextstep-original-libc-runtime-import-v1\n"
  OUTPUT_FILES = %w[
    libnext-original-libc-runtime.a
    crt0.o
    IND_LIST
    provenance.json
  ].freeze
  GUEST_BINARIES = %w[archive-startup archive-allocation archive-port].freeze

  class Failure < StandardError; end

  def self.profile_path_for_name(name)
    path = PROFILE_PATHS[name]
    fail_check("unknown runtime import profile name #{name.inspect}") unless path
    path
  end

  def self.fail_check(message)
    raise Failure, message
  end

  Member = Struct.new(:name, :offset, :bytes, keyword_init: true)
  ParsedArchive = Struct.new(:members, :symbols, :index_entry_count,
    keyword_init: true)

  module Helpers
    def fail_check(message)
      NextstepRuntimeArchiveImport.fail_check(message)
    end

    def sha256_file(path)
      Digest::SHA256.file(path).hexdigest
    rescue SystemCallError => error
      fail_check("cannot hash #{path}: #{error.message}")
    end

    def safe_relative_path!(path, context)
      fail_check("invalid #{context} path #{path.inspect}") unless
        path.is_a?(String) && !path.empty? && !Pathname.new(path).absolute? &&
        path.split('/').none? { |part| part.empty? || part == '.' || part == '..' } &&
        !path.include?("\\")
      path
    end

    def real_destination(path)
      absolute = File.expand_path(path)
      suffix = []
      cursor = absolute
      until File.exist?(cursor)
        suffix.unshift(File.basename(cursor))
        parent = File.dirname(cursor)
        fail_check("invalid destination path #{path}") if parent == cursor
        cursor = parent
      end
      File.join(File.realpath(cursor), *suffix)
    rescue SystemCallError => error
      fail_check("cannot resolve destination #{path}: #{error.message}")
    end

    def path_within?(path, root)
      path == root || path.start_with?(root.end_with?(File::SEPARATOR) ? root : root + File::SEPARATOR)
    end

    def path_overlap?(left, right)
      path_within?(left, right) || path_within?(right, left)
    end

    def file_inventory(root, context)
      fail_check("missing #{context} directory: #{root}") unless File.directory?(root)
      fail_check("#{context} directory cannot be a symlink: #{root}") if File.symlink?(root)
      real_root = File.realpath(root)
      result = {}
      Dir.glob(File.join(real_root, '**', '*'), File::FNM_DOTMATCH).each do |path|
        base = File.basename(path)
        next if base == '.' || base == '..'
        fail_check("#{context} contains a symlink: #{path}") if File.symlink?(path)
        next if File.directory?(path)
        fail_check("#{context} contains a non-file entry: #{path}") unless File.file?(path)
        relative = path.delete_prefix(real_root + File::SEPARATOR)
        safe_relative_path!(relative, context)
        result[relative] = path
      end
      result
    rescue SystemCallError => error
      fail_check("cannot enumerate #{context}: #{error.message}")
    end
  end

  class Archive
    include Helpers
    def self.fail_check(message)
      NextstepRuntimeArchiveImport.fail_check(message)
    end
    ARCHIVE_MAGIC = "!<arch>\n".b
    HEADER_SIZE = 60
    SORTED_INDEX_NAME = '__.SYMDEF SORTED'

    def self.parse(bytes, expected_index_entries:, expected_member_count:)
      fail_check('archive is not an ordinary BSD ar archive') unless
        bytes.is_a?(String) && bytes.start_with?(ARCHIVE_MAGIC)

      offset = ARCHIVE_MAGIC.bytesize
      members = []
      index_symbols = nil
      index_count = nil
      saw_index = false
      while offset < bytes.bytesize
        fail_check("truncated archive header at offset #{offset}") if
          bytes.bytesize - offset < HEADER_SIZE
        header = bytes.byteslice(offset, HEADER_SIZE)
        fail_check("invalid archive header trailer at offset #{offset}") unless
          header.byteslice(58, 2) == "`\n".b
        raw_name = header.byteslice(0, 16)
        name = raw_name.to_s.sub(/[ \t]+\z/, '').sub(/\/$/, '')
        size_field = header.byteslice(48, 10).to_s.strip
        fail_check("invalid archive member size at offset #{offset}") unless
          size_field.match?(/\A[0-9]+\z/)
        size = Integer(size_field, 10)
        data_start = offset + HEADER_SIZE
        data_end = data_start + size
        fail_check("truncated archive member #{name} at offset #{offset}") if
          data_end > bytes.bytesize
        payload = bytes.byteslice(data_start, size)

        if name.start_with?('__.SYMDEF')
          fail_check('archive sorted symbol index must be the first member') unless
            offset == ARCHIVE_MAGIC.bytesize && !saw_index && members.empty?
          fail_check("unsupported archive symbol index #{name.inspect}") unless
            name == SORTED_INDEX_NAME
          index_symbols, index_count = parse_sorted_index(payload,
            expected_index_entries: expected_index_entries)
          saw_index = true
        else
          fail_check("archive member name is empty at offset #{offset}") if name.empty?
          members << Member.new(name: name, offset: offset, bytes: payload)
        end

        next_offset = data_end + (size.odd? ? 1 : 0)
        fail_check("truncated archive padding after #{name}") if next_offset > bytes.bytesize
        offset = next_offset
      end
      fail_check('archive has no leading __.SYMDEF SORTED index') unless saw_index
      fail_check("archive member count #{members.length} does not match #{expected_member_count}") unless
        members.length == expected_member_count
      duplicate = members.group_by(&:name).find { |_name, rows| rows.length > 1 }
      fail_check("archive has duplicate member #{duplicate.first}") if duplicate
      member_offsets = members.map(&:offset).to_set
      index_symbols.each do |symbol, member_offset|
        fail_check("archive index offset #{member_offset} for #{symbol.inspect} does not name a member header") unless
          member_offsets.include?(member_offset)
      end
      ParsedArchive.new(members: members, symbols: index_symbols,
        index_entry_count: index_count)
    end

    def self.parse_sorted_index(payload, expected_index_entries:)
      fail_check('truncated __.SYMDEF SORTED table') if payload.bytesize < 8
      ranlib_bytes = payload.byteslice(0, 4).unpack1('N')
      fail_check('sorted archive index has an invalid ranlib byte count') unless
        ranlib_bytes.positive? && (ranlib_bytes % 8).zero? && 4 + ranlib_bytes + 4 <= payload.bytesize
      count = ranlib_bytes / 8
      fail_check("sorted archive index has #{count} entries, expected #{expected_index_entries}") unless
        count == expected_index_entries
      records = []
      count.times do |index|
        string_offset, member_offset = payload.byteslice(4 + index * 8, 8).unpack('N2')
        records << [string_offset, member_offset]
      end
      string_size_offset = 4 + ranlib_bytes
      string_size = payload.byteslice(string_size_offset, 4).unpack1('N')
      strings_offset = string_size_offset + 4
      fail_check('sorted archive index string table size does not fit its member') unless
        strings_offset + string_size == payload.bytesize
      strings = payload.byteslice(strings_offset, string_size)
      content_end = strings.bytesize
      content_end -= 1 while content_end.positive? && strings.getbyte(content_end - 1).zero?
      padding_size = strings.bytesize - content_end
      fail_check('sorted archive index string table has invalid trailing padding') unless
        padding_size.between?(1, 4)
      content = strings.byteslice(0, content_end + 1)
      starts = {}
      cursor = 0
      while cursor < content.bytesize
        ending = content.index("\0".b, cursor)
        fail_check('unterminated symbol in sorted archive index') unless ending
        starts[cursor] = content.byteslice(cursor, ending - cursor)
        fail_check('empty symbol in sorted archive index') if starts.fetch(cursor).empty?
        cursor = ending + 1
      end
      names = records.map do |string_offset, _member_offset|
        fail_check("sorted archive index string offset #{string_offset} is invalid") unless
          starts.key?(string_offset)
        starts.fetch(string_offset)
      end
      fail_check('sorted archive index symbol names are not in byte order') unless
        names == names.sort
      [records.map { |string_offset, member_offset|
        [starts.fetch(string_offset), member_offset]
      }, count]
    end
  end

  class Importer
    include Helpers
    def initialize(profile:)
      @profile = profile
      validate_profile!
    end

    def verify_inputs!(receipt_path:, input_dir:, guest_dir:)
      receipt_real = checked_file(receipt_path, 'acceptance receipt')
      input_real = checked_directory(input_dir, 'archive input')
      guest_real = checked_directory(guest_dir, 'guest runtime receipt')
      fail_check('acceptance receipt SHA-256 differs from the pinned profile') unless
        sha256_file(receipt_real) == @profile.fetch('receipt_sha256')

      receipt = begin
        JSON.parse(File.binread(receipt_real))
      rescue JSON::ParserError => error
        fail_check("invalid acceptance receipt JSON: #{error.message}")
      end
      validate_receipt_fields!(receipt)
      verify_archive_input_directory!(input_real, receipt)
      verify_guest_directory!(guest_real, receipt)
      verify_derived_archive!(input_real, receipt)
      {
        receipt: receipt,
        receipt_path: receipt_real,
        input_dir: input_real,
        guest_dir: guest_real
      }
    end

    def import!(receipt_path:, input_dir:, guest_dir:, output_dir:, build_root:)
      inputs = verify_inputs!(receipt_path: receipt_path, input_dir: input_dir,
        guest_dir: guest_dir)
      output, build = checked_output_path!(output_dir, build_root, inputs)
      if File.exist?(output)
        fail_check("package output cannot be a symlink: #{output}") if File.symlink?(output)
        if File.directory?(output) && Dir.empty?(output)
          Dir.rmdir(output)
        else
          return check_package!(inputs, output, build)
        end
      end

      FileUtils.mkdir_p(File.dirname(output))
      stage = Dir.mktmpdir('.nextstep-runtime-import-', File.dirname(output))
      begin
        source = inputs.fetch(:input_dir)
        File.binwrite(File.join(stage, 'libnext-original-libc-runtime.a'),
          File.binread(File.join(source, 'libnext-original-libc-runtime.a')))
        File.binwrite(File.join(stage, @startup_object_name), File.binread(File.join(source, @startup_object_name)))
        File.binwrite(File.join(stage, 'IND_LIST'), File.binread(File.join(source, 'IND_LIST')))
        File.binwrite(File.join(stage, 'provenance.json'),
          JSON.pretty_generate(provenance(inputs)) + "\n")
        File.binwrite(File.join(stage, '.nextstep-original-runtime-import-owner'), IMPORT_MARKER)
        File.rename(stage, output)
        stage = nil
      ensure
        FileUtils.remove_entry(stage) if stage && File.directory?(stage)
      end
      check_package!(inputs, output, build)
    rescue SystemCallError => error
      fail_check("runtime package import failed: #{error.message}")
    end

    def check!(receipt_path:, input_dir:, guest_dir:, output_dir:, build_root:)
      inputs = verify_inputs!(receipt_path: receipt_path, input_dir: input_dir,
        guest_dir: guest_dir)
      output, build = checked_output_path!(output_dir, build_root, inputs)
      check_package!(inputs, output, build)
    end

    def guest_binary_names
      @guest_binary_names
    end

    def guest_binary_count
      @guest_binary_names.length
    end

    private

    def validate_profile!
      fail_check('invalid checked-in runtime import profile format') unless
        @profile.is_a?(Hash) && @profile['format'] == PROFILE_FORMAT
      fail_check('invalid profile acceptance scope') unless
        @profile['acceptance_scope'].is_a?(String) && !@profile['acceptance_scope'].empty?
      %w[receipt_sha256].each do |field|
        digest = @profile[field]
        fail_check("invalid profile #{field}") unless digest.is_a?(String) && digest.match?(/\A[0-9a-f]{64}\z/)
      end
      %w[input_file_count component_members_staged version_members_staged
        ordered_member_count raw_member_count final_member_count ind_list_count
        raw_index_entry_count final_index_entry_count].each do |field|
        fail_check("invalid profile count #{field}") unless @profile[field].is_a?(Integer) && @profile[field].positive?
      end
      %w[artifact_sha256 guest_artifact_sha256 omitted_members].each do |field|
        fail_check("invalid profile map #{field}") unless @profile[field].is_a?(Hash)
      end
      if @profile.key?('guest_binaries')
        guest_binaries = @profile['guest_binaries']
        fail_check('invalid profile guest_binaries: expected a non-empty array of safe leaf names') unless
          guest_binaries.is_a?(Array) && !guest_binaries.empty? &&
          guest_binaries.all? { |name|
            name.is_a?(String) && name.match?(/\A[A-Za-z0-9][A-Za-z0-9._+-]*\z/)
          }
        fail_check('invalid profile guest_binaries: names must be unique') unless
          guest_binaries.uniq.length == guest_binaries.length
        @guest_binary_names = guest_binaries.dup.freeze
      else
        @guest_binary_names = GUEST_BINARIES
      end
      @startup_object_name = @profile.fetch('startup_object_name', 'crt0.o')
      fail_check('invalid profile startup_object_name') unless %w[crt0.o pscrt0.o].include?(@startup_object_name)
      (%w[libc.tmp libnext-original-libc-runtime.a IND_LIST order.txt
        order-results.txt indr-results.txt ansi-symbols.txt partial-symbols.txt] + [@startup_object_name]).each do |name|
        fail_check("profile omits required archive artifact #{name}") unless
          @profile.fetch('artifact_sha256').key?(name)
      end
      @guest_binary_names.each do |name|
        fail_check("profile omits guest runtime binary #{name}") unless
          @profile.fetch('guest_artifact_sha256').key?(name)
      end
      fail_check('profile guest artifact set omits runtime-results.txt') unless
        @profile.fetch('guest_artifact_sha256').key?('runtime-results.txt')
    end

    def checked_file(path, context)
      fail_check("missing #{context}: #{path}") unless File.file?(path)
      fail_check("#{context} cannot be a symlink: #{path}") if File.symlink?(path)
      File.realpath(path)
    rescue SystemCallError => error
      fail_check("cannot resolve #{context} #{path}: #{error.message}")
    end

    def checked_directory(path, context)
      fail_check("missing #{context} directory: #{path}") unless File.directory?(path)
      fail_check("#{context} directory cannot be a symlink: #{path}") if File.symlink?(path)
      File.realpath(path)
    rescue SystemCallError => error
      fail_check("cannot resolve #{context} directory #{path}: #{error.message}")
    end

    def validate_receipt_fields!(receipt)
      fail_check('acceptance receipt root must be a JSON object') unless receipt.is_a?(Hash)
      receipt_scope = @profile.fetch('acceptance_scope')
      fail_check('acceptance receipt scope differs from the checked-in profile') unless
        receipt.fetch('scope') == receipt_scope
      %w[component_members_staged version_members_staged].each do |field|
        fail_check("acceptance receipt #{field} differs from the checked-in profile") unless
          receipt.fetch(field) == @profile.fetch(field)
      end
      fail_check('acceptance receipt ordered member count differs from the profile') unless
        receipt.fetch('ordered_members') == @profile.fetch('ordered_member_count')
      fail_check('acceptance receipt IND_LIST count differs from the profile') unless
        receipt.fetch('ind_list_count') == @profile.fetch('ind_list_count')
      fail_check('acceptance receipt does not record raw archive member byte identity') unless
        receipt.fetch('raw_member_byte_identity_verified') == true
      fail_check('acceptance receipt does not preserve original tsort cycle diagnostics') unless
        receipt.fetch('tsort_cycle_diagnostics_preserved') == true

      input_hashes = receipt.fetch('input_sha256')
      fail_check('acceptance receipt original input hash map is invalid') unless input_hashes.is_a?(Hash)
      fail_check("acceptance receipt has #{input_hashes.length} original inputs, expected #{@profile.fetch('input_file_count')}") unless
        input_hashes.length == @profile.fetch('input_file_count')
      input_hashes.each do |path, digest|
        safe_relative_path!(path, 'original input')
        fail_check("invalid SHA-256 for original input #{path}") unless digest.is_a?(String) && digest.match?(/\A[0-9a-f]{64}\z/)
      end
      fail_check('acceptance receipt omitted-member map differs from the checked-in profile') unless
        receipt.fetch('original_lorder_omitted_symbol_free_objects') == @profile.fetch('omitted_members')
      fail_check('acceptance receipt raw archive hash differs from the checked-in profile') unless
        receipt.fetch('raw_archive_sha256') == @profile.fetch('artifact_sha256').fetch('libc.tmp')
      fail_check('acceptance receipt final archive hash differs from the checked-in profile') unless
        receipt.fetch('final_archive_sha256') == @profile.fetch('artifact_sha256').fetch('libnext-original-libc-runtime.a')
      fail_check('acceptance receipt matching CSU hash differs from the checked-in profile') unless
        receipt.fetch('final_csu_sha256') == @profile.fetch('artifact_sha256').fetch(@startup_object_name)
      fail_check('acceptance receipt IND_LIST hash differs from the checked-in profile') unless
        receipt.fetch('ind_list_sha256') == @profile.fetch('artifact_sha256').fetch('IND_LIST')

      version_receipt = receipt.fetch('version_receipt')
      fail_check('version receipt object hash differs from the staged original version member') unless
        version_receipt.is_a?(Hash) &&
        version_receipt.fetch('object_sha256') == input_hashes.fetch('objects/libc_vers.o')
      guest_receipt = receipt.fetch('runtime_receipt')
      expected_guest = @profile.fetch('guest_artifact_sha256')
      fail_check('runtime receipt is not a string') unless guest_receipt.is_a?(String)
      binaries = receipt.fetch('binaries')
      fail_check('acceptance receipt guest binary map is invalid') unless
        binaries.is_a?(Hash)
      fail_check('acceptance receipt guest binary map is invalid') unless
        binaries.keys.sort == @guest_binary_names.sort
      @guest_binary_names.each do |name|
        binary = binaries.fetch(name)
        fail_check("acceptance receipt does not record zero guest exit for #{name}") unless
          binary.is_a?(Hash) && binary.fetch('guest_exit_status') == 0
        fail_check("acceptance receipt does not record a self-contained #{name}") unless
          binary.fetch('retained_shared_library_load_commands') == false
        fail_check("acceptance receipt guest binary hash differs for #{name}") unless
          binary.fetch('sha256') == expected_guest.fetch(name)
      end
    rescue KeyError => error
      fail_check("acceptance receipt is missing #{error.key}")
    end

    def verify_archive_input_directory!(input_dir, receipt)
      input_hashes = receipt.fetch('input_sha256')
      artifact_hashes = @profile.fetch('artifact_sha256')
      expected_names = input_hashes.keys + artifact_hashes.keys
      fail_check('accepted input and derived artifact paths overlap') unless
        input_hashes.keys.uniq.length == input_hashes.length &&
        artifact_hashes.keys.uniq.length == artifact_hashes.length &&
        (input_hashes.keys & artifact_hashes.keys).empty?
      expected_names.each { |name| safe_relative_path!(name, 'archive input') }
      actual_files = file_inventory(input_dir, 'archive input')
      fail_check('archive input directory contents differ from the pinned profile') unless
        actual_files.keys.sort == expected_names.sort
      (input_hashes.merge(artifact_hashes)).each do |relative, expected_sha|
        actual = sha256_file(actual_files.fetch(relative))
        fail_check("archive input/artifact SHA-256 mismatch for #{relative}") unless
          actual == expected_sha
      end
      fail_check('order receipt differs from the acceptance receipt') unless
        File.binread(File.join(input_dir, 'order-results.txt')) == receipt.fetch('order_receipt')
      fail_check('indr receipt differs from the acceptance receipt') unless
        File.binread(File.join(input_dir, 'indr-results.txt')) == receipt.fetch('indr_receipt')
    rescue KeyError => error
      fail_check("acceptance receipt is missing #{error.key}")
    end

    def verify_guest_directory!(guest_dir, receipt)
      expected_hashes = @profile.fetch('guest_artifact_sha256')
      actual_files = file_inventory(guest_dir, 'guest runtime receipt')
      fail_check('guest runtime receipt directory contents differ from the pinned profile') unless
        actual_files.keys.sort == expected_hashes.keys.sort
      expected_hashes.each do |relative, expected_sha|
        fail_check("guest runtime artifact SHA-256 mismatch for #{relative}") unless
          sha256_file(actual_files.fetch(relative)) == expected_sha
      end
      fail_check('guest runtime-results.txt differs from the acceptance receipt') unless
        File.binread(actual_files.fetch('runtime-results.txt')) == receipt.fetch('runtime_receipt')
    rescue KeyError => error
      fail_check("acceptance receipt is missing #{error.key}")
    end

    def verify_derived_archive!(input_dir, receipt)
      input_hashes = receipt.fetch('input_sha256')
      order_bytes = File.binread(File.join(input_dir, 'order.txt'))
      order = parse_name_lines!(order_bytes, 'original order', sorted: false)
      fail_check('ordered member list size differs from the profile') unless
        order.length == @profile.fetch('ordered_member_count')
      objects_dir = File.join(input_dir, 'objects')
      object_files = Dir.glob(File.join(objects_dir, '*.o')).sort
      object_names = object_files.map { |path| File.basename(path) }
      fail_check('staged object set differs from receipt input object identities') unless
        object_names.sort == input_hashes.keys.grep(/\Aobjects\/[^\/]+[.]o\z/).map { |path| path.delete_prefix('objects/') }.sort
      expected_omitted = @profile.fetch('omitted_members')
      omitted_names = object_names - order
      fail_check('original lorder omissions differ from the checked-in profile') unless
        omitted_names.sort == expected_omitted.keys.sort
      expected_omitted.each do |name, expected_sha|
        fail_check("omitted object hash differs for #{name}") unless
          sha256_file(File.join(objects_dir, name)) == expected_sha
      end

      raw = Archive.parse(File.binread(File.join(input_dir, 'libc.tmp')),
        expected_index_entries: @profile.fetch('raw_index_entry_count'),
        expected_member_count: @profile.fetch('raw_member_count'))
      fail_check('raw archive member order differs from original lorder output') unless
        raw.members.map(&:name) == order
      raw.members.each do |member|
        path = File.join(objects_dir, member.name)
        fail_check("raw archive member #{member.name} has no staged object") unless File.file?(path)
        fail_check("raw archive member bytes differ from staged object #{member.name}") unless
          File.binread(path) == member.bytes
      end

      ind_list_bytes = File.binread(File.join(input_dir, 'IND_LIST'))
      indirections = parse_name_lines!(ind_list_bytes, 'IND_LIST', sorted: true)
      fail_check('IND_LIST count differs from the checked-in profile') unless
        indirections.length == @profile.fetch('ind_list_count')
      derived = derive_indirections(
        File.binread(File.join(input_dir, 'ansi-symbols.txt')),
        File.binread(File.join(input_dir, 'partial-symbols.txt')))
      fail_check('IND_LIST derivation differs from the original ANSI_TEST link inputs') unless
        indirections == derived

      final = Archive.parse(File.binread(File.join(input_dir, 'libnext-original-libc-runtime.a')),
        expected_index_entries: @profile.fetch('final_index_entry_count'),
        expected_member_count: @profile.fetch('final_member_count'))
      alias_names = indirections.each_index.map { |index| format('INDR%05d.o', index) }
      expected_final_names = alias_names + order
      fail_check('final runtime archive members differ from the genuine indr order') unless
        final.members.map(&:name) == expected_final_names
      fail_check('matching CSU has no bytes') if File.zero?(File.join(input_dir, @startup_object_name))
      true
    rescue KeyError => error
      fail_check("acceptance receipt is missing #{error.key}")
    end

    def parse_name_lines!(bytes, context, sorted: false)
      fail_check("#{context} is not newline-terminated text") unless
        bytes.is_a?(String) && bytes.end_with?("\n")
      names = bytes.split("\n", -1)
      names.pop
      fail_check("#{context} contains an empty line") if names.any?(&:empty?)
      fail_check("#{context} contains an invalid member or symbol name") unless
        names.all? { |name| name.match?(/\A[A-Za-z0-9_.$+-]+\z/) }
      fail_check("#{context} contains duplicate names") unless names.uniq == names
      fail_check("#{context} is not sorted") if sorted && names != names.sort
      names
    end

    def derive_indirections(ansi_symbols, partial_symbols)
      filter = lambda do |bytes|
        bytes.lines.filter_map do |line|
          match = /\A[ 0-9a-f]*[TUDCB] (_[^_][^ \r\n]*).*/.match(line)
          match && match[1]
        end.uniq.sort
      end
      ((filter.call(ansi_symbols) - filter.call(partial_symbols)) |
        (filter.call(partial_symbols) - filter.call(ansi_symbols))).sort
    end

    def checked_output_path!(output_dir, build_root, inputs)
      build = checked_directory(build_root, 'build root')
      output = real_destination(output_dir)
      fail_check("package output must be a dedicated directory inside build root: #{output_dir}") unless
        path_within?(output, build) && output != build
      fail_check("package output cannot be a symlink: #{output_dir}") if File.symlink?(output_dir)
      read_only = [inputs.fetch(:receipt_path), inputs.fetch(:input_dir), inputs.fetch(:guest_dir)]
      fail_check('package output overlaps a read-only archive input') if
        read_only.any? { |path| path_overlap?(output, path) }
      [output, build]
    end

    def provenance(inputs)
      receipt = inputs.fetch(:receipt)
      artifacts = @profile.fetch('artifact_sha256')
      {
        'format' => IMPORT_FORMAT,
        'classification' => 'frozen accepted runtime subset import',
        'scope' => 'Copies the accepted final runtime archive, matching CSU, IND_LIST, and provenance without changing their bytes.',
        'acceptance_scope' => receipt.fetch('scope'),
        'receipt_path' => inputs.fetch(:receipt_path),
        'receipt_sha256' => @profile.fetch('receipt_sha256'),
        'archive_input_directory' => inputs.fetch(:input_dir),
        'guest_receipt_directory' => inputs.fetch(:guest_dir),
        'component_members_staged' => @profile.fetch('component_members_staged'),
        'version_members_staged' => @profile.fetch('version_members_staged'),
        'ordered_raw_members' => @profile.fetch('raw_member_count'),
        'final_archive_members' => @profile.fetch('final_member_count'),
        'ind_list_names' => @profile.fetch('ind_list_count'),
        'raw_sorted_index_entries' => @profile.fetch('raw_index_entry_count'),
        'final_sorted_index_entries' => @profile.fetch('final_index_entry_count'),
        'raw_archive_sha256' => artifacts.fetch('libc.tmp'),
        'final_archive_sha256' => artifacts.fetch('libnext-original-libc-runtime.a'),
        'matching_csu_sha256' => artifacts.fetch(@startup_object_name),
        'ind_list_sha256' => artifacts.fetch('IND_LIST'),
        'runtime_receipt' => receipt.fetch('runtime_receipt'),
        'guest_binaries' => receipt.fetch('binaries'),
        'fresh_full_runtime_rebuild' => false,
        'complete_source_coverage' => false,
        'final_system_libc_install' => false,
        'desktop_acceptance' => false,
        'imported_files' => ['libnext-original-libc-runtime.a', @startup_object_name, 'IND_LIST'].map do |name|
          {
            'name' => name,
            'sha256' => artifacts.fetch(name),
            'bytes' => File.size(File.join(inputs.fetch(:input_dir), name))
          }
        end
      }
    end

    def check_package!(inputs, output, _build)
      fail_check("package output is missing: #{output}") unless File.directory?(output)
      fail_check("package output cannot be a symlink: #{output}") if File.symlink?(output)
      marker = File.join(output, '.nextstep-original-runtime-import-owner')
      fail_check('package output is not owned by the runtime import target') unless
        File.file?(marker) && !File.symlink?(marker) && File.binread(marker) == IMPORT_MARKER
      expected_names = OUTPUT_FILES.map { |name| name == 'crt0.o' ? @startup_object_name : name } + ['.nextstep-original-runtime-import-owner']
      actual_names = Dir.children(output).sort
      fail_check("package output contents differ from the runtime import profile: #{actual_names.join(', ')}") unless
        actual_names == expected_names.sort
      expected_sources = {
        'libnext-original-libc-runtime.a' => File.join(inputs.fetch(:input_dir), 'libnext-original-libc-runtime.a'),
        @startup_object_name => File.join(inputs.fetch(:input_dir), @startup_object_name),
        'IND_LIST' => File.join(inputs.fetch(:input_dir), 'IND_LIST')
      }
      expected_sources.each do |name, source|
        destination = File.join(output, name)
        fail_check("package output #{name} is missing or is a symlink") unless
          File.file?(destination) && !File.symlink?(destination)
        fail_check("package output bytes differ for #{name}") unless
          File.binread(destination) == File.binread(source)
      end
      provenance_path = File.join(output, 'provenance.json')
      fail_check('package provenance is missing or is a symlink') unless
        File.file?(provenance_path) && !File.symlink?(provenance_path)
      expected_provenance = JSON.pretty_generate(provenance(inputs)) + "\n"
      fail_check('package provenance differs from the pinned receipt') unless
        File.binread(provenance_path) == expected_provenance
      true
    rescue SystemCallError => error
      fail_check("cannot check runtime package: #{error.message}")
    end
  end

  def self.run_cli(argv)
    options = { profile_name: DEFAULT_PROFILE_NAME }
    OptionParser.new do |parser|
      parser.banner = 'Usage: libc-runtime-archive-import.rb --mode verify|import|check [--profile-name legacy|expanded-o0|expanded-o1|current-o0|current-o1|current-ps-o0|current-ps-o1] --receipt FILE --input-dir DIR --guest-dir DIR [--output-dir DIR --build-root DIR]'
      parser.on('--mode MODE', %w[verify import check]) { |value| options[:mode] = value }
      parser.on('--profile-name NAME', 'Select a checked-in runtime import profile') do |value|
        options[:profile_name] = value
      end
      parser.on('--receipt FILE') { |value| options[:receipt] = value }
      parser.on('--input-dir DIR') { |value| options[:input_dir] = value }
      parser.on('--guest-dir DIR') { |value| options[:guest_dir] = value }
      parser.on('--output-dir DIR') { |value| options[:output_dir] = value }
      parser.on('--build-root DIR') { |value| options[:build_root] = value }
    end.parse!(argv)
    fail_check('unexpected arguments') unless argv.empty?
    profile_path = profile_path_for_name(options.fetch(:profile_name))
    %i[mode receipt input_dir guest_dir].each do |key|
      fail_check("missing --#{key.to_s.tr('_', '-')}") unless options[key]
    end
    if options[:mode] != 'verify'
      %i[output_dir build_root].each do |key|
        fail_check("missing --#{key.to_s.tr('_', '-')}") unless options[key]
      end
    end
    profile = JSON.parse(File.binread(profile_path))
    importer = Importer.new(profile: profile)
    case options.fetch(:mode)
    when 'verify'
      importer.verify_inputs!(receipt_path: options.fetch(:receipt),
        input_dir: options.fetch(:input_dir), guest_dir: options.fetch(:guest_dir))
      puts "Verified #{profile.fetch('input_file_count')} frozen original inputs, #{profile.fetch('raw_member_count')} raw members, #{profile.fetch('ind_list_count')} IND_LIST names, #{profile.fetch('final_member_count')} final members, and #{importer.guest_binary_count} guest binary receipts."
    when 'import'
      importer.import!(receipt_path: options.fetch(:receipt),
        input_dir: options.fetch(:input_dir), guest_dir: options.fetch(:guest_dir),
        output_dir: options.fetch(:output_dir), build_root: options.fetch(:build_root))
      puts "Imported frozen accepted NeXT runtime subset to #{options.fetch(:output_dir)}"
    when 'check'
      importer.check!(receipt_path: options.fetch(:receipt),
        input_dir: options.fetch(:input_dir), guest_dir: options.fetch(:guest_dir),
        output_dir: options.fetch(:output_dir), build_root: options.fetch(:build_root))
      puts "Checked frozen accepted NeXT runtime subset at #{options.fetch(:output_dir)}"
    end
    0
  rescue StandardError => error
    warn "original runtime archive import failed: #{error.message}"
    1
  end
end

exit NextstepRuntimeArchiveImport.run_cli(ARGV) if $PROGRAM_NAME == __FILE__
