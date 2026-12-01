# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'json'
require 'open3'

module OwnedException32Debugger
  REGISTER_FIELDS = %w[eip cs ds es ss fs gs esp eflags].freeze

  def self.provider_commands(index, count)
    fields = REGISTER_FIELDS.map { |name| "$#{name}" }
    format = '%08x %04x %04x %04x %04x %04x %04x %08x %08x'
    commands = [
      'info registers',
      %(printf "OWNED375_PROVIDER #{format}\\n", #{fields.join(', ')})
    ]
    if index < count - 1
      commands.concat(['disable 2', 'stepi', 'enable 2', 'continue'])
    end
    commands
  end

  def self.capture(gdb, socket, mov_linear, redirect_linear,
                   redirect_offset,
                   redirect_flags_linear, probe_linear, release_linear,
                   descriptor_access_linear, expected_ss_eip, provider_low,
                   provider_top, client_stack_base, count, output, fault_linear, client_code_base)
    raise 'Unsupported debugger socket path' if socket.match?(/\s/)
    script = File.join(output, 'exception-oracle.gdb')
    fields = REGISTER_FIELDS.map { |name| "$#{name}" }
    format = '%08x %04x %04x %04x %04x %04x %04x %08x %08x %08x'
    commands = [
      'set confirm off',
      'set pagination off',
      'set architecture i386',
      "target remote #{socket}",
      Kernel.format('hbreak *0x%x', mov_linear),
      Kernel.format('hbreak *0x%x', probe_linear),
      Kernel.format('hbreak *0x%x', mov_linear + 5),
      Kernel.format('hbreak *0x%x', redirect_linear),
      Kernel.format('hbreak *0x%x', fault_linear),
      Kernel.format('set {unsigned char}0x%x = 1', release_linear),
      'disable 1 3 4',
      'continue'
    ]
    commands.concat([
      'delete 5',
      'set $esp = ((unsigned int)$esp & 0xffff) | 0xa55a0000',
      Kernel.format('hbreak *0x%x', fault_linear + 3),
      'continue'
    ])
    commands.concat(provider_commands(0, 1))
    commands.concat([
      'disable 2', 'stepi', 'enable 2', 'continue',
      'printf "STACK16_EXCEPTION_RETURN %08x\n", $esp',
      'set $esp = (unsigned int)$esp & 0xffff', 'delete 6', 'enable 1 3 4', 'continue'
    ])
    commands.concat(provider_commands(1, count))
    commands.concat([
      'info registers',
      %(printf "OWNED375_REDIRECT %08x %08x %08x %08x %08x\\n", $eip, $edi, $eflags, *(unsigned int *)0x#{redirect_flags_linear.to_s(16)}, *(unsigned int *)0x#{(redirect_flags_linear + 4).to_s(16)}),
      'disable 4',
      'continue',
      'info registers',
      %(printf "OWNED375_SS_STOP #{format}\\n", #{fields.join(', ')}, $edx),
      Kernel.format('set {unsigned char}0x%x = 0x13', descriptor_access_linear),
      'disable 1',
      'continue'
    ])
    commands.concat(provider_commands(2, count))
    commands.concat([
      'info registers',
      %(printf "OWNED375_AFTER_SS\\n"),
      Kernel.format('x/14wx $edi + 0x%x', client_stack_base),
      'disable 3',
      'continue'
    ])
    commands.concat(provider_commands(3, count))
    commands.concat(['disable 2', 'stepi', 'continue'])
    File.write(script, commands.join("\n") + "\n")
    text, status = Open3.capture2e(gdb, '--batch', '-nx', '-x', script)
    File.write(File.join(output, 'exception-oracle.log'), text)
    rows = text.lines.grep(/^OWNED375_PROVIDER /).map do |line|
      line.split.drop(1).map { |value| Integer(value, 16) }
    end
    ss_stops = text.lines.grep(/^OWNED375_SS_STOP /).map do |line|
      line.split.drop(1).map { |value| Integer(value, 16) }
    end
    redirects = text.lines.grep(/^OWNED375_REDIRECT /).map do |line|
      line.split.drop(1).map { |value| Integer(value, 16) }
    end
    raise "Expected #{count} provider observations, got #{rows.length}" unless
      rows.length == count
    raise "Expected one #SS breakpoint observation, got #{ss_stops.length}" unless
      ss_stops.length == 1
    raise 'Expected one redirected client observation' unless redirects.length == 1
    returned = text.lines.grep(/^STACK16_EXCEPTION_RETURN /)
    raise 'Exception IRETD did not preserve upper ESP' unless
      returned.length == 1 && (Integer(returned.first.split.last, 16) >> 16) == 0xa55a
    expected_disconnect = text.match?(/Remote communication error.*(?:closed|Broken pipe|Connection reset)/m)
    raise 'Provider debugger oracle failed' unless status.success? || expected_disconnect

    rows.each do |eip, cs, ds, es, ss, fs, gs, esp, eflags|
      raise 'Provider C did not run in its 32-bit code selector' unless cs == 64
      raise 'Provider C did not load provider DS/ES' unless ds == 72 && es == 72
      raise 'Provider C did not load its owned SS' unless ss == 80
      raise 'Provider C did not clear FS/GS' unless fs.zero? && gs.zero?
      raise 'Provider stack ESP escaped its owned range' unless
        esp >= provider_low + 64 && esp < provider_top
      raise 'Provider C entered with IF or DF set' unless (eflags & 0x600).zero?
      raise 'Provider C address is outside the provider image' unless
        eip >= 0x18000 && eip < 0x20000
    end

    eip, cs, ds, es, ss, fs, gs, esp, eflags, edx = ss_stops.fetch(0)
    raise '#SS was not triggered at the intended MOV SS instruction' unless
      eip == expected_ss_eip && cs == 40 && ds == 56 && es == 112 && ss == 56
    raise '#SS trigger segment registers do not match the client contract' unless
      fs == 48 && gs == 56
    raise '#SS trigger stack escaped the client stack' unless
      esp >= 0x1000 && esp < 0x1400
    raise '#SS trigger unexpectedly had IF or DF set' unless (eflags & 0x600).zero?
    raise 'MOV SS source register did not hold the target selector' unless edx == 0x70

    redirect_eip, redirect_edi, redirect_eflags, incoming_flags, target_flags =
      redirects.fetch(0)
    raise 'IRETD did not resume at the edited client EIP' unless
      redirect_eip == redirect_offset
    raise 'IRETD did not restore the edited client EDI' unless
      redirect_edi == 0x375c375c
    arithmetic_mask = 0x8d5
    non_arithmetic_mask = 0xffffffff ^ arithmetic_mask
    raise 'C did not toggle CF in the client EFLAGS image' unless
      (target_flags & 1) == ((incoming_flags & 1) ^ 1)
    raise 'IRETD did not apply the edited arithmetic EFLAGS bits' unless
      (redirect_eflags & arithmetic_mask) == (target_flags & arithmetic_mask)
    raise 'IRETD changed non-arithmetic EFLAGS bits' unless
      (redirect_eflags & non_arithmetic_mask) ==
        (incoming_flags & non_arithmetic_mask)

    File.write(File.join(output, 'provider-observations.json'),
               JSON.pretty_generate(rows.map do |row|
                 REGISTER_FIELDS.zip(row).to_h
               end))
    File.write(File.join(output, 'ss-trigger-observation.json'),
               JSON.pretty_generate(REGISTER_FIELDS.zip(ss_stops.fetch(0)).to_h.merge('edx' => edx)))
    rows
  end
end
