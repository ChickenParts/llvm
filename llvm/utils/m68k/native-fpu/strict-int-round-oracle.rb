#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Independent exact-Rational reference for constrained integer rounding.
require_relative 'strict-fma-oracle'
abort 'usage: strict-int-round-oracle.rb OUTPUT' unless ARGV.length == 1
rng = Random.new(292_202_611)
count = 0
File.open(ARGV[0], 'w') do |out|
  out.puts '#include <stdint.h>'
  out.puts 'static const struct { uint64_t bits, result; unsigned iw, ow, mode, flags; } vectors[] = {'
  [32, 64].each do |width|
    fmt = fma_format(width)
    fb = fmt[:fraction_bits]
    es = [-2, -1, 0, 1, 29, 30, 31, 32, 51, 52, 53, 61, 62, 63, 64, 65]
    values = [0, 1, fmt[:frac], fmt[:infinity], fmt[:infinity] | 1,
              fmt[:infinity] | fmt[:quiet]]
    es.each do |e|
      next unless (0...(1 << fmt[:exponent_bits])).cover?(e + fmt[:bias])
      center = (e + fmt[:bias]) << fb
      (-3..3).each { |d| values << center + d }
    end
    500.times { values << rng.rand(1 << (width - 1)) }
    values.uniq.product([0, fmt[:sign]], [32, 64], (0..4).to_a).each do |v, sign, ow, mode|
      bits = v | sign
      if fma_nan?(bits, width) || fma_infinity?(bits, width)
        result = 0
        flags = fma_snan?(bits, width) ? 4 : 2
      else
        value = fma_decode_finite(bits, width)
        magnitude = value.abs
        integer = magnitude.floor
        fraction = magnitude - integer
        integer += 1 if fma_should_increment?(fraction, integer, value.negative?, mode)
        integer = -integer if value.negative?
        if !(-(1 << (ow - 1))...(1 << (ow - 1))).cover?(integer)
          result = 0
          flags = 2
        else
          result = integer & ((1 << 64) - 1)
          flags = fraction.zero? ? 0 : 1
        end
      end
      out.puts ' {UINT64_C(0x%016x), UINT64_C(0x%016x), %d, %d, %d, %d},' % [bits, result, width, ow, mode, flags]
      count += 1
    end
  end
  out.puts '};'
  out.puts 'static const unsigned vector_count = sizeof(vectors) / sizeof(vectors[0]);'
end
warn "#{count} exact integer-round vectors"
