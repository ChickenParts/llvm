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
FMA64_SIGN = 0x8000_0000_0000_0000
FMA64_EXP = 0x7ff0_0000_0000_0000
FMA64_FRAC = 0x000f_ffff_ffff_ffff
FMA64_QUIET = 0x0008_0000_0000_0000
FMA64_INFINITY = FMA64_EXP
FMA64_CANONICAL_NAN = FMA64_EXP | FMA64_QUIET
FMA64_MAX_FINITE_BITS = 0x7fef_ffff_ffff_ffff

def fma_format(width)
  case width
  when 32
    { sign: FMA_SIGN, exp: FMA_EXP, frac: FMA_FRAC, quiet: FMA_QUIET,
      infinity: FMA_INFINITY, canonical_nan: FMA_CANONICAL_NAN,
      max_finite: FMA_MAX_FINITE_BITS, fraction_bits: 23, exponent_bits: 8,
      bias: 127 }
  when 64
    { sign: FMA64_SIGN, exp: FMA64_EXP, frac: FMA64_FRAC, quiet: FMA64_QUIET,
      infinity: FMA64_INFINITY, canonical_nan: FMA64_CANONICAL_NAN,
      max_finite: FMA64_MAX_FINITE_BITS, fraction_bits: 52, exponent_bits: 11,
      bias: 1023 }
  else
    raise "unsupported FMA width #{width}"
  end
end

def fma_pow2(exponent)
  exponent >= 0 ? Rational(1 << exponent) : Rational(1, 1 << -exponent)
end

def fma_nan?(bits, width = 32)
  format = fma_format(width)
  (bits & format[:exp]) == format[:exp] && (bits & format[:frac]) != 0
end

def fma_snan?(bits, width = 32)
  format = fma_format(width)
  fma_nan?(bits, width) && (bits & format[:quiet]).zero?
end

def fma_infinity?(bits, width = 32)
  format = fma_format(width)
  (bits & ~format[:sign]) == format[:infinity]
end

def fma_zero?(bits, width = 32)
  format = fma_format(width)
  (bits & ~format[:sign]).zero?
end

def fma_decode_finite(bits, width = 32)
  format = fma_format(width)
  fraction_bits = format[:fraction_bits]
  sign = (bits & format[:sign]) != 0
  exponent = (bits & format[:exp]) >> fraction_bits
  fraction = bits & format[:frac]
  significand = exponent.zero? ? fraction : (1 << fraction_bits) | fraction
  scale = exponent.zero? ? 1 - format[:bias] - fraction_bits :
                           exponent - format[:bias] - fraction_bits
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
def fma_round_finite(value, mode, zero_sign = false, width = 32)
  format = fma_format(width)
  sign_mask = format[:sign]
  fraction_bits = format[:fraction_bits]
  precision = fraction_bits + 1
  min_normal_exponent = 1 - format[:bias]
  max_exponent = format[:bias]
  fraction_mask = format[:frac]
  exponent_mask = (1 << format[:exponent_bits]) - 1
  max_exponent_field = exponent_mask - 1
  return [zero_sign ? sign_mask : 0, 0] if value.zero?

  sign = value.negative?
  magnitude = value.abs
  exponent = fma_floor_log2(magnitude)
  tiny = exponent < min_normal_exponent
  unit_exponent = tiny ? min_normal_exponent - fraction_bits :
                         exponent - fraction_bits
  scaled = magnitude / fma_pow2(unit_exponent)
  integer = scaled.numerator / scaled.denominator
  fraction = scaled - integer
  inexact = !fraction.zero?
  integer += 1 if fma_should_increment?(fraction, integer, sign, mode)

  flags = 0
  flags |= FMA_INEXACT if inexact
  flags |= FMA_TINY if tiny

  if tiny
    if integer >= (1 << fraction_bits)
      exponent_field = 1
      fraction_field = integer - (1 << fraction_bits)
    else
      exponent_field = 0
      fraction_field = integer
    end
  else
    if integer >= (1 << precision)
      integer >>= 1
      exponent += 1
    end
    if exponent > max_exponent
      flags = FMA_INEXACT | FMA_OVERFLOW
      to_infinity = mode == FMA_NEAREST_EVEN || mode == FMA_NEAREST_AWAY ||
                    (mode == FMA_UPWARD && !sign) ||
                    (mode == FMA_DOWNWARD && sign)
      magnitude_bits = to_infinity ? format[:infinity] :
                                     ((max_exponent_field << fraction_bits) |
                                      fraction_mask)
      return [magnitude_bits | (sign ? sign_mask : 0), flags]
    end
    exponent_field = exponent + format[:bias]
    fraction_field = integer - (1 << fraction_bits)
  end

  bits = (sign ? sign_mask : 0) | (exponent_field << fraction_bits) |
         fraction_field
  [bits, flags]
end

def fma_reference(a, b, c, mode, width = 32)
  format = fma_format(width)
  sign_mask = format[:sign]
  width_mask = (1 << width) - 1
  a &= width_mask
  b &= width_mask
  c &= width_mask

  operands = [a, b, c]
  nan_operands = operands.select { |x| fma_nan?(x, width) }
  unless nan_operands.empty?
    chosen = nan_operands.find { |x| fma_snan?(x, width) } || nan_operands.first
    flags = nan_operands.any? { |x| fma_snan?(x, width) } ? FMA_SNAN : 0
    return [chosen | format[:quiet], flags]
  end

  a_zero, b_zero = fma_zero?(a, width), fma_zero?(b, width)
  a_inf, b_inf, c_inf = fma_infinity?(a, width), fma_infinity?(b, width),
                         fma_infinity?(c, width)
  product_sign = ((a ^ b) & sign_mask) != 0
  c_sign = (c & sign_mask) != 0

  if (a_inf && b_zero) || (b_inf && a_zero)
    return [format[:canonical_nan], FMA_INVALID]
  end

  product_inf = a_inf || b_inf
  if product_inf
    if c_inf && product_sign != c_sign
      return [format[:canonical_nan], FMA_INVALID]
    end
    return [(product_sign ? sign_mask : 0) | format[:infinity], 0]
  end
  return [c, 0] if c_inf

  av = fma_decode_finite(a, width)
  bv = fma_decode_finite(b, width)
  cv = fma_decode_finite(c, width)
  product = av * bv
  result = product + cv
  zero_sign = if product.zero? && cv.zero? && product_sign == c_sign
                product_sign
              else
                mode == FMA_DOWNWARD
              end
  fma_round_finite(result, mode, zero_sign, width)
end

def fma_vectors(width = 32)
  edge_values = if width == 32
                  [
                    0x0000_0000, 0x8000_0000, 0x0000_0001, 0x007f_ffff,
                    0x0080_0000, 0x3f00_0000, 0x3f7f_ffff, 0x3f80_0000,
                    0x3f80_0001, 0x3f7f_fffe, 0xbf80_0000, 0x7f7f_ffff,
                    0xff7f_ffff, 0x7f80_0000, 0xff80_0000, 0x7fc0_0123,
                    0xffc0_0456, 0x7f80_0123, 0xff80_0456
                  ]
                else
                  [
                    0x0000_0000_0000_0000, 0x8000_0000_0000_0000,
                    0x0000_0000_0000_0001, 0x000f_ffff_ffff_ffff,
                    0x0010_0000_0000_0000, 0x3fe0_0000_0000_0000,
                    0x3fef_ffff_ffff_ffff, 0x3ff0_0000_0000_0000,
                    0x3ff0_0000_0000_0001, 0x3fef_ffff_ffff_fffe,
                    0xbff0_0000_0000_0000, 0x7fef_ffff_ffff_ffff,
                    0xffef_ffff_ffff_ffff, 0x7ff0_0000_0000_0000,
                    0xfff0_0000_0000_0000, 0x7ff8_0000_0000_0123,
                    0xfff8_0000_0000_0456, 0x7ff0_0000_0000_0123,
                    0xfff0_0000_0000_0456
                  ]
                end
  triples = edge_values.product(edge_values, edge_values)
  if width == 32
    triples.concat([
      [0x3f80_0001, 0x3f7f_fffe, 0xbf80_0000], # exact -2^-46; not mul+add
      [0x3f80_0000, 0x3f80_0000, 0x3380_0000], # halfway above 1
      [0xbf80_0000, 0x3f80_0000, 0xb380_0000], # halfway below -1
      [0x3f80_0000, 0x3f80_0000, 0xbf80_0000], # exact cancellation
      [0x0000_0001, 0x3f00_0000, 0x0000_0000], # inexact subnormal
      [0x7f7f_ffff, 0x4000_0000, 0x0000_0000], # overflow
      [0x0000_0001, 0x3f80_0000, 0x0000_0000]  # exact tiny result
    ])
  else
    triples.concat([
      [0x3ff0_0000_0000_0001, 0x3fef_ffff_ffff_fffe,
       0xbff0_0000_0000_0000], # exact -2^-104; not mul+add
      [0x3ff0_0000_0000_0000, 0x3ff0_0000_0000_0000,
       0x3ca0_0000_0000_0000], # halfway above 1
      [0xbff0_0000_0000_0000, 0x3ff0_0000_0000_0000,
       0xbca0_0000_0000_0000], # halfway below -1
      [0x3ff0_0000_0000_0000, 0x3ff0_0000_0000_0000,
       0xbff0_0000_0000_0000], # exact cancellation
      [0x0000_0000_0000_0001, 0x3fe0_0000_0000_0000,
       0x0000_0000_0000_0000], # inexact subnormal
      [0x7fef_ffff_ffff_ffff, 0x4000_0000_0000_0000,
       0x0000_0000_0000_0000], # overflow
      [0x0000_0000_0000_0001, 0x3ff0_0000_0000_0000,
       0x0000_0000_0000_0000]  # exact tiny result
    ])
  end
  rng = Random.new(width == 32 ? 292_2026_1128 : 292_2026_1129)
  1024.times do
    triples << [rng.rand(1 << width), rng.rand(1 << width),
                rng.rand(1 << width)]
  end

  rows = triples.uniq.flat_map do |a, b, c|
    FMA_MODES.map do |mode|
      [a, b, c, mode, *fma_reference(a, b, c, mode, width)]
    end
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

def fma64_self_test
  classic = [0x3ff0_0000_0000_0001, 0x3fef_ffff_ffff_fffe,
             0xbff0_0000_0000_0000]
  FMA_MODES.each do |mode|
    fused = fma_reference(*classic, mode, 64)
    abort "binary64 fused discriminator mode #{mode}" unless
      fused == [0xb970_0000_0000_0000, 0]
    product, = fma_round_finite(fma_decode_finite(classic[0], 64) *
                                fma_decode_finite(classic[1], 64), mode,
                                false, 64)
    nonfused, = fma_round_finite(fma_decode_finite(product, 64) +
                                 fma_decode_finite(classic[2], 64), mode,
                                 false, 64)
    abort "binary64 non-fused discriminator mode #{mode}" if
      nonfused == fused[0]
  end

  tie = [0x3ff0_0000_0000_0000, 0x3ff0_0000_0000_0000,
         0x3ca0_0000_0000_0000]
  expected = {
    FMA_ZERO => [0x3ff0_0000_0000_0000, FMA_INEXACT],
    FMA_NEAREST_EVEN => [0x3ff0_0000_0000_0000, FMA_INEXACT],
    FMA_UPWARD => [0x3ff0_0000_0000_0001, FMA_INEXACT],
    FMA_DOWNWARD => [0x3ff0_0000_0000_0000, FMA_INEXACT],
    FMA_NEAREST_AWAY => [0x3ff0_0000_0000_0001, FMA_INEXACT]
  }
  expected.each do |mode, answer|
    abort "binary64 halfway mode #{mode}" unless
      fma_reference(*tie, mode, 64) == answer
  end

  negative_tie = [0xbff0_0000_0000_0000, 0x3ff0_0000_0000_0000,
                  0xbca0_0000_0000_0000]
  negative_expected = {
    FMA_ZERO => [0xbff0_0000_0000_0000, FMA_INEXACT],
    FMA_NEAREST_EVEN => [0xbff0_0000_0000_0000, FMA_INEXACT],
    FMA_UPWARD => [0xbff0_0000_0000_0000, FMA_INEXACT],
    FMA_DOWNWARD => [0xbff0_0000_0000_0001, FMA_INEXACT],
    FMA_NEAREST_AWAY => [0xbff0_0000_0000_0001, FMA_INEXACT]
  }
  negative_expected.each do |mode, answer|
    abort "binary64 negative halfway mode #{mode}" unless
      fma_reference(*negative_tie, mode, 64) == answer
  end

  abort 'binary64 sNaN classification' unless
    fma_reference(0x7ff0_0000_0000_0123, 0x3ff0_0000_0000_0000, 0,
                  FMA_NEAREST_EVEN, 64) ==
      [0x7ff8_0000_0000_0123, FMA_SNAN]
  abort 'binary64 zero-times-infinity invalid' unless
    fma_reference(0, 0x7ff0_0000_0000_0000, 0, FMA_NEAREST_EVEN, 64) ==
      [FMA64_CANONICAL_NAN, FMA_INVALID]
end

def fma_write_vectors(path, width, rows)
  name = width == 32 ? 'fma_vectors' : 'fma64_vectors'
  ctype = width == 32 ? 'uint32_t' : 'uint64_t'
  digits = width / 4
  constant = width == 32 ? 'UINT32_C' : 'UINT64_C'
  File.open(path, 'w') do |file|
    file.puts '#include <stdint.h>'
    file.puts "static const struct { #{ctype} a, b, c, result; unsigned mode, flags; } #{name}[] = {"
    rows.each do |a, b, c, mode, result, flags|
      file.puts '  {%s(0x%0*x),%s(0x%0*x),%s(0x%0*x),%s(0x%0*x),%u,%u},' %
                [constant, digits, a, constant, digits, b, constant, digits,
                 c, constant, digits, result, mode, flags]
    end
    file.puts "};"
    file.puts "static const unsigned #{name.sub('vectors', 'vector_count')} = sizeof(#{name}) / sizeof(#{name}[0]);"
  end
end

if $PROGRAM_NAME == __FILE__
  fma_self_test
  fma64_self_test
  output_path = ARGV.fetch(0)
  rows32 = fma_vectors
  fma_write_vectors(output_path, 32, rows32)
  warn "#{rows32.length} exact binary32 FMA vectors written to #{output_path}"
  if ARGV[1]
    rows64 = fma_vectors(64)
    fma_write_vectors(ARGV[1], 64, rows64)
    warn "#{rows64.length} exact binary64 FMA vectors written to #{ARGV[1]}"
  end
end
