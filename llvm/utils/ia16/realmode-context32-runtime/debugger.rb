# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'json'
require 'open3'

module IA16RealModeContext32Debugger
  SEED_HIGH_WORDS = {
    eax: 0x1111, ebx: 0x2222, ecx: 0x3333, edx: 0x4444,
    esi: 0x5555, edi: 0x6666, ebp: 0x7777, esp: 0x829a
  }.freeze
  OUTPUT_REGISTERS = %i[eax ebx ecx edx esi edi ebp ds es fs gs
                        eip cs eflags esp ss].freeze
  OUTPUT_GPRS = {
    eax: 0x13572468, ebx: 0x2468ace0, ecx: 0x369cdef1,
    edx: 0x48adbe02, esi: 0x5abec013, edi: 0x6bcd2345,
    ebp: 0x7ced4567
  }.freeze
  NORMALIZED_FLAGS = (0xf2d5 & 0x0fd5) | 2

  def self.print_registers(tag)
    fields = OUTPUT_REGISTERS.map { |reg| "(unsigned int)$#{reg}" }
    formats = Array.new(fields.size, '%08x').join(' ')
    %(printf "#{tag} #{formats}\\n", #{fields.join(', ')})
  end

  def self.observe(socket, entry_segment, entry_offset, release_address,
                   landing_offset, scratch_offset, output, negative: false)
    raise 'Unsupported debugger socket path' if socket.match?(/\s/)
    foreign_linear = (entry_segment << 4) + entry_offset
    landing_linear = (entry_segment << 4) + landing_offset
    script = File.join(output, 'context-oracle.gdb')
    commands = [
      'set confirm off',
      'set pagination off',
      'set architecture i386',
      "target remote #{socket}",
      format('hbreak *0x%x', foreign_linear),
      format('hbreak *0x%x', landing_linear),
      format('set {unsigned char}0x%x = 1', release_address),
      'continue',
      format('if (((unsigned int)$cs & 0xffff) != 0x%x) || ((unsigned int)$eip & 0xffff) != 0x%x',
             entry_segment, entry_offset),
      '  echo Unexpected stop outside the foreign CALL FAR entry\\n',
      '  quit 1',
      'end',
      print_registers('CTX378_ENTRY')
    ]
    SEED_HIGH_WORDS.each do |register, high|
      commands << format('set $%s = ((unsigned int)$%s & 0xffff) | 0x%08x',
                         register, register, high << 16)
    end
    commands << print_registers('CTX378_SEEDED')
    commands << 'disable 1'
    commands << 'stepi'
    commands << 'continue'
    commands << print_registers('CTX378_OUTPUT')
    commands << 'detach'
    File.write(script, commands.join("\n") + "\n")

    text, status = Open3.capture2e('gdb', '--batch', '-nx', '-x', script)
    File.write(File.join(output, 'context-oracle.log'), text)
    raise 'Real-mode context GDB oracle failed' unless status.success?

    rows = %w[CTX378_ENTRY CTX378_SEEDED CTX378_OUTPUT].to_h do |tag|
      matches = text.lines.grep(/^#{tag} /)
      raise "Expected one #{tag} register row, found #{matches.size}" unless matches.size == 1
      [tag, matches.first.split.drop(1).map { |value| Integer(value, 16) }]
    end
    entry = register_hash(rows.fetch('CTX378_ENTRY'))
    seeded = register_hash(rows.fetch('CTX378_SEEDED'))
    actual = register_hash(rows.fetch('CTX378_OUTPUT'))

    SEED_HIGH_WORDS.each do |register, high|
      raise "Could not seed #{register.upcase} upper half" unless
        ((seeded.fetch(register) >> 16) & 0xffff) == high
    end
    raise 'Foreign CALL FAR did not reach its 16-bit CS:IP target' unless
      (entry.fetch(:cs) & 0xffff) == entry_segment &&
      (entry.fetch(:eip) & 0xffff) == entry_offset
    raise 'Real-mode terminal context did not zero-extend ESP' unless
      actual.fetch(:esp) == 42

    expected = OUTPUT_GPRS.merge(
      ds: entry_segment,
      es: (entry_segment + 0x0333) & 0xffff,
      fs: (entry_segment + 0x0111) & 0xffff,
      gs: (entry_segment + 0x0222) & 0xffff,
      eip: landing_offset,
      cs: entry_segment,
      eflags: NORMALIZED_FLAGS,
      esp: 42,
      ss: (entry_segment + (scratch_offset >> 4)) & 0xffff
    )
    oracle_expected = expected.dup
    oracle_expected[:ebx] += 1 if negative
    mismatches = OUTPUT_REGISTERS.filter do |register|
      actual_value = actual.fetch(register)
      expected_value = oracle_expected.fetch(register)
      if register == :eflags
        (actual_value & 0xffff) != expected_value
      else
        actual_value != expected_value
      end
    end
    if negative
      unless mismatches == [:ebx] && actual.fetch(:ebx) == OUTPUT_GPRS.fetch(:ebx)
        raise "Wrong-register oracle control was not isolated to EBX: #{mismatches}"
      end
      File.write(File.join(output, 'negative-oracle.json'),
                 JSON.pretty_generate({
                   deliberate_expected_ebx: oracle_expected.fetch(:ebx),
                   observed_ebx: actual.fetch(:ebx),
                   rejected_field: 'ebx'
                 }) + "\n")
    elsif !mismatches.empty?
      raise "Terminal context mismatch in #{mismatches.join(', ')}"
    end

    { entry: entry, seeded: seeded, output: actual,
      mismatches: mismatches, expected: expected }
  end

  def self.register_hash(values)
    raise 'Incorrect GDB register row width' unless values.size == OUTPUT_REGISTERS.size
    OUTPUT_REGISTERS.zip(values).to_h
  end
end
