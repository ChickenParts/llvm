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
      address = map[/^\s*([0-9a-f]+)\s+\S+\s+\S+\s+\d+\s+_?#{name}$/i, 1]
      raise "Link map lacks #{name}" unless address
      [name, Integer(address, 16)]
    end
    far_section = map[/^\s*([0-9a-f]+)\s+\S+\s+\S+\s+\d+\s+far_target!$/i, 1]
    raise 'Link map lacks the far function section base' unless far_section
    far_section = Integer(far_section, 16)
    raise 'Far function section is not segment aligned' unless (far_section & 0xf).zero?
    text_address = map[/^\s*([0-9a-f]+)\s+\S+\s+\S+\s+\d+\s+farcall\.o:\(\.text\)$/i, 1]
    raise 'Link map lacks the .text input section' unless text_address
    dump, status = Open3.capture2e(objdump, '-dr', '--mattr=+16bit-mode',
                                  File.join(directory, 'farcall.o'))
    raise "Disassembly failed: #{dump}" unless status.success?
    File.write(File.join(directory, 'farcall.dis'), dump)
    start = /^\s*([0-9a-f]+) <far_target>:\s*$/i.match(dump)
    raise 'Disassembly lacks far_target' unless start
    body = start.post_match.split(/^\s*[0-9a-f]+ <[^>]+>:/i, 2).first
    retf = body[/^\s*([0-9a-f]+):[^\n]*\blretw\b/i, 1]
    raise 'Disassembly lacks far_target RETF' unless retf
    iret_offsets = dump.scan(/^\s*([0-9a-f]+):[^\n]*\biretw\b/i).flatten
    raise 'Disassembly lacks the far-call IRET' unless iret_offsets.size >= 2
    [symbols.fetch('far_target'),
     Integer(retf, 16) - Integer(start[1], 16),
     symbols.fetch('oracle_release'), symbols.fetch('expected_sp'),
     Integer(text_address, 16) + Integer(iret_offsets.last, 16), far_section]
  end

  def self.observe(socket, offsets, cs, directory)
    regs = GPRS.map { |name| "$#{name}" } + %w[$ds $es $fs $gs $ss $sp $eflags]
    format = ' %08x' * GPRS.size + ' %04x' * 6 + ' %08x'
    commands = ['set confirm off', 'set pagination off',
                'set architecture i386', "target remote #{socket}",
                'handle SIGTRAP nostop noprint pass']
    commands << "set $release_addr = (($ds << 4) + #{offsets.fetch(2)})"
    commands << 'set {unsigned short} $release_addr = 1'
    commands << "set $expected_sp_addr = (($ds << 4) + #{offsets.fetch(3)})"
    capture_iret = lambda do |index|
      commands << "while $eip != 0x#{offsets.fetch(4).to_s(16)}"
      commands << 'stepi'
      commands << 'end'
      commands << 'set $iret_frame_addr = (((unsigned int)$ss << 4) + ((unsigned int)$esp & 0xffff))'
      commands << %(printf "PRE_IRET#{index} %04x %08x %04x %04x %04x %04x %08x %04x\\n", $cs, $eip, $ss, $sp, *(unsigned short *)$iret_frame_addr, *(unsigned short *)($iret_frame_addr + 2), *(unsigned short *)($iret_frame_addr + 4), *(unsigned short *)$expected_sp_addr)
      commands << 'set $target_ip = *(unsigned short *)$iret_frame_addr'
      commands << 'set $target_cs = *(unsigned short *)($iret_frame_addr + 2)'
      commands << 'while $eip != $target_ip || $cs != $target_cs'
      commands << 'stepi'
      commands << 'end'
    end
    2.times do |index|
      capture_iret.call(index)
      commands.concat([
                       %(printf "ENTRY#{index}#{format}\\n", #{regs.join(', ')}),
                       %(set $entry_frame = (((unsigned int)$ss << 4) + ((unsigned int)$esp & 0xffff))),
                       %(printf "FRAME#{index} %04x %04x %04x %04x\\n", *(unsigned short *)$entry_frame, *(unsigned short *)($entry_frame + 2), *(unsigned short *)($entry_frame + 4), *(unsigned short *)$expected_sp_addr),
                       "while $eip != ($target_ip + 0x#{offsets.fetch(1).to_s(16)})",
                       'stepi',
                       'end',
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
    end
    commands << 'detach'
    script = File.join(directory, 'oracle.gdb')
    File.write(script, commands.join("\n") + "\n")
    output = +''
    log = File.open(File.join(directory, 'oracle.log'), 'w')
    Open3.popen2e('gdb', '--batch', '-nx', '-x', script) do |stdin, stdout, wait_thread|
      stdin.close
      stdout.each_line do |line|
        output << line
        log.write(line)
        log.flush
      end
      status = wait_thread.value
      raise "Debugger failed; see #{directory}/oracle.log" unless status.success?
    end
    log.close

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

    pre_irets = output.lines.grep(/^PRE_IRET[01] /).map do |line|
      [line[/^PRE_IRET([01]) /, 1].to_i,
       line.split.drop(1).map { |value| Integer(value, 16) }]
    end
    raise "Expected two pre-IRET snapshots, observed #{pre_irets.size}" unless
      pre_irets.size == 2
    pre_irets.each do |index, row|
      expected_target_ip = offsets.fetch(0) - offsets.fetch(5)
      expected_target_cs = cs + offsets.fetch(5) / 16
      expected_sp = (row.fetch(7) - 10) & 0xffff
      unless row.fetch(0) == cs && row.fetch(1) == offsets.fetch(4) &&
             row.fetch(2) == cs + 4 && row.fetch(3) == expected_sp &&
             row.fetch(4) == expected_target_ip &&
             row.fetch(5) == expected_target_cs && row.fetch(6) == 0x0cd7
        raise "Pre-IRET stack image #{index} did not match target and stack contract"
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
      pre_iret = pre_irets.fetch(index).last
      expected_target_ip = pre_iret.fetch(4)
      expected_target_cs = pre_iret.fetch(5)
      unless row.fetch(0) == expected_target_cs &&
             (row.fetch(1) & 0xffff) == expected_target_ip + offsets.fetch(1)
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
