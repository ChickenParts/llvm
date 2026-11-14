#!/usr/bin/env ruby
# Decode binary64 using integer arithmetic, never host floating-point math.
bits = [0, 0x8000000000000000, 1, 0x8000000000000001,
        0x3fefffffffffffff, 0xbfefffffffffffff, 0x3ff0000000000000,
        0x3ff8000000000000, 0xbff8000000000000,
        0x41dfffffffc00000, 0x41dffffffff00000, 0x41e0000000000000,
        0xc1e0000000000000, 0xc1e0000000180000, 0xc1e0000000200000,
        0x41efffffffe00000, 0x41efffffffffffff, 0x41f0000000000000,
        0x7ff0000000000000, 0xfff0000000000000,
        0x7ff8000000000001, 0x7ff0000000000001]
rng = Random.new(292)
128.times { bits << rng.rand(1 << 64) }

def expected(bits, unsigned)
  neg = bits >> 63 != 0
  exp = (bits >> 52) & 0x7ff
  frac = bits & ((1 << 52) - 1)
  return [0, 0x80] if exp == 0x7ff
  return [0, 0] if exp.zero? && frac.zero?
  sig = exp.zero? ? frac : (1 << 52) | frac
  power = (exp.zero? ? -1022 : exp - 1023) - 52
  if power >= 0
    magnitude = sig << power
    rem = 0
  else
    magnitude, rem = sig.divmod(1 << -power)
  end
  invalid = unsigned ? (neg && magnitude != 0) || magnitude > 0xffffffff : magnitude > (neg ? 0x80000000 : 0x7fffffff)
  return [0, 0x80] if invalid
  value = neg ? -magnitude : magnitude
  [value & 0xffffffff, rem.zero? ? 0 : 8]
end
File.open(ARGV.fetch(0), 'w') do |f|
  f.puts 'static const struct { unsigned hi, lo, si, sf, ui, uf, sc, uc; } vectors[] = {'
  bits.each do |v|
    si, sf = expected(v, false)
    ui, uf = expected(v, true)
    snan = ((v >> 52) & 0x7ff) == 0x7ff && (v & ((1 << 52) - 1)) != 0 && (v & (1 << 51)).zero?
    sc = sf == 8 ? 0x200 : sf == 0x80 ? (snan ? 0x4000 : 0x2000) : 0
    uc = uf == 8 ? 0x200 : uf == 0x80 ? (snan ? 0x4000 : 0x2000) : 0
    f.puts '  {0x%08xU,0x%08xU,0x%08xU,0x%02xU,0x%08xU,0x%02xU,0x%04xU,0x%04xU},' % [v >> 32, v & 0xffffffff, si, sf, ui, uf, sc, uc]
  end
  f.puts '};'
  values32 = [0, 0x80000000, 1, 0x80000001, 0x3f7fffff, 0xbf7fffff,
              0x3f800000, 0x3fc00000, 0xbfc00000, 0x4effffff,
              0x4f000000, 0xcf000000, 0xcf000001, 0x4f7fffff,
              0x4f800000, 0x7f800000, 0xff800000, 0x7fc00001, 0x7f800001]
  128.times { values32 << rng.rand(1 << 32) }
  f.puts 'static const struct { unsigned bits, si, sf, ui, uf, sc, uc; } vectors32[] = {'
  values32.each do |v|
    sign = v >> 31 != 0
    exp = (v >> 23) & 0xff
    frac = v & 0x7fffff
    if exp == 0xff
      si = ui = 0; sf = uf = 0x80
    else
      sig = exp.zero? ? frac : (1 << 23) | frac
      power = (exp.zero? ? -126 : exp - 127) - 23
      mag, rem = power >= 0 ? [sig << power, 0] : sig.divmod(1 << -power)
      value = (sign ? -mag : mag) & 0xffffffff
      si, sf = mag > (sign ? 0x80000000 : 0x7fffffff) ? [0, 0x80] : [value, rem.zero? ? 0 : 8]
      ui, uf = (sign && mag != 0) || mag > 0xffffffff ? [0, 0x80] : [value, rem.zero? ? 0 : 8]
    end
    snan = exp == 0xff && frac != 0 && (frac & 0x400000).zero?
    sc = sf == 8 ? 0x200 : sf == 0x80 ? (snan ? 0x4000 : 0x2000) : 0
    uc = uf == 8 ? 0x200 : uf == 0x80 ? (snan ? 0x4000 : 0x2000) : 0
    f.puts '  {0x%08xU,0x%08xU,0x%02xU,0x%08xU,0x%02xU,0x%04xU,0x%04xU},' % [v, si, sf, ui, uf, sc, uc]
  end
  f.puts '};'
end
