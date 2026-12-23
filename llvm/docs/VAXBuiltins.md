# VAX compiler-rt builtins

The VAX archive provides the compiler-rt helpers for 64-bit integer
multiplication, division, and remainder, along with software IEEE binary32
and binary64 arithmetic, comparisons, conversions, and complex multiplication
and division. LLVM VAX passes the
floating-point bit patterns in the ordinary CALLS argument list and returns
them in R0 for binary32 or R0 and R1 for binary64, with the low word first.
The software runtime uses round-to-nearest, ties-to-even.

Bare-metal VAX and ChickenOS mlibc select compiler-rt by default. Use
`--rtlib=compiler-rt` to select it explicitly. The
`-print-libgcc-file-name` compatibility query reports the archive path for
both targets. The ChickenOS driver first checks its own resource path and
then uses the freestanding VAX archive with the same builtins ABI.

The platform supplies `memcpy`, `memmove`, and `memset` when needed. Integer
division by zero and signed `INT64_MIN / -1` retain C's undefined behavior.

## Standalone build and staged install

Use a Clang build with the VAX backend and the matching LLVM archive tools:

```sh
CLANG=/path/to/clang
CLANGXX=/path/to/clang++
LLVM_AR=/path/to/llvm-ar
LLVM_RANLIB=/path/to/llvm-ranlib
LLVM_CMAKE_DIR=/path/to/llvm/lib/cmake/llvm
RESOURCE_DIR="$($CLANG --target=vax-unknown-none-elf -print-resource-dir)"
STAGE_ROOT=/path/to/stage

cmake -G Ninja \
  -DCMAKE_C_COMPILER="$CLANG" \
  -DCMAKE_CXX_COMPILER="$CLANGXX" \
  -DCMAKE_ASM_COMPILER="$CLANG" \
  -DCMAKE_AR="$LLVM_AR" \
  -DCMAKE_RANLIB="$LLVM_RANLIB" \
  -DLLVM_CMAKE_DIR="$LLVM_CMAKE_DIR" \
  -DCMAKE_INSTALL_PREFIX="$RESOURCE_DIR" \
  -C compiler-rt/cmake/caches/VAXBuiltins.cmake \
  -S compiler-rt/lib/builtins -B <build>
ninja -C <build> builtins
DESTDIR="$STAGE_ROOT" ninja -C <build> install-builtins

"$CLANG" -resource-dir="$STAGE_ROOT$RESOURCE_DIR" \
  --target=vax-unknown-none-elf --rtlib=compiler-rt \
  -print-libgcc-file-name
```

The query should resolve to the staged
`lib/vax-unknown-none-elf/libclang_rt.builtins.a` below Clang's resource
directory. A normal compile-and-link can request the archive with
`--target=vax-unknown-none-elf --rtlib=compiler-rt`.

## Rooster build profile

The maintained `clang/cmake/caches/RoosterBuiltins.cmake` profile keeps the
existing Rooster and IA-16 target matrix unchanged by default. Opt into the
VAX compiler-rt target with:

```sh
cmake -G Ninja -DROOSTER_BUILD_VAX_BUILTINS=ON \
  -C clang/cmake/caches/RoosterBuiltins.cmake -S llvm -B <build>
ninja -C <build> builtins-vax-unknown-none-elf
DESTDIR=<stage-root> ninja -C <build> install-builtins-vax-unknown-none-elf
```

This option adds only the VAX target and its experimental backend to that
build. It does not change the profile's default architecture list.

## SIMH acceptance

`llvm/utils/vax/builtins-smoke/run.rb` checks the integer and complex helpers
and executes signed/unsigned division, remainder, multiplication, and finite
complex multiplication and scaled division cases at `-O0` and `-O2`. It also
checks the helper archive's required symbols, R6 and stack preservation, and a
wrong-expectation control. The runner uses LLVM
Clang, MC, LLD, objcopy, and nm plus SIMH; it does not use GCC or GNU libgcc.
