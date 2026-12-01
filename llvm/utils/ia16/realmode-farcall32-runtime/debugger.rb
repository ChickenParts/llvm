# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'open3'

module FarCallDebugger
  GPRS = %w[eax ebx ecx edx esi edi ebp].freeze
  INPUT_GPRS = [0x11110011, 0x22220022, 0x33330033, 0x44440044,
                0x55550055, 0x66660066, 0x77770077].freeze
  OUTPUT_GPRS = [[0xa5a50011, 0xa5a50022, 0xa5a50033, 0xa5a50044,
                  0xa5a50055, 0xa5a50066, 0xa5a50077],
                 [0x5a5a1011, 0x5a5a1022, 0x5a5a1033, 0x5a5a1044,
                  0x5a5a1055, 0x5a5a1066, 0x5a5a1077]].freeze
  OUTPUT_FLAGS = [0x0703, 0x0502].freeze

  def self.offsets(objdump, directory)
    map = File.read(File.join(directory, 'FARCALL.COM.map'))
    symbols = %w[far_target oracle_release expected_sp].to_h do |name|
      address = map[/^\s*([0-9a-f]+)\s+\S+\s+\S+\s+\d+\s+#{name}$/i, 1]
      raise "Link map lacks #{name}" unless address
      [name, Integer(address, 16)]
    end
    dump, status = Open3.capture2e(objdump, '-d', '--mattr=+16bit-mode',
                                  File.join(directory, 'farcall.o'))
    raise "Disassembly failed: #{dump}" unless status.success?
    File.write(File.join(directory, 'farcall.dis'), dump)
    start = /^\s*([0-9a-f]+) <far_target>:\s*$/i.match(dump)
    raise 'Disassembly lacks far_target' unless start
    body = start.post_match.split(/^\s*[0-9a-f]+ <[^>]+>:/i, 2).first
    retf = body[/^\s*([0-9a-f]+):[^\n]*\blretw\b/i, 1]
    raise 'Disassembly lacks far_target RETF' unless retf
    [symbols.fetch('far_target'),
     symbols.fetch('far_target') + Integer(retf, 16) - Integer(start[1], 16),
     symbols.fetch('oracle_release'), symbols.fetch('expected_sp')]
  end

  def self.observe(socket, offsets, cs, directory)
    addresses = offsets.take(2).map { |offset| (cs << 4) + offset }
    release = (cs << 4) + offsets.fetch(2)
    stack_pointer = (cs << 4) + offsets.fetch(3)
    regs = GPRS.map { |name| "$#{name}" } + %w[$ds $es $fs $gs $ss $sp $eflags]
    format = ' %08x' * GPRS.size + ' %04x' * 6 + ' %08x'
    commands = ['set confirm off', 'set pagination off',
                'set architecture i386', "target remote #{socket}",
                'handle SIGTRAP nostop noprint pass']
    commands.concat(addresses.map { |address| "hbreak *0x#{address.to_s(16)}" })
    commands << "set {unsigned short}0x#{release.to_s(16)} = 1"
    2.times do |index|
      commands.concat([
                       'continue',
                       %(printf "ENTRY#{index}#{format}\\n", #{regs.join(', ')}),
                       %(set $entry_frame = (($ss << 4) + ($esp & 0xffff))),
                       %(printf "FRAME#{index} %04x %04x %04x %04x\\n", *(unsigned short *)$entry_frame, *(unsigned short *)($entry_frame + 2), *(unsigned short *)($entry_frame + 4), *(unsigned short *)(0x#{stack_pointer.to_s(16)})),
                       'continue',
                       %(printf "TARGET_RETF#{index} %04x %08x\\n", $cs, $eip)])
      GPRS.each_with_index do |name, reg_index|
        commands << "set $#{name} = 0x#{OUTPUT_GPRS[index][reg_index].to_s(16)}"
      end
      commands.concat([
        "set $ds = #{cs + 7 + index}",
        "set $es = #{cs + 8 + index}",
        "set $fs = #{cs + 9 + index}",
        "set $gs = #{cs + 10 + index}",
        "set $eflags = 0x#{OUTPUT_FLAGS[index].to_s(16)}",
        %(printf "RETF#{index}#{format}\\n", #{regs.join(', ')})
      ])
      commands << 'continue' if index.zero?
    end
    commands << 'detach'
    script = File.join(directory, 'oracle.gdb')
    File.write(script, commands.join("\n") + "\n")
    output, status = Open3.capture2e('gdb', '--batch', '-nx', '-x', script)
    File.write(File.join(directory, 'oracle.log'), output)
    raise "Debugger failed; see #{directory}/oracle.log" unless status.success?

    entries = output.lines.grep(/^ENTRY[01] /).map do |line|
      [line[/^ENTRY([01]) /, 1].to_i,
       line.split.drop(1).map { |value| Integer(value, 16) }]
    end
    raise "Expected two callee entries, observed #{entries.size}" unless entries.size == 2
    entries.each do |index, row|
      expected_segments = [cs, cs + 2, cs + 5, cs + 6, cs + 4]
      expected = INPUT_GPRS + expected_segments
      unless row.take(12) == expected && (row.fetch(13) & 0xffff) == 0x0cd7
        raise "Entry #{index} register/segment/FLAGS image did not match"
      end
    end

    frames = output.lines.grep(/^FRAME[01] /).map do |line|
      [line[/^FRAME([01]) /, 1].to_i,
       line.split.drop(1).map { |value| Integer(value, 16) }]
    end
    raise "Expected two RETF frames, observed #{frames.size}" unless frames.size == 2
    frames.each do |index, row|
      first_argument = index.zero? ? 0x1928 : 0x7b00
      unless row.fetch(0) != 0 && row.fetch(1) == cs && row.fetch(2) == first_argument
        raise "Target-visible frame for call #{index} is not IP:CS followed by arguments"
      end
      expected_entry_sp = (row.fetch(3) - 4) & 0xffff
      unless entries.fetch(index).last.fetch(12) == expected_entry_sp
        raise "Target-visible RETF frame for call #{index} is not at SP-4"
      end
    end

    target_retfs = output.lines.grep(/^TARGET_RETF[01] /).map do |line|
      [line[/^TARGET_RETF([01]) /, 1].to_i,
       line.split.drop(1).map { |value| Integer(value, 16) }]
    end
    raise "Expected two RETF instruction stops, observed #{target_retfs.size}" unless
      target_retfs.size == 2
    target_retfs.each do |index, row|
      unless row.fetch(0) == cs && (row.fetch(1) & 0xffff) == offsets.fetch(1)
        raise "Call #{index} did not stop at the C far procedure RETF"
      end
    end

    returns = output.lines.grep(/^RETF[01] /).map do |line|
      [line[/^RETF([01]) /, 1].to_i,
       line.split.drop(1).map { |value| Integer(value, 16) }]
    end
    raise "Expected two injected RETF states, observed #{returns.size}" unless
      returns.size == 2
    returns.each do |index, row|
      expected_segments = [cs + 7 + index, cs + 8 + index, cs + 9 + index,
                           cs + 10 + index, cs + 4]
      expected_sp = (frames.fetch(index).last.fetch(3) - 4) & 0xffff
      unless row.take(12) == OUTPUT_GPRS[index] + expected_segments &&
             row.fetch(12) == expected_sp &&
             (row.fetch(13) & 0xffff) == OUTPUT_FLAGS[index]
        raise "Injected RETF state #{index} did not match"
      end
    end
  end
end
