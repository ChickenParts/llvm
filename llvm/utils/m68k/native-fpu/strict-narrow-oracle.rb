#!/usr/bin/env ruby
# Independent exact rational binary64 to binary32 rounding reference.
def narrow(bits, mode)
  sign = bits >> 63
  exp = (bits >> 52) & 2047
  frac = bits & ((1 << 52) - 1)
  return (sign << 31) | 0x7f800000 | (frac >> 29) | (frac.zero? ? 0 : 0x400000) if exp == 2047
  return sign << 31 if exp.zero? && frac.zero?
  m = exp.zero? ? frac : (1 << 52) | frac
  power = exp.zero? ? -1074 : exp - 1023 - 52
  x = power >= 0 ? Rational(m << power) : Rational(m, 1 << -power)
  e = x.numerator.bit_length - x.denominator.bit_length
  threshold = e >= 0 ? Rational(1 << e) : Rational(1, 1 << -e)
  e -= 1 if x < threshold
  shift = [e - 23, -149].max
  scaled = shift >= 0 ? x / (1 << shift) : x * (1 << -shift)
  q, rem = scaled.numerator.divmod(scaled.denominator)
  inc = case mode
        when :nearest then rem * 2 > scaled.denominator || (rem * 2 == scaled.denominator && q.odd?)
        when :away then rem * 2 >= scaled.denominator
        when :zero then false
        when :up then sign.zero? && !rem.zero?
        when :down then sign == 1 && !rem.zero?
        else raise 'mode'
        end
  q += 1 if inc
  if q >= (1 << 24)
    q >>= 1
    shift += 1
  end
  if shift > 104
    infinite = [:nearest, :away].include?(mode) || (mode == :up && sign.zero?) || (mode == :down && sign == 1)
    return (sign << 31) | (infinite ? 0x7f800000 : 0x7f7fffff)
  end
  return sign << 31 if q.zero?
  if shift == -149 && q < (1 << 23)
    (sign << 31) | q
  else
    (sign << 31) | ((shift + 150) << 23) | (q & 0x7fffff)
  end
end
if $PROGRAM_NAME == __FILE__
  # These include even and odd halfway significands, an exact subnormal,
  # a halfway subnormal, and the maximum finite binary32 value.
  checks = {
    [0x3ff0000010000000, :nearest] => 0x3f800000,
    [0x3ff0000010000000, :away] => 0x3f800001,
    [0x3ff0000030000000, :nearest] => 0x3f800002,
    [0x36a0000000000000, :nearest] => 0x00000001,
    [0x3690000000000000, :nearest] => 0x00000000,
    [0x3690000000000000, :away] => 0x00000001,
    [0xb690000000000000, :down] => 0x80000001,
    [0xb690000000000000, :up] => 0x80000000,
    [0x47efffffe0000000, :nearest] => 0x7f7fffff,
    [0x47f0000000000000, :zero] => 0x7f7fffff,
    [0x47f0000000000000, :nearest] => 0x7f800000
  }
  checks.each do |(bits, mode), expected|
    got = narrow(bits, mode)
    abort '%016x %s: got %08x expected %08x' % [bits, mode, got, expected] if got != expected
  end
  random = Random.new(292)
  50_000.times do
    bits = random.rand(1 << 64)
    next if ((bits >> 52) & 2047) == 2047
    host = [bits].pack('Q>').unpack1('G')
    expected = [host].pack('g').unpack1('N')
    got = narrow(bits, :nearest)
    abort '%016x: got %08x expected %08x' % [bits, got, expected] if got != expected
  end
  if ARGV.empty?
    puts 'Boundary checks and 50000 finite random nearest cases passed'
  else
    # Include neighbors of the exponent boundaries and exact halfway values.
    seeds = checks.keys.map(&:first) + [0, 1, 0x0010000000000000,
      0x380fffffc0000000, 0x3810000000000000, 0x7ff0000000000000,
      0x7ff0000000000001, 0x7ff8000000000001]
    values = seeds.flat_map { |v| [v, v ^ (1 << 63), v - 1, v + 1] }
                  .select { |v| v.between?(0, (1 << 64) - 1) }
    512.times { values << random.rand(1 << 64) }
    File.open(ARGV.fetch(0), 'w') do |file|
      file.puts 'static const struct { unsigned high, low, result[5]; } narrow_vectors[] = {'
      values.uniq.each do |bits|
        results = [:nearest, :zero, :down, :up, :away].map { |mode| narrow(bits, mode) }
        file.puts '  {0x%08xU,0x%08xU,{%s}},' %
                  [bits >> 32, bits & 0xffffffff,
                   results.map { |v| '0x%08xU' % v }.join(',')]
      end
      file.puts '};'
    end
  end
end
