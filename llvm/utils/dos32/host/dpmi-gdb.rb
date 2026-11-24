#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# frozen_string_literal: true

require 'socket'

abort 'Usage: dpmi-gdb.rb QEMU_GDB_SOCKET LINEAR_BASE' unless ARGV.length == 2
base = Integer(ARGV.fetch(1), 0)
abort 'Expected a 32-bit linear base' unless (0..0xffffffff).cover?(base)
qemu = UNIXSocket.new(ARGV.fetch(0))
STDIN.binmode
STDOUT.binmode
STDOUT.sync = true

# The i386 stub reports offset registers, but its memory and breakpoint
# requests use linear addresses. Leave registers and packet framing intact.
def translate(packet, base)
  address = /\A(?:[mMX]|[Zz][0-4],)([[:xdigit:]]+),/n.match(packet)
  return packet unless address

  linear = base + address[1].to_i(16)
  abort 'DPMI debug address exceeds the linear address space' if linear > 0xffffffff
  packet[address.begin(1)...address.end(1)] = linear.to_s(16)
  packet
end

pending = ''.b
loop do
  readable, = IO.select([STDIN, qemu])
  if readable.include?(qemu)
    bytes = qemu.readpartial(4096)
    STDOUT.write(bytes)
  end
  next unless readable.include?(STDIN)

  pending << STDIN.readpartial(4096)
  until pending.empty?
    unless pending.start_with?('$')
      # Acknowledgements and the asynchronous interrupt byte are unframed.
      qemu.write(pending.slice!(0))
      next
    end

    delimiter = pending.index('#', 1)
    break unless delimiter && pending.bytesize >= delimiter + 3

    frame = pending.slice!(0, delimiter + 3)
    packet = frame.byteslice(1, delimiter - 1)
    # Let the stub handle a malformed checksum rather than repairing it.
    unless (packet.bytes.sum & 0xff) == frame.byteslice(delimiter + 1, 2).to_i(16)
      qemu.write(frame)
      next
    end
    packet = translate(packet, base)
    qemu.write("$#{packet}#%02x" % (packet.bytes.sum & 0xff))
  end
rescue EOFError, Errno::EPIPE
  break
end
