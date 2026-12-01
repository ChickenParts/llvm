# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'open3'
require 'json'

module IA16FarEntryDebugger
  HIGH_WORDS = {
    eax: 0x1357, ebx: 0x2468, ecx: 0x369c, edx: 0x48ad,
    esi: 0x5abe, edi: 0x6bcd, ebp: 0x7ced, esp: 0x829a
  }.freeze
  REGISTERS = (HIGH_WORDS.keys + %i[ds es fs gs ss cs pc eflags]).freeze

  def self.print_registers(tag, extra = [])
    fields = REGISTERS.map { |reg| "(unsigned int)$#{reg}" } + extra
    values = Array.new(fields.length, '%08x').join(' ')
    %(printf "#{tag} #{values}\\n", #{fields.join(', ')})
  end

  # The guest publishes its relocated addresses, then waits for the latch.
  # Stop at the first entry instruction after the guest's actual CALL FAR.
  # Leave the low words, flags and hardware return frame intact. Test lanes
  # can seed data segments to exercise restoration of distinct values.
  def self.seed(socket, entry_segment, entry_offset, gate_address, count, out,
                outcomes: nil, failure_segments: {}, success_segments: {},
                protected_selectors: nil)
    raise 'Unsupported debugger socket path' if socket.match?(/\s/)
    raise 'Incorrect debugger outcome count' if outcomes && outcomes.size != count
    raise 'Unsupported debugger segment' unless
      (failure_segments.keys - %i[ds es fs gs]).empty? &&
      (success_segments.keys - %i[es fs gs]).empty?

    linear_entry = (entry_segment << 4) + entry_offset
    script = File.join(out, 'entry-oracle.gdb')
    commands = [
      'set confirm off',
      'set pagination off',
      'set architecture i386',
      "target remote #{socket}",
      format('hbreak *0x%x', linear_entry),
      format('set {unsigned char}0x%x = 1', gate_address)
    ]
    count.times do |index|
      commands << 'continue'
      commands << 'info registers eax ebx ecx edx esi edi ebp esp ds es fs gs ss cs pc eflags'
      commands << format('if (((unsigned int)$cs & 0xffff) != 0x%x) || (((unsigned int)$pc & 0xffff) != 0x%x)',
                         entry_segment, entry_offset)
      commands << '  echo Unexpected stop outside the foreign entry\n'
      commands << '  quit 1'
      commands << 'end'
      commands << 'set $return_frame = (((unsigned int)$ss & 0xffff) << 4) + ((unsigned int)$esp & 0xffff)'
      HIGH_WORDS.each do |reg, upper|
        commands << format('set $%s = ((unsigned int)$%s & 0xffff) | 0x%08x', reg, reg, upper << 16)
      end
      transparent = outcomes && outcomes[index] == :transparent
      failure = outcomes && (outcomes[index] == :failure || transparent)
      segment_words = failure ? failure_segments : success_segments
      caller_segments = failure ? (segment_words.keys & %i[ds es]) : []
      caller_segments.each do |reg|
        commands << "set $fixture_#{reg} = (unsigned int)$#{reg}"
      end
      segment_words.each do |reg, value|
        commands << format('set $%s = 0x%04x', reg, value)
      end
      if transparent
        flags = index.zero? ? '0x440' : '0x481'
        commands << "set $eflags = ($eflags & ~0x8d5) | #{flags}"
        commands << 'set {unsigned short}($return_frame - 36) = 0xa55a'
      end
      commands << 'set $return_ip = *(unsigned short *)$return_frame'
      commands << 'set $return_cs = *(unsigned short *)($return_frame + 2)'
      commands << print_registers('FAR373_ENTRY', %w[$return_ip $return_cs])
      next unless outcomes

      # In the protected lane the caller's new CS descriptor uses the old CS
      # linear base, so the same hardware breakpoint identifies both returns.
      commands << 'set $return_linear = ($return_cs << 4) + $return_ip'
      commands << 'disable 1'
      commands << 'hbreak *$return_linear'
      commands << 'continue'
      commands << print_registers('FAR373_RETURN', ['(unsigned int)$cr0'])
      if transparent
        commands << 'if *(unsigned short *)($return_frame - 36) != 0xa55a'
        commands << '  echo Far-entry scratch floor canary changed\n'
        commands << '  quit 1'
        commands << 'end'
        commands << 'set $eflags = $eflags & ~0x400'
      end
      # The debugger has observed the compiler restoring the seeded values.
      # Return the fixture's DS/ES before resuming the ordinary C caller.
      caller_segments.each do |reg|
        commands << "set $#{reg} = $fixture_#{reg}"
      end
      commands << "delete #{index + 2}"
      commands << 'enable 1'
    end
    commands.concat(['delete breakpoints', 'detach'])
    File.write(script, commands.join("\n") + "\n")

    output, status = Open3.capture2e('gdb', '--batch', '-nx', '-x', script)
    File.write(File.join(out, 'entry-oracle.log'), output)
    raise 'Far-entry debugger oracle failed' unless status.success?

    entries = register_rows(output, 'FAR373_ENTRY')
    raise 'Incorrect foreign-entry debugger observation count' unless entries.size == count

    entries.each do |entry|
      raise 'Could not seed 32-bit registers' unless
        entry.first(HIGH_WORDS.size).map { |value| value >> 16 } == HIGH_WORDS.values
    end
    results = register_rows(output, 'FAR373_RETURN')
    if outcomes
      raise 'Incorrect far-return debugger observation count' unless results.size == count

      File.write(File.join(out, 'entry-oracle-returns.json'), JSON.pretty_generate(results))
      entries.zip(results, outcomes).each do |entry, result, outcome|
        check_return(entry, result, outcome, protected_selectors)
      end
    end
    { entries: entries, returns: results }
  end

  def self.register_rows(output, tag)
    output.lines.grep(/^#{tag} /).map do |line|
      line.split.drop(1).map { |value| Integer(value, 16) }
    end
  end

  def self.check_return(entry, result, outcome, protected_selectors)
    before = REGISTERS.zip(entry).to_h
    after = REGISTERS.zip(result).to_h
    return_ip, return_cs = entry.drop(REGISTERS.size)
    cr0 = result.fetch(REGISTERS.size)
    raise 'Far-entry GPRs changed on return' unless
      HIGH_WORDS.keys.first(7).all? { |reg| before.fetch(reg) == after.fetch(reg) }
    raise 'Wrong caller continuation offset' unless after.fetch(:pc) == return_ip

    post_call_sp = (before.fetch(:esp) + 4) & 0xffff
    if outcome == :failure || outcome == :transparent
      raise 'Expected real-mode failure RETF' unless (cr0 & 1).zero? && after.fetch(:cs) == return_cs
      raise 'Failure return changed a segment' unless
        %i[ds es fs gs ss].all? { |reg| before.fetch(reg) == after.fetch(reg) }
      raise 'Failure RETF changed ESP' unless
        after.fetch(:esp) == ((before.fetch(:esp) & 0xffff0000) | post_call_sp)
      carry = outcome == :failure ? 1 : 0
      raise 'Real-mode RETF did not restore expected FLAGS' unless
        (after.fetch(:eflags) & 0xffff) == ((before.fetch(:eflags) & 0xffff) | carry)
    elsif outcome == :success
      raise 'Expected successful protected transfer' unless (cr0 & 1) == 1 && (after.fetch(:eflags) & 1).zero?
      raise 'Protected continuation retained upper ESP, FS or GS' unless
        after.fetch(:esp) == post_call_sp && after.fetch(:fs).zero? && after.fetch(:gs).zero?
      if protected_selectors
        raise 'Protected continuation loaded incorrect selectors' unless
          protected_selectors.all? { |reg, selector| after.fetch(reg) == selector }
      end
    else
      raise 'Unknown far-entry outcome'
    end
  end
end
