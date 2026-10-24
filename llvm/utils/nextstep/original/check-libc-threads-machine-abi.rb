#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'digest'
require 'open3'
require 'optparse'

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-libc-threads-machine-abi.rb --source-root DIR --manifest FILE [--object FILE --objdump FILE]'
  parser.on('--source-root DIR') { |value| options[:source_root] = value }
  parser.on('--manifest FILE') { |value| options[:manifest] = value }
  parser.on('--object FILE') { |value| options[:object] = value }
  parser.on('--objdump FILE') { |value| options[:objdump] = value }
end.parse!

abort 'missing --source-root' unless options[:source_root]
abort 'missing --manifest' unless options[:manifest]
abort 'unexpected arguments' unless ARGV.empty?
if options.key?(:object) != options.key?(:objdump)
  abort 'object validation requires both --object and --objdump'
end

source_root = File.realpath(options.fetch(:source_root))
abort "source root is not a directory: #{source_root}" unless File.directory?(source_root)
manifest_path = File.realpath(options.fetch(:manifest))
expected_inputs = %w[
  libc-34.1/libc/threads/Makefile
  libc-34.1/libc/threads/next/thread.c
  libc-34.1/libc/threads/cthread_internals.h
  libc-34.1/usr.include/cthreads.h
].freeze

inputs = []
File.foreach(manifest_path).with_index(1) do |line, line_number|
  row = line.strip
  next if row.empty? || row.start_with?('#')

  kind, relative, sha, extra = row.split(/\s+/, 4)
  unless kind == 'INPUT' && relative && sha&.match?(/\A[0-9a-f]{64}\z/) && !extra
    abort "malformed thread machine ABI manifest row #{line_number}: #{row}"
  end
  inputs << [relative, sha]
end
paths = inputs.map(&:first)
unless paths == expected_inputs
  abort "thread machine ABI input set mismatch: expected=#{expected_inputs.inspect} actual=#{paths.inspect}"
end

inputs.each do |relative, expected_sha|
  path = File.realpath(File.join(source_root, relative))
  unless path.start_with?(source_root + File::SEPARATOR) && File.file?(path)
    abort "thread machine ABI input escapes the source root or is missing: #{relative}"
  end
  actual_sha = Digest::SHA256.file(path).hexdigest
  unless actual_sha == expected_sha
    abort "thread machine ABI input SHA-256 mismatch for #{relative}: expected #{expected_sha}, got #{actual_sha}"
  end
end

makefile_path = File.join(source_root, expected_inputs.fetch(0))
makefile = File.binread(makefile_path)
machine = makefile.match(/^MACHINE\s*=\s*(\S+)\s*$/)&.captures&.first
abort "original thread Makefile MACHINE must be next, got #{machine.inspect}" unless machine == 'next'

cfiles_match = makefile.match(/^CFILES\s*=\s*(.*?)^SFILES\s*=/m)
abort 'original thread Makefile has no CFILES group before SFILES' unless cfiles_match
cfiles = cfiles_match[1].gsub(/\\[ \t]*\n/, ' ').split
unless cfiles.include?('thread.c')
  abort 'original thread Makefile no longer builds thread.c in CFILES'
end

std_copts = makefile.match(/^STD_COPTS\s*=\s*(.*?)\s*$/)&.captures&.first&.strip
unless std_copts == '-O -g'
  abort "original thread Makefile STD_COPTS changed: expected '-O -g', got #{std_copts.inspect}"
end
unless makefile.match?(/^thread\.c:\s*\$\(MACHINE\)\/thread\.c\s*$/)
  abort 'original thread Makefile no longer maps thread.c from $(MACHINE)/thread.c'
end

puts 'verified original thread Makefile profile and pinned source/header identity'
exit 0 unless options.key?(:object)

[options.fetch(:object), options.fetch(:objdump)].each do |path|
  abort "missing object ABI input: #{path}" unless File.file?(path)
end

stdout, stderr, status = Open3.capture3(options.fetch(:objdump), '--macho',
  '--disassemble', '--no-show-raw-insn', options.fetch(:object))
unless status.success?
  warn stderr
  abort "llvm-objdump failed for #{options.fetch(:object)} (#{status})"
end

def function_instructions(disassembly, symbol)
  lines = disassembly.lines
  start = lines.index { |line| line.strip == "#{symbol}:" }
  abort "object is missing #{symbol}" unless start

  finish = ((start + 1)...lines.length).find do |index|
    lines[index].match?(/^\s*_[A-Za-z0-9_.$]+:\s*$/)
  end || lines.length
  lines[(start + 1)...finish].filter_map do |line|
    match = line.match(/^\s*[0-9a-fA-F]+:\s*(.*?)\s*$/)
    next unless match

    mnemonic, operands = match[1].split(/\s+/, 2)
    [mnemonic.downcase, operands.to_s.downcase]
  end
end

def split_operands(text)
  operands = []
  depth = 0
  current = +''
  text.each_char do |character|
    depth += 1 if character == '('
    depth -= 1 if character == ')'
    if character == ',' && depth.zero?
      operands << current.strip
      current.clear
    else
      current << character
    end
  end
  operands << current.strip unless current.empty?
  operands
end

def signed_immediate(operand)
  match = operand.match(/\A#(-?\d+)\z/)
  match && Integer(match[1], 10)
end

def stack_delta_after(mnemonic, operands, current)
  if mnemonic.start_with?('link') && operands[0] == '%a6'
    immediate = signed_immediate(operands[1].to_s)
    return current unless immediate
    signed_disp = immediate >= 0x8000 ? immediate - 0x1_0000 : immediate
    return 4 - signed_disp
  end
  return 0 if mnemonic == 'unlk' && operands[0] == '%a6'

  if (mnemonic.start_with?('suba', 'sub') || mnemonic.start_with?('adda', 'add')) &&
     operands.last == '%sp'
    immediate = signed_immediate(operands.first.to_s)
    return current unless immediate
    return mnemonic.start_with?('sub') ? current + immediate : current - immediate
  end
  current
end

def stack_slot_key(operand, sp_delta, a6_bias)
  match = operand.match(/\A\((-?\d+),\s*%(sp|a6)\)\z/)
  return unless match

  offset = Integer(match[1], 10)
  base = match[2]
  base == 'sp' ? offset - sp_delta : (a6_bias ? offset + a6_bias : nil)
end

def setter_passes_first_argument?(instructions)
  registers = {}
  stack_slots = {}
  sp_delta = 0
  a6_bias = nil

  instructions.each do |mnemonic, operand_text|
    operands = split_operands(operand_text)
    if mnemonic == 'trap' && operands == ['#6']
      return registers['%d0'] == :argument
    end

    if mnemonic.start_with?('move') && operands.length == 2
      source, destination = operands
      source_key = stack_slot_key(source, sp_delta, a6_bias)
      source_is_argument = if source_key == 4
                             true
                           elsif source_key
                             stack_slots[source_key] == :argument
                           else
                             registers[source] == :argument
                           end
      destination_key = stack_slot_key(destination, sp_delta, a6_bias)
      if destination_key
        stack_slots[destination_key] = source_is_argument ? :argument : nil
      elsif destination.match?(/\A%[da][0-7]\z/)
        registers[destination] = source_is_argument ? :argument : nil
      end
    else
      destination = operands.last
      if destination && destination.match?(/\A%[da][0-7]\z/) &&
         !mnemonic.start_with?('cmp', 'tst', 'btst', 'trap', 'bra', 'bsr', 'jsr', 'jmp')
        registers[destination] = nil
      end
    end

    if mnemonic.start_with?('link') && operands[0] == '%a6'
      a6_bias = -4
    elsif mnemonic == 'unlk' && operands[0] == '%a6'
      a6_bias = nil
    end
    sp_delta = stack_delta_after(mnemonic, operands, sp_delta)
  end
  false
end

setter = function_instructions(stdout, '_cthread_set_self')
unless setter_passes_first_argument?(setter)
  abort '_cthread_set_self does not pass its first argument in D0 to trap #6'
end

getter = function_instructions(stdout, '_ur_cthread_self')
trap_index = getter.index { |mnemonic, operands| mnemonic == 'trap' && operands == '#5' }
abort '_ur_cthread_self does not execute trap #5' unless trap_index
rts_index = ((trap_index + 1)...getter.length).find { |index| getter[index][0] == 'rts' }
abort '_ur_cthread_self has no return after trap #5' unless rts_index

getter[(trap_index + 1)...rts_index].each do |mnemonic, operand_text|
  operands = split_operands(operand_text)
  if %w[jsr bsr jmp].include?(mnemonic) ||
     (operands.last == '%d0' &&
      !mnemonic.start_with?('cmp', 'tst', 'btst', 'trap', 'bra', 'bsr', 'jsr', 'jmp')) ||
     (mnemonic == 'trap' && operands != ['#5'])
    abort '_ur_cthread_self overwrites or may clobber D0 after trap #5 before RTS'
  end
end

puts 'verified cthread_set_self D0/trap #6 and ur_cthread_self trap #5-to-RTS D0 contract'
