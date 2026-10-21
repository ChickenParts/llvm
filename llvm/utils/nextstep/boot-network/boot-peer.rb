#!/usr/bin/env ruby
# Local-only NeXT ROM BOOTP/TFTP peer for a QEMU socket netdev.
# This utility reads one explicit MH_PRELOAD image and never writes it.

require 'digest'
require 'ipaddr'
require 'optparse'
require 'socket'

module LegacyNextBootPeer
  LOOPBACK = '127.0.0.1'.freeze
  ETH_IPV4 = 0x0800
  ETH_HEADER = 14
  IP_HEADER = 20
  UDP_HEADER = 8
  BOOTP_BYTES = 300
  BOOTP_VENDOR_OFFSET = 236
  TFTP_BLOCK_BYTES = 512
  TFTP_SERVER_PORT = 49_152
  MAX_FRAME_BYTES = 65_535
  MAX_IMAGE_BYTES = 1024 * 1024
  # O0 source-built kernels exceed this peer's first-stage image budget.
  # 2 MB still requires only 4097 TFTP blocks, including an empty EOF block.
  MAX_SECOND_STAGE_IMAGE_BYTES = 2 * 1024 * 1024

  module_function

  def ipv4_bytes(address)
    parsed = IPAddr.new(address)
    raise ArgumentError, "IPv4 address required: #{address}" unless parsed.ipv4?

    parsed.hton
  end

  def mac_bytes(address)
    pieces = address.split(':')
    raise ArgumentError, "invalid Ethernet address: #{address}" unless pieces.length == 6

    bytes = pieces.map { |piece| Integer(piece, 16) }
    raise ArgumentError, "invalid Ethernet address: #{address}" unless bytes.all? { |byte| byte.between?(0, 255) }
    raise ArgumentError, "server Ethernet address must be unicast" unless (bytes[0] & 1).zero?

    bytes.pack('C*')
  end

  def checksum(bytes)
    data = bytes.dup
    data << "\0" if data.bytesize.odd?
    sum = data.unpack('n*').sum
    sum = (sum & 0xffff) + (sum >> 16) while sum > 0xffff
    (~sum) & 0xffff
  end

  def build_ipv4_udp_frame(destination_mac:, source_mac:, source_ip:, destination_ip:,
                           source_port:, destination_port:, payload:, identification:)
    source_ip = source_ip.bytesize == 4 ? source_ip : ipv4_bytes(source_ip) if source_ip.is_a?(String)
    destination_ip = destination_ip.bytesize == 4 ? destination_ip : ipv4_bytes(destination_ip) if destination_ip.is_a?(String)
    udp_length = UDP_HEADER + payload.bytesize
    udp = [source_port, destination_port, udp_length, 0].pack('n4') + payload
    total_length = IP_HEADER + udp.bytesize
    ip_without_checksum = [0x45, 0, total_length, identification & 0xffff,
                           0x4000, 64, 17, 0].pack('CCnnnCCn') + source_ip + destination_ip
    ip_header = ip_without_checksum.dup
    ip_header[10, 2] = [checksum(ip_header)].pack('n')
    ethernet = destination_mac + source_mac + [ETH_IPV4].pack('n')
    ethernet + ip_header + udp
  end

  def parse_ipv4_udp(frame)
    return nil if frame.bytesize < ETH_HEADER + IP_HEADER + UDP_HEADER

    destination_mac = frame.byteslice(0, 6)
    source_mac = frame.byteslice(6, 6)
    return nil unless frame.byteslice(12, 2).unpack1('n') == ETH_IPV4

    ip_start = ETH_HEADER
    version_ihl, _tos, total_length, _identification, fragment, _ttl, protocol,
      _ip_checksum, source_ip, destination_ip = frame.byteslice(ip_start, IP_HEADER).unpack('CCnnnCCnN2')
    header_length = (version_ihl & 0x0f) * 4
    return nil unless (version_ihl >> 4) == 4 && header_length >= IP_HEADER
    return nil unless total_length >= header_length + UDP_HEADER
    return nil if (fragment & 0x3fff) != 0
    return nil unless protocol == 17
    return nil if ip_start + total_length > frame.bytesize

    ip_header = frame.byteslice(ip_start, header_length)
    return nil unless checksum(ip_header).zero?

    udp_start = ip_start + header_length
    source_port, destination_port, udp_length, udp_checksum =
      frame.byteslice(udp_start, UDP_HEADER).unpack('n4')
    return nil unless udp_length >= UDP_HEADER && udp_length <= total_length - header_length

    payload = frame.byteslice(udp_start + UDP_HEADER, udp_length - UDP_HEADER)
    {destination_mac: destination_mac, source_mac: source_mac,
     source_ip: [source_ip].pack('N'), destination_ip: [destination_ip].pack('N'),
     source_port: source_port, destination_port: destination_port,
     udp_checksum: udp_checksum, payload: payload}
  end

  class FrameStream
    def initialize(socket)
      @socket = socket
    end

    def read_frame
      prefix = read_exact(4, allow_clean_eof: true)
      return nil unless prefix

      length = prefix.unpack1('N')
      raise IOError, "invalid QEMU Ethernet frame length #{length}" unless length.between?(ETH_HEADER, MAX_FRAME_BYTES)

      read_exact(length)
    end

    def write_frame(frame)
      raise ArgumentError, 'invalid Ethernet frame length' unless frame.bytesize.between?(ETH_HEADER, MAX_FRAME_BYTES)

      bytes = [frame.bytesize].pack('N') + frame
      offset = 0
      while offset < bytes.bytesize
        offset += @socket.write(bytes.byteslice(offset, bytes.bytesize - offset))
      end
    end

    private

    def read_exact(length, allow_clean_eof: false)
      result = ''.b
      while result.bytesize < length
        chunk = @socket.readpartial(length - result.bytesize)
        result << chunk
      end
      result
    rescue EOFError
      return nil if allow_clean_eof && result.empty?

      raise EOFError, 'QEMU socket closed inside a frame'
    rescue Errno::ECONNRESET
      return nil if allow_clean_eof && result.empty?

      raise EOFError, 'QEMU socket reset inside a frame'
    end
  end

  class Transfer
    attr_reader :complete, :block_number, :client_port, :acknowledged_bytes

    def initialize(image:, filename:, client_mac:, client_ip:, client_port:,
                   server_mac:, server_ip:, server_port:, identification:)
      @image = image
      @filename = filename
      @client_mac = client_mac
      @client_ip = client_ip
      @client_port = client_port
      @server_mac = server_mac
      @server_ip = server_ip
      @server_port = server_port
      @identification = identification
      @block_number = 1
      @pending_payload = nil
      @pending_frame = nil
      @pending_final = false
      @complete = false
      @acknowledged_bytes = 0
    end

    def first_data
      make_pending_data
    end

    def repeated_request
      @pending_frame
    end

    def acknowledge(number)
      return [] if @complete

      if number == @block_number
        @acknowledged_bytes += @pending_payload.bytesize
        if @pending_final
          @complete = true
          return []
        end

        @block_number = (@block_number + 1) & 0xffff
        return [make_pending_data]
      end

      return [@pending_frame] if number == ((@block_number - 1) & 0xffff)

      []
    end

    private

    def make_pending_data
      offset = (@block_number - 1) * TFTP_BLOCK_BYTES
      @pending_payload = @image.byteslice(offset, TFTP_BLOCK_BYTES) || ''.b
      @pending_final = @pending_payload.bytesize < TFTP_BLOCK_BYTES
      payload = [3, @block_number].pack('n2') + @pending_payload
      @pending_frame = LegacyNextBootPeer.build_ipv4_udp_frame(
        destination_mac: @client_mac, source_mac: @server_mac,
        source_ip: @server_ip, destination_ip: @client_ip,
        source_port: @server_port, destination_port: @client_port,
        payload: payload, identification: @identification.call
      )
    end
  end

  class Protocol
    attr_reader :events

    def initialize(image:, filename:, server_ip: '128.135.11.1', client_ip: '128.135.11.2',
                   server_mac: '02:4e:58:54:00:01', second_stage_image: nil,
                   second_stage_filename: nil)
      raise ArgumentError, 'image must be a String' unless image.is_a?(String)
      raise ArgumentError, 'image is empty or too large' unless image.bytesize.between?(28, MAX_IMAGE_BYTES)
      @first_stage_loadable_bytes = validate_preload(image, allowed_cpu_subtypes: [2])
      validate_filename(filename)
      if second_stage_image.nil? != second_stage_filename.nil?
        raise ArgumentError, 'second-stage image and filename must be provided together'
      end
      if second_stage_image
        raise ArgumentError, 'second-stage image must be a String' unless second_stage_image.is_a?(String)
        raise ArgumentError, 'second-stage image is empty or too large' unless second_stage_image.bytesize.between?(28, MAX_SECOND_STAGE_IMAGE_BYTES)
        validate_preload(second_stage_image, allowed_cpu_subtypes: [1, 2])
        validate_filename(second_stage_filename)
      end

      @image = image.b
      @filename = filename.b
      @second_stage_image = second_stage_image&.b
      @second_stage_filename = second_stage_filename&.b
      @server_ip = LegacyNextBootPeer.ipv4_bytes(server_ip)
      @client_ip = LegacyNextBootPeer.ipv4_bytes(client_ip)
      @server_mac = LegacyNextBootPeer.mac_bytes(server_mac)
      @client_mac = nil
      @stage = nil
      @current_image = nil
      @current_filename = nil
      @transfer = nil
      @ip_identification = 1
      @events = []
    end

    def handle_frame(frame)
      packet = LegacyNextBootPeer.parse_ipv4_udp(frame)
      return [] unless packet

      if packet[:source_port] == 68 && packet[:destination_port] == 67
        handle_bootp(packet)
      elsif packet[:destination_port] == 69
        handle_rrq(packet)
      elsif packet[:destination_port] == TFTP_SERVER_PORT
        handle_tftp_transfer(packet)
      else
        []
      end
    end

    def pop_events
      @events.shift(@events.length)
    end

    private

    def validate_filename(filename)
      raise ArgumentError, 'invalid TFTP filename' unless filename.is_a?(String) &&
                                                            filename.bytesize.between?(1, 127) && !filename.include?("\0")
    end

    def validate_preload(image, allowed_cpu_subtypes:)
      words = macho_words(image, 0, 7)
      unless words[0] == 0xfeedface && words[1] == 6 && allowed_cpu_subtypes.include?(words[2]) && words[3] == 5
        raise ArgumentError, 'only supported M68K MH_PRELOAD images are accepted'
      end
      raise ArgumentError, 'MH_PRELOAD must not require dyld' unless (words[6] & 4).zero?

      command_count = words[4]
      command_end = 28 + words[5]
      raise ArgumentError, 'invalid Mach-O load command extent' unless command_end <= image.bytesize &&
                                                                       command_count >= 2 && command_count <= words[5] / 8
      offset = 28
      commands = []
      command_count.times do
        raise ArgumentError, 'truncated Mach-O load command' unless offset + 8 <= command_end
        command, length = macho_words(image, offset, 2)
        raise ArgumentError, 'invalid Mach-O load command size' unless length >= 8 && (length % 4).zero? &&
                                                                        offset + length <= command_end
        if command == 1
          raise ArgumentError, 'truncated Mach-O segment' unless length >= 56
          vmaddr, vmsize, fileoff, filesize, _maxprot, _initprot, section_count = macho_words(image, offset + 24, 7)
          raise ArgumentError, 'invalid Mach-O segment shape' unless length == 56 + 68 * section_count
          raise ArgumentError, 'invalid Mach-O segment extent' unless filesize <= vmsize &&
                                                                      fileoff + filesize <= image.bytesize &&
                                                                      vmaddr + vmsize <= 0x1_0000_0000
          name = image.byteslice(offset + 8, 16).split("\0".b, 2).first
          commands << {name: name, address: vmaddr, vm_size: vmsize,
                       file_offset: fileoff, file_size: filesize}
        else
          commands << nil
        end
        offset += length
      end
      raise ArgumentError, 'Mach-O load command size/count mismatch' unless offset == command_end

      text, data = commands.first(2)
      raise ArgumentError, 'first two commands must be __TEXT and __DATA' unless
        text && data && text[:name] == '__TEXT' && data[:name] == '__DATA'
      raise ArgumentError, 'invalid contiguous __TEXT/__DATA layout' unless
        text[:file_size].positive? && text[:file_offset] >= command_end &&
        text[:vm_size] == text[:file_size] &&
        data[:file_offset] == text[:file_offset] + text[:file_size] &&
        data[:address] == text[:address] + text[:file_size]
      raise ArgumentError, 'unsupported trailing Mach-O segment' unless
        commands.drop(2).compact.all? { |segment| segment[:name] == '__LINKEDIT' }

      # The original stand/boot.c loader reads the first 1024 bytes, then the
      # remaining file bytes through the second loaded segment's end.
      data[:file_offset] + data[:file_size]
    end

    def macho_words(bytes, offset, count)
      data = bytes.byteslice(offset, count * 4)
      raise ArgumentError, 'truncated Mach-O record' unless data && data.bytesize == count * 4

      data.unpack('N*')
    end

    def next_identification
      value = @ip_identification
      @ip_identification = (@ip_identification + 1) & 0xffff
      value
    end

    def handle_bootp(packet)
      request = packet[:payload]
      return [] unless request.bytesize >= BOOTP_BYTES
      return [] unless request.getbyte(0) == 1 && request.getbyte(1) == 1 && request.getbyte(2) == 6
      return [] unless request.byteslice(28, 6) == packet[:source_mac]

      vendor = request.byteslice(BOOTP_VENDOR_OFFSET, 64)
      requested_filename = bootp_filename(request)
      valid_second_stage_name = if @stage == :second
                                  ['', @filename, @second_stage_filename].include?(requested_filename)
                                else
                                  ['', @filename].include?(requested_filename)
                                end
      if vendor.byteslice(0, 4) == 'NeXT' && vendor.getbyte(4) == 1 && vendor.getbyte(5) == 0
        next_stage = :first
        next_image = @image
        next_filename = @filename
      elsif vendor == ("\0".b * 64) && @second_stage_image &&
            valid_second_stage_name &&
            ((@stage == :first && @transfer &&
              @transfer.acknowledged_bytes >= @first_stage_loadable_bytes) || @stage == :second) &&
            (!@client_mac || packet[:source_mac] == @client_mac)
        next_stage = :second
        next_image = @second_stage_image
        next_filename = @second_stage_filename
      else
        return []
      end

      @transfer = nil if next_stage != @stage
      @stage = next_stage
      @current_image = next_image
      @current_filename = next_filename

      @client_mac = packet[:source_mac]
      reply = request.byteslice(0, BOOTP_BYTES).dup
      reply.setbyte(0, 2)
      reply[16, 4] = @client_ip
      reply[20, 4] = @server_ip
      reply[44, 64] = "next82-local\0".b.ljust(64, "\0")
      reply[108, 128] = (@current_filename + "\0").ljust(128, "\0")
      reply[BOOTP_VENDOR_OFFSET, 64] = ('NeXT'.b + [1, 0].pack('C*')).ljust(64, "\0")

      frame = build_reply(packet[:source_mac], @client_ip, 67, 68, reply)
      if @stage == :second
        @events << "BOOTP reply stage=second xid=#{request.byteslice(4, 4).unpack1('H*')} requested=#{bootp_filename(request)} client=#{mac_text(@client_mac)} file=#{@current_filename}"
      else
        @events << "BOOTP reply xid=#{request.byteslice(4, 4).unpack1('H*')} client=#{mac_text(@client_mac)} file=#{@current_filename}"
      end
      [frame]
    end

    def bootp_filename(request)
      field = request.byteslice(108, 128)
      filename, padding = field.split("\0".b, 2)
      return nil unless padding && padding.bytes.all?(&:zero?)

      filename
    end

    def handle_rrq(packet)
      return [] unless @current_image && @current_filename && @client_mac &&
                       packet[:source_mac] == @client_mac && packet[:source_ip] == @client_ip
      return [] unless packet[:destination_mac] == @server_mac && packet[:destination_ip] == @server_ip

      request = packet[:payload]
      return [] unless request.bytesize >= 6 && request.byteslice(0, 2) == "\0\x01".b
      filename, mode, tail = request.byteslice(2..).split("\0".b, -1)
      return [] unless filename == @current_filename && mode&.downcase == 'octet' && tail == ''

      if @transfer
        frame = @transfer.repeated_request
        @events << "TFTP retransmit DATA block=#{@transfer.block_number} cause=RRQ"
        return [frame]
      end

      @transfer = Transfer.new(image: @current_image, filename: @current_filename,
                               client_mac: @client_mac, client_ip: @client_ip,
                               client_port: packet[:source_port], server_mac: @server_mac,
                               server_ip: @server_ip, server_port: TFTP_SERVER_PORT,
                               identification: method(:next_identification))
      data = @transfer.first_data
      log_data(1, data, @current_image.byteslice(0, TFTP_BLOCK_BYTES).to_s.bytesize, false)
      [data]
    end

    def handle_tftp_transfer(packet)
      return [] unless @transfer && @client_mac
      return [] unless packet[:source_mac] == @client_mac && packet[:destination_mac] == @server_mac
      return [] unless packet[:source_ip] == @client_ip && packet[:destination_ip] == @server_ip
      return [] unless packet[:source_port] == @transfer.client_port

      payload = packet[:payload]
      return [] unless payload.bytesize == 4

      opcode, number = payload.unpack('n2')
      return [] unless opcode == 4

      before = @transfer.block_number
      was_complete = @transfer.complete
      pending = @transfer.acknowledge(number)
      if @transfer.complete && !was_complete
        @events << "TFTP complete bytes=#{@current_image.bytesize} sha256=#{Digest::SHA256.hexdigest(@current_image)} final_block=#{number}"
      elsif pending.any?
        retransmission = number != before
        log_data(@transfer.block_number, pending.first,
                 @current_image.byteslice((@transfer.block_number - 1) * TFTP_BLOCK_BYTES,
                                           TFTP_BLOCK_BYTES).to_s.bytesize,
                 retransmission)
      end
      pending
    end

    def build_reply(destination_mac, destination_ip, source_port, destination_port, payload)
      LegacyNextBootPeer.build_ipv4_udp_frame(destination_mac: destination_mac, source_mac: @server_mac,
                                              source_ip: @server_ip, destination_ip: destination_ip,
                                              source_port: source_port, destination_port: destination_port,
                                              payload: payload, identification: next_identification)
    end

    def log_data(number, _frame, bytes, retransmission)
      suffix = retransmission ? ' retransmit' : ''
      @events << "TFTP DATA block=#{number} bytes=#{bytes}#{suffix}"
    end

    def mac_text(bytes)
      bytes.bytes.map { |byte| '%02x' % byte }.join(':')
    end
  end

  def read_explicit_image(path)
    raise ArgumentError, 'image path must be absolute' unless path.is_a?(String) && path.start_with?('/')
    raise ArgumentError, 'image path must name a regular file, not a symlink' unless File.file?(path) && !File.symlink?(path)

    File.binread(path)
  end

  def run(port:, image_path:, filename:, second_stage_path: nil,
          second_stage_filename: 'sdmach')
    image = read_explicit_image(image_path)
    protocol_options = {image: image, filename: filename}
    if second_stage_path
      second_stage_image = read_explicit_image(second_stage_path)
      protocol_options[:second_stage_image] = second_stage_image
      protocol_options[:second_stage_filename] = second_stage_filename
    end
    protocol = Protocol.new(**protocol_options)
    server = TCPServer.new(LOOPBACK, port)
    description = "Listening only on #{LOOPBACK}:#{port}; image_bytes=#{image.bytesize} sha256=#{Digest::SHA256.hexdigest(image)} filename=#{filename}"
    if second_stage_path
      description += " second_stage_bytes=#{second_stage_image.bytesize} second_stage_sha256=#{Digest::SHA256.hexdigest(second_stage_image)} second_stage_filename=#{second_stage_filename}"
    end
    puts description
    socket = server.accept
    puts "QEMU socket connected from #{socket.peeraddr[3]}"
    stream = FrameStream.new(socket)
    while (frame = stream.read_frame)
      protocol.handle_frame(frame).each { |reply| stream.write_frame(reply) }
      protocol.pop_events.each { |event| puts event }
    end
    puts 'QEMU socket closed; guest execution acceptance is not inferred from transfer completion.'
  ensure
    socket&.close
    server&.close
  end
end

if $PROGRAM_NAME == __FILE__
  $stdout.sync = true
  options = {port: 22_582}
  OptionParser.new do |parser|
    parser.banner = 'Usage: boot-peer.rb (--boot PATH | --diagnostics PATH) [--second-stage PATH [--second-stage-name NAME]] [--port PORT]'
    parser.on('--boot PATH', 'Read only this explicit standalone boot MH_PRELOAD') { |value| options[:boot] = value }
    parser.on('--diagnostics PATH', 'Read only this explicit diagnostics MH_PRELOAD') { |value| options[:diagnostics] = value }
    parser.on('--second-stage PATH', 'Read only this explicit second-stage M68K MH_PRELOAD') { |value| options[:second_stage] = value }
    parser.on('--second-stage-name NAME', 'Exact TFTP name returned for the zero-vendor standalone request (default: sdmach)') { |value| options[:second_stage_name] = value }
    parser.on('--port PORT', Integer, 'Loopback TCP port shared with QEMU socket netdev') { |value| options[:port] = value }
  end.parse!

  begin
    raise ArgumentError, 'unexpected positional arguments' unless ARGV.empty?
    raise ArgumentError, 'select exactly one of --boot or --diagnostics' unless options.key?(:boot) ^ options.key?(:diagnostics)
    raise ArgumentError, 'port must be in 1..65535' unless options[:port].between?(1, 65_535)
    raise ArgumentError, '--second-stage-name requires --second-stage' if options.key?(:second_stage_name) && !options.key?(:second_stage)

    second_stage_options = if options.key?(:second_stage)
                             {second_stage_path: options[:second_stage],
                              second_stage_filename: options.fetch(:second_stage_name, 'sdmach')}
                           else
                             {}
                           end
    if options.key?(:boot)
      LegacyNextBootPeer.run(port: options[:port], image_path: options[:boot], filename: 'boot82', **second_stage_options)
    else
      LegacyNextBootPeer.run(port: options[:port], image_path: options[:diagnostics], filename: 'diagnostics82', **second_stage_options)
    end
  rescue StandardError => error
    warn "boot-peer: #{error.message}"
    exit 1
  end
end
