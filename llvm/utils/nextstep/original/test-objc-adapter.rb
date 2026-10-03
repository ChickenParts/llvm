#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Source-backed acceptance checks for the output-only Objective-C adapter.
require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'optparse'
require 'rbconfig'
require 'tmpdir'

SOURCE_UNITS = %w[
  Object.m HashTable.m List.m Storage.m StreamTable.m NXStringTable.m
  objc-runtime.m objc-class.m hashtable.m typedstream.m objc-globaltext.m
  objc-globaldata.m objc-utils.m objc-sel.m objc-load.m except.c objc-msg.s
].freeze
LOCAL_HEADERS = %w[
  HashTable.h List.h NXStringTable.h Object.h Storage.h StreamTable.h
  error.h hashtable.h objc-class.h objc-dispatch.h objc-load.h objc-private.h
  objc-runtime.h objc.h typedstream.h typedstreamprivate.h vectors.h
].freeze
SOURCE_INPUTS = (SOURCE_UNITS + LOCAL_HEADERS + ['Makefile']).freeze
PREPARE = File.join(__dir__, 'prepare-objc.rb')
STAMP = '.prepare-objc-fingerprint'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: test-objc-adapter.rb --source-dir DIR --sdk-header FILE --work-dir DIR'
  parser.on('--source-dir DIR') { |value| options[:source_dir] = value }
  parser.on('--sdk-header FILE') { |value| options[:sdk_header] = value }
  parser.on('--work-dir DIR') { |value| options[:work_dir] = value }
end.parse!

required = %i[source_dir sdk_header work_dir]
abort 'source-dir, sdk-header and work-dir are required' unless
  required.all? { |key| options.key?(key) }
abort 'unexpected arguments' unless ARGV.empty?

source_dir = File.realpath(options.fetch(:source_dir))
sdk_header = File.realpath(options.fetch(:sdk_header))
work_dir = File.expand_path(options.fetch(:work_dir))
FileUtils.mkdir_p(work_dir)
failures = []

def source_hashes(source_dir, sdk_header)
  hashes = SOURCE_INPUTS.to_h do |relative|
    [relative, Digest::SHA256.file(File.join(source_dir, relative)).hexdigest]
  end
  hashes['sdk/usr/include/objc/objc-class.h'] = Digest::SHA256.file(sdk_header).hexdigest
  hashes
end

def invoke(source_dir, sdk_header, work_dir, stage_dir)
  Open3.capture3(
    RbConfig.ruby, PREPARE,
    '--source-dir', source_dir,
    '--sdk-header', sdk_header,
    '--work-dir', work_dir,
    '--staging-dir', stage_dir
  )
end

before_hashes = source_hashes(source_dir, sdk_header)
stage_dir = File.join(work_dir, 'objc-34-compat')
stdout, stderr, status = invoke(source_dir, sdk_header, work_dir, stage_dir)
unless status.success?
  failures << "adapter staging failed (status #{status.exitstatus}): #{stderr}\n#{stdout}"
else
  receipt_path = File.join(stage_dir, 'inputs.json')
  if !File.file?(receipt_path)
    failures << 'adapter did not write inputs.json'
  else
    receipt = JSON.parse(File.read(receipt_path))
    expected_units = SOURCE_UNITS.map do |name|
      language = if name.end_with?('.m')
        'OBJC'
      elsif name.end_with?('.c')
        'C'
      else
        'ASM'
      end
      { 'name' => name, 'language' => language }
    end
    failures << 'receipt unit order/membership differs from objc-34/Makefile' unless
      receipt['units'] == expected_units
    failures << 'receipt input hashes differ from the original source and SDK' unless
      receipt['inputs'] == before_hashes.sort.to_h

    expected_entries = (SOURCE_INPUTS.reject { |name| name == 'Makefile' } +
                        %w[inputs.json .prepare-objc-fingerprint]).sort
    unless Dir.children(stage_dir).sort == expected_entries
      failures << "unexpected staged entries: #{(Dir.children(stage_dir).sort - expected_entries).join(', ')}"
    end

    staged = lambda { |name| File.read(File.join(stage_dir, name)) }
    unless staged.call('StreamTable.m').include?('value: &pickValue') &&
           staged.call('StreamTable.m').include?('pick = (Pickle *)pickValue;') &&
           !staged.call('StreamTable.m').include?('&((void *) pick)')
      failures << 'StreamTable cast-lvalue adaptation is missing or changed'
    end
    unless staged.call('objc-sel.m').include?('_maxSelector = (SEL)((unsigned int)_maxSelector + 1);') &&
           !staged.call('objc-sel.m').include?('++(unsigned int)_maxSelector')
      failures << 'selector increment adaptation is missing or changed'
    end
    unless staged.call('objc-runtime.m').include?('move.w %0,-(%%sp)') &&
           !staged.call('objc-runtime.m').include?('movew %0,sp@-')
      failures << 'inline assembly dialect adaptation is missing or changed'
    end
    unless staged.call('Object.h').match?(/@public\s+Class isa;/)
      failures << 'Object.isa visibility adaptation is missing'
    end
    expected_method_declaration =
      'method_getArgumentInfo(Method m, int arg, const char **type, int *offset);'
    unless staged.call('objc-class.h').include?(expected_method_declaration)
      failures << 'method_getArgumentInfo declaration does not match the SDK and implementation'
    end
    unless staged.call('typedstreamprivate.h').match?(/static _CodingStream \*_NXOpenEncodingStream/)
      failures << 'typedstream private declarations still conflict with file-local definitions'
    end
    %w[InternalWriteObject InternalReadObject NXWriteClass NXReadClass].each do |name|
      unless staged.call('typedstreamprivate.h').match?(/\bstatic\b[^;\n]*\b#{Regexp.escape(name)}\s*\(/)
        failures << "typedstream private declaration remains externally linked: #{name}"
      end
    end

    dispatch = staged.call('objc-msg.s')
    unless dispatch.include?('lea 8(%sp),%a0') &&
           dispatch.include?('lea 12(%sp),%a0') &&
           dispatch.include?('move.l %a0,-(%sp)') &&
           dispatch.include?('_objc_msgSendSuper:') &&
           !dispatch.match?(/\b(?:movl|movel|beqs|bnes|bras|bcss)\b|[ad][0-7]@|sp@/)
      failures << 'dispatch assembly was not translated through the exact supported dialect forms'
    end
  end
end

Dir.mktmpdir('objc-mutation-', File.dirname(work_dir)) do |mutation_root|
  mutation_source = File.join(mutation_root, 'objc-34')
  FileUtils.mkdir_p(mutation_source)
  SOURCE_INPUTS.each do |relative|
    FileUtils.copy_file(File.join(source_dir, relative), File.join(mutation_source, relative))
  end
  assembly_path = File.join(mutation_source, 'objc-msg.s')
  assembly = File.read(assembly_path)
  unless assembly.sub!(/\bmovl\s+sp@\(self\),d0/, 'unsupportedop sp@(self),d0')
    failures << 'could not construct the unknown-assembly mutation fixture'
  else
    File.write(assembly_path, assembly)
    mutation_stage = File.join(work_dir, 'mutation-stage')
    _stdout, mutation_stderr, mutation_status =
      invoke(mutation_source, sdk_header, work_dir, mutation_stage)
    unless !mutation_status.success? && mutation_stderr.include?('unsupported assembler instruction') &&
           !File.exist?(mutation_stage)
      failures << "unknown assembly syntax was not rejected before staging: #{mutation_stderr}"
    end
  end
end

after_hashes = source_hashes(source_dir, sdk_header)
failures << 'adapter changed the archived source or SDK header' unless before_hashes == after_hashes

unless failures.empty?
  warn "#{failures.length} Objective-C adapter check(s) failed:"
  failures.each { |failure| warn "  #{failure}" }
  exit 1
end

puts 'Original Objective-C adapter membership, input hashes, guarded transforms, and read-only inputs passed.'
