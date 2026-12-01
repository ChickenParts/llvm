# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'open3'

module ReflectionDebugger
  GPRS = %w[eax ebx ecx edx esi edi ebp].freeze

  def self.offsets(objdump, directory)
    map = File.read(File.join(directory, 'REFLECT.COM.map'))
    symbols = %w[first second oracle_release].to_h do |name|
      address = map[/^\s*([0-9a-f]+)\s+\S+\s+\S+\s+\d+\s+#{name}$/i, 1]
      raise "Link map lacks #{name}" unless address
      [name, Integer(address, 16)]
    end
    dump, status = Open3.capture2e(objdump, '-d', '--mattr=+16bit-mode',
                                  File.join(directory, 'reflect.o'))
    raise "Disassembly failed: #{dump}" unless status.success?
    File.write(File.join(directory, 'reflect.dis'), dump)
    returns = %w[first second].map do |name|
      start = /^\s*([0-9a-f]+) <#{name}>:\s*$/i.match(dump)
      raise "Disassembly lacks #{name}" unless start
      body = start.post_match.split(/^\s*[0-9a-f]+ <[^>]+>:/i, 2).first
      iret = body[/^\s*([0-9a-f]+):[^\n]*\biretw\b/i, 1]
      raise "Disassembly lacks #{name}'s IRET" unless iret
      symbols.fetch(name) + Integer(iret, 16) - Integer(start[1], 16)
    end
    [symbols.fetch('first'), symbols.fetch('second'), *returns,
     symbols.fetch('oracle_release')]
  end

  def self.observe(socket, offsets, cs, directory)
    addresses = offsets.map { |offset| (cs << 4) + offset }
    addresses, release = addresses.take(4), addresses.last
    names = GPRS + %w[ds es fs gs ss eflags]
    expression = names.map { |name| "$#{name}" }.join(', ')
    registers = ' %08x' * names.size
    commands = ['set confirm off', 'set pagination off', 'set architecture i386',
                "target remote #{socket}"]
    commands.concat(addresses.map { |address| "hbreak *0x#{address.to_s(16)}" })
    commands << "set {unsigned short}0x#{release.to_s(16)} = 1"
    4.times do |index|
      entry = index % 2 + 1
      ret = entry + 2
      commands.concat(['continue', %(printf "ENTRY#{registers}\\n", #{expression}),
                       "disable #{entry}", 'stepi', "enable #{entry}", 'continue'])
      GPRS.each do |name|
        commands << "set $#{name} = ((unsigned int)$#{name}) ^ 0xa5a50000"
      end
      commands << "set $fs = #{cs + 9}"
      commands << "set $gs = #{cs + 10}"
      commands.concat(["disable #{ret}", 'stepi', "enable #{ret}"])
    end
    commands << 'detach'
    script = File.join(directory, 'oracle.gdb')
    File.write(script, commands.join("\n") + "\n")
    output, status = Open3.capture2e('gdb', '--batch', '-nx', '-x', script)
    File.write(File.join(directory, 'oracle.log'), output)
    raise "Debugger failed; see #{directory}/oracle.log" unless status.success?
    rows = output.lines.grep(/^ENTRY /).map do |line|
      line.split.drop(1).map { |value| Integer(value, 16) }
    end
    raise "Expected four handler entries, observed #{rows.size}" unless rows.size == 4
    rows.each_with_index do |row, index|
      flags = index.even? ? 0x003 : 0x043
      expected = [0x11110011, 0x22220022, 0x33330033, 0x44440044,
                  0x55550055, 0x66660066, 0x77770077,
                  cs + 1, cs + 2, cs + 5, cs + 6, cs + 4]
      unless row.take(12) == expected && row.fetch(12) & 0x0fd7 == flags
        raise "Entry #{index + 1} did not match the full register image"
      end
    end
  end
end
