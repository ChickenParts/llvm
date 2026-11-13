#!/usr/bin/env ruby
require 'fileutils'
abort "usage: ruby #{$PROGRAM_NAME} CLANG SYSROOT CRT1 LIBCDIR LLD OUTDIR SOFT_BUILTINS MLIBC_ANSI_HEADERS" unless ARGV.size == 8
cc, sysroot, crt1, libcdir, ld, out, builtins, headers = ARGV.map { |p| File.expand_path(p) }
[cc, sysroot, crt1, libcdir, ld, builtins, headers].each { |p| abort "missing #{p}" unless File.exist?(p) }
src = File.expand_path(__dir__)
fenv_test = File.expand_path('../../../tests/ansi/m68k-fenv-soft.c', headers)
abort 'paths containing spaces are not supported' if [cc, sysroot, crt1, libcdir, ld, out, builtins, headers, src].any? { |p| p.match?(/\s/) }
FileUtils.mkdir_p(out)
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  cc = #{cc}
  sysroot = #{sysroot}
  libcdir = #{libcdir}
  ld = #{ld}
  flags = --target=m68k-linux-gnu --sysroot=$sysroot -mcpu=M68040 -msoft-float -malign-int -mcmodel=large -O2 -fno-stack-protector
  rule cc
    command = $cc $flags -fPIC -fno-builtin -I#{headers} -c $in -o $out
  rule link
    command = $cc $flags --ld-path=$ld -Wl,-m,m68kchickenos -nostdlib -no-pie -Wl,--dynamic-linker,/lib/ld.so -Wl,-rpath,/usr/lib #{crt1} $in -L$libcdir -Wl,-rpath-link,$libcdir -lc -o $out
  build mlibc-soft.o: cc #{src}/mlibc-soft.c
  build muldiv-soft.o: cc #{src}/muldiv-soft.c
  build mlibc-soft: link mlibc-soft.o #{builtins}
  build muldiv-soft: link muldiv-soft.o #{builtins}
  #{File.file?(fenv_test) ? "build mlibc-fenv-soft.o: cc #{fenv_test}\nbuild mlibc-fenv-soft: link mlibc-fenv-soft.o #{builtins}" : ''}
  default mlibc-soft muldiv-soft#{File.file?(fenv_test) ? ' mlibc-fenv-soft' : ''}
NINJA
abort 'Ninja build failed' unless system('ninja', '-C', out)
