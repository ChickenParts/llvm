#!/usr/bin/env ruby
# Generate deterministic IEEE multiply/divide vectors using exact rationals.
def pow2(e)
  e >= 0 ? Rational(1 << e, 1) : Rational(1, 1 << -e)
end

def quantize(x, precision, emin, emax, mode)
  neg = x.negative?
  v = x.abs
  e = v.numerator.bit_length - v.denominator.bit_length
  e -= 1 if v < pow2(e)
  step = pow2([e - precision + 1, emin - precision + 1].max)
  scaled = v / step
  q, rem = scaled.numerator.divmod(scaled.denominator)
  unless rem.zero?
    inc = case mode
    when :nearest then 2 * rem > scaled.denominator || (2 * rem == scaled.denominator && q.odd?)
    when :up then !neg
    when :down then neg
    else false
    end
    q += 1 if inc
  end
  value = q * step
  max = ((1 << precision) - 1) * pow2(emax - precision + 1)
  if value > max
    infinity = mode == :nearest || (mode == :up && !neg) || (mode == :down && neg)
    return neg ? :negative_infinity : :positive_infinity if infinity
    value = max
  end
  neg ? -value : value
end

def bits_to_rat(bits, frac, bias)
  sign = bits >> (frac + (bias + 1).bit_length) == 0 ? 1 : -1
  exponent = (bits >> frac) & (2 * bias + 1)
  significand = bits & ((1 << frac) - 1)
  exponent.zero? ? sign * significand * pow2(1 - bias - frac) :
                   sign * (significand | (1 << frac)) * pow2(exponent - bias - frac)
end

def to_bits(value, neg, frac, bias)
  sign = neg ? (1 << (frac + (bias + 1).bit_length)) : 0
  max_exp = (2 * bias + 1) << frac
  return sign | max_exp if value == :positive_infinity || value == :negative_infinity
  return sign if value.zero?
  v = value.abs
  e = v.numerator.bit_length - v.denominator.bit_length
  e -= 1 if v < pow2(e)
  return sign | (v / pow2(1 - bias - frac)).to_i if e < 1 - bias
  sign | ((e + bias) << frac) | ((v / pow2(e - frac)).to_i - (1 << frac))
end

def vectors(frac, bias, exp_pairs, seed)
  rng = Random.new(seed)
  modes = [:nearest, :zero, :down, :up]
  exp_bits = (bias + 1).bit_length
  rows = 72.times.map do |i|
    es = exp_pairs[i % exp_pairs.size]
    a, b = es.map do |e|
      fraction = rng.rand(1 << frac)
      fraction = 1 if e.zero? && fraction.zero?
      (rng.rand(2) << (frac + exp_bits)) | (e << frac) | fraction
    end
    av = bits_to_rat(a, frac, bias)
    bv = bits_to_rat(b, frac, bias)
    results = [av * bv, av / bv].map do |v|
      modes.map { |m| to_bits(quantize(v, frac + 1, 1 - bias, bias, m), v.negative?, frac, bias) }
    end
    [a, b, results]
  end
  if frac == 52
    a = 0x1ff29bfd8fd21a01
    b = 0x2005128dab31988e
    av = bits_to_rat(a, frac, bias); bv = bits_to_rat(b, frac, bias)
    results = [av * bv, av / bv].map do |v|
      modes.map { |m| to_bits(quantize(v, frac + 1, 1 - bias, bias, m), v.negative?, frac, bias) }
    end
    rows << [a, b, results]
  end
  rows
end

def emit(name, type, suffix, rows)
  fmt = type == 'unsigned' ? '0x%08x' : '0x%016x'
  c = ->(n) { (fmt % n) + suffix }
  body = rows.map do |a, b, results|
    groups = results.map { |r| '{' + r.map { |n| c.call(n) }.join(', ') + '}' }
    "  {#{c.call(a)}, #{c.call(b)}, {#{groups.join(', ')}}}"
  end.join(",\n")
  "static volatile struct { #{type} a, b, expected[2][4]; } #{name}[] = {\n#{body}\n};\n"
end

v32 = vectors(23, 127, [[63, 64], [1, 126], [254, 128], [127, 127], [1, 1], [254, 254], [127, 100], [0, 127], [127, 0]], 29211)
v64 = vectors(52, 1023, [[511, 512], [1, 1022], [2046, 1024], [1023, 1023], [1, 1], [2046, 2046], [1023, 970], [0, 1023], [1023, 0]], 29210)
File.write(ARGV.fetch(0), emit('f32_vectors', 'unsigned', 'U', v32) + emit('f64_vectors', 'unsigned long long', 'ULL', v64))
