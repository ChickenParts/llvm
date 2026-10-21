#!/usr/bin/env ruby
require 'minitest/autorun'
require 'socket'
require 'thread'
require_relative 'boot-peer'

class LegacyNextBootPeerTest < Minitest::Test
  SERVER_IP = '128.135.11.1'
  CLIENT_IP = '128.135.11.2'
  SERVER_MAC_TEXT = '02:4e:58:54:00:01'
  CLIENT_MAC_TEXT = '02:00:00:12:34:56'
  SERVER_MAC = [0x02, 0x4e, 0x58, 0x54, 0x00, 0x01].pack('C*')
  CLIENT_MAC = [0x02, 0x00, 0x00, 0x12, 0x34, 0x56].pack('C*')
  ROM_MAC = [0x00, 0x00, 0x0f, 0x00, 0xf3, 0x02].pack('C*')
  BROADCAST_MAC = "\xff".b * 6
  CLIENT_PORT = 30_411
  XID = "\x6a\x9b\x34\x12".b
  SECOND_XID = "\x00\x00\x03\x1f".b
  ROM_SECOND_XID = "\x00\x00\x02\x45".b

  def setup
    @image = valid_preload('I'.b * 1000)
    @peer = LegacyNextBootPeer::Protocol.new(image: @image, filename: 'boot82',
                                              server_ip: SERVER_IP, client_ip: CLIENT_IP,
                                              server_mac: SERVER_MAC_TEXT)
  end

  def test_qemu_tcp_frame_prefix_is_big_endian_and_preserves_packet_bytes
    local, remote = Socket.pair(:UNIX, :STREAM, 0)
    stream = LegacyNextBootPeer::FrameStream.new(local)
    frame = ("\x01\x02\x03".b * 31)
    remote.write([frame.bytesize].pack('N') + frame)
    assert_equal frame, stream.read_frame

    stream.write_frame(frame)
    assert_equal [frame.bytesize].pack('N') + frame, remote.read(4 + frame.bytesize)
  ensure
    local&.close
    remote&.close
  end

  def test_tcp_frame_stream_reads_and_writes_real_socket_frames
    server = TCPServer.new('127.0.0.1', 0)
    client = TCPSocket.new('127.0.0.1', server.addr[1])
    remote = server.accept
    stream = LegacyNextBootPeer::FrameStream.new(client)
    frame = ("\x01\x02\x03".b * 31)

    remote.write([frame.bytesize].pack('N') + frame)
    assert_equal frame, stream.read_frame
    stream.write_frame(frame)
    assert_equal [frame.bytesize].pack('N') + frame, remote.read(4 + frame.bytesize)
  ensure
    client&.close
    remote&.close
    server&.close
  end

  def test_tcp_frame_stream_treats_reset_at_frame_boundary_as_clean_eof
    server = TCPServer.new('127.0.0.1', 0)
    client = TCPSocket.new('127.0.0.1', server.addr[1])
    remote = server.accept
    remote.setsockopt(Socket::SOL_SOCKET, Socket::SO_LINGER, [1, 0].pack('ii'))
    remote.close

    assert_nil LegacyNextBootPeer::FrameStream.new(client).read_frame
  ensure
    client&.close
    remote&.close
    server&.close
  end

  def test_tcp_frame_stream_rejects_reset_after_partial_frame_prefix
    server = TCPServer.new('127.0.0.1', 0)
    client = TCPSocket.new('127.0.0.1', server.addr[1])
    remote = server.accept
    read_signal = Queue.new
    observed_socket = Object.new
    observed_socket.define_singleton_method(:readpartial) do |length|
      chunk = client.readpartial(length)
      read_signal << chunk.bytesize
      chunk
    end
    reader = Thread.new do
      begin
        LegacyNextBootPeer::FrameStream.new(observed_socket).read_frame
      rescue EOFError => error
        error
      end
    end

    remote.write("\0\0".b)
    assert_equal 2, read_signal.pop
    remote.setsockopt(Socket::SOL_SOCKET, Socket::SO_LINGER, [1, 0].pack('ii'))
    remote.close

    assert_instance_of EOFError, reader.value
  ensure
    reader&.kill if reader&.alive?
    client&.close
    remote&.close
    server&.close
  end

  def test_bootp_reply_preserves_xid_and_dynamic_mac_and_returns_legacy_vendor
    request = bootp_request
    reply_frame = @peer.handle_frame(request).fetch(0)
    reply = decode_udp(reply_frame)

    assert_equal CLIENT_MAC, reply[:destination_mac]
    assert_equal SERVER_MAC, reply[:source_mac]
    assert_equal CLIENT_IP, ip_text(reply[:destination_ip])
    assert_equal SERVER_IP, ip_text(reply[:source_ip])
    assert_equal [67, 68], [reply[:source_port], reply[:destination_port]]
    assert_equal 300, reply[:payload].bytesize
    assert_equal 2, reply[:payload].getbyte(0)
    assert_equal XID, reply[:payload].byteslice(4, 4)
    assert_equal CLIENT_MAC, reply[:payload].byteslice(28, 6)
    assert_equal CLIENT_IP, ip_text(reply[:payload].byteslice(16, 4))
    assert_equal SERVER_IP, ip_text(reply[:payload].byteslice(20, 4))
    assert_equal "boot82\0", reply[:payload].byteslice(108, 7)
    assert_equal 'NeXT', reply[:payload].byteslice(236, 4)
    assert_equal [1, 0], reply[:payload].byteslice(240, 2).bytes
    assert_equal 328, reply[:ip_total_length]
    assert_equal 308, reply[:udp_length]
    assert_equal 0, reply[:udp_checksum]
  end

  def test_bad_ipv4_checksum_and_non_next_vendor_are_ignored
    bad_checksum = bootp_request.dup
    bad_checksum.setbyte(24, bad_checksum.getbyte(24) ^ 0x01)
    assert_empty @peer.handle_frame(bad_checksum)

    non_next = bootp_request(vendor: 'DHCP')
    assert_empty @peer.handle_frame(non_next)
  end

  def test_zero_vendor_request_selects_and_transfers_configured_second_stage
    second_image = valid_preload('S'.b * 900, cpu_subtype: 1)
    peer = protocol(@image, second_stage_image: second_image,
                    second_stage_filename: 'sdmach')
    peer.handle_frame(bootp_request)
    first_data = peer.handle_frame(rrq_frame).fetch(0)
    complete_transfer(peer, first_data)

    request = bootp_request(vendor: :zero, file: 'boot82', xid: SECOND_XID)
    reply = decode_udp(peer.handle_frame(request).fetch(0))
    assert_equal SECOND_XID, reply[:payload].byteslice(4, 4)
    assert_equal "sdmach\0", reply[:payload].byteslice(108, 7)

    second_data = peer.handle_frame(rrq_frame(filename: 'sdmach')).fetch(0)
    received, blocks = complete_transfer(peer, second_data)
    assert_equal [[1, 512], [2, second_image.bytesize - 512]], blocks
    assert_equal second_image, received
    assert_includes peer.pop_events.join("\n"), 'stage=second'
  end

  def test_two_megabyte_second_stage_preserves_payload_and_empty_eof
    second_image = valid_preload('K'.b * (2 * 1024 * 1024))
    peer = protocol(@image, second_stage_image: second_image,
                    second_stage_filename: 'sdmach')
    peer.handle_frame(bootp_request)
    complete_transfer(peer, peer.handle_frame(rrq_frame).fetch(0))
    peer.handle_frame(bootp_request(vendor: :zero, file: 'boot82', xid: SECOND_XID))
    first = peer.handle_frame(rrq_frame(filename: 'sdmach')).fetch(0)
    received, blocks = complete_transfer(peer, first)
    assert_equal second_image, received
    assert_equal [4097, 0], blocks.last
    assert_equal (1..4097).to_a, blocks.map(&:first)
  end

  def test_larger_second_stage_does_not_widen_first_stage_or_remove_bounds
    oversized_second = valid_preload('K'.b * (2 * 1024 * 1024 + 1))
    assert_raises(ArgumentError) do
      protocol(@image, second_stage_image: oversized_second,
               second_stage_filename: 'sdmach')
    end
    assert_raises(ArgumentError) do
      protocol(valid_preload('B'.b * (1024 * 1024 + 1)))
    end
  end

  def test_second_stage_requires_explicit_selection_loadable_first_stage_and_matching_request
    assert_empty @peer.handle_frame(bootp_request(vendor: :zero, file: 'boot82'))

    second_image = valid_preload('S'.b * 900, cpu_subtype: 1)
    peer = protocol(@image, second_stage_image: second_image,
                    second_stage_filename: 'sdmach')
    peer.handle_frame(bootp_request)
    assert_empty peer.handle_frame(bootp_request(vendor: :zero, file: 'boot82'))

    first_data = peer.handle_frame(rrq_frame).fetch(0)
    complete_transfer(peer, first_data)
    assert_empty peer.handle_frame(bootp_request(vendor: :zero, file: 'other'))
  end

  def test_second_stage_can_start_after_loader_segments_before_tftp_eof
    boot_image = loader_preload
    second_image = valid_preload('S'.b * 900, cpu_subtype: 1)
    peer = protocol(boot_image, second_stage_image: second_image,
                    second_stage_filename: 'sdmach')
    peer.handle_frame(bootp_request(client_mac: ROM_MAC))
    data = peer.handle_frame(rrq_frame(client_mac: ROM_MAC)).fetch(0)
    captured_request = captured_rom_empty_file_request
    captured_packet = decode_udp(captured_request)
    assert_equal ROM_MAC, captured_packet[:source_mac]
    assert_equal ROM_SECOND_XID, captured_packet[:payload].byteslice(4, 4)
    assert captured_packet[:payload].byteslice(108, 128).bytes.all?(&:zero?)
    assert captured_packet[:payload].byteslice(236, 64).bytes.all?(&:zero?)

    178.times do |index|
      packet = decode_udp(data)
      block = index + 1
      assert_equal block, packet[:payload].byteslice(2, 2).unpack1('n')
      pending = peer.handle_frame(ack_frame(block, server_port: packet[:source_port],
                                             client_mac: ROM_MAC))
      if block == 177
        assert_empty peer.handle_frame(captured_request)
      end
      data = pending.fetch(0)
    end

    assert_equal 179, decode_udp(data)[:payload].byteslice(2, 2).unpack1('n')
    reply = decode_udp(peer.handle_frame(captured_request).fetch(0))
    assert_equal ROM_SECOND_XID, reply[:payload].byteslice(4, 4)
    assert_equal "sdmach\0", reply[:payload].byteslice(108, 7)
    retry_reply = decode_udp(peer.handle_frame(captured_request).fetch(0))
    assert_equal ROM_SECOND_XID, retry_reply[:payload].byteslice(4, 4)
    assert_equal "sdmach\0", retry_reply[:payload].byteslice(108, 7)
    first_stage_retry = bootp_request(vendor: :zero, file: 'boot82', xid: SECOND_XID,
                                      client_mac: ROM_MAC)
    first_stage_retry_reply = decode_udp(peer.handle_frame(first_stage_retry).fetch(0))
    assert_equal SECOND_XID, first_stage_retry_reply[:payload].byteslice(4, 4)
    assert_equal "sdmach\0", first_stage_retry_reply[:payload].byteslice(108, 7)
    assert_empty peer.handle_frame(ack_frame(179, client_mac: ROM_MAC))

    follow_up = bootp_request(vendor: :zero, file: 'sdmach', xid: SECOND_XID,
                              client_mac: ROM_MAC)
    follow_up_reply = decode_udp(peer.handle_frame(follow_up).fetch(0))
    assert_equal SECOND_XID, follow_up_reply[:payload].byteslice(4, 4)
    assert_equal "sdmach\0", follow_up_reply[:payload].byteslice(108, 7)
    retry_after_confirmation = decode_udp(peer.handle_frame(captured_request).fetch(0))
    assert_equal ROM_SECOND_XID, retry_after_confirmation[:payload].byteslice(4, 4)
    assert_equal "sdmach\0", retry_after_confirmation[:payload].byteslice(108, 7)

    wrong_mac = bootp_request(vendor: :zero, file: '', xid: SECOND_XID)
    wrong_name = bootp_request(vendor: :zero, file: 'other', xid: SECOND_XID,
                               client_mac: ROM_MAC)
    assert_empty peer.handle_frame(wrong_mac)
    assert_empty peer.handle_frame(wrong_name)

    second_data = peer.handle_frame(rrq_frame(filename: 'sdmach', client_mac: ROM_MAC)).fetch(0)
    assert_equal second_image.byteslice(0, 512), decode_udp(second_data)[:payload].byteslice(4..)
  end

  def test_only_structurally_valid_m68040_preload_layout_is_accepted
    assert_raises(ArgumentError) do
      LegacyNextBootPeer::Protocol.new(image: 'not a Mach-O image'.b.ljust(28, "\0"), filename: 'boot82')
    end

    malformed = @image.dup
    malformed[36, 8] = [0, 0].pack('N2')
    assert_raises(ArgumentError) do
      LegacyNextBootPeer::Protocol.new(image: malformed, filename: 'boot82')
    end

    truncated = @image.byteslice(0, 80)
    assert_raises(ArgumentError) do
      LegacyNextBootPeer::Protocol.new(image: truncated, filename: 'boot82')
    end
  end

  def test_tftp_stream_uses_512_byte_blocks_and_acknowledges_short_eof
    image = valid_preload(('A'.b * 512) + ('B'.b * 512) + 'tail'.b)
    peer = protocol(image)
    peer.handle_frame(bootp_request)
    request = rrq_frame
    first = peer.handle_frame(request).fetch(0)
    assert_equal first, peer.handle_frame(request).fetch(0), 'duplicate RRQ retransmits the outstanding block'

    received = ''.b
    blocks = []
    current = first
    loop do
      packet = decode_udp(current)
      opcode, number = packet[:payload].byteslice(0, 4).unpack('n2')
      assert_equal 3, opcode
      assert_equal 0, packet[:udp_checksum]
      blocks << [number, packet[:payload].bytesize - 4]
      received << packet[:payload].byteslice(4..)

      ack = ack_frame(number, server_port: packet[:source_port])
      next_frames = peer.handle_frame(ack)
      if packet[:payload].bytesize - 4 < 512
        assert_empty next_frames
        break
      end
      current = next_frames.fetch(0)
    end

    assert_equal [[1, 512], [2, 512], [3, 4]], blocks
    assert_equal image, received
    assert_includes peer.pop_events.join("\n"), "TFTP complete bytes=#{image.bytesize}"
  end

  def test_duplicate_ack_retransmits_pending_block_and_exact_multiple_has_empty_eof
    image = valid_preload('Z'.b * 512)
    peer = protocol(image)
    peer.handle_frame(bootp_request)
    data1 = peer.handle_frame(rrq_frame).fetch(0)
    ack1 = ack_frame(1, server_port: decode_udp(data1)[:source_port])
    data2 = peer.handle_frame(ack1).fetch(0)
    assert_equal 512, decode_udp(data1)[:payload].bytesize - 4
    assert_equal 0, decode_udp(data2)[:payload].bytesize - 4
    assert_equal data2, peer.handle_frame(ack1).fetch(0), 'duplicate ACK retransmits the empty final block'
    assert_empty peer.handle_frame(ack_frame(2, server_port: decode_udp(data2)[:source_port]))
    assert_includes peer.pop_events.join("\n"), 'TFTP complete bytes=512'
  end

  private

  def protocol(image, second_stage_image: nil, second_stage_filename: nil)
    options = {image: image, filename: 'boot82', server_ip: SERVER_IP,
               client_ip: CLIENT_IP, server_mac: SERVER_MAC_TEXT}
    options[:second_stage_image] = second_stage_image if second_stage_image
    options[:second_stage_filename] = second_stage_filename if second_stage_filename
    LegacyNextBootPeer::Protocol.new(**options)
  end

  def bootp_request(vendor: 'NeXT', file: 'boot', xid: XID, client_mac: CLIENT_MAC)
    bootp = "\0".b * 300
    bootp[0, 4] = [1, 1, 6, 0].pack('C*')
    bootp[4, 4] = xid
    bootp[28, 6] = client_mac
    bootp[108, 128] = (file.b + "\0").ljust(128, "\0")
    bootp[236, 64] = if vendor == :zero
                       "\0".b * 64
                     else
                       (vendor.b + [1, 0].pack('C*')).ljust(64, "\0")
                     end
    ipv4_frame(destination_mac: BROADCAST_MAC, source_mac: client_mac,
               source_ip: '0.0.0.0', destination_ip: '255.255.255.255',
               source_port: 68, destination_port: 67, payload: bootp)
  end

  def rrq_frame(filename: 'boot82', client_mac: CLIENT_MAC)
    payload = "\0\x01".b + filename.b + "\0octet\0".b
    ipv4_frame(destination_mac: SERVER_MAC, source_mac: client_mac,
               source_ip: CLIENT_IP, destination_ip: SERVER_IP,
               source_port: CLIENT_PORT, destination_port: 69, payload: payload)
  end

  def ack_frame(number, server_port: LegacyNextBootPeer::TFTP_SERVER_PORT, client_mac: CLIENT_MAC)
    ipv4_frame(destination_mac: SERVER_MAC, source_mac: client_mac,
               source_ip: CLIENT_IP, destination_ip: SERVER_IP,
               source_port: CLIENT_PORT, destination_port: server_port,
               payload: [4, number].pack('n2'))
  end

  def ipv4_frame(destination_mac:, source_mac:, source_ip:, destination_ip:,
                 source_port:, destination_port:, payload:)
    source = IPAddr.new(source_ip).hton.b
    destination = IPAddr.new(destination_ip).hton.b
    udp_length = 8 + payload.bytesize
    udp = [source_port, destination_port, udp_length, 0].pack('n4') + payload
    total_length = 20 + udp.bytesize
    ip = [0x45, 0, total_length, 0x2314, 0x4000, 64, 17, 0].pack('CCnnnCCn') + source + destination
    ip[10, 2] = [ones_complement(ip)].pack('n')
    destination_mac + source_mac + [0x0800].pack('n') + ip + udp
  end

  def decode_udp(frame)
    destination_mac = frame.byteslice(0, 6)
    source_mac = frame.byteslice(6, 6)
    assert_equal 0x0800, frame.byteslice(12, 2).unpack1('n')
    ip = frame.byteslice(14, 20)
    fields = ip.unpack('CCnnnCCnN2')
    total_length = fields[2]
    assert_equal 4, fields[0] >> 4
    assert_equal 5, fields[0] & 0x0f
    assert_equal total_length, frame.bytesize - 14
    assert_equal 0, ones_complement(ip)
    source_ip = [fields[8]].pack('N')
    destination_ip = [fields[9]].pack('N')
    udp = frame.byteslice(34, total_length - 20)
    source_port, destination_port, udp_length, udp_checksum = udp.byteslice(0, 8).unpack('n4')
    assert_equal udp_length, udp.bytesize
    {destination_mac: destination_mac, source_mac: source_mac,
     source_ip: source_ip, destination_ip: destination_ip,
     source_port: source_port, destination_port: destination_port,
     udp_checksum: udp_checksum, udp_length: udp_length,
     ip_total_length: total_length, ip_checksum: fields[7], payload: udp.byteslice(8..)}
  end

  def ones_complement(bytes)
    data = bytes.dup
    data << "\0" if data.bytesize.odd?
    sum = data.unpack('n*').sum
    sum = (sum & 0xffff) + (sum >> 16) while sum > 0xffff
    (~sum) & 0xffff
  end

  def ip_text(bytes)
    IPAddr.new_ntoh(bytes).to_s
  end

  def captured_rom_empty_file_request
    hex = File.read(File.join(__dir__, 'testdata/rom-second-stage-empty-file.hex'))
              .delete(" \t\r\n")
    [hex].pack('H*')
  end

  def complete_transfer(peer, first_data)
    received = ''.b
    blocks = []
    current = first_data
    loop do
      packet = decode_udp(current)
      opcode, number = packet[:payload].byteslice(0, 4).unpack('n2')
      assert_equal 3, opcode
      data = packet[:payload].byteslice(4..)
      blocks << [number, data.bytesize]
      received << data
      pending = peer.handle_frame(ack_frame(number, server_port: packet[:source_port]))
      if data.bytesize < 512
        assert_empty pending
        break
      end
      current = pending.fetch(0)
    end
    [received, blocks]
  end

  def valid_preload(bytes, cpu_subtype: 2)
    bytes = bytes.dup.b
    raise ArgumentError, 'fixture payload must fit two segment commands' unless bytes.bytesize > 204

    text_size = 64
    data_size = bytes.bytesize - 140 - text_size
    segment = lambda do |name, address, size, file_offset|
      [1, 56].pack('N2') + name.b.ljust(16, "\0".b) +
        [address, size, file_offset, size, 7, 7, 0, 0].pack('N8')
    end
    header = [0xfeedface, 6, cpu_subtype, 5, 2, 112, 0].pack('N7')
    header + segment.call('__TEXT', 0x04380000, text_size, 140) +
      segment.call('__DATA', 0x04380000 + text_size, data_size, 140 + text_size) +
      bytes.byteslice(140..)
  end

  def loader_preload
    image = "\0".b * 100_596
    segment = lambda do |name, address, vm_size, file_offset, file_size, section_count|
      length = 56 + 68 * section_count
      [1, length].pack('N2') + name.b.ljust(16, "\0".b) +
        [address, vm_size, file_offset, file_size, 7, 7, section_count, 0].pack('N8') +
        ("\0".b * (68 * section_count))
    end
    commands = [
      segment.call('__TEXT', 0x04380000, 81_920, 680, 81_920, 2),
      segment.call('__DATA', 0x04394000, 294_912, 82_600, 8_192, 3),
      segment.call('__LINKEDIT', 0x043d8000, 9_804, 90_792, 9_804, 0),
      [2, 24].pack('N2') + ("\0".b * 16),
      [5, 88].pack('N2') + ("\0".b * 80)
    ].join
    raise 'fixture load commands must match the original boot layout' unless commands.bytesize == 620

    image[0, 648] = [0xfeedface, 6, 2, 5, 5, 620, 1].pack('N7') + commands
    image[680, 81_920] = 'T'.b * 81_920
    image[82_600, 8_192] = 'D'.b * 8_192
    image[90_792, 9_804] = 'L'.b * 9_804
    image
  end
end
