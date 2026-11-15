#!/usr/bin/env ruby
# Exact Rational reference, independent of the runtime's machine-word shifts.
MASK64 = (1 << 64) - 1

def integer_fp(value, width, mode)
  return [0, 0] if value.zero?
  negative = value.negative?
  magnitude = value.abs
  fraction = width == 32 ? 23 : 52
  bias = width == 32 ? 127 : 1023
  exponent = magnitude.bit_length - 1
  scaled = Rational(magnitude, 1 << exponent) * (1 << fraction)
  q, rem = scaled.numerator.divmod(scaled.denominator)
  increment = case mode
              when 0 then false
              when 1 then rem * 2 > scaled.denominator || (rem * 2 == scaled.denominator && q.odd?)
              when 2 then !negative && rem.positive?
              when 3 then negative && rem.positive?
              when 4 then rem * 2 >= scaled.denominator
              end
  q += 1 if increment
  if q == (1 << (fraction + 1))
    q /= 2
    exponent += 1
  end
  bits = ((exponent + bias) << fraction) | (q - (1 << fraction))
  bits |= 1 << (width - 1) if negative
  [bits, rem.zero? ? 0 : 1]
end

def fp_integer(bits, width, unsigned)
  fraction = width == 32 ? 23 : 52
  ebits = width == 32 ? 8 : 11
  bias = width == 32 ? 127 : 1023
  sign = (bits >> (width - 1)) != 0
  exponent = (bits >> fraction) & ((1 << ebits) - 1)
  mantissa = bits & ((1 << fraction) - 1)
  if exponent == (1 << ebits) - 1
    signaling = mantissa.nonzero? && (mantissa & (1 << (fraction - 1))).zero?
    return [0, signaling ? 4 : 2]
  end
  power = (exponent.zero? ? 1 : exponent) - bias - fraction
  mantissa += 1 << fraction unless exponent.zero?
  exact = Rational(mantissa) * (power.negative? ? Rational(1, 1 << -power) : 1 << power)
  exact = -exact if sign
  truncated = exact.truncate
  range = unsigned ? (0...(1 << 64)) : (-(1 << 63)...(1 << 63))
  return [0, 2] unless range.cover?(truncated)
  [truncated & MASK64, exact == truncated ? 0 : 1]
end

integers = [0, 1, MASK64, 1 << 63, (1 << 63) - 1]
64.times do |e|
  [-1, 0, 1].each { |d| v = (1 << e) + d; integers << v if (0..MASK64).cover?(v) }
end
# One unit above a binary32 tie may be lost by an intermediate binary64.
[24, 31, 32, 40, 52, 53, 62, 63].each do |e|
  [24, 53].each do |precision|
    next if e < precision
    half = 1 << (e - precision)
    [-1, 0, 1].each do |d|
      v = (1 << e) + half + d
      next unless (0..MASK64).cover?(v)
      integers << v << ((-v) & MASK64)
    end
  end
end
rng = Random.new(292_64_20261115)
48.times { integers << rng.rand(1 << 64) }
integers.uniq!

File.open(ARGV.fetch(0), 'w') do |f|
  f.puts 'static const struct { uint64_t input, bits; unsigned width, mode, is_signed, inexact; } int64_to_vectors[] = {'
  integers.product([32, 64], (0..4).to_a, [0, 1]).each do |value, width, mode, signed|
    input = signed == 1 && value >= (1 << 63) ? value - (1 << 64) : value
    bits, inexact = integer_fp(input, width, mode)
    f.puts ' {UINT64_C(0x%016x), UINT64_C(0x%016x), %d, %d, %d, %d},' % [value, bits, width, mode, signed, inexact]
  end
  f.puts '};'
  f.puts 'static const struct { uint64_t bits, result; unsigned width, is_unsigned, flags; } int64_from_vectors[] = {'
  [32, 64].each do |width|
    fraction = width == 32 ? 23 : 52
    ebits = width == 32 ? 8 : 11
    bias = width == 32 ? 127 : 1023
    infinity = ((1 << ebits) - 1) << fraction
    values = [0, 1, (1 << fraction) - 1, 1 << fraction, infinity - 1,
              infinity, infinity + 1, infinity | (1 << (fraction - 1)), infinity | ((1 << fraction) - 1)]
    [-2, -1, 0, 1, 31, 32, 52, 53, 62, 63, 64, 65].each do |e|
      center = (e + bias) << fraction
      [-3, -2, -1, 0, 1, 2, 3].each { |d| values << center + d }
    end
    96.times { values << rng.rand(1 << (width - 1)) }
    values.uniq.product([0, 1], [0, 1]).each do |magnitude, negative, unsigned|
      bits = magnitude | (negative << (width - 1))
      result, flags = fp_integer(bits, width, unsigned == 1)
      f.puts ' {UINT64_C(0x%016x), UINT64_C(0x%016x), %d, %d, %d},' % [bits, result, width, unsigned, flags]
    end
  end
  f.puts '};'
end
