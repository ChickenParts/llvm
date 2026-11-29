# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Generate independent host-Float comparison vectors, including NaN payloads.
out = ARGV.fetch(0)
rng = Random.new(0x292)
rows = []
[32, 64].each do |w|
  frac = w == 32 ? 23 : 52
  sign = 1 << (w - 1)
  exp = ((1 << (w == 32 ? 8 : 11)) - 1) << frac
  quiet = 1 << (frac - 1)
  specials = [0, sign, 1, sign | 1, exp, sign | exp,
              exp | 1, sign | exp | 2, exp | quiet | 3,
              sign | exp | quiet | 4, (w == 32 ? 0x3f800000 : 0x3ff0000000000000)]
  pairs = specials.product(specials)
  500.times { pairs << [rng.rand(1 << w), rng.rand(1 << w)] }
  nan = ->(v) { (v & exp) == exp && (v & ((1 << frac) - 1)) != 0 }
  snan = ->(v) { nan.call(v) && (v & quiet) == 0 }
  number = ->(v) { w == 32 ? [v].pack('L>').unpack1('g') : [v].pack('Q>').unpack1('G') }
  pairs.each do |a, b|
    4.times do |op|
      max = op & 1
      propagate = op >= 2
      invalid = snan.call(a) || snan.call(b)
      result = if invalid
                 (snan.call(a) ? a : b) | quiet
               elsif nan.call(a)
                 (propagate || nan.call(b)) ? a : b
               elsif nan.call(b)
                 propagate ? b : a
               elsif (a & ~sign) == 0 && (b & ~sign) == 0
                 max == 1 ? a & b : a | b
               elsif max == 1
                 number.call(a) >= number.call(b) ? a : b
               else
                 number.call(a) <= number.call(b) ? a : b
               end
      rows << [a,b,result,w,op,invalid ? 1 : 0]
    end
  end
end
File.open(out,'w') do |f|
  f.puts '#include <stdint.h>'
  f.puts 'static const struct { uint64_t a,b,result; unsigned width,max,invalid; } minmax_vectors[] = {'
  rows.each { |a,b,r,w,m,i| f.puts "{UINT64_C(0x#{a.to_s(16)}),UINT64_C(0x#{b.to_s(16)}),UINT64_C(0x#{r.to_s(16)}),#{w},#{m},#{i}}," }
  f.puts '};'
  f.puts 'static const unsigned minmax_vector_count = sizeof(minmax_vectors)/sizeof(minmax_vectors[0]);'
end
