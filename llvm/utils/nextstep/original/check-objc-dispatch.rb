#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Independently inspect the mandatory objc-msg.s archive member.
require 'fileutils'
require 'open3'
require 'optparse'
require 'tmpdir'

EXPECTED_MEMBERS = %w[
  Object.m.o HashTable.m.o List.m.o Storage.m.o StreamTable.m.o NXStringTable.m.o
  objc-runtime.m.o objc-class.m.o hashtable.m.o typedstream.m.o objc-globaltext.m.o
  objc-globaldata.m.o objc-utils.m.o objc-sel.m.o objc-load.m.o except.c.obj objc-msg.s.obj
].freeze

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-objc-dispatch.rb --ar PATH --objdump PATH --archive FILE'
  parser.on('--ar PATH') { |value| options[:ar] = value }
  parser.on('--objdump PATH') { |value| options[:objdump] = value }
  parser.on('--archive FILE') { |value| options[:archive] = value }
end.parse!
%i[ar objdump archive].each do |key|
  abort "missing --#{key}" unless options[key]
  abort "#{key} does not exist: #{options[key]}" unless File.file?(options[key])
end

members_output, members_status = Open3.capture2(
  options.fetch(:ar), 't', options.fetch(:archive)
)
abort "llvm-ar failed with #{members_status.exitstatus}: #{members_output}" unless members_status.success?
members = members_output.lines.map(&:strip)
unless members == EXPECTED_MEMBERS
  abort "Objective-C archive members differ from exact Makefile order: #{members}"
end

archive_directory = File.dirname(File.realpath(options.fetch(:archive)))
Dir.mktmpdir('objc-dispatch-check-', archive_directory) do |temporary_dir|
  _extract_output, extract_status = Open3.capture2(
    options.fetch(:ar), 'x', File.realpath(options.fetch(:archive)),
    'objc-msg.s.obj', chdir: temporary_dir
  )
  unless extract_status.success?
    abort "could not extract mandatory objc-msg.s.obj member (status #{extract_status.exitstatus})"
  end
  object = File.join(temporary_dir, 'objc-msg.s.obj')
  unless File.file?(object) && !File.symlink?(object)
    abort 'llvm-ar did not extract a regular objc-msg.s.obj object'
  end
  disassembly, disassembly_status = Open3.capture2(
    options.fetch(:objdump), '--macho', '--disassemble', '--reloc', object
  )
  unless disassembly_status.success?
    abort "llvm-objdump failed with #{disassembly_status.exitstatus}: #{disassembly}"
  end

  send_start = disassembly.index('_objc_msgSend:')
  super_start = disassembly.index('_objc_msgSendSuper:')
  unless send_start && super_start && super_start > send_start
    abort 'objc_msgSend and objc_msgSendSuper definitions are absent'
  end
  send_body = disassembly[send_start...super_start]
  super_body = disassembly[super_start..]

  checks = {
    'normal receiver is loaded from the first stack argument' =>
      send_body.match?(/move\.l\s+\(4,%sp\),\s*%d0/),
    'normal selector is loaded from the second stack argument' =>
      send_body.match?(/move\.l\s+\(8,%sp\),\s*%d1/),
    'normal send pushes the caller self-slot address' => send_body.match?(/lea\s+\(8,%sp\),\s*%a0/) &&
      send_body.match?(/move\.l\s+%a0,\s*-\(%sp\)/),
    'normal miss removes three 32-bit arguments' => send_body.match?(/lea\s+\(12,%sp\),\s*%sp/),
    'normal collision path preserves d2 and structure-return register a1' =>
      send_body.match?(/move\.l\s+%a1,\s*-\(%sp\)/) &&
      send_body.match?(/move\.l\s+\(%sp\)\+,\s*%d2/) &&
      send_body.match?(/move\.l\s+\(%sp\)\+,\s*%a1/),
    'normal hit uses a tail dispatch' => send_body.match?(/jmp\s+\(%a0\)/),
    'super send saves and restores a2' => super_body.match?(/move\.l\s+%a2,\s*-\(%sp\)/) &&
      super_body.match?(/move\.l\s+\(%sp\)\+,\s*%a2/),
    'super caller is loaded after saving a2' => super_body.match?(/move\.l\s+\(8,%sp\),\s*%a2/),
    'super receiver replaces the stack slot passed as self' =>
      super_body.match?(/move\.l\s+\(%a2\)\+,\s*\(8,%sp\)/),
    'super dispatch uses the class from the caller record' =>
      super_body.match?(/move\.l\s+\(%a2\),\s*%a2/),
    'super miss passes the caller-slot address' => super_body.match?(/lea\s+\(12,%sp\),\s*%a0/) &&
      super_body.match?(/move\.l\s+%a0,\s*-\(%sp\)/),
    'super cache-create cleanup removes one 32-bit argument' => super_body.match?(/lea\s+\(4,%sp\),\s*%sp/),
    'super miss preserves the structure-return register a1' =>
      super_body.match?(/move\.l\s+%a1,\s*-\(%sp\)/) &&
      super_body.match?(/move\.l\s+\(%sp\)\+,\s*%a1/),
    'super collision restores d2 and both address registers' =>
      super_body.match?(/movem\.l\s+\(%sp\)\+,\s*%d2\/%a1-%a2/),
    'super hit uses a tail dispatch' => super_body.match?(/jmp\s+\(%a0\)/)
  }
  failed = checks.reject { |_description, passed| passed }.keys
  unless failed.empty?
    abort "dispatch object semantics failed: #{failed.join('; ')}"
  end

  relocation_section = disassembly.split('Relocation information', 2)[1]
  abort 'dispatch object has no relocation table' unless relocation_section
  declared_relocations = relocation_section[/\A[^\n]*?(\d+) entries/, 1]&.to_i
  relocation_rows = relocation_section.lines.select { |line| line.match?(/\A[0-9A-Fa-f]{8}\s/) }
  relocation_names = relocation_rows.map { |line| line.split.last }
  expected_relocations = %w[
    __cache_create __cache_create
    __class_lookupMethodAndLoadCache __class_lookupMethodAndLoadCache
  ]
  unless declared_relocations == expected_relocations.length &&
      relocation_rows.length == expected_relocations.length &&
      relocation_names.sort == expected_relocations.sort
    abort "dispatch relocations differ from historical calls: #{relocation_names}"
  end
  puts "Objective-C archive has 17 recipe members; dispatch stack/register checks and " \
    "#{relocation_names.length} external call relocations passed."
end
