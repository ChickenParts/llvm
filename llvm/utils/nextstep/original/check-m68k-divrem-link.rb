#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
require 'open3'
require 'optparse'
require 'pathname'

ORACLE_SYMBOLS = %w[__divsi3 __modsi3].freeze
CANDIDATE_SYMBOLS = %w[
  nextstep_m68k_srem_i32
  nextstep_m68k_sdiv_i32
  nextstep_m68k_divrem_i32
  nextstep_m68k_srem_live_i32
].freeze
DIVREM_HELPER = /(?:u?div(?:mod)?(?:si|di)[34]|u?mod(?:si|di)[34])(?:\$stub)?/i
CONTROL_TRANSFER_INSTRUCTION = /\A(?:jsr|jmp|jra|bsr|bra|b(?:hi|ls|cc|cs|ne|eq|vc|vs|pl|mi|ge|lt|gt|le|t|f|hs|lo))(?:\.[bwl])?\z/i

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-m68k-divrem-link.rb --nm PATH --objdump PATH --binary PATH --map PATH --builtins PATH [--require-native]'
  parser.on('--nm PATH') { |value| options[:nm] = value }
  parser.on('--objdump PATH') { |value| options[:objdump] = value }
  parser.on('--binary PATH') { |value| options[:binary] = value }
  parser.on('--map PATH') { |value| options[:map] = value }
  parser.on('--builtins PATH') { |value| options[:builtins] = value }
  parser.on('--require-native') { options[:require_native] = true }
end.parse!

%i[nm objdump binary map builtins].each do |key|
  abort "missing --#{key}" unless options[key]
  abort "#{key} path must be absolute" unless Pathname.new(options[key]).absolute?
  abort "missing #{key}: #{options[key]}" unless File.file?(options[key])
end
abort 'unexpected arguments' unless ARGV.empty?

def symbol_spellings(name)
  [name, "_#{name}", "__#{name}"].uniq
end

def archive_object?(object, archive_path, map_path)
  match = object.match(/\A(.+)\(([^()]*)\)\z/)
  return false unless match

  mapped_archive = File.expand_path(match[1], File.dirname(map_path))
  File.realpath(mapped_archive) == File.realpath(archive_path)
rescue Errno::ENOENT
  false
end

def read_link_map(path)
  object_files = {}
  symbol_owners = Hash.new { |owners, name| owners[name] = [] }
  symbol_ranges = Hash.new { |ranges, name| ranges[name] = [] }
  section = nil

  File.foreach(path) do |line|
    case line.strip
    when '# Object files:'
      section = :objects
      next
    when '# Sections:'
      section = nil
      next
    when '# Symbols:'
      section = :symbols
      next
    end

    if section == :objects
      match = line.match(/\A\[\s*(\d+)\]\s+(.+?)\s*\z/)
      next unless match
      index = Integer(match[1], 10)
      abort "duplicate link-map object index #{index}" if object_files.key?(index)
      object_files[index] = match[2]
    elsif section == :symbols
      match = line.match(
        /\A0x([0-9A-Fa-f]+)\s+0x([0-9A-Fa-f]+)\s+\[\s*(\d+)\]\s+(\S+)\s*\z/
      )
      next unless match
      address = Integer(match[1], 16)
      size = Integer(match[2], 16)
      object_index = Integer(match[3], 10)
      symbol = match[4]
      symbol_owners[symbol] << object_index
      symbol_ranges[symbol] << [address, size, object_index]
    end
  end

  [object_files, symbol_owners, symbol_ranges]
end

nm_output, nm_error, nm_status = Open3.capture3(
  options.fetch(:nm), '--defined-only', '--format=posix', options.fetch(:binary)
)
abort "llvm-nm could not inspect the divrem fixture: #{nm_error}#{nm_output}" unless
  nm_status.success?
binary_types = {}
nm_output.each_line do |line|
  fields = line.split
  binary_types[fields[0]] = fields[1] if fields.length >= 3
end

missing_candidates = CANDIDATE_SYMBOLS.reject do |name|
  symbol_spellings(name).any? { |spelling| binary_types[spelling] == 'T' }
end
abort "linked divrem fixture lacks global candidate code symbols: #{missing_candidates.join(', ')}" unless
  missing_candidates.empty?
missing_oracles = ORACLE_SYMBOLS.reject do |name|
  symbol_spellings(name).any? { |spelling| %w[T t].include?(binary_types[spelling]) }
end
abort "linked divrem fixture lacks compiler-rt oracle code symbols: #{missing_oracles.join(', ')}" unless
  missing_oracles.empty?

object_files, symbol_owners, symbol_ranges = read_link_map(options.fetch(:map))
ORACLE_SYMBOLS.each do |symbol|
  owners = symbol_spellings(symbol).flat_map do |spelling|
    symbol_owners.fetch(spelling, [])
  end.uniq
  expected_owner = owners.find do |index|
    object = object_files[index]
    object && archive_object?(object, options.fetch(:builtins), options.fetch(:map))
  end
  next if expected_owner

  descriptions = owners.map do |index|
    "[#{index}] #{object_files[index] || 'unknown object'}"
  end
  detail = descriptions.empty? ? 'no link-map symbol entry' : descriptions.join(', ')
  abort "compiler-rt oracle #{symbol} is not owned by #{options.fetch(:builtins)} (#{detail})"
end

disassembly, disassembly_error, disassembly_status = Open3.capture3(
  options.fetch(:objdump), '--macho', '--disassemble', '--symbolize-operands',
  options.fetch(:binary)
)
abort "llvm-objdump could not inspect the divrem fixture: #{disassembly_error}#{disassembly}" unless
  disassembly_status.success?

instructions = []
disassembly.each_line do |line|
  fields = line.split("\t").map(&:strip)
  next unless fields.length >= 3
  address_match = fields[0].match(/\A([0-9A-Fa-f]+):\z/)
  next unless address_match
  bytes = fields[1].split.filter_map do |byte|
    Integer(byte, 16) if byte.match?(/\A[0-9A-Fa-f]{2}\z/)
  end
  next if bytes.empty?
  mnemonic_fields = fields[2].split
  next if mnemonic_fields.empty?
  instructions << {
    address: Integer(address_match[1], 16),
    bytes: bytes,
    mnemonic: mnemonic_fields.first.downcase,
    operands: (fields[3] || '').strip
  }
end
instructions.uniq! { |instruction| instruction.fetch(:address) }

def instruction_target(instruction)
  mnemonic = instruction.fetch(:mnemonic).sub(/\.[bwl]\z/, '')
  operands = instruction.fetch(:operands)
  if %w[jsr jmp].include?(mnemonic)
    target = operands.match(/\A\s*(?:\$|0x)([0-9A-Fa-f]+)(?:\s+<[^>]+>)?\s*\z/i)
    return Integer(target[1], 16) if target
    return nil
  end
  return nil unless CONTROL_TRANSFER_INSTRUCTION.match?(mnemonic)

  bytes = instruction.fetch(:bytes)
  return nil if bytes.length < 2
  displacement = bytes[1]
  if displacement.zero?
    return nil if bytes.length < 4
    displacement = (bytes[2] << 8) | bytes[3]
    displacement -= 0x10000 if displacement >= 0x8000
  elsif displacement == 0xff
    return nil if bytes.length < 6
    displacement = (bytes[2] << 24) | (bytes[3] << 16) |
                   (bytes[4] << 8) | bytes[5]
    displacement -= 0x1_0000_0000 if displacement >= 0x8000_0000
  else
    displacement -= 0x100 if displacement >= 0x80
  end
  instruction.fetch(:address) + 2 + displacement
end

def instruction_symbol(instruction)
  operands = instruction.fetch(:operands).strip
  match = operands.match(/\A<?([_A-Za-z.][_A-Za-z0-9.$]*)(?:>|\b)/)
  match && match[1]
end

# NXP's M68000 Family Programmer's Reference Manual specifies a PC value of
# instruction address + 2 for all Bcc/BRA/BSR displacement sizes. These known
# encodings guard the byte decoder independently of the linked fixture.
BRANCH_TARGET_PROBES = [
  { name: 'byte', bytes: [0x61, 0x04], mnemonic: 'bsr', target: 0x1006 },
  { name: 'word', bytes: [0x60, 0x00, 0xff, 0xfc], mnemonic: 'bra.w',
    target: 0x0ffe },
  { name: 'long', bytes: [0x61, 0xff, 0xff, 0xff, 0xff, 0xfc],
    mnemonic: 'bsr.l', target: 0x0ffe }
].freeze
BRANCH_TARGET_PROBES.each do |probe|
  instruction = {
    address: 0x1000,
    bytes: probe.fetch(:bytes),
    mnemonic: probe.fetch(:mnemonic),
    operands: ''
  }
  actual = instruction_target(instruction)
  next if actual == probe.fetch(:target)

  abort "#{probe.fetch(:name)}-displacement probe decoded as 0x#{actual.to_s(16)}, expected 0x#{probe.fetch(:target).to_s(16)}"
end

helper_ranges = symbol_ranges.flat_map do |name, ranges|
  next [] unless DIVREM_HELPER.match?(name)
  ranges.map { |address, size, _index| [address, size, name] }
end
helper_calls = {}
unresolved_transfers = {}
CANDIDATE_SYMBOLS.each do |candidate|
  range = symbol_spellings(candidate).lazy.flat_map do |name|
    symbol_ranges.fetch(name, []).map { |address, size, _index| [address, size] }
  end.first
  abort "link map has no address range for candidate #{candidate}" unless range
  start_address, size = range
  body = instructions.select do |instruction|
    instruction[:address] >= start_address && instruction[:address] < start_address + size
  end
  abort "llvm-objdump has no instructions for candidate #{candidate}" if body.empty?

  calls = body.filter_map do |instruction|
    next unless CONTROL_TRANSFER_INSTRUCTION.match?(instruction.fetch(:mnemonic))
    target = instruction_target(instruction)
    target_symbol = instruction_symbol(instruction)
    helper = if target
      helper_ranges.find do |address, helper_size, _name|
        target >= address && target < address + helper_size
      end&.last
    end
    helper ||= target_symbol if target_symbol && DIVREM_HELPER.match?(target_symbol)
    if helper
      description = if target
        "0x#{instruction.fetch(:address).to_s(16)} -> 0x#{target.to_s(16)}"
      else
        "0x#{instruction.fetch(:address).to_s(16)} -> #{target_symbol}"
      end
      [helper, description]
    elsif target || target_symbol
      nil
    else
      [nil, "0x#{instruction.fetch(:address).to_s(16)} #{instruction.fetch(:mnemonic)} #{instruction.fetch(:operands)}".strip]
    end
  end
  helper_calls[candidate] = calls.reject { |name, _description| name.nil? }
  unresolved_transfers[candidate] = calls.filter_map do |name, description|
    description if name.nil?
  end
end

if options[:require_native]
  offenders = helper_calls.filter_map do |candidate, calls|
    next if calls.empty?
    "#{candidate}: #{calls.map(&:first).uniq.join(', ')}"
  end
  abort "candidate functions still call division/remainder helpers: #{offenders.join('; ')}" unless
    offenders.empty?

  unresolved = unresolved_transfers.filter_map do |candidate, transfers|
    next if transfers.empty?
    "#{candidate}: #{transfers.join(', ')}"
  end
  abort "candidate functions contain unresolved control transfers: #{unresolved.join('; ')}" unless
    unresolved.empty?
end

call_summary = CANDIDATE_SYMBOLS.map do |candidate|
  names = helper_calls.fetch(candidate).map(&:first).uniq
  "#{candidate}=#{names.empty? ? 0 : names.join('+')}"
end.join(',')
unresolved_summary = CANDIDATE_SYMBOLS.map do |candidate|
  "#{candidate}=#{unresolved_transfers.fetch(candidate).length}"
end.join(',')
puts "LLVM-NEXTSTEP-M68K-DIVREM-LINK-PASS oracles=#{ORACLE_SYMBOLS.length} compiler-rt=#{File.basename(options.fetch(:builtins))} candidates=#{CANDIDATE_SYMBOLS.length} helper-calls=#{call_summary} unresolved-transfers=#{unresolved_summary}"
