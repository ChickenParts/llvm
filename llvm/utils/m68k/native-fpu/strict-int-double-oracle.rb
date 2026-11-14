#!/usr/bin/env ruby
# Independent exact reference: Ruby's integer-to-binary64 conversion, checked
# by recovering each finite value with Rational. No target FP implementation.
values = [0, 1, 0x7fffffff, 0x80000000, 0xffffffff]
32.times { |n| [-3, -1, 0, 1, 3].each { |d| v = (1 << n) + d; values << v if (0..0xffffffff).cover?(v) } }
rng = Random.new(292_64_20261114)
128.times { values << rng.rand(1 << 32) }
values.uniq!
File.open(ARGV.fetch(0), 'w') do |f|
  f.puts 'static const struct { unsigned input; unsigned long long signed_bits, unsigned_bits; } int_double_vectors[] = {'
  values.each do |v|
    signed = v >= 0x80000000 ? v - (1 << 32) : v
    bits = [signed, v].map do |x|
      d = x.to_f
      abort 'inexact reference conversion' unless d.to_r == Rational(x)
      [d].pack('G').unpack1('Q>')
    end
    f.puts ' {0x%08xU, 0x%016xULL, 0x%016xULL},' % [v, *bits]
  end
  f.puts '};'
end
