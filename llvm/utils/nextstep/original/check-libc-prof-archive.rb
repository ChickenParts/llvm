#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Verify profile C archive membership and the NeXT bare-mcount ABI.
require 'digest'
require 'json'
require 'open3'
require 'optparse'
require 'tempfile'
require 'tmpdir'
require 'fileutils'

class LibcProfileArchiveCheck
  class Failure < StandardError; end

  def self.expected_members(cfiles, omitted = [], sfiles = [], source_object_names = false)
    omitted_set = omitted.to_h { |name| [name, true] }
    raise Failure, 'profile omission is absent from CFILES' unless
      (omitted_set.keys - cfiles).empty?
    c_members = cfiles.uniq.reject { |name| omitted_set.key?(name) }.map do |name|
      source_object_names ? name.sub(/\.c\z/, '.o') : "#{name}.obj"
    end
    return c_members unless source_object_names

    c_members + sfiles.uniq.map { |name| name.sub(/\.s\z/, '.o') }
  end

  def self.profile_archive_rules(manifest_lines, group)
    manifest_lines.filter_map do |line|
      next unless line.start_with?("archive-rule|#{group}|PROF|")

      fields = line.split('|', -1)
      raise Failure, "malformed #{group} PROF archive-rule manifest entry" unless
        fields.length == 7 && fields[0] == 'archive-rule' && fields[2] == 'PROF' &&
        fields[6].match?(/\A[0-9a-f]{64}\z/)
      { 'target' => fields[3], 'removed_object' => fields[4],
        'removed_archive_member' => fields[5], 'recipe_sha256' => fields[6] }
    end
  end

  def self.expected_profile_omissions(manifest_lines, group)
    omissions = self.profile_archive_rules(manifest_lines, group).filter_map do |rule|
      object = rule.fetch('removed_archive_member')
      next if object == '-'

      match = object.match(/\A([A-Za-z0-9_]+)\.c\.obj\z/)
      raise Failure, "unsupported PROF omission object #{object.inspect}" unless match
      source = "#{match[1]}.c"
      expected_removed_object = "#{match[1]}.o"
      raise Failure, "PROF omission #{object} differs from archived recipe object" unless
        rule.fetch('removed_object') == expected_removed_object
      source
    end
    # libc/next/gen builds gmon.c as an uninstrumented PROF runtime with the
    # separate gmon.ex recipe instead of archiving an instrumented object.
    omissions << 'gmon.c' if group == 'next/gen'
    omissions.uniq
  end

  def self.validate_members(actual, expected, group)
    return if actual == expected

    missing = expected - actual
    extra = actual - expected
    detail = []
    detail << "missing=#{missing.inspect}" unless missing.empty?
    detail << "extra=#{extra.inspect}" unless extra.empty?
    detail << 'member order differs' if missing.empty? && extra.empty?
    raise Failure, "libc/#{group} PROF archive members differ: #{detail.join('; ')}"
  end

  def self.undefined_mcount?(nm_output)
    nm_output.lines.any? { |line| line.strip.split.last == 'mcount' }
  end

  def self.require_mcount!(nm_output, member)
    return if undefined_mcount?(nm_output)

    if nm_output.lines.any? { |line| line.strip.split.last == '_mcount' }
      raise Failure, "#{member} references _mcount; NeXT gmon.ex requires bare mcount"
    end
    raise Failure, "#{member} has no undefined bare mcount profiling hook"
  end

  def self.require_profile_hook!(undefined_symbols, all_symbols, member)
    if undefined_symbols.lines.any? { |line| line.strip.split.last == '_mcount' }
      raise Failure, "#{member} references _mcount; NeXT gmon.ex requires bare mcount"
    end
    return true if self.undefined_mcount?(undefined_symbols)

    has_text_definition = all_symbols.lines.any? do |line|
      fields = line.strip.split
      fields.length >= 2 && fields[-2].match?(/\A[Tt]\z/)
    end
    if has_text_definition
      self.require_mcount!(undefined_symbols, member)
    else
      false
    end
  end

  def self.tool_record(path, args)
    real = File.realpath(path)
    stdout, stderr, status = Open3.capture3(real, *args)
    raise Failure, "could not query #{real}: #{stderr}#{stdout}" unless status.success?
    { 'path' => real, 'sha256' => Digest::SHA256.file(real).hexdigest,
      'version' => stdout.lines.first.to_s.strip }
  end

  def self.run!(options)
    %i[group archive ar nm libc_root manifest receipt].each do |key|
      raise Failure, "missing --#{key.to_s.tr('_', '-')}" unless options[key]
    end
    group = options.fetch(:group)
    manifest = File.realpath(options.fetch(:manifest))
    libc_root = File.realpath(options.fetch(:libc_root))
    makefile = File.join(libc_root, group, 'Makefile')
    raise Failure, "missing archived recipe #{makefile}" unless File.file?(makefile)
    makefile_sha = Digest::SHA256.file(makefile).hexdigest

    record = File.readlines(manifest, chomp: true).filter_map do |line|
      next unless line.start_with?("#{group}|")
      fields = line.split('|', -1)
      raise Failure, "malformed libc manifest entry for #{group}" unless fields.length == 4
      { 'makefile_sha256' => fields[1],
        'cfiles' => fields[2].empty? ? [] : fields[2].split,
        'sfiles' => fields[3].empty? ? [] : fields[3].split }
    end
    raise Failure, "expected exactly one archive manifest entry for libc/#{group}" unless
      record.length == 1
    record = record.fetch(0)
    raise Failure, "libc/#{group} Makefile SHA-256 differs from pinned recipe" unless
      makefile_sha == record.fetch('makefile_sha256')

    omitted = options.fetch(:omit, [])
    manifest_lines = File.readlines(manifest, chomp: true)
    expected_omissions = self.expected_profile_omissions(manifest_lines, group)
    raise Failure, "libc/#{group} PROF omissions differ from archived recipe: expected=#{expected_omissions.inspect} actual=#{omitted.inspect}" unless
      omitted.sort == expected_omissions.sort
    thread_object_members = options.fetch(:threads_object_members, false)
    raise Failure, '--threads-object-members requires --group threads' if
      thread_object_members && group != 'threads'
    expected = self.expected_members(record.fetch('cfiles'), omitted,
      thread_object_members ? record.fetch('sfiles') : [], thread_object_members)
    ar = File.realpath(options.fetch(:ar))
    nm = File.realpath(options.fetch(:nm))
    archive = File.realpath(options.fetch(:archive))
    archive_members, stderr, status = Open3.capture3(ar, 't', archive)
    raise Failure, "could not list #{archive}: #{stderr}" unless status.success?
    actual = archive_members.lines.map(&:strip)
    self.validate_members(actual, expected, group)

    uninstrumented = options.fetch(:uninstrumented, [])
    allowed = uninstrumented.to_h { |member| [member, true] }
    unexpected = allowed.keys - expected
    raise Failure, "uninstrumented list names absent members: #{unexpected.inspect}" unless
      unexpected.empty?
    thread_c_members = if thread_object_members
                         self.expected_members(record.fetch('cfiles'), [], [], true)
                       else
                         []
                       end
    member_records = actual.map do |member|
      bytes, error, extract_status = Open3.capture3(ar, 'p', archive, member)
      raise Failure, "could not extract #{archive}(#{member}): #{error}" unless
        extract_status.success?
      Tempfile.create(['next-prof-object-', '.o']) do |object|
        object.binmode
        object.write(bytes)
        object.flush
        symbols, nm_error, nm_status = Open3.capture3(nm, '-u', object.path)
        raise Failure, "llvm-nm failed for #{member}: #{nm_error}" unless nm_status.success?
        all_symbols, all_error, all_status = Open3.capture3(nm, '-a', object.path)
        raise Failure, "llvm-nm failed for #{member}: #{all_error}" unless all_status.success?
        member_kind = thread_object_members && !thread_c_members.include?(member) ?
          'assembly' : 'c'
        if member_kind == 'assembly'
          raise Failure, "threads assembly member #{member} unexpectedly references mcount" if
            self.undefined_mcount?(symbols) || symbols.lines.any? { |line| line.strip.split.last == '_mcount' }
          instrumented = false
        elsif allowed.key?(member)
          raise Failure, "declared uninstrumented member #{member} unexpectedly references mcount" if
            self.undefined_mcount?(symbols)
          instrumented = false
        else
          instrumented = self.require_profile_hook!(symbols, all_symbols, member)
        end
        { 'member' => member, 'sha256' => Digest::SHA256.hexdigest(bytes),
          'undefined_symbols_sha256' => Digest::SHA256.hexdigest(symbols),
          'instrumented' => instrumented, 'kind' => member_kind }
      end
    end

    receipt = {
      'format' => 'NeXT libc PROF C group archive receipt v1',
      'group' => group,
      'recipe' => { 'makefile' => makefile,
                    'makefile_sha256' => makefile_sha,
                    'manifest_sha256' => Digest::SHA256.file(manifest).hexdigest,
                    'cfiles' => record.fetch('cfiles'),
                    'sfiles' => record.fetch('sfiles'),
                    'profile_member_style' => thread_object_members ?
                      'threads C .o objects plus unchanged STD assembly .o objects' :
                      'CMake C object members',
                    'profile_archive_rules' => self.profile_archive_rules(manifest_lines, group),
                    'intentional_omissions' => expected_omissions,
                    'profile_compile_flags' => ['-pg', '-fno-omit-frame-pointer'],
                    'intentional_uninstrumented_c_members' => uninstrumented },
      'archive' => { 'path' => archive,
                     'sha256' => Digest::SHA256.file(archive).hexdigest,
                     'members' => actual, 'member_objects' => member_records },
      'tools' => { 'llvm-ar' => self.tool_record(ar, ['--version']),
                   'llvm-nm' => self.tool_record(nm, ['--version']) }
    }
    File.write(options.fetch(:receipt), JSON.pretty_generate(receipt) + "\n")
    if thread_object_members
      puts "Verified libc/threads PROF: C=#{thread_c_members.length} profiled objects, S=#{record.fetch('sfiles').length} PROF-preprocessed assembly members"
    else
      puts "Verified libc/#{group} PROF: #{actual.length} C objects, bare mcount ABI"
    end
  end

  def self.self_test!
    actual = %w[atexit.c.obj bsearch.c.obj]
    expected = expected_members(%w[atexit.c bsearch.c])
    raise 'C archive member mapping changed' unless expected == actual
    raise 'threads PROF object member mapping changed' unless
      expected_members(%w[cprocs.c thread.c], [], %w[csw.s lock.s], true) ==
        %w[cprocs.o thread.o csw.o lock.o]
    raise 'repeated CFILES generated duplicate object members' unless
      expected_members(%w[lookupUser.c _lu_types_xdr.c lookupUser.c]) ==
        %w[lookupUser.c.obj _lu_types_xdr.c.obj]
    validate_members(actual, expected, 'ansi')
    begin
      validate_members(actual.reverse, expected, 'ansi')
      raise 'reordered profile archive passed'
    rescue Failure => error
      raise unless error.message.include?('member order differs')
    end
    require_mcount!("mcount\n", 'profiled.o')
    require_mcount!("         U mcount\n", 'profiled.o')
    raise 'PROF hook validator is missing' unless respond_to?(:require_profile_hook!)
    begin
      require_profile_hook!("         U _malloc\n", "00000000 T routine\n", 'routine.c.obj')
      raise 'code member without mcount passed'
    rescue Failure => error
      raise unless error.message.include?('no undefined bare mcount')
    end
    raise 'data-only member was not recognized' unless
      require_profile_hook!("         U _malloc\n", "00000000 D data\n", 'data.c.obj') == false
    raise 'profiled code member was not recognized' unless
      require_profile_hook!("         U mcount\n", "00000000 T routine\n", 'routine.c.obj')
    raise 'PROF archive-rule omission parser is missing' unless
      respond_to?(:expected_profile_omissions)
    synthetic_manifest = [
      'archive-rule|gen|STD|genlib|debug_malloc.o|debug_malloc.c.obj|' + ('a' * 64),
      'archive-rule|gen|PROF|genlib_p|debug_malloc.o|debug_malloc.c.obj|' + ('b' * 64),
      'archive-rule|gen|SHLIB|genlib_s|-|-|' + ('c' * 64)
    ]
    raise 'PROF archive omission did not come from the recipe ledger' unless
      expected_profile_omissions(synthetic_manifest, 'gen') == ['debug_malloc.c']
    begin
      require_mcount!("_mcount\n", 'profiled.o')
      raise 'prefixed mcount passed'
    rescue Failure => error
      raise unless error.message.include?('bare mcount')
    end
    begin
      require_mcount!("         U _foo\n", 'profiled.o')
      raise 'missing mcount passed'
    rescue Failure => error
      raise unless error.message.include?('no undefined bare mcount')
    end
    Dir.mktmpdir('next-libc-prof-check-') do |directory|
      root = File.join(directory, 'libc')
      FileUtils.mkdir_p(File.join(root, 'ansi'))
      makefile = File.join(root, 'ansi', 'Makefile')
      File.write(makefile, "CFILES = fixture.c\n")
      manifest = File.join(directory, 'manifest.txt')
      File.write(manifest, "ansi|#{Digest::SHA256.file(makefile).hexdigest}|fixture.c|\n")
      archive = File.join(directory, 'fixture.a')
      File.write(archive, 'synthetic archive')
      fake_ar = File.join(directory, 'llvm-ar')
      File.write(fake_ar, <<~RUBY)
        #!/usr/bin/env ruby
        if ARGV == ['--version']
          puts 'llvm-ar synthetic'
        elsif ARGV[0] == 't'
          puts 'fixture.c.obj'
        elsif ARGV[0] == 'p'
          STDOUT.write('synthetic object')
        else
          abort "unexpected fake ar arguments: #{ARGV.inspect}"
        end
      RUBY
      File.chmod(0o755, fake_ar)
      fake_nm = File.join(directory, 'llvm-nm')
      File.write(fake_nm, <<~RUBY)
        #!/usr/bin/env ruby
        if ARGV == ['--version']
          puts 'llvm-nm synthetic'
        else
          puts 'mcount'
        end
      RUBY
      File.chmod(0o755, fake_nm)
      receipt = File.join(directory, 'receipt.json')
      run!(group: 'ansi', archive: archive, ar: fake_ar, nm: fake_nm,
           libc_root: root, manifest: manifest, receipt: receipt,
           omit: [], uninstrumented: [])
      raise 'group checker runner failed to write a receipt' unless File.file?(receipt)
    end
    puts 'original libc PROF archive checker self-test passed'
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    options = { omit: [], uninstrumented: [] }
    OptionParser.new do |parser|
      parser.on('--group NAME') { |value| options[:group] = value }
      parser.on('--archive FILE') { |value| options[:archive] = value }
      parser.on('--ar FILE') { |value| options[:ar] = value }
      parser.on('--nm FILE') { |value| options[:nm] = value }
      parser.on('--libc-root DIR') { |value| options[:libc_root] = value }
      parser.on('--manifest FILE') { |value| options[:manifest] = value }
      parser.on('--receipt FILE') { |value| options[:receipt] = value }
      parser.on('--omit-source FILE') { |value| options[:omit] << value }
      parser.on('--uninstrumented-member FILE') { |value| options[:uninstrumented] << value }
      parser.on('--threads-object-members') { options[:threads_object_members] = true }
      parser.on('--self-test') { options[:self_test] = true }
    end.parse!
    abort 'unexpected arguments' unless ARGV.empty?
    options[:self_test] ? LibcProfileArchiveCheck.self_test! :
      LibcProfileArchiveCheck.run!(options)
  rescue StandardError => error
    warn "original libc PROF archive check failed: #{error.message}"
    exit 1
  end
end
