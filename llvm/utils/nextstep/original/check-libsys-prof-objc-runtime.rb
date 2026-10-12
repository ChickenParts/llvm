#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Verify original Objective-C runtime provenance in a normal PROF link.

require 'open3'
require 'optparse'
require_relative 'check-libsys-prof-install'
require_relative 'objc-link-map'

module LibsysProfObjCRuntimeCheck
  Check = LibsysProfInstallCheck
  Failure = Check::Failure
  DISPATCH_SYMBOLS = %w[_objc_msgSend _objc_msgSendSuper].freeze
  DISPATCH_MEMBER = 'objc-msg.o'
  OBJECT_MEMBER = 'Object.o'
  MCOUNT_MEMBER = 'gmon.o'
  OBJECT_METHODS = [
    '+[Object new]', '+[Object alloc]', '-[Object init]', '-[Object free]'
  ].freeze
  OBJC_POOL_OBJECT_COUNT = 18
  PROF_ARCHIVE_MEMBER_COUNT = 862
  MCOUNT_RELOCATION_COUNT = 7
  OBJC_SECTIONS = %w[
    __meta_class __inst_meth __class __message_refs __cls_refs __module_info
    __selector_strs
  ].freeze

  module_function

  def capture!(tool, *arguments)
    stdout, stderr, status = Open3.capture3(tool, *arguments)
    raise Failure, "#{File.basename(tool)} failed: #{stderr.strip}" unless status.success?
    stdout
  end

  def require_provenance!(map, symbols, member, label)
    missing = symbols.reject { |symbol| ObjCLinkMap.provenance?(map, symbol, member) }
    raise Failure, "link map does not attribute #{label} to #{member}: #{missing.join(', ')}" unless
      missing.empty?
  end

  def check_object_metadata!(objdump:, object:)
    headers = capture!(objdump, '--macho', '--private-headers', object)
    unless headers.match?(/MH_MAGIC\s+6\s+2\s+0x[0-9A-Fa-f]+\s+OBJECT/)
      raise Failure, 'fixture is not a 32-bit M68k Mach-O object'
    end
    missing = OBJC_SECTIONS.reject do |section|
      headers.match?(/sectname\s+#{Regexp.escape(section)}\s*\n\s+segname\s+__OBJC/)
    end
    raise Failure, "fixture lacks fragile Objective-C ABI sections: #{missing.join(', ')}" unless
      missing.empty?
    true
  end

  def check_linked_selector_pool!(headers)
    unless headers.match?(/sectname\s+__selector_strs\s*\n\s+segname\s+__OBJC/)
      raise Failure, 'linked image lacks the original __OBJC,__selector_strs pool'
    end
    true
  end

  def validate_mcount_relocations!(relocations)
    text_relocations = relocations[/^Relocation information \(__TEXT,__text\).*?(?=^Relocation information|\z)/m]
    raise Failure, 'fixture object has no __TEXT,__text relocation table' unless text_relocations

    count = text_relocations.lines.count do |line|
      line.match?(/^\s*[0-9A-Fa-f]+\s+False\s+long\s+True\s+0\s+False\s+mcount\s*$/)
    end
    unless count == MCOUNT_RELOCATION_COUNT
      raise Failure, "fixture has #{count} bare mcount relocations; expected " \
                     "#{MCOUNT_RELOCATION_COUNT} for main and six Objective-C methods"
    end
    true
  end

  def validate!(options)
    stage = Check.canonical_directory(options.fetch(:stage_root), 'libsys PROF stage root')
    stage_receipt = File.join(stage, 'install-receipt.json')
    stage_data = Check.parse_json(stage_receipt, 'libsys PROF stage receipt')
    archive = File.join(stage, 'usr/lib/libsys_p.a')
    gcrt0 = File.join(stage, 'usr/lib/gcrt0.o')
    aggregate = stage_data.dig('aggregate', 'archive_path')
    aggregate_receipt = stage_data.dig('aggregate', 'receipt_path')
    Check.validate_stage_receipt!(stage_receipt:, stage_root: stage,
      aggregate_archive: aggregate,
      gcrt0_object: stage_data.dig('gcrt0', 'object_path'))

    aggregate_data = Check.validate_aggregate_receipt!(archive: aggregate,
      receipt: aggregate_receipt)
    archive_record = aggregate_data.fetch('archive')
    raise Failure, "PROF archive member count differs from #{PROF_ARCHIVE_MEMBER_COUNT}" unless
      archive_record.fetch('member_count') == PROF_ARCHIVE_MEMBER_COUNT
    objc_project = aggregate_data.fetch('projects').find { |project| project['name'] == 'libobjc' }
    objc_objects = aggregate_data.fetch('objects').count { |object| object['project'] == 'libobjc' }
    unless objc_project && objc_project['member_count'] == OBJC_POOL_OBJECT_COUNT &&
        objc_project['expected_member_count'] == OBJC_POOL_OBJECT_COUNT &&
        objc_objects == OBJC_POOL_OBJECT_COUNT
      raise Failure, "PROF archive Objective-C pool differs from #{OBJC_POOL_OBJECT_COUNT} original objects"
    end
    actual_members = capture!(options.fetch(:ar), 't', archive).lines.map(&:strip)
    unless actual_members == Check.aggregate_members(aggregate_data).map { |member|
      member.is_a?(Hash) ? member.fetch('name') : member
    }
      raise Failure, 'staged PROF archive members differ from the ordered aggregate receipt'
    end

    map_path = options.fetch(:map)
    map_contents = File.binread(map_path)
    Check.validate_link_map!(map: map_contents, stage_root: stage, gcrt0_object: gcrt0,
      aggregate_archive: archive, builtins_archive: options.fetch(:builtins))
    parsed_map = ObjCLinkMap.parse(map_contents, map_path, archive)
    require_provenance!(parsed_map, DISPATCH_SYMBOLS, DISPATCH_MEMBER, 'dispatch symbols')
    require_provenance!(parsed_map, OBJECT_METHODS, OBJECT_MEMBER, 'Object methods')
    require_provenance!(parsed_map, ['mcount'], MCOUNT_MEMBER, 'mcount profiling function')

    check_object_metadata!(objdump: options.fetch(:objdump), object: options.fetch(:object))
    linked_headers = capture!(options.fetch(:objdump), '--macho', '--private-headers',
                              options.fetch(:binary))
    check_linked_selector_pool!(linked_headers)
    validate_mcount_relocations!(capture!(options.fetch(:objdump), '--macho', '--reloc',
                                          options.fetch(:object)))
    undefined = capture!(options.fetch(:nm), '--undefined-only', '--format=posix',
                         options.fetch(:binary))
    Check.validate_no_undefined_symbols!(undefined)

    puts "PROF Objective-C link passed: objc_pool_objects=#{objc_objects} " \
         "archive_members=#{actual_members.length} dispatch=#{DISPATCH_SYMBOLS.length} " \
         "Object_methods=#{OBJECT_METHODS.length} " \
         "mcount_relocations=#{MCOUNT_RELOCATION_COUNT} mcount_source=#{MCOUNT_MEMBER} " \
         "fragile_metadata_sections=#{OBJC_SECTIONS.length} undefined_symbols=0"
  rescue KeyError, Errno::ENOENT, ArgumentError => error
    raise Failure, error.message
  end

  def expect_failure(label)
    begin
      yield
    rescue Failure
      return true
    end
    raise "negative self-test did not reject #{label}"
  end

  def self_test!
    stage = '/stage'
    archive = File.join(stage, 'usr/lib/libsys_p.a')
    gcrt0 = File.join(stage, 'usr/lib/gcrt0.o')
    builtins = '/tool/compiler-rt.a'
    map_text = <<~MAP
      # Object files:
      [  1] #{archive}(Object.o)
      [  2] #{archive}(objc-msg.o)
      [  3] #{archive}(gmon.o)
      # Sections:
      # Symbols:
      0x00000001 0x00000000 [  2] _objc_msgSend
      0x00000002 0x00000000 [  2] _objc_msgSendSuper
      0x00000003 0x00000000 [  1] +[Object new]
      0x00000004 0x00000000 [  1] +[Object alloc]
      0x00000005 0x00000000 [  1] -[Object init]
      0x00000006 0x00000000 [  1] -[Object free]
      0x00000007 0x00000000 [  3] mcount
    MAP
    parsed = ObjCLinkMap.parse(map_text, '/build/probe.map', archive)
    raise 'dispatch provenance self-test failed' unless
      DISPATCH_SYMBOLS.all? { |symbol| ObjCLinkMap.provenance?(parsed, symbol, DISPATCH_MEMBER) }
    raise 'mcount provenance self-test failed' unless
      ObjCLinkMap.provenance?(parsed, 'mcount', MCOUNT_MEMBER)
    expect_failure('a dispatch symbol attributed to an unrelated member') do
      require_provenance!(parsed, ['_objc_msgSend'], OBJECT_MEMBER, 'dispatch symbol')
    end
    Check.validate_link_map!(map: "#{gcrt0}\n#{archive}\n#{builtins}\n", stage_root: stage,
      gcrt0_object: gcrt0, aggregate_archive: archive, builtins_archive: builtins)
    expect_failure('a fallback static SDK library') do
      Check.validate_link_map!(map: "#{gcrt0}\n#{stage}/usr/lib/libsys_s.a\n#{builtins}\n",
        stage_root: stage, gcrt0_object: gcrt0, aggregate_archive: archive,
        builtins_archive: builtins)
    end
    valid_relocations = <<~RELOCATIONS
      Relocation information (__TEXT,__text) #{MCOUNT_RELOCATION_COUNT} entries
      address  pcrel length extern type    scattered symbolnum/value
      #{Array.new(MCOUNT_RELOCATION_COUNT) { |index|
        format('%08x False long   True   0       False     mcount', index * 4)
      }.join("\n")}
      Relocation information (__OBJC,__inst_meth) 0 entries
    RELOCATIONS
    validate_mcount_relocations!(valid_relocations)
    expect_failure('missing Objective-C method profiling relocations') do
      validate_mcount_relocations!(valid_relocations.sub('mcount', '_mcount'))
    end
    expect_failure('an incomplete profiling relocation table') do
      validate_mcount_relocations!(valid_relocations.lines.reject {
        |line| line.include?('mcount')
      }.join)
    end
    linked_selector_pool = <<~HEADERS
      Section
        sectname __selector_strs
         segname __OBJC
    HEADERS
    check_linked_selector_pool!(linked_selector_pool)
    expect_failure('a linked image missing the selector string pool') do
      check_linked_selector_pool!("sectname __cstring\n segname __TEXT\n")
    end
    expect_failure('a selector string pool in the wrong segment') do
      check_linked_selector_pool!("sectname __selector_strs\n segname __TEXT\n")
    end
    puts 'PROF Objective-C checker self-test passed: wrong member, SDK libsys, incomplete mcount coverage, and missing selector pool rejected'
  end
end

if $PROGRAM_NAME == __FILE__
  options = {}
  OptionParser.new do |parser|
    parser.on('--ar PATH') { |value| options[:ar] = value }
    parser.on('--nm PATH') { |value| options[:nm] = value }
    parser.on('--objdump PATH') { |value| options[:objdump] = value }
    parser.on('--binary FILE') { |value| options[:binary] = value }
    parser.on('--object FILE') { |value| options[:object] = value }
    parser.on('--map FILE') { |value| options[:map] = value }
    parser.on('--stage-root DIR') { |value| options[:stage_root] = value }
    parser.on('--builtins FILE') { |value| options[:builtins] = value }
    parser.on('--self-test') { options[:self_test] = true }
  end.parse!

  begin
    raise LibsysProfObjCRuntimeCheck::Failure, 'unexpected arguments' unless ARGV.empty?
    if options.delete(:self_test)
      raise LibsysProfObjCRuntimeCheck::Failure, 'self-test does not accept other options' unless
        options.empty?
      LibsysProfObjCRuntimeCheck.self_test!
    else
      %i[ar nm objdump binary object map stage_root builtins].each do |key|
        raise LibsysProfObjCRuntimeCheck::Failure, "missing --#{key.to_s.tr('_', '-')}" unless
          options[key]
        found = key == :stage_root ? File.directory?(options[key]) : File.file?(options[key])
        raise LibsysProfObjCRuntimeCheck::Failure, "missing #{key}: #{options[key]}" unless found
      end
      LibsysProfObjCRuntimeCheck.validate!(options)
    end
  rescue LibsysProfObjCRuntimeCheck::Failure => error
    warn "check-libsys-prof-objc-runtime.rb: #{error.message}"
    exit 1
  end
end
