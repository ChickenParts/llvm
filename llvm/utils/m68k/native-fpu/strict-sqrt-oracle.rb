#!/usr/bin/env ruby
# Exact rational square-root rounding reference for nonnegative finite inputs.
def sqrt_bits(bits, width, mode)
  eb, fb, bias = width == 32 ? [8, 23, 127] : [11, 52, 1023]
  sign = bits >> (width - 1)
  exponent = (bits >> fb) & ((1 << eb) - 1)
  fraction = bits & ((1 << fb) - 1)
  raise 'nonfinite input' if exponent == (1 << eb) - 1
  return bits if exponent.zero? && fraction.zero?
  raise 'negative input' unless sign.zero?
  mantissa = exponent.zero? ? fraction : (1 << fb) | fraction
  power = (exponent.zero? ? 1 - bias : exponent - bias) - fb
  x = power >= 0 ? Rational(mantissa << power) : Rational(mantissa, 1 << -power)
  e = x.numerator.bit_length - x.denominator.bit_length
  p2 = e >= 0 ? Rational(1 << e) : Rational(1, 1 << -e)
  e -= 1 if x < p2
  e = e.div(2)
  shift = e - fb
  scaled = shift >= 0 ? x / (1 << (2 * shift)) : x * (1 << (-2 * shift))
  q = Integer.sqrt(scaled.numerator / scaled.denominator)
  exact = q * q * scaled.denominator == scaled.numerator
  midpoint = 4 * scaled.numerator <=> (2 * q + 1)**2 * scaled.denominator
  increment = case mode
              when :nearest then midpoint.positive? || (midpoint.zero? && q.odd?)
              when :away then midpoint >= 0
              when :up then !exact
              when :zero, :down then false
              else raise 'invalid rounding mode'
              end
  q += 1 if increment
  if q == (1 << (fb + 1))
    q >>= 1
    e += 1
  end
  ((e + bias) << fb) | (q & ((1 << fb) - 1))
end

if $PROGRAM_NAME == __FILE__
  checks = [
    [0, 32, :nearest, 0], [0x80000000, 32, :up, 0x80000000],
    [0x3f800000, 32, :nearest, 0x3f800000],
    [0x40800000, 32, :nearest, 0x40000000],
    [0x40000000, 32, :nearest, 0x3fb504f3],
    [0x40000000, 32, :up, 0x3fb504f4],
    [0x4000000000000000, 64, :nearest, 0x3ff6a09e667f3bcd]
  ]
  checks.each do |bits, width, mode, expected|
    got = sqrt_bits(bits, width, mode)
    abort 'sqrt boundary mismatch %x got %x expected %x' % [bits, got, expected] unless got == expected
  end
  random = Random.new(29202)
  20_000.times do
    bits = random.rand(1 << 63)
    next if ((bits >> 52) & 2047) == 2047
    input = [bits].pack('Q>').unpack1('G')
    expected = [Math.sqrt(input)].pack('G').unpack1('Q>')
    got = sqrt_bits(bits, 64, :nearest)
    abort 'sqrt host mismatch %x got %x expected %x' % [bits, got, expected] unless got == expected
  end
  if ARGV.empty?
    puts 'square-root boundaries and 20000 random nearest checks passed'
  else
    modes = [:nearest, :zero, :down, :up, :away]
    File.open(ARGV.fetch(0), 'w') do |out|
      [32,64].each do |width|
        eb, fb = width == 32 ? [8,23] : [11,52]
        maxexp = ((1 << eb) - 1) << fb
        seeds = width == 32 ? [0,0x80000000,1,0x007fffff,0x00800000,0x3f800000,0x40000000,0x40800000,0x7f7fffff] :
                              [0,0x8000000000000000,1,0x000fffffffffffff,0x0010000000000000,0x3ff0000000000000,0x4000000000000000,0x4010000000000000,0x7fefffffffffffff]
        1024.times do
          bits = random.rand(1 << (width - 1))
          seeds << bits unless (bits & maxexp) == maxexp
        end
        out.puts "static const struct { unsigned long long input,result[5]; } sqrt#{width}_vectors[] = {"
        seeds.uniq.each do |bits|
          results = modes.map { |mode| sqrt_bits(bits,width,mode) }
          out.puts '  {0x%xULL,{%s}},' % [bits, results.map { |v| '0x%xULL' % v }.join(',')]
        end
        out.puts '};'
      end
    end
  end
end
