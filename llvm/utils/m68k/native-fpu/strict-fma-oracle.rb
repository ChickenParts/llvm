#!/usr/bin/env ruby
# Exact Rational reference for strict binary32 fused multiply-add.
# The reference forms the product and sum as rationals, then rounds once.

FMA_ZERO = 0
FMA_NEAREST_EVEN = 1
FMA_UPWARD = 2
FMA_DOWNWARD = 3
FMA_NEAREST_AWAY = 4
FMA_MODES = [FMA_ZERO, FMA_NEAREST_EVEN, FMA_UPWARD, FMA_DOWNWARD,
             FMA_NEAREST_AWAY].freeze

FMA_INEXACT = 1
FMA_TINY = 2
FMA_OVERFLOW = 4
FMA_INVALID = 8
FMA_SNAN = 16

FMA_SIGN = 0x8000_0000
FMA_EXP = 0x7f80_0000
FMA_FRAC = 0x007f_ffff
FMA_QUIET = 0x0040_0000
FMA_INFINITY = FMA_EXP
FMA_CANONICAL_NAN = FMA_EXP | FMA_QUIET
FMA_MIN_NORMAL = Rational(1, 1 << 126)
FMA_MAX_FINITE_BITS = 0x7f7f_ffff

def fma_pow2(exponent)
  exponent >= 0 ? Rational(1 << exponent) : Rational(1, 1 << -exponent)
end

def fma_nan?(bits)
  (bits & FMA_EXP) == FMA_EXP && (bits & FMA_FRAC) != 0
end

def fma_snan?(bits)
  fma_nan?(bits) && (bits & FMA_QUIET).zero?
end

def fma_infinity?(bits)
  (bits & ~FMA_SIGN) == FMA_INFINITY
end

def fma_zero?(bits)
  (bits & ~FMA_SIGN).zero?
end

def fma_decode_finite(bits)
  sign = (bits & FMA_SIGN) != 0
  exponent = (bits & FMA_EXP) >> 23
  fraction = bits & FMA_FRAC
  significand = exponent.zero? ? fraction : (1 << 23) | fraction
  scale = exponent.zero? ? -149 : exponent - 127 - 23
  value = significand * fma_pow2(scale)
  sign ? -value : value
end

def fma_floor_log2(value)
  exponent = value.numerator.bit_length - value.denominator.bit_length
  exponent -= 1 if value < fma_pow2(exponent)
  exponent
end

def fma_should_increment?(fraction, integer, sign, mode)
  return false if fraction.zero?
  case mode
  when FMA_ZERO
    false
  when FMA_NEAREST_EVEN
    half = (fraction * 2) <=> 1
    half.positive? || (half.zero? && integer.odd?)
  when FMA_UPWARD
    !sign
  when FMA_DOWNWARD
    sign
  when FMA_NEAREST_AWAY
    (fraction * 2) >= 1
  else
    raise "invalid rounding mode #{mode}"
  end
end

# Round one exact finite result to binary32. TINY records the target helper's
# pre-rounding tininess observation; the runtime chooses exact/inexact raiser.
def fma_round_finite(value, mode, zero_sign = false)
  return [zero_sign ? FMA_SIGN : 0, 0] if value.zero?

  sign = value.negative?
  magnitude = value.abs
  exponent = fma_floor_log2(magnitude)
  tiny = exponent < -126
  unit_exponent = tiny ? -149 : exponent - 23
  scaled = magnitude / fma_pow2(unit_exponent)
  integer = scaled.numerator / scaled.denominator
  fraction = scaled - integer
  inexact = !fraction.zero?
  integer += 1 if fma_should_increment?(fraction, integer, sign, mode)

  flags = 0
  flags |= FMA_INEXACT if inexact
  flags |= FMA_TINY if tiny

  if tiny
    if integer >= (1 << 23)
      exponent_field = 1
      fraction_field = integer - (1 << 23)
    else
      exponent_field = 0
      fraction_field = integer
    end
  else
    if integer >= (1 << 24)
      integer >>= 1
      exponent += 1
    end
    if exponent > 127
      flags = FMA_INEXACT | FMA_OVERFLOW
      to_infinity = mode == FMA_NEAREST_EVEN || mode == FMA_NEAREST_AWAY ||
                    (mode == FMA_UPWARD && !sign) ||
                    (mode == FMA_DOWNWARD && sign)
      magnitude_bits = to_infinity ? FMA_INFINITY : FMA_MAX_FINITE_BITS
      return [magnitude_bits | (sign ? FMA_SIGN : 0), flags]
    end
    exponent_field = exponent + 127
    fraction_field = integer - (1 << 23)
  end

  bits = (sign ? FMA_SIGN : 0) | (exponent_field << 23) | fraction_field
  [bits, flags]
end

def fma_reference(a, b, c, mode)
  a &= 0xffff_ffff
  b &= 0xffff_ffff
  c &= 0xffff_ffff

  operands = [a, b, c]
  nan_operands = operands.select { |x| fma_nan?(x) }
  unless nan_operands.empty?
    chosen = nan_operands.find { |x| fma_snan?(x) } || nan_operands.first
    flags = nan_operands.any? { |x| fma_snan?(x) } ? FMA_SNAN : 0
    return [chosen | FMA_QUIET, flags]
  end

  a_zero, b_zero = fma_zero?(a), fma_zero?(b)
  a_inf, b_inf, c_inf = fma_infinity?(a), fma_infinity?(b), fma_infinity?(c)
  product_sign = ((a ^ b) & FMA_SIGN) != 0
  c_sign = (c & FMA_SIGN) != 0

  if (a_inf && b_zero) || (b_inf && a_zero)
    return [FMA_CANONICAL_NAN, FMA_INVALID]
  end

  product_inf = a_inf || b_inf
  if product_inf
    if c_inf && product_sign != c_sign
      return [FMA_CANONICAL_NAN, FMA_INVALID]
    end
    return [(product_sign ? FMA_SIGN : 0) | FMA_INFINITY, 0]
  end
  return [c, 0] if c_inf

  av = fma_decode_finite(a)
  bv = fma_decode_finite(b)
  cv = fma_decode_finite(c)
  product = av * bv
  result = product + cv
  zero_sign = if product.zero? && cv.zero? && product_sign == c_sign
                product_sign
              else
                mode == FMA_DOWNWARD
              end
  fma_round_finite(result, mode, zero_sign)
end

def fma_vectors
  edge_values = [
    0x0000_0000, 0x8000_0000, 0x0000_0001, 0x007f_ffff,
    0x0080_0000, 0x3f00_0000, 0x3f7f_ffff, 0x3f80_0000,
    0x3f80_0001, 0x3f7f_fffe, 0xbf80_0000, 0x7f7f_ffff,
    0xff7f_ffff, 0x7f80_0000, 0xff80_0000, 0x7fc0_0123,
    0xffc0_0456, 0x7f80_0123, 0xff80_0456
  ]
  triples = edge_values.product(edge_values, edge_values)
  triples.concat([
    [0x3f80_0001, 0x3f7f_fffe, 0xbf80_0000], # exact -2^-46; not mul+add
    [0x3f80_0000, 0x3f80_0000, 0x3380_0000], # halfway above 1
    [0xbf80_0000, 0x3f80_0000, 0xb380_0000], # halfway below -1
    [0x3f80_0000, 0x3f80_0000, 0xbf80_0000], # exact cancellation
    [0x0000_0001, 0x3f00_0000, 0x0000_0000], # inexact subnormal
    [0x7f7f_ffff, 0x4000_0000, 0x0000_0000], # overflow
    [0x0000_0001, 0x3f80_0000, 0x0000_0000]  # exact tiny result
  ])
  rng = Random.new(292_2026_1128)
  1024.times do
    triples << [rng.rand(1 << 32), rng.rand(1 << 32), rng.rand(1 << 32)]
  end

  rows = triples.uniq.flat_map do |a, b, c|
    FMA_MODES.map { |mode| [a, b, c, mode, *fma_reference(a, b, c, mode)] }
  end
  rows.uniq
end

def fma_self_test
  classic = [0x3f80_0001, 0x3f7f_fffe, 0xbf80_0000]
  FMA_MODES.each do |mode|
    fused = fma_reference(*classic, mode)
    abort "fused discriminator mode #{mode}" unless fused == [0xa880_0000, 0]
    product, = fma_round_finite(fma_decode_finite(classic[0]) *
                                fma_decode_finite(classic[1]), mode)
    nonfused, = fma_round_finite(fma_decode_finite(product) +
                                 fma_decode_finite(classic[2]), mode)
    abort "non-fused discriminator mode #{mode}" if nonfused == fused[0]
  end
  tie = [0x3f80_0000, 0x3f80_0000, 0x3380_0000]
  expected = {
    FMA_ZERO => [0x3f80_0000, FMA_INEXACT],
    FMA_NEAREST_EVEN => [0x3f80_0000, FMA_INEXACT],
    FMA_UPWARD => [0x3f80_0001, FMA_INEXACT],
    FMA_DOWNWARD => [0x3f80_0000, FMA_INEXACT],
    FMA_NEAREST_AWAY => [0x3f80_0001, FMA_INEXACT]
  }
  expected.each do |mode, answer|
    abort "halfway mode #{mode}" unless fma_reference(*tie, mode) == answer
  end
  negative_tie = [0xbf80_0000, 0x3f80_0000, 0xb380_0000]
  negative_expected = {
    FMA_ZERO => [0xbf80_0000, FMA_INEXACT],
    FMA_NEAREST_EVEN => [0xbf80_0000, FMA_INEXACT],
    FMA_UPWARD => [0xbf80_0000, FMA_INEXACT],
    FMA_DOWNWARD => [0xbf80_0001, FMA_INEXACT],
    FMA_NEAREST_AWAY => [0xbf80_0001, FMA_INEXACT]
  }
  negative_expected.each do |mode, answer|
    abort "negative halfway mode #{mode}" unless
      fma_reference(*negative_tie, mode) == answer
  end
  abort 'sNaN classification' unless
    fma_reference(0x7f80_0123, 0x3f80_0000, 0, FMA_NEAREST_EVEN) ==
      [0x7fc0_0123, FMA_SNAN]
  abort 'zero-times-infinity invalid' unless
    fma_reference(0, 0x7f80_0000, 0, FMA_NEAREST_EVEN) ==
      [FMA_CANONICAL_NAN, FMA_INVALID]
end

if $PROGRAM_NAME == __FILE__
  fma_self_test
  output_path = ARGV.fetch(0)
  rows = fma_vectors
  File.open(output_path, 'w') do |file|
    file.puts '#include <stdint.h>'
    file.puts 'static const struct { uint32_t a, b, c, result; unsigned mode, flags; } fma_vectors[] = {'
    rows.each do |a, b, c, mode, result, flags|
      file.puts '  {UINT32_C(0x%08x),UINT32_C(0x%08x),UINT32_C(0x%08x),UINT32_C(0x%08x),%u,%u},' %
                [a, b, c, result, mode, flags]
    end
    file.puts '};'
    file.puts 'static const unsigned fma_vector_count = sizeof(fma_vectors) / sizeof(fma_vectors[0]);'
  end
  warn "#{rows.length} exact FMA vectors written to #{output_path}"
end
