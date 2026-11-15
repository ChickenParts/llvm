#!/usr/bin/env ruby
# Exact Rational reference for truncating-quotient remainder, independent of
# the runtime's normalized-significand shift/subtract algorithm.
def rem_reference(a, b, width)
  fb, eb, bias = width == 32 ? [23, 8, 127] : [52, 11, 1023]
  sign = 1 << (width - 1)
  fraction = (1 << fb) - 1
  exponent = ((1 << eb) - 1) << fb
  quiet = 1 << (fb - 1)
  nan = ->(x) { x & exponent == exponent && x & fraction != 0 }
  snan = ->(x) { nan.call(x) && x & quiet == 0 }
  if nan.call(a) || nan.call(b)
    chosen = snan.call(a) ? a : snan.call(b) ? b : nan.call(a) ? a : b
    return [chosen | quiet, snan.call(a) || snan.call(b) ? 2 : 0]
  end
  return [exponent | quiet, 1] if a & exponent == exponent || b & ~sign == 0
  return [a, 0] if a & ~sign == 0 || b & exponent == exponent
  pow2 = ->(n) { n >= 0 ? Rational(1 << n) : Rational(1, 1 << -n) }
  decode = lambda do |x|
    e = (x & exponent) >> fb
    magnitude = (x & fraction) | (e.zero? ? 0 : 1 << fb)
    power = (e.zero? ? 1 : e) - bias - fb
    (x & sign == 0 ? 1 : -1) * magnitude * pow2.call(power)
  end
  av, bv = decode.call(a), decode.call(b)
  value = av - (av / bv).truncate * bv
  return [a & sign, 0] if value.zero?
  v = value.abs
  e = v.numerator.bit_length - v.denominator.bit_length
  e -= 1 if v < pow2.call(e)
  unit = pow2.call([e, 1 - bias].max - fb)
  q = v / unit
  abort 'remainder not exactly representable' unless q.denominator == 1
  field = e < 1 - bias ? 0 : e + bias
  bits = ((field << fb) | (q.to_i & fraction)) | (a & sign)
  [bits, 0]
end

def rem_vectors(width)
  fb, eb, bias = width == 32 ? [23, 8, 127] : [52, 11, 1023]
  sign = 1 << (width - 1)
  one = bias << fb
  inf = ((1 << eb) - 1) << fb
  quiet = 1 << (fb - 1)
  values = [0, 1, (1 << fb) - 1, 1 << fb, (1 << fb) + 1,
            one - 1, one, one + 1, (bias - 1) << fb,
            (bias + 1) << fb, ((bias + 1) << fb) | (1 << (fb - 1)),
            ((bias + 2) << fb) | (3 << (fb - 2)), inf - 1, inf,
            inf | quiet | 0x123, inf | 0x321]
  values += values.map { |x| x | sign }
  pairs = values.product(values)
  rng = Random.new(292_151_100 + width)
  512.times { pairs << [rng.rand(1 << width), rng.rand(1 << width)] }
  pairs.uniq.map { |a, b| [a, b, *rem_reference(a, b, width), width] }
end

if $PROGRAM_NAME == __FILE__
  rows = rem_vectors(32) + rem_vectors(64)
  # Distinguish fmod/truncating quotient from nearest-quotient remainder.
  abort 'quotient rule' unless rem_reference(0x40e00000, 0x40000000, 32) == [0x3f800000, 0]
  abort 'signed zero' unless rem_reference(0xc0000000, 0x3f800000, 32) == [0x80000000, 0]
  File.open(ARGV.fetch(0), 'w') do |f|
    f.puts '#include <stdint.h>'
    f.puts 'static const struct { uint64_t a, b, result; unsigned flags, width; uint64_t reverse; unsigned reverse_flags; } rem_vectors[] = {'
    rows.each do |a, b, result, flags, width|
      reverse, reverse_flags = rem_reference(b, a, width)
      f.puts '  {UINT64_C(0x%016x),UINT64_C(0x%016x),UINT64_C(0x%016x),%u,%u,UINT64_C(0x%016x),%u},' % [a, b, result, flags, width, reverse, reverse_flags]
    end
    f.puts '};'
  end
  warn "#{rows.size} exact remainder vectors"
end
