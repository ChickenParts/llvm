#!/usr/bin/env ruby
# Build the Linux hard-float ABI smoke test with a supplied compiler and sysroot.
require 'fileutils'

abort "usage: ruby #{$PROGRAM_NAME} CLANG SYSROOT CRT1 LIBCDIR LLD OUTDIR [HARD_BUILTINS [MLIBC_ANSI_HEADERS]]" unless (6..8).cover?(ARGV.size)
cc, sysroot, crt1, libcdir, ld, out, builtins, mlibc_headers = ARGV.map { |p| File.expand_path(p) }
[cc, sysroot, crt1, libcdir, ld].each { |p| abort "missing #{p}" unless File.exist?(p) }
abort "missing #{builtins}" if builtins && !File.file?(builtins)
abort "missing #{mlibc_headers}" if mlibc_headers && !File.directory?(mlibc_headers)
paths = [cc, sysroot, crt1, libcdir, ld, out, builtins, mlibc_headers, File.expand_path(__dir__)].compact
abort 'paths containing spaces are not supported' if paths.any? { |p| p.match?(/\s/) }
FileUtils.mkdir_p(out)
src = File.expand_path(__dir__)
runtime_fma = File.expand_path('../../../../compiler-rt/lib/builtins/m68k/hard-float-strict-fma.c', src)
host_cc = ENV.fetch('M68K_NATIVE_FPU_HOST_CC', 'clang')
File.write(File.join(out, 'build.ninja'), <<~NINJA)
  cc = #{cc}
  host_cc = #{host_cc}
  sysroot = #{sysroot}
  libcdir = #{libcdir}
  ld = #{ld}
  flags = --target=m68k-linux-gnu --sysroot=$sysroot -mcpu=M68040 -mhard-float -malign-int -mcmodel=large -O2 -fno-stack-protector
  rule cc
    command = $cc $flags -fPIC -c $in -o $out
  rule cc_sqrt
    command = $cc $flags -fno-math-errno -fPIC -c $in -o $out
  rule gen_vectors
    command = ruby $in $out
  rule gen_fpclass
    command = ruby $in #{out}/strict-fpclass-generated.ll #{out}/strict-fpclass-generated.h
  rule cc_vectors
    command = $cc $flags -fPIC -I#{out} -c $in -o $out
  rule host_ubsan
    command = $host_cc -std=gnu11 -O2 -fsanitize=undefined -fno-sanitize-recover=undefined -I#{out} $in -o $out
  rule cc_mlibc
    command = $cc $flags -fPIC -fno-builtin #{mlibc_headers ? "-I#{mlibc_headers}" : ''} -c $in -o $out
  rule shared
    command = $cc $flags --ld-path=$ld -shared -fPIC -nostdlib -Wl,-m,m68kchickenos -Wl,-soname,lib292mul.so $in -o $out
  rule link
    command = $cc $flags --ld-path=$ld -Wl,-m,m68kchickenos -nostdlib -no-pie -Wl,--dynamic-linker,/lib/ld.so -Wl,-rpath,/usr/lib #{crt1} $in -L$libcdir -Wl,-rpath-link,$libcdir -lc -o $out
  #{builtins ? "build strict-fpclass-generated.ll strict-fpclass-generated.h: gen_fpclass #{src}/strict-fpclass-generate.rb\nbuild strict-fpclass-ir.o: cc strict-fpclass-generated.ll\nbuild strict-fpclass-guest.o: cc_vectors #{src}/strict-fpclass-guest.c | strict-fpclass-generated.h\nbuild strict-fpclass-guest: link strict-fpclass-ir.o strict-fpclass-guest.o #{builtins}" : ''}
  #{builtins ? "build strict-int-double-vectors.h: gen_vectors #{src}/strict-int-double-oracle.rb\nbuild strict-int-double.o: cc_vectors #{src}/strict-int-double.c | strict-int-double-vectors.h\nbuild strict-int-double-ir.o: cc #{src}/strict-int-double.ll\nbuild strict-int-double-observe.o: cc #{src}/strict-int-double-observe.S\nbuild strict-int-double: link strict-int-double.o strict-int-double-ir.o strict-int-double-observe.o #{builtins}\ndefault strict-int-double" : ''}
  #{builtins ? "build strict-sign.o: cc #{src}/strict-sign.c\nbuild strict-sign-ir.o: cc #{src}/strict-sign.ll\nbuild strict-sign-observe.o: cc #{src}/strict-sign-observe.S\nbuild strict-sign: link strict-sign.o strict-sign-ir.o strict-sign-observe.o #{builtins}\ndefault strict-sign" : ''}
  #{builtins ? "build strict-int64-vectors.h: gen_vectors #{src}/strict-int64-oracle.rb\nbuild strict-int64-kernels.o: cc_vectors #{src}/strict-int64-kernels.c | strict-int64-vectors.h\nbuild strict-int64-kernels: link strict-int64-kernels.o #{builtins}\nbuild strict-int64.o: cc_vectors #{src}/strict-int64.c | strict-int64-vectors.h\nbuild strict-int64-ir.o: cc #{src}/strict-int64.ll\nbuild strict-int64-observe.o: cc #{src}/strict-int64-observe.S\nbuild strict-int64: link strict-int64.o strict-int64-ir.o strict-int64-observe.o #{builtins}\ndefault strict-int64-kernels strict-int64" : ''}
  #{builtins ? "build strict-narrow-int.o: cc #{src}/strict-narrow-int.c\nbuild strict-narrow-int-ir.o: cc #{src}/strict-narrow-int.ll\nbuild strict-narrow-int: link strict-narrow-int.o strict-narrow-int-ir.o #{builtins}\ndefault strict-narrow-int" : ''}
  #{builtins ? "build strict-rem-vectors.h: gen_vectors #{src}/strict-rem-oracle.rb\nbuild strict-rem-kernels.o: cc_vectors #{src}/strict-rem-kernels.c | strict-rem-vectors.h\nbuild strict-rem-kernels: link strict-rem-kernels.o #{builtins}\nbuild strict-rem.o: cc_vectors #{src}/strict-rem.c | strict-rem-vectors.h\nbuild strict-rem-ir.o: cc #{src}/strict-rem.ll\nbuild strict-rem: link strict-rem.o strict-rem-ir.o #{builtins}\ndefault strict-rem-kernels strict-rem" : ''}
  #{builtins ? "build strict-fma-vectors.h strict-fma64-vectors.h: gen_vectors #{src}/strict-fma-oracle.rb\nbuild strict-fma-bits.o: cc_vectors #{src}/strict-fma-bits.c | strict-fma-vectors.h\nbuild strict-fma-bits: link strict-fma-bits.o #{builtins}\nbuild strict-fma64-bits.o: cc_vectors #{src}/strict-fma64-bits.c | strict-fma64-vectors.h\nbuild strict-fma64-bits: link strict-fma64-bits.o #{builtins}\nbuild strict-fma64-host: host_ubsan #{src}/strict-fma64-host.c #{runtime_fma} | strict-fma-vectors.h strict-fma64-vectors.h\ndefault strict-fma-bits strict-fma64-bits" : ''}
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
  build hardware-trap-control.o: cc #{src}/hardware-trap-control.c
  build hardware-trap-control: link hardware-trap-control.o
  build strict: link strict.o strict-ops.o #{builtins}
  #{builtins ? "build call-result-vectors.h: gen_vectors #{src}/call-result-oracle.rb\nbuild call-result-decode.o: cc_vectors #{src}/call-result-decode.c | call-result-vectors.h\nbuild call-result-decode: link call-result-decode.o #{builtins}\nbuild strict-call-results.o: cc #{src}/strict-call-results.c\nbuild strict-call-results-ir.o: cc #{src}/strict-call-results.ll\nbuild strict-call-results-produce.o: cc #{src}/strict-call-results-produce.S\nbuild strict-call-results: link strict-call-results.o strict-call-results-ir.o strict-call-results-produce.o #{builtins}\ndefault call-result-decode strict-call-results" : ''}

  #{builtins ? "build strict-call-args.o: cc #{src}/strict-call-args.c\nbuild strict-call-args-ir.o: cc #{src}/strict-call-args.ll\nbuild strict-call-args-observe.o: cc #{src}/strict-call-args-observe.S\nbuild strict-call-args: link strict-call-args.o strict-call-args-ir.o strict-call-args-observe.o #{builtins}\ndefault strict-call-args" : ''}
  #{builtins ? "build muldiv.o: cc #{src}/muldiv.c\nbuild muldiv: link muldiv.o #{builtins}\nbuild muldiv-vectors.h: gen_vectors #{src}/muldiv-oracle.rb\nbuild muldiv-vectors.o: cc_vectors #{src}/muldiv-vectors.c | muldiv-vectors.h\nbuild muldiv-vectors: link muldiv-vectors.o #{builtins}\nbuild muldiv-precision.o: cc_vectors #{src}/muldiv-precision.c | muldiv-vectors.h\nbuild muldiv-precision-call.o: cc #{src}/muldiv-precision.S\nbuild muldiv-precision: link muldiv-precision.o muldiv-precision-call.o #{builtins}\nbuild strict-compare.o: cc #{src}/strict-compare.c\nbuild strict-compare-ir.o: cc #{src}/strict-compare.ll\nbuild strict-compare: link strict-compare.o strict-compare-ir.o #{builtins}\nbuild strict-chain.o: cc #{src}/strict-chain.c\nbuild strict-chain-ir.o: cc #{src}/strict-chain.ll\nbuild strict-chain-call.o: cc #{src}/strict-chain-call.S\nbuild strict-chain: link strict-chain.o strict-chain-ir.o strict-chain-call.o #{builtins}\nbuild strict-muldiv-vectors.h: gen_vectors #{src}/strict-muldiv-oracle.rb\nbuild strict-muldiv-bits.o: cc_vectors #{src}/strict-muldiv-bits.c | strict-muldiv-vectors.h\nbuild strict-muldiv-bits: link strict-muldiv-bits.o #{builtins}\nbuild strict-muldiv.o: cc_vectors #{src}/strict-muldiv.c | strict-muldiv-vectors.h\nbuild strict-muldiv-ir.o: cc #{src}/strict-muldiv.ll\nbuild strict-muldiv-call.o: cc #{src}/strict-muldiv-call.S\nbuild strict-muldiv: link strict-muldiv.o strict-muldiv-ir.o strict-muldiv-call.o #{builtins}\nbuild strict-sqrt-vectors.h: gen_vectors #{src}/strict-sqrt-oracle.rb\nbuild strict-sqrt-control.o: cc_vectors #{src}/strict-sqrt-control.c | strict-sqrt-vectors.h\nbuild strict-sqrt-control: link strict-sqrt-control.o #{builtins}\nbuild strict-sqrt-bits.o: cc_vectors #{src}/strict-sqrt-bits.c | strict-sqrt-vectors.h\nbuild strict-sqrt-bits: link strict-sqrt-bits.o #{builtins}\nbuild strict-sqrt.o: cc_vectors #{src}/strict-sqrt.c | strict-sqrt-vectors.h\nbuild strict-sqrt-ir.o: cc #{src}/strict-sqrt.ll\nbuild strict-sqrt-call.o: cc #{src}/strict-sqrt-call.S\nbuild strict-sqrt: link strict-sqrt.o strict-sqrt-ir.o strict-sqrt-call.o #{builtins}\nbuild strict-add-vectors.h: gen_vectors #{src}/strict-add-oracle.rb\nbuild strict-add-control.o: cc_vectors #{src}/strict-add-control.c | strict-add-vectors.h\nbuild strict-add-control: link strict-add-control.o #{builtins}\nbuild strict-add-bits.o: cc_vectors #{src}/strict-add-bits.c | strict-add-vectors.h\nbuild strict-add-bits: link strict-add-bits.o #{builtins}\nbuild strict-add.o: cc_vectors #{src}/strict-add.c | strict-add-vectors.h\nbuild strict-add-ir.o: cc #{src}/strict-add.ll\nbuild strict-add-call.o: cc #{src}/strict-add-call.S\nbuild strict-add: link strict-add.o strict-add-ir.o strict-add-call.o #{builtins}\nbuild strict-compare-bits.o: cc #{src}/strict-compare-bits.c\nbuild strict-compare-bits: link strict-compare-bits.o #{builtins}\nbuild strict-compare-raw.o: cc #{src}/strict-compare-raw.c\nbuild strict-compare-raw-ir.o: cc #{src}/strict-compare-raw.ll\nbuild strict-compare-raw: link strict-compare-raw.o strict-compare-raw-ir.o #{builtins}\nbuild strict-int-vectors.h: gen_vectors #{src}/strict-int-oracle.rb\nbuild strict-int.o: cc_vectors #{src}/strict-int.c | strict-int-vectors.h\nbuild strict-int-ir.o: cc #{src}/strict-int.ll\nbuild strict-int-observe.o: cc #{src}/strict-int-observe.S\nbuild strict-int: link strict-int.o strict-int-ir.o strict-int-observe.o #{builtins}\nbuild strict-int-precision.o: cc_vectors #{src}/strict-int-precision.c | strict-int-vectors.h\nbuild strict-int-precision: link strict-int-precision.o strict-int-ir.o #{builtins}\nbuild strict-fptoi-vectors.h: gen_vectors #{src}/strict-fptoi-oracle.rb\nbuild strict-fptoi.o: cc_vectors #{src}/strict-fptoi.c | strict-fptoi-vectors.h\nbuild strict-fptoi-ir.o: cc #{src}/strict-fptoi.ll\nbuild strict-fptoi-call.o: cc #{src}/strict-fptoi-call.S\nbuild strict-fptoi: link strict-fptoi.o strict-fptoi-ir.o strict-fptoi-call.o #{builtins}\nbuild strict-narrow-vectors.h: gen_vectors #{src}/strict-narrow-oracle.rb\nbuild strict-narrow-control.o: cc_vectors #{src}/strict-narrow-control.c | strict-narrow-vectors.h\nbuild strict-narrow-control: link strict-narrow-control.o #{builtins}\nbuild strict-narrow-bits.o: cc_vectors #{src}/strict-narrow-bits.c | strict-narrow-vectors.h\nbuild strict-narrow-bits: link strict-narrow-bits.o #{builtins}\nbuild strict-narrow-raise.o: cc #{src}/strict-narrow-raise.c\nbuild strict-narrow-raise: link strict-narrow-raise.o #{builtins}\nbuild strict-narrow.o: cc_vectors #{src}/strict-narrow.c | strict-narrow-vectors.h\nbuild strict-narrow-ir.o: cc #{src}/strict-narrow.ll\nbuild strict-narrow-call.o: cc #{src}/strict-narrow-call.S\nbuild strict-narrow: link strict-narrow.o strict-narrow-ir.o strict-narrow-call.o #{builtins}\nbuild strict-width-vectors.h: gen_vectors #{src}/strict-width-oracle.rb\nbuild strict-width.o: cc_vectors #{src}/strict-width.c | strict-width-vectors.h\nbuild strict-width-ir.o: cc #{src}/strict-width.ll\nbuild strict-width-call.o: cc #{src}/strict-width-call.S\nbuild strict-width: link strict-width.o strict-width-ir.o strict-width-call.o #{builtins}\nbuild muldiv-shared.o: cc #{src}/muldiv-shared.S\nbuild lib292mul.so: shared muldiv-shared.o #{builtins}\nbuild muldiv-shared-call.o: cc #{src}/muldiv-shared-call.S\nbuild muldiv-shared: link muldiv-precision.o muldiv-shared-call.o lib292mul.so
" : ''}
  #{mlibc_headers ? "build mlibc.o: cc_mlibc #{src}/mlibc.c\nbuild mlibc: link mlibc.o #{builtins}" : ''}
  #{builtins ? "build strict-copy-status-ir.o: cc #{src}/strict-copy-status.ll\nbuild strict-copy-status.o: cc #{src}/strict-copy-status.c\nbuild strict-copy-status-call.o: cc #{src}/strict-copy-status-call.S\nbuild strict-copy-status: link strict-copy-status.o strict-copy-status-ir.o strict-copy-status-call.o #{builtins}\ndefault strict-copy-status" : ""}
  default abi-addsub sqrt convert compare#{builtins ? ' strict muldiv muldiv-vectors muldiv-precision muldiv-shared strict-compare strict-chain strict-muldiv-bits strict-muldiv strict-sqrt-control strict-sqrt-bits strict-sqrt strict-add-control strict-add-bits strict-add strict-compare-bits strict-compare-raw strict-int strict-int-precision strict-fptoi strict-narrow-control strict-narrow-bits strict-narrow-raise strict-narrow strict-width strict-fma-bits strict-fma64-bits' : ''}#{mlibc_headers ? ' mlibc' : ''}
NINJA
ninja_targets = ENV.fetch('M68K_NATIVE_FPU_TARGETS', '').split
abort 'Ninja build failed' unless system('ninja', '-C', out, *ninja_targets)
