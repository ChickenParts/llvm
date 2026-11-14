#!/usr/bin/env ruby
# Exact integer oracle for 32-bit integer to binary32 rounding.
values = [0, 1, 0x7fffff, 0xffffff, 0x1000000, 0x1000001,
          0x1000003, 0x1ffffff, 0x40000001, 0x7fffffff,
          0x80000000, 0x80000001, 0xfffffffe, 0xffffffff]

def rounded_float(magnitude, negative, mode)
  return [0, false] if magnitude.zero?
  n = magnitude.bit_length
  shift = [n - 24, 0].max
  q, r = magnitude.divmod(1 << shift)
  increment = case mode
              when 0 then shift.positive? && (r * 2 > (1 << shift) || (r * 2 == (1 << shift) && q.odd?))
              when 0x20 then negative && !r.zero?
              when 0x30 then !negative && !r.zero?
              when 0x40 then shift.positive? && r * 2 >= (1 << shift)
              else false
              end
  q += 1 if increment
  if q == (1 << 24)
    q >>= 1
    n += 1
  end
  significand = shift.zero? ? q << (24 - n) : q
  bits = ((n - 1 + 127) << 23) | (significand & 0x7fffff)
  bits |= 0x80000000 if negative
  [bits, !r.zero?]
end

def exact_double(magnitude, negative)
  return 0 if magnitude.zero?
  n = magnitude.bit_length
  significand = magnitude << (53 - n)
  bits = ((n - 1 + 1023) << 52) | (significand & ((1 << 52) - 1))
  negative ? bits | (1 << 63) : bits
end
File.open(ARGV.fetch(0), 'w') do |f|
  f.puts 'static const struct { unsigned input, mode, signed_bits, unsigned_bits, signed_inexact, unsigned_inexact; unsigned long long signed_double, unsigned_double; } vectors[] = {'
  values.product([0, 0x10, 0x20, 0x30]).each do |v, mode|
    s = v >= 0x80000000 ? v - (1 << 32) : v
    sb, si = rounded_float(s.abs, s.negative?, mode)
    ub, ui = rounded_float(v, false, mode)
    f.puts "  {0x%08xU, 0x%02xU, 0x%08xU, 0x%08xU, %d, %d, 0x%016xULL, 0x%016xULL}," % [v, mode, sb, ub, si ? 1 : 0, ui ? 1 : 0, exact_double(s.abs, s.negative?), exact_double(v, false)]
  end
  f.puts '};'
  f.puts 'static const struct { unsigned input, signed_bits, unsigned_bits, signed_inexact, unsigned_inexact; } away_vectors[] = {'
  values.each do |v|
    s = v >= 0x80000000 ? v - (1 << 32) : v
    sb, si = rounded_float(s.abs, s.negative?, 0x40)
    ub, ui = rounded_float(v, false, 0x40)
    f.puts "  {0x%08xU, 0x%08xU, 0x%08xU, %d, %d}," % [v, sb, ub, si ? 1 : 0, ui ? 1 : 0]
  end
  f.puts '};'
end
