#!/usr/bin/env ruby
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Generate every legal scalar FPClassTest mask against a strict raw graph.
abort "usage: ruby #{$PROGRAM_NAME} OUT_LL OUT_H" unless ARGV.size == 2
File.open(ARGV[0], 'w') do |f|
  %w[32 64].each do |width|
    ty = width == '32' ? 'float' : 'double'
    f.puts "declare #{ty} @llvm.experimental.constrained.fadd.f#{width}(#{ty}, #{ty}, metadata, metadata)"
    f.puts "declare i1 @llvm.is.fpclass.f#{width}(#{ty}, i32 immarg)"
  end
  %w[32 64].each do |width|
    ty = width == '32' ? 'float' : 'double'
    1024.times do |mask|
      f.puts <<~IR
        define i32 @class#{width}_#{mask}(i#{width} %bits, i32 %pick) strictfp {
          %input = bitcast i#{width} %bits to #{ty}
          %sum = call #{ty} @llvm.experimental.constrained.fadd.f#{width}(#{ty} 1.000000e+00, #{ty} 1.000000e+00, metadata !"round.dynamic", metadata !"fpexcept.strict")
          %choose = icmp ne i32 %pick, 0
          %v = select i1 %choose, #{ty} %sum, #{ty} %input
          %r = call i1 @llvm.is.fpclass.f#{width}(#{ty} %v, i32 #{mask})
          %result = zext i1 %r to i32
          ret i32 %result
        }
      IR
    end
  end
end
File.open(ARGV[1], 'w') do |f|
  %w[32 64].each do |width|
    1024.times { |i| f.puts "extern unsigned class#{width}_#{i}(uint#{width}_t, unsigned);" }
    f.puts "static unsigned (*const tests#{width}[1024])(uint#{width}_t, unsigned) = {"
    1024.times { |i| f.puts "class#{width}_#{i}," }
    f.puts '};'
  end
end
