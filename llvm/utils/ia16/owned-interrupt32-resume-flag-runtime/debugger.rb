#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'json'
require 'open3'

module OwnedInterrupt32ResumeFlagDebugger
  RF = 0x10000

  def self.capture(gdb, socket, release_linear, client_ss_base, entry_points,
                   return_points, output)
    raise 'Unsupported debugger socket path' if socket.match?(/\s/)

    script = File.join(output, 'resume-flag-oracle.gdb')
    commands = [
      'set confirm off',
      'set pagination off',
      'set architecture i386',
      "target remote #{socket}"
    ]
    # QEMU matches breakpoints in linear space but reports segmented EIP.
    # Collect each event explicitly without GDB breakpoint command lists.
    capture_frame = lambda do |kind, name, address|
      commands.concat([format('hbreak *0x%x', address), 'continue', 'delete $bpnum'])
      commands << format('set $rf_frame_address = (0x%08x + (unsigned int)$esp + 8) & 0xffffffff',
                         client_ss_base)
      commands << format('printf "RF_%s %s %%08x %%08x\\n", (unsigned int)$esp, *(unsigned int *)$rf_frame_address',
                         kind, name)
      if kind == 'ENTRY' && name == 'preserve'
        commands << 'set *(unsigned int *)$rf_frame_address = *(unsigned int *)$rf_frame_address | 0x10000'
        commands << 'printf "RF_SEEDED preserve %08x\\n", *(unsigned int *)$rf_frame_address'
      end
    end
    entries = entry_points.to_h
    returns = return_points.to_h
    commands << format('set *(unsigned char *)0x%x = 1', release_linear)
    %w[int31 int32 preserve].each do |name|
      capture_frame.call('ENTRY', name, entries.fetch(name))
      capture_frame.call('RETURN', name, returns.fetch(name))
    end
    commands.concat(['monitor quit', 'quit'])
    File.write(script, commands.join("\n") + "\n")

    text, status = Open3.capture2e(gdb, '--batch', '-nx', '-x', script)
    File.write(File.join(output, 'resume-flag-oracle.log'), text)
    frames = text.lines.filter_map do |line|
      match = line.match(/^RF_(ENTRY|RETURN) (\S+) ([0-9a-f]{8}) ([0-9a-f]{8})$/i)
      next unless match

      { kind: match[1].downcase, entry: match[2], esp: match[3].to_i(16),
        eflags: match[4].to_i(16) }
    end
    seeded = text.lines.filter_map do |line|
      match = line.match(/^RF_SEEDED (\S+) ([0-9a-f]{8})$/i)
      { entry: match[1], eflags: match[2].to_i(16) } if match
    end

    expected_disconnect = text.match?(/Remote communication error.*(?:closed|disconnected)/i) ||
                          text.match?(/Remote connection closed/i)
    raise 'GDB did not collect the complete RF return trace' unless
      (status.success? || expected_disconnect) && frames.length == 6 &&
      seeded.length == 1

    entry = frames.select { |frame| frame[:kind] == 'entry' }
    returned = frames.select { |frame| frame[:kind] == 'return' }
    raise 'Expected three handler entries and three IRET observations' unless
      entry.length == 3 && returned.length == 3

    by_name = lambda do |rows, name|
      rows.select { |row| row[:entry] == name }
    end
    %w[int31 int32 preserve].each do |name|
      raise "Expected one #{name} entry and return" unless
        by_name.call(entry, name).length == 1 &&
        by_name.call(returned, name).length == 1
    end

    int31_in = by_name.call(entry, 'int31').first[:eflags]
    int31_out = by_name.call(returned, 'int31').first[:eflags]
    int32_in = by_name.call(entry, 'int32').first[:eflags]
    int32_out = by_name.call(returned, 'int32').first[:eflags]
    preserve_in = by_name.call(entry, 'preserve').first[:eflags]
    preserve_out = by_name.call(returned, 'preserve').first[:eflags]
    raise 'Opted-in gate did not set RF from an initially clear frame' unless
      (int31_in & RF).zero? && (int31_out & RF) != 0
    raise 'Default gate changed RF from its initially clear frame' unless
      (int32_in & RF).zero? && (int32_out & RF).zero?
    raise 'GDB did not seed RF in the preservation case' unless
      (preserve_in & RF).zero? && (seeded.first[:eflags] & RF) != 0
    raise 'Opt-in cleared a pre-existing RF bit' unless
      (preserve_out & RF) != 0

    { frames: frames, seeded: seeded,
      assertions: [
        'the opted-in no-error gate sets RF from a clear incoming frame',
        'the unmarked #374 gate cannot set RF from its edited state record',
        'the opt-in preserves an incoming RF bit when C clears staged RF'
      ] }
  end
end
