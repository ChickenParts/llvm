#!/usr/bin/env ruby
# Build the Linux hard-float ABI smoke test with a supplied compiler and sysroot.
require 'fileutils'

abort "usage: ruby #{$PROGRAM_NAME} CLANG SYSROOT CRT1 LIBCDIR LLD OUTDIR" unless ARGV.size == 6
cc, sysroot, crt1, libcdir, ld, out = ARGV.map { |p| File.expand_path(p) }
[cc, sysroot, crt1, libcdir, ld].each { |p| abort "missing #{p}" unless File.exist?(p) }
paths = [cc, sysroot, crt1, libcdir, ld, out, File.expand_path(__dir__)]
abort 'paths containing spaces are not supported' if paths.any? { |p| p.match?(/\s/) }
FileUtils.mkdir_p(out)
src = File.expand_path(__dir__)
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  cc = #{cc}
  sysroot = #{sysroot}
  libcdir = #{libcdir}
  ld = #{ld}
  flags = --target=m68k-linux-gnu --sysroot=$sysroot -mcpu=M68040 -mhard-float -malign-int -mcmodel=large -O2 -fno-stack-protector
  rule cc
    command = $cc $flags -fPIC -c $in -o $out
  rule cc_sqrt
    command = $cc $flags -fno-math-errno -fPIC -c $in -o $out
  rule link
    command = $cc $flags --ld-path=$ld -Wl,-m,m68kchickenos -nostdlib -no-pie -Wl,--dynamic-linker,/lib/ld.so -Wl,-rpath,/usr/lib #{crt1} $in -L$libcdir -Wl,-rpath-link,$libcdir -lc -o $out
  build ops.o: cc #{src}/ops.c
  build main.o: cc #{src}/main.c
  build oracle.o: cc #{src}/oracle.S
  build sqrt.o: cc_sqrt #{src}/sqrt.c
  build convert.o: cc #{src}/convert.c
  build compare.o: cc #{src}/compare.c
  build strict.o: cc #{src}/strict.c
  build strict-ops.o: cc #{src}/strict.ll
  build abi-addsub: link ops.o main.o oracle.o
  build sqrt: link sqrt.o
  build convert: link convert.o
  build compare: link compare.o
  build strict: link strict.o strict-ops.o
  default abi-addsub sqrt convert compare strict
NINJA
abort 'Ninja build failed' unless system('ninja', '-C', out)
