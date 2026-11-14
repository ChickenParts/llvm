#!/usr/bin/env ruby
# Independent exact-Rational oracle for decoding the extended call-result image.
def power2(exponent)
  exponent >= 0 ? Rational(1 << exponent) : Rational(1, 1 << -exponent)
end

def expected(words, fraction_bits, exponent_bits, mode)
  se, high, low = words
  negative = se >> 31
  sign = negative << (fraction_bits + exponent_bits)
  exponent = (se >> 16) & 0x7fff
  significand = (high << 32) | low
  max_exponent = (1 << exponent_bits) - 1
  bias = max_exponent / 2
  mask = (1 << fraction_bits) - 1
  if exponent == 0x7fff
    payload = significand & ((1 << 63) - 1)
    fraction = payload >> (63 - fraction_bits)
    fraction = 1 if payload != 0 && fraction == 0
    return sign | (max_exponent << fraction_bits) | fraction
  end
  return sign if significand.zero?

  value = Rational(significand, 1 << 63) *
          power2(exponent.zero? ? -16382 : exponent - 16383)
  e = value.numerator.bit_length - value.denominator.bit_length
  e -= 1 if value < power2(e)
  subnormal = e < 1 - bias
  step = power2([e, 1 - bias].max - fraction_bits)
  scaled = value / step
  q, remainder = scaled.numerator.divmod(scaled.denominator)
  increment = case mode
              when 0
                twice = remainder * 2
                twice > scaled.denominator ||
                  (twice == scaled.denominator && q.odd?)
              when 1 then false
              when 2 then negative != 0 && remainder != 0
              when 3 then negative == 0 && remainder != 0
              end
  q += 1 if increment
  return sign | q if subnormal

  if q.bit_length > fraction_bits + 1
    q >>= 1
    e += 1
  end
  if e > bias
    infinity = mode == 0 || (mode == 2 && negative != 0) ||
               (mode == 3 && negative == 0)
    return sign | ((max_exponent << fraction_bits) - (infinity ? 0 : 1))
  end
  sign | ((e + bias) << fraction_bits) | (q & mask)
end

def extended(bits, fraction_bits, exponent_bits)
  negative = bits >> (fraction_bits + exponent_bits)
  exponent = (bits >> fraction_bits) & ((1 << exponent_bits) - 1)
  fraction = bits & ((1 << fraction_bits) - 1)
  if exponent == (1 << exponent_bits) - 1
    e = 0x7fff
    sig = (1 << 63) | (fraction << (63 - fraction_bits))
  elsif exponent.zero? && fraction.zero?
    e = sig = 0
  else
    bias = ((1 << exponent_bits) - 1) / 2
    mantissa = fraction | (exponent.zero? ? 0 : 1 << fraction_bits)
    unbiased = (exponent.zero? ? 1 - bias : exponent - bias) - fraction_bits
    e = unbiased + mantissa.bit_length - 1 + 16383
    sig = mantissa << (64 - mantissa.bit_length)
  end
  [(negative << 31) | (e << 16), sig >> 32, sig & 0xffffffff]
end

rng = Random.new(292_20261114)
rows = []
[[23, 8], [52, 11]].each do |fraction_bits, exponent_bits|
  width = fraction_bits + exponent_bits + 1
  special = [0, 1, (1 << fraction_bits) - 1, 1 << fraction_bits,
             ((1 << exponent_bits) - 1) << fraction_bits,
             (((1 << exponent_bits) - 1) << fraction_bits) | 1,
             (((1 << exponent_bits) - 1) << fraction_bits) |
               (1 << (fraction_bits - 1)) | 1,
             ((((1 << exponent_bits) - 1) << fraction_bits) - 1)]
  samples = special + special.map { |x| x | (1 << (width - 1)) }
  samples.concat(Array.new(200) { rng.rand(1 << width) })
  images = samples.map { |bits| extended(bits, fraction_bits, exponent_bits) }
  [-1076, -1075, -1074, -1023, -1022, -151, -150, -149, -127,
   -126, -1, 0, 1, 24, 127, 128, 1023, 1024, 16383].each do |e|
    [1 << 63, (1 << 63) + 1, (1 << 63) + (1 << 39),
     (1 << 64) - 1, rng.rand(1 << 63) | (1 << 63)].each do |sig|
      [0, 1].each do |negative|
        images << [(negative << 31) | ((e + 16383) << 16), sig >> 32,
                   sig & 0xffffffff]
      end
    end
  end
  images.concat([[0, 0, 1], [0x80000000, 0x7fffffff, 0xffffffff],
                 [0x7fff0000, 0x80000000, 1],
                 [0xffff0000, 0x80000000, 1]])
  images.each do |words|
    4.times do |mode|
      bits = expected(words, fraction_bits, exponent_bits, mode)
      rows << [*words, mode << 4, width, bits >> 32, bits & 0xffffffff]
    end
  end
end
File.open(ARGV.fetch(0), 'w') do |file|
  file.puts 'struct call_result_vector { unsigned se, high, low, fpcr, width, result_high, result_low; };'
  file.puts 'static const struct call_result_vector call_result_vectors[] = {'
  rows.each { |row| file.puts "  {#{row.map { |x| format('0x%xU', x) }.join(', ')}}," }
  file.puts '};'
end
