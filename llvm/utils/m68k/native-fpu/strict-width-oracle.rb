#!/usr/bin/env ruby
# Exact binary32 to binary64 widening using integer arithmetic.
values = [0, 0x80000000, 1, 0x80000001, 0x007fffff, 0x00800000,
          0x3f800000, 0xbf800000, 0x7f7fffff, 0x7f800000, 0xff800000,
          0x7fc00001, 0x7f800001, 0xffc12345, 0xff812345]
rng = Random.new(293)
128.times { values << rng.rand(1 << 32) }
File.open(ARGV.fetch(0), 'w') do |f|
  f.puts 'static const struct { unsigned input, high, low, condition, current, accrued; } width_vectors[] = {'
  values.each do |v|
    sign = (v >> 31) << 63
    exp = (v >> 23) & 0xff
    frac = v & 0x7fffff
    snan = exp == 0xff && frac != 0 && (frac & 0x400000).zero?
    result = if exp == 0xff
               sign | (0x7ff << 52) | (frac << 29) | (snan ? (1 << 51) : 0)
             elsif exp == 0 && frac == 0
               sign
             elsif exp == 0
               n = frac.bit_length
               sign | ((n - 1 - 149 + 1023) << 52) | ((frac << (53 - n)) & ((1 << 52) - 1))
             else
               sign | ((exp - 127 + 1023) << 52) | (frac << 29)
             end
    condition = (v & 0x80000000).zero? ? 0 : 0x08000000
    condition |= exp == 0xff ? (frac.zero? ? 0x02000000 : 0x01000000) :
                               (exp.zero? && frac.zero? ? 0x04000000 : 0)
    f.puts '  {0x%08xU,0x%08xU,0x%08xU,0x%08xU,0x%04xU,0x%02xU},' % [v, result >> 32, result & 0xffffffff, condition, snan ? 0x4000 : 0, snan ? 0x80 : 0]
  end
  f.puts '};'
end
