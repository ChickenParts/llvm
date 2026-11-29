#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Independent exact-Rational reference for same-format integral rounding.
require_relative 'strict-fma-oracle'

def round_reference(bits, width, mode, operation)
  fmt = fma_format(width)
  if fma_nan?(bits, width)
    return [bits | fmt[:quiet], fma_snan?(bits, width) ? 2 : 0]
  end
  return [bits, 0] if fma_infinity?(bits, width) || fma_zero?(bits, width)
  value = fma_decode_finite(bits, width)
  magnitude = value.abs
  integral = magnitude.floor
  fraction = magnitude - integral
  direction = [FMA_UPWARD, FMA_DOWNWARD, FMA_ZERO, mode, mode, FMA_NEAREST_AWAY, FMA_NEAREST_EVEN][operation]
  integral += 1 if fma_should_increment?(fraction, integral, value.negative?, direction)
  rounded = value.negative? ? -integral : integral
  result, = fma_round_finite(Rational(rounded), FMA_NEAREST_EVEN,
                             value.negative?, width)
  [result, operation == 3 && !fraction.zero? ? 1 : 0]
end

abort 'usage: strict-round-oracle.rb OUTPUT' unless ARGV.length == 1
rng = Random.new(29_292)
File.open(ARGV[0], 'w') do |out|
  out.puts '#include <stdint.h>'
  out.puts 'static const struct { uint64_t input, result; unsigned width, mode, operation, flags; } round_vectors[] = {'
  [32, 64].each do |width|
    fmt = fma_format(width)
    fraction_bits = fmt[:fraction_bits]
    exponents = [0, 1, fmt[:bias] - 2, fmt[:bias] - 1, fmt[:bias],
                 fmt[:bias] + 1, fmt[:bias] + fraction_bits - 1,
                 fmt[:bias] + fraction_bits, (1 << fmt[:exponent_bits]) - 1]
    fractions = [0, 1, fmt[:quiet] - 1, fmt[:quiet], fmt[:frac]]
    values = [0, fmt[:sign], fmt[:infinity], fmt[:infinity] | fmt[:sign]]
    exponents.product(fractions, [0, fmt[:sign]]).each do |exp, frac, sign|
      values << (sign | (exp << fraction_bits) | frac)
    end
    160.times { values << rng.rand(1 << width) }
    values.uniq.each do |bits|
      7.times do |operation|
        5.times do |mode|
          expected, flags = round_reference(bits, width, mode, operation)
          out.puts "  {UINT64_C(0x#{bits.to_s(16)}), UINT64_C(0x#{expected.to_s(16)}), #{width}, #{mode}, #{operation}, #{flags}},"
        end
      end
    end
  end
  out.puts '};'
  out.puts 'static const unsigned round_vector_count = sizeof(round_vectors) / sizeof(round_vectors[0]);'
end
