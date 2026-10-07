#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# A layout gate for the original standalone loader, not boot acceptance.
require 'json'
require 'open3'
require 'optparse'

module NeXTPreload
  module_function

  def require_layout(condition, message)
    raise ArgumentError, message unless condition
  end

  def words(bytes, offset, count)
    part = bytes.byteslice(offset, count * 4)
    require_layout(part && part.bytesize == count * 4, 'truncated Mach-O record')
    part.unpack('N*')
  end

  def parse_macho(bytes)
    magic, cpu, subtype, type, count, size, flags = words(bytes, 0, 7)
    require_layout(magic == 0xfeedface && cpu == 6 && subtype == 2,
                   'expected big-endian M68040 Mach-O')
    require_layout(type == 5, 'expected MH_PRELOAD; an ordinary executable is not firmware')
    require_layout((flags & 4).zero?, 'dyld-linked firmware is unsupported')
    limit = 28 + size
    require_layout(limit <= bytes.bytesize && count >= 2 && count <= size / 8,
                   'invalid load command extent/count')
    offset = 28
    commands = []
    segments = []
    count.times do
      require_layout(offset + 8 <= limit, 'truncated load command')
      command, length = words(bytes, offset, 2)
      require_layout(length >= 8 && length % 4 == 0 && offset + length <= limit,
                     'invalid load command size')
      if command == 1
        require_layout(length >= 56, 'truncated segment command')
        vmaddr, vmsize, fileoff, filesize, _maxprot, _initprot, nsects = words(bytes, offset + 24, 7)
        require_layout(length == 56 + 68 * nsects, 'invalid segment section count')
        require_layout(filesize <= vmsize && fileoff + filesize <= bytes.bytesize &&
                       vmaddr + vmsize <= 0x100000000, 'invalid segment extent')
        segments << {name: bytes.byteslice(offset + 8, 16).split("\0").first,
                     address: vmaddr, size: vmsize, file_offset: fileoff,
                     file_size: filesize, section_count: nsects}
      end
      commands << {command: command, offset: offset, size: length}
      offset += length
    end
    require_layout(offset == limit, 'load command size/count mismatch')
    {cpu: cpu, subtype: subtype, file_type: type, flags: flags,
     commands: commands, segments: segments, commands_end: limit}
  end

  def validate(bytes, address:, entry: nil)
    macho = parse_macho(bytes)
    segments = macho.fetch(:segments)
    require_layout(macho.fetch(:commands).first(2).all? { |command| command[:command] == 1 } &&
                   segments.length >= 2, 'MH_PRELOAD has no text/data segments first')
    text, data = segments.first(2)
    limit = macho.fetch(:commands_end)
    require_layout(text[:name] == '__TEXT' && data[:name] == '__DATA',
                   'standalone loader requires __TEXT and __DATA as the first two commands')
    require_layout(text[:address] == address, 'wrong fixed __TEXT load address')
    require_layout(text[:file_size] > 0 && text[:file_offset] >= limit,
                   'preload headers must not be mapped into text')
    require_layout(text[:file_offset] <= 1024,
                   'payload must begin within the original loader initial 1024-byte read')
    require_layout(text[:size] == text[:file_size],
                   'text zero fill must not overlap contiguous data')
    require_layout(data[:file_offset] == text[:file_offset] + text[:file_size] &&
                   data[:address] == text[:address] + text[:file_size],
                   'standalone loader requires contiguous text/data payload')
    payload_bytes = text[:file_size] + data[:file_size]
    initial_payload_bytes = [1024, bytes.bytesize].min - text[:file_offset]
    require_layout(initial_payload_bytes >= 0 && payload_bytes > initial_payload_bytes,
                   'payload must cover the initial buffered copy and leave a positive second read')
    require_layout(entry.nil? || entry == text[:address],
                   'entry symbol must be the first loaded instruction')
    {file_type: 'MH_PRELOAD', load_address: address, entry: entry,
     payload_bytes: payload_bytes,
     guest_execution: 'not checked'}
  end

  def entry_address(output, name)
    matches = output.lines.map(&:split).select { |fields| fields.first == name }
    require_layout(matches.length == 1 && matches.first[1] == 'T' &&
                   matches.first[2]&.match?(/\A[0-9a-fA-F]+\z/),
                   'entry must be a unique defined text symbol')
    Integer(matches.first[2], 16)
  end

  def run(arguments)
    options = {}
    OptionParser.new do |parser|
      parser.on('--input PATH') { |v| options[:input] = v }
      parser.on('--text-address VALUE') { |v| options[:address] = Integer(v, 0) }
      parser.on('--entry SYMBOL') { |v| options[:entry] = v }
      parser.on('--nm PATH') { |v| options[:nm] = v }
    end.parse!(arguments)
    require_layout(arguments.empty? && options[:input] && options[:address],
                   '--input and --text-address are required')
    entry = nil
    if options[:entry]
      require_layout(options[:nm], '--entry requires --nm')
      stdout, stderr, status = Open3.capture3(options[:nm], '--defined-only',
                                             '--format=posix', options[:input])
      require_layout(status.success?, "entry inspection failed: #{stderr}")
      entry = entry_address(stdout, options[:entry])
    end
    puts JSON.pretty_generate(validate(File.binread(options[:input]),
                                       address: options[:address], entry: entry))
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    NeXTPreload.run(ARGV)
  rescue ArgumentError, SystemCallError => error
    warn "invalid NeXT preload: #{error.message}"
    exit 1
  end
end
