# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'json'
require 'open3'

module OwnedInterrupt32Debugger
  REGISTER_FIELDS = %w[eip cs ds es ss fs gs esp eflags].freeze
  FAR_GPRS = {
    eax: 0xa8410000, ebx: 0xb8521020, ecx: 0xc8632030, edx: 0xd8743040,
    esi: 0xe9854050, edi: 0x15018, ebp: 0xf1965060
  }.freeze

  def self.far_calls(site, gate, code_base, stack_base, probe = nil,
                     stack_low = nil, stack_top = nil, canaries = nil)
    site_linear = code_base + site
    commands = [
      "set {unsigned char}#{site_linear} = 0x9a",
      "set {unsigned int}#{site_linear + 1} = #{gate}",
      "set {unsigned short}#{site_linear + 5} = 64",
      "set {unsigned char}#{site_linear + 7} = 0xc3"
    ]
    4.times do |visit|
      commands.concat(["hbreak *#{site_linear}", 'continue', 'delete $bpnum'])
      selector = probe && visit.odd? ? 88 : 64
      client_es = probe ? 112 : 56
      commands << "set {unsigned short}#{site_linear + 5} = #{selector}"
      commands << 'set $initial_flags = $eflags'
      commands << 'set $initial_es = $es'
      commands << 'set $initial_esp = $esp'
      commands << "set $client_stack_linear = #{stack_base} + (unsigned int)$esp"
      commands << 'set $near_return = *(unsigned int *)$client_stack_linear'
      commands << 'set {unsigned int}($client_stack_linear - 48) = 0xa3855cce'
      FAR_GPRS.each do |name, value|
        value += visit & 1 if name == :eax
        commands << "set $initial_#{name} = (unsigned int)$#{name}"
        commands << "set $#{name} = #{value}"
      end
      flags = visit.odd? ? 0x481 : 0x440
      flags |= 0x200 if visit < 2
      commands << "set $es = #{client_es}"
      commands << "set $eflags = ($eflags & ~0xed5) | #{flags}"
      commands << 'set $far_flags = $eflags'
      if canaries
        commands << "if *(unsigned int *)#{canaries} != 0xd475a1c3 || " \
                    "*(unsigned int *)#{canaries + 0x2000} != 0xe475b2d4"
        commands << '  echo Client data canaries incorrect before far call\n'
        commands << '  quit 1'
        commands << 'end'
      end
      if probe
        commands.concat(["hbreak *#{probe}", 'continue', 'delete $bpnum'])
        checks = ["$cs == #{selector}", "$ds == #{selector + 8}",
                  "$es == #{selector + 8}", "$ss == #{selector + 16}",
                  '$fs == 0', '$gs == 0', '($eflags & 0x600) == 0',
                  "$esp >= #{stack_low + 64}", "$esp < #{stack_top}"]
        commands << "if !(#{checks.map { |check| "(#{check})" }.join(' && ')})"
        commands << '  info registers'
        commands << '  echo CS-relative provider selectors or stack incorrect\n'
        commands << '  quit 1'
        commands << 'end'
        commands << %(printf "OWNED475_PROVIDER #{visit} %x %x %x %x\\n", $cs, $ds, $es, $ss)
      end
      commands.concat(["hbreak *#{site_linear + 7}", 'continue', 'delete $bpnum'])
      checks = [
        "(unsigned int)$eip == #{site + 7}", '$cs == 40', '$ds == 48',
        "$es == #{client_es}", '$fs == 48', '$gs == 56', '$ss == 56',
        '$esp == $initial_esp', "($eflags & 0xed5) == #{flags}",
        '($eflags & ~0x10000) == ($far_flags & ~0x10000)',
        '*(unsigned int *)$client_stack_linear == $near_return',
        "*(unsigned int *)($client_stack_linear - 8) == #{site + 7}",
        '*(unsigned short *)($client_stack_linear - 4) == 40',
        '*(unsigned int *)($client_stack_linear - 48) == 0xa3855cce'
      ]
      if canaries
        checks << "*(unsigned int *)#{canaries} == 0xd475a1c3"
        checks << "*(unsigned int *)#{canaries + 0x2000} == 0xe475b2d4"
      end
      FAR_GPRS.each do |name, value|
        value += visit & 1 if name == :eax
        checks << "(unsigned int)$#{name} == #{value}"
      end
      commands << "if !(#{checks.map { |check| "(#{check})" }.join(' && ')})"
      commands << '  info registers'
      commands << '  echo Protected LCALL/RETF restoration check failed\n'
      commands << '  quit 1'
      commands << 'end'
      commands << %(printf "OWNED385_RETF #{visit} %08x %08x\\n", $esp, $eflags)
      FAR_GPRS.each_key { |name| commands << "set $#{name} = $initial_#{name}" }
      commands << 'set $es = $initial_es'
      commands << 'set $eflags = $initial_flags'
    end
    commands
  end

  def self.capture(gdb, socket, probe_linear, release_linear, count, stack_low,
                   stack_top, output, allow_terminal_disconnect: false,
                   far_call_layout: nil)
    raise 'Unsupported debugger socket path' if socket.match?(/\s/)
    script = File.join(output, 'provider-oracle.gdb')
    fields = REGISTER_FIELDS.map { |name| "(unsigned int)$#{name}" }
    format = Array.new(fields.length, '%08x').join(' ')
    commands = [
      'set confirm off',
      'set pagination off',
      'set architecture i386',
      "target remote #{socket}",
      Kernel.format('set {unsigned char}0x%x = 1', release_linear)
    ]
    commands.concat(far_calls(*far_call_layout)) if far_call_layout
    commands.concat([Kernel.format('hbreak *0x%x', probe_linear), 'continue'])
    count.times do |index|
      commands << 'info registers'
      commands << %(printf "OWNED374_PROVIDER #{format}\\n", #{fields.join(', ')})
      unless index == count - 1
        commands.concat(['disable $bpnum', 'stepi', 'enable $bpnum', 'continue'])
      end
    end
    commands.concat(['detach', 'quit'])
    File.write(script, commands.join("\n") + "\n")
    text, status = Open3.capture2e(gdb, '--batch', '-nx', '-x', script)
    File.write(File.join(output, 'provider-oracle.log'), text)
    if far_call_layout && text.lines.grep(/^OWNED385_RETF /).length != 4
      raise 'Expected four real protected far returns'
    end
    if far_call_layout && far_call_layout.length > 4 &&
       text.lines.grep(/^OWNED475_PROVIDER /).length != 4
      raise 'Expected four CS-relative provider observations'
    end
    rows = text.lines.grep(/^OWNED374_PROVIDER /).map do |line|
      line.split.drop(1).map { |value| Integer(value, 16) }
    end
    raise "Expected #{count} provider observations, got #{rows.length}" unless
      rows.length == count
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
