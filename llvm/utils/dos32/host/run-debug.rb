#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'json'
require 'open3'
require 'rbconfig'
require 'shellwords'
require 'socket'

abort 'Usage: run-debug.rb QMP_SOCKET QEMU_GDB_SOCKET ELF LLVM_NM [GDB_ARGS...]' if ARGV.length < 4
qmp_path, gdb_path, elf, nm, *gdb_args = ARGV
symbols, status = Open3.capture2e(nm, elf)
abort symbols unless status.success?
gate = symbols.lines.find { |line| line.end_with?(" T __dos32_debug_gate\n") }
abort 'ELF file is missing the DOS32 debug startup symbol' unless gate
gate_offset = gate.split.first.to_i(16)

def request(qmp, command, arguments = {})
  qmp.write(JSON.generate('execute' => command, 'arguments' => arguments) + "\r\n")
  while (line = qmp.gets)
    reply = JSON.parse(line)
    abort reply.fetch('error').inspect if reply.key?('error')
    return reply.fetch('return') if reply.key?('return')
  end
  abort "QMP disconnected during #{command}"
end

base = nil
UNIXSocket.open(qmp_path) do |qmp|
  abort 'Missing QMP greeting' unless qmp.gets
  request(qmp, 'qmp_capabilities')
  loop do
    registers = request(qmp, 'human-monitor-command', 'command-line' => 'info registers')
    eip = /\bEIP=([[:xdigit:]]+)/i.match(registers)
    segments = registers.scan(/^\s*(CS|DS|SS)\s*=[[:xdigit:]]+\s+([[:xdigit:]]+)\s+(.+)$/i)
    bases = segments.map { |_, address, _| address.to_i(16) }.uniq
    code = segments.find { |segment, _, _| segment == 'CS' }
    if eip && eip[1].to_i(16) == gate_offset && code && code[2].include?('CS32') &&
       segments.size == 3 && bases.size == 1 && bases.first.positive?
      base = bases.first
      request(qmp, 'stop')
      break
    end
    sleep 0.1
  end
end

puts format('DOS32 DPMI segment base 0x%08x', base)
STDOUT.flush
relay = File.join(__dir__, 'dpmi-gdb.rb')
pipe = Shellwords.join([RbConfig.ruby, relay, gdb_path, format('0x%x', base)])
exec('gdb', '-nx', '-ex', "target remote | #{pipe}",
     '-ex', 'set $pc = (unsigned)&__dos32_debug_resume', *gdb_args, elf)
