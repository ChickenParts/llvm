# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'json'
require 'open3'

module OwnedInterrupt32Debugger
  REGISTER_FIELDS = %w[eip cs ds es ss fs gs esp eflags].freeze

  def self.capture(gdb, socket, probe_linear, release_linear, count, stack_low,
                   stack_top, output, int_linear, client_code_base,
                   client_stack_base, allow_terminal_disconnect: false)
    raise 'Unsupported debugger socket path' if socket.match?(/\s/)
    script = File.join(output, 'provider-oracle.gdb')
    fields = REGISTER_FIELDS.map { |name| "(unsigned int)$#{name}" }
    format = Array.new(fields.length, '%08x').join(' ')
    commands = [
      'set confirm off', 'set pagination off', 'set architecture i386',
      "target remote #{socket}",
      Kernel.format('hbreak *0x%x', int_linear),
      Kernel.format('hbreak *0x%x', probe_linear),
      Kernel.format('set {unsigned char}0x%x = 1', release_linear),
      'continue'
    ]
    4.times do |index|
      commands.concat([
        'disable 1',
        'set $esp = ((unsigned int)$esp & 0xffff) | 0xa55a0000',
        Kernel.format('hbreak *0x%x', int_linear + 2),
        'continue',
        %(printf "OWNED374_PROVIDER #{format}\\n", #{fields.join(', ')}),
        'disable 2', 'stepi', 'enable 2', 'continue',
        'printf "STACK16_RETURN %08x\\n", $esp',
        'set $esp = (unsigned int)$esp & 0xffff',
        "delete #{3 + index}", 'enable 1', 'continue'
      ])
    end
    commands << %(printf "OWNED374_PROVIDER #{format}\\n", #{fields.join(', ')})
    commands.concat(['detach', 'quit'])
    File.write(script, commands.join("\n") + "\n")
    text, status = Open3.capture2e(gdb, '--batch', '-nx', '-x', script)
    File.write(File.join(output, 'provider-oracle.log'), text)
    rows = text.lines.grep(/^OWNED374_PROVIDER /).map do |line|
      line.split.drop(1).map { |value| Integer(value, 16) }
    end
    raise "Expected #{count} provider observations, got #{rows.length}" unless
      rows.length == count
    returns = text.lines.grep(/^STACK16_RETURN /).map { |line| Integer(line.split.last, 16) }
    raise 'Upper ESP was not preserved on four returns' unless
      returns.length == 4 && returns.all? { |esp| (esp >> 16) == 0xa55a }
    expected_disconnect = allow_terminal_disconnect &&
                          text.match?(/Remote communication error.*Broken pipe/m)
    raise 'Provider debugger oracle failed' unless status.success? || expected_disconnect

    low = 0x10000 + stack_low
    high = 0x10000 + stack_top
    rows.each do |eip, cs, ds, es, ss, fs, gs, esp, eflags|
      raise 'Provider C did not run in its 32-bit code selector' unless cs == 64
      raise 'Provider C did not load provider DS/ES' unless ds == 72 && es == 72
      raise 'Provider C did not load its owned SS' unless ss == 80
      raise 'Provider C did not clear FS/GS' unless fs.zero? && gs.zero?
      raise 'Provider stack ESP escaped its owned range' unless
        esp >= low + 64 && esp < high
      raise 'Provider C entered with IF or DF set' unless (eflags & 0x600).zero?
      raise 'Provider C address is outside provider image' unless
        eip >= 0x18000 && eip < 0x20000
    end
    File.write(File.join(output, 'provider-observations.json'),
               JSON.pretty_generate(rows.map do |row|
                 REGISTER_FIELDS.zip(row).to_h
               end))
    rows
  end
end
