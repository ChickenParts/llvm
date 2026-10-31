# Host-only model of observed valid stream messages. It is not a general
# Mach-message parser or a validation/cleanup implementation.
module Sound279WireModel
  INTEGER32 = 0x02200018
  PORT = 0x06200018
  COMPONENT_SIZES = { 0 => 40, 2 => 24, 3 => 16, 4 => 16 }.freeze

  def self.classify(bytes)
    raise ArgumentError, 'short message' if bytes.bytesize < 24
    words = bytes.unpack('N*')
    raise ArgumentError, 'wrong message length' unless words[1] == bytes.bytesize
    return :nsamples if words[5] == 1 && bytes.bytesize == 24
    return :stream if words[5] == 0 && bytes.bytesize >= 32
    raise ArgumentError, 'outside observed message corpus'
  end

  def self.decode_stream(bytes)
    raise ArgumentError, 'unaligned message' unless (bytes.bytesize % 4).zero?
    words = bytes.unpack('N*')
    raise ArgumentError, 'wrong message length' unless words[1] == bytes.bytesize
    raise ArgumentError, 'not a stream message' unless words[5] == 0
    raise ArgumentError, 'unexpected tag type' unless words[6] == INTEGER32

    if words[8] == PORT
      wire = :sdk31
      owner = words[9]
      offset = 40
    else
      wire = :legacy
      owner = nil
      offset = 32
    end
    components = []
    while offset < bytes.bytesize
      raise ArgumentError, 'unexpected component type' unless words[offset / 4] == INTEGER32
      type = words[offset / 4 + 1]
      size = COMPONENT_SIZES[type]
      raise ArgumentError, 'outside observed component corpus' unless size && offset + size <= bytes.bytesize
      components << [type, offset, size]
      offset += size
    end
    { wire: wire, owner: owner, tag: words[7], components: components }
  end

  def self.decode_ndma(bytes)
    result = decode_stream(bytes)
    type, offset, = result.fetch(:components).first
    raise ArgumentError, 'outside observed NDMA corpus' unless type == 4 && result.fetch(:components).length == 1
    words = bytes.unpack('N*')
    raise ArgumentError, 'unexpected NDMA type' unless words[offset / 4 + 2] == INTEGER32
    result.merge(ndma: words[offset / 4 + 3])
  end
end
