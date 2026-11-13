#!/usr/bin/env ruby
# Exact finite IEEE binary addition/subtraction reference. No host FP rounding is
# used by the oracle; the optional self-check compares nearest results to Ruby.
def format_for(width)
  width == 32 ? [8, 23, 127] : [11, 52, 1023]
end

def decode(bits, width)
  eb, fb, bias = format_for(width)
  sign = bits >> (width - 1)
  exp = (bits >> fb) & ((1 << eb) - 1)
  frac = bits & ((1 << fb) - 1)
  raise 'nonfinite input' if exp == (1 << eb) - 1
  mantissa = exp.zero? ? frac : (1 << fb) | frac
  power = (exp.zero? ? 1 - bias : exp - bias) - fb
  value = power >= 0 ? Rational(mantissa << power) : Rational(mantissa, 1 << -power)
  sign.zero? ? value : -value
end

def add_bits(a, b, width, mode, subtract = false)
  eb, fb, bias = format_for(width)
  b ^= 1 << (width - 1) if subtract
  x = decode(a, width) + decode(b, width)
  if x.zero?
    sign_bit = 1 << (width - 1)
    return a if (a & ~sign_bit).zero? && a == b
    return (mode == :down ? 1 : 0) << (width - 1)
  end
  sign = x.negative? ? 1 : 0
  x = x.abs
  exponent = x.numerator.bit_length - x.denominator.bit_length
  p2 = exponent >= 0 ? Rational(1 << exponent) : Rational(1, 1 << -exponent)
  exponent -= 1 if x < p2
  shift = [exponent - fb, 1 - bias - fb].max
  scaled = shift >= 0 ? x / (1 << shift) : x * (1 << -shift)
  q, rem = scaled.numerator.divmod(scaled.denominator)
  increment = case mode
              when :nearest then rem * 2 > scaled.denominator || (rem * 2 == scaled.denominator && q.odd?)
              when :away then rem * 2 >= scaled.denominator
              when :zero then false
              when :up then sign.zero? && !rem.zero?
              when :down then sign == 1 && !rem.zero?
              else raise 'invalid rounding mode'
              end
  q += 1 if increment
  if q >= (1 << (fb + 1))
    q >>= 1
    shift += 1
  end
  max_shift = bias - fb
  if shift > max_shift
    inf = [:nearest, :away].include?(mode) || (mode == :up && sign.zero?) || (mode == :down && sign == 1)
    exp_bits = (1 << eb) - 1
    return (sign << (width - 1)) | (inf ? exp_bits << fb : ((exp_bits - 1) << fb) | ((1 << fb) - 1))
  end
  sign_bits = sign << (width - 1)
  return sign_bits if q.zero?
  return sign_bits | q if shift == 1 - bias - fb && q < (1 << fb)
  sign_bits | ((shift + fb + bias) << fb) | (q & ((1 << fb) - 1))
end

if $PROGRAM_NAME == __FILE__
  checks = [
    [0x3f800000, 0x33800000, 32, :nearest, false, 0x3f800000],
    [0x3f800000, 0x33800000, 32, :away, false, 0x3f800001],
    [0x3f800000, 0x3f800000, 32, :down, true, 0x80000000],
    [0, 0, 32, :down, false, 0],
    [0x80000000, 0x80000000, 32, :nearest, false, 0x80000000],
    [0x00800000, 0x007fffff, 32, :nearest, true, 1],
    [0x7f7fffff, 0x7f7fffff, 32, :zero, false, 0x7f7fffff],
    [0x7f7fffff, 0x7f7fffff, 32, :nearest, false, 0x7f800000]
  ]
  checks.each do |a, b, width, mode, subtract, expected|
    got = add_bits(a, b, width, mode, subtract)
    abort 'boundary check failed: %x %x got %x expected %x' % [a, b, got, expected] unless got == expected
  end
  random = Random.new(29201)
  20_000.times do
    a, b = Array.new(2) { random.rand(1 << 64) }
    next if ((a >> 52) & 2047) == 2047 || ((b >> 52) & 2047) == 2047
    host_a = [a].pack('Q>').unpack1('G')
    host_b = [b].pack('Q>').unpack1('G')
    expected = [host_a + host_b].pack('G').unpack1('Q>')
    got = add_bits(a, b, 64, :nearest)
    abort 'host nearest mismatch: %x %x got %x expected %x' % [a, b, got, expected] unless got == expected
  end
  if ARGV.empty?
    puts 'finite addition boundaries and 20000 random nearest checks passed'
  else
    modes = [:nearest, :zero, :down, :up, :away]
    File.open(ARGV.fetch(0), 'w') do |out|
      [32, 64].each do |width|
        eb, fb, = format_for(width)
        nonfinite = ((1 << eb) - 1) << fb
        seeds = width == 32 ? [0, 1, 0x007fffff, 0x00800000, 0x33800000, 0x3f800000, 0x7f7fffff] :
                              [0, 1, 0x000fffffffffffff, 0x0010000000000000, 0x3ca0000000000000, 0x3ff0000000000000, 0x7fefffffffffffff]
        vals = seeds.flat_map { |v| [v, v | (1 << (width - 1))] }
        pairs = vals.product(vals)
        512.times do
          a, b = Array.new(2) { random.rand(1 << width) }
          next if (a & nonfinite) == nonfinite || (b & nonfinite) == nonfinite
          pairs << [a, b]
        end
        # Nearby exponents exercise cancellation and the guard/sticky boundary,
        # which uniform random encodings rarely reach.
        512.times do
          exponent = random.rand((1 << eb) - 1)
          sign = random.rand(2) << (width - 1)
          fraction = random.rand(1 << fb)
          a = sign | (exponent << fb) | fraction
          delta = [-4, -1, 0, 1, 4].sample(random: random)
          exponent_b = [[exponent + delta, 0].max, (1 << eb) - 2].min
          b = (random.rand(2) << (width - 1)) | (exponent_b << fb) |
              (random.rand(2).zero? ? fraction : random.rand(1 << fb))
          pairs << [a, b]
        end
        out.puts "static const struct { unsigned long long a,b,result[10]; } add#{width}_vectors[] = {"
        pairs.each do |a, b|
          results = [false, true].flat_map { |sub| modes.map { |mode| add_bits(a,b,width,mode,sub) } }
          out.puts '  {0x%xULL,0x%xULL,{%s}},' % [a,b,results.map { |v| '0x%xULL' % v }.join(',')]
        end
        out.puts '};'
      end
    end
  end
end
