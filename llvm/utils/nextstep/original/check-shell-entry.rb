#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Check the M68k Mach-O executable entry against the original CRT0 symbol.
require 'open3'
require 'optparse'

module NextShellEntryCheck
  class CheckFailure < StandardError; end

  MACH_MAGIC_32_BIG = 0xfeedface
  MACH_HEADER_SIZE_32 = 28
  CPU_TYPE_MC680X0 = 6
  MH_EXECUTE = 2
  LC_UNIXTHREAD = 5
  M68K_THREAD_STATE_REGS = 1
  M68K_THREAD_STATE_REGS_COUNT = 18
  M68K_THREAD_STATE_PC_INDEX = 17

  def self.require_condition(condition, message)
    raise CheckFailure, message unless condition
  end

  def self.read_u32(bytes, offset, label)
    require_condition(offset >= 0 && offset + 4 <= bytes.bytesize,
                      "truncated Mach-O while reading #{label}")
    bytes.byteslice(offset, 4).unpack1('N')
  end

  def self.thread_pc(binary)
    bytes = File.binread(binary)
    require_condition(bytes.bytesize >= MACH_HEADER_SIZE_32,
                      'file is shorter than a 32-bit Mach-O header')
    require_condition(read_u32(bytes, 0, 'magic') == MACH_MAGIC_32_BIG,
                      'file is not a big-endian 32-bit Mach-O executable')
    require_condition(read_u32(bytes, 4, 'CPU type') == CPU_TYPE_MC680X0,
                      'executable is not M68k')
    require_condition(read_u32(bytes, 12, 'file type') == MH_EXECUTE,
                      'Mach-O file is not an executable')

    command_count = read_u32(bytes, 16, 'load-command count')
    command_bytes = read_u32(bytes, 20, 'load-command size')
    commands_start = MACH_HEADER_SIZE_32
    commands_end = commands_start + command_bytes
    require_condition(commands_end <= bytes.bytesize,
                      'load commands extend past end of file')

    thread_commands = []
    offset = commands_start
    command_count.times do
      command = read_u32(bytes, offset, 'load-command type')
      size = read_u32(bytes, offset + 4, 'load-command size')
      require_condition(size >= 8 && offset + size <= commands_end,
                        'invalid Mach-O load-command bounds')
      thread_commands << [offset, size] if command == LC_UNIXTHREAD
      offset += size
    end
    require_condition(offset == commands_end,
                      'load-command sizes do not match the Mach-O header')
    require_condition(thread_commands.length == 1,
                      "expected one LC_UNIXTHREAD, found #{thread_commands.length}")

    thread_offset, thread_size = thread_commands.first
    flavor = read_u32(bytes, thread_offset + 8, 'thread-state flavor')
    count = read_u32(bytes, thread_offset + 12, 'thread-state count')
    require_condition(flavor == M68K_THREAD_STATE_REGS,
                      "unexpected M68k thread-state flavor #{flavor}")
    require_condition(count == M68K_THREAD_STATE_REGS_COUNT,
                      "unexpected M68k thread-state register count #{count}")
    require_condition(thread_size >= 16 + count * 4,
                      'LC_UNIXTHREAD is shorter than its M68k register state')
    read_u32(bytes, thread_offset + 16 + M68K_THREAD_STATE_PC_INDEX * 4,
             'M68k program counter')
  end

  def self.start_address(binary, nm)
    stdout, stderr, status = Open3.capture3(nm, '-nm', binary)
    require_condition(status.success?,
                      "llvm-nm failed: #{stderr.strip.empty? ? stdout.strip : stderr.strip}")
    addresses = stdout.each_line.filter_map do |line|
      match = line.match(/\A\s*([[:xdigit:]]+)\s+\([^)]*\)\s+external\s+start\s*\z/)
      Integer(match[1], 16) if match
    end
    require_condition(addresses.length == 1,
                      "expected one external start symbol, found #{addresses.length}")
    addresses.first
  end

  def self.check!(binary, nm)
    pc = thread_pc(binary)
    start = start_address(binary, nm)
    require_condition(pc == start,
                      format('LC_UNIXTHREAD PC 0x%08x does not point to start (0x%08x)',
                             pc, start))
    puts format('shell entry check passed: LC_UNIXTHREAD PC and start are 0x%08x', pc)
  rescue CheckFailure => error
    abort "shell entry check failed: #{error.message}"
  end
end

options = {}
OptionParser.new do |parser|
  parser.banner = 'Usage: check-shell-entry.rb --binary PATH --nm PATH'
  parser.on('--binary PATH') { |value| options[:binary] = value }
  parser.on('--nm PATH') { |value| options[:nm] = value }
end.parse!

unless options[:binary] && options[:nm]
  warn 'missing required --binary or --nm argument'
  exit 2
end
unless File.file?(options[:binary]) && File.file?(options[:nm])
  warn 'binary and llvm-nm must be existing files'
  exit 2
end

NextShellEntryCheck.check!(options[:binary], options[:nm])
