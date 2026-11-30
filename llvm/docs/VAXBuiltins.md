# VAX compiler-rt integer builtins

The VAX backend currently emits compiler runtime calls for 64-bit integer
multiplication, signed and unsigned division, and signed and unsigned
remainder. This profile builds those generic compiler-rt implementations from
source into the conventional VAX per-target archive
`libclang_rt.builtins.a`. Clang's bare-metal VAX toolchain already selects
compiler-rt by default; consumers can make that choice explicit with
`--rtlib=compiler-rt`, and `-print-libgcc-file-name` reports the archive path.
The archive exports these five helpers plus `__udivmoddi4`, the shared
division/remainder implementation used by signed and unsigned wrappers.

The VAX archive is intentionally limited to the validated integer helpers and
their compiler-rt dependencies. It does not include the generic IEEE
floating-point routines: VAX floating-point representation and lowering remain
unvalidated. The backend's `memcpy`, `memmove`, and `memset` calls are separate
platform memory-provider interfaces and are not included in the compiler-rt
archive. A consumer still needs a provider for those symbols when its code
uses them. Division by zero and signed `INT64_MIN / -1` retain C's undefined
behavior.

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

`llvm/utils/vax/builtins-smoke/run.rb` checks the five backend-emitted helpers
and executes signed/unsigned division, remainder, and multiplication cases at
`-O0` and `-O2`. It also checks the helper archive's required symbols, R6 and
stack preservation, and a wrong-expectation control. The runner uses LLVM
Clang, MC, LLD, objcopy, and nm plus SIMH; it does not use GCC or GNU libgcc.
