# Original NeXT source builds

This standalone CMake overlay generates Ninja builds from an external NeXTSrc
archive. It does not modify, import, or invoke the archived makefiles. The
existing `../build-original.rb` entry point remains available for echo/wc.

Configure with the original NeXTSTEP 3.1 Developer SDK and canonical LLVM:

```sh
LLVM_SOURCE=/mnt/build/llvm/metachicken-source
OVERLAY="$LLVM_SOURCE/llvm/utils/nextstep/original"
BUILD=/mnt/build/llvm/nextstep-bringup/original-cmake/build
cmake -G Ninja -S "$OVERLAY" -B "$BUILD" \
  -DCMAKE_TOOLCHAIN_FILE="$OVERLAY/NeXTSTEPToolchain.cmake" \
  -DNEXT_SOURCE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc \
  -DNEXT_SYSROOT=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31 \
  -DNEXT_TOOLCHAIN=/mnt/build/llvm/metachicken-llvm \
  -DNEXT_LEGACY_DIAGNOSTICS=ON \
  -DNEXT_OPTIMIZATION_LEVEL=0
ninja -C "$BUILD" nextstep-original-utilities
ninja -C "$BUILD" nextstep-original-receipt
```

The target is M68040 with the NeXT soft-float ABI, GNU89, common symbols, and
writable string literals. `NEXT_LEGACY_DIAGNOSTICS` defaults to OFF. Explicitly
enabling it demotes only return mismatch, integer/pointer conversion, and
function-pointer compatibility diagnostics to visible warnings. It does not
make every historical C extension valid or prove that a program executes
correctly. Preserve strict-build logs when starting a new source group.

Executables are in `bin/`: echo, wc, diff, diffh, sort, tbl, dc, compress,
cat, head, tee, and uniq.
Each executable passes the maintained Mach-O/FVMLIB format checker after
linking. They link against the original SDK's fixed-VM shared runtime and the
toolchain's own compiler-rt archive. Input and output comparisons in an actual
NeXTSTEP guest are a separate acceptance gate.

`nextstep-original-receipt` hashes the archived sources (excluding Git metadata),
SDK headers/startup/runtime, toolchain binaries, build layer/format checker,
executables and component archives. Later invocations reject changes to source
or SDK content. Build directories must remain below `/mnt/build/llvm` and must
not overlap the archive, SDK, toolchain, or shared LLVM source tree.

`NEXT_OPTIMIZATION_LEVEL` defaults to `0`; use `0`, `1`, `2`, `3`, `s`, or `z`
for independent diagnostic configurations. dc disables strict aliasing because
its allocator intentionally overlays incompatible `blk`/`wblk` structure types.
Start acceptance at `-O0`, then validate `-O1` independently. Existing CMake
caches retain their selected level when the default changes.

Guest smoke checks pass for all twelve utilities at `-O0`, including table
processing compared with the installed tbl, dc arithmetic, compress/decompress
roundtrip, and tee's stdout and file outputs. These are bounded checks, not
complete utility acceptance. The indexed stack-store bug discovered by tbl is
tracked in [#84](https://github.com/ChickenParts/llvm/issues/84).
Higher optimization levels have their own acceptance gate; dc failed arithmetic
in the earlier `-O2` experiment even after disabling strict aliasing.

Ninja tracks the compiler executable for each original object and the compiler,
linker, compiler-rt archive, and original SDK link inputs for executables. An
in-place shared toolchain update therefore rebuilds the affected objects and
links, rather than retaining outputs merely because command paths are unchanged.

## Larger diagnostic targets

Attempt all selected original units, including those that currently fail:

```sh
ninja -C "$BUILD" -k 0 next_libdb next_libm next_objc_runtime \
  next_libc_ansi next_libc_gen next_libc_stdio next_libc_next_gen \
  next_libc_next_stdio next_libc_next_ansi next_libc_next_sys
```

These archives are excluded from the default build and use distinctive
`libnext-original-*` filenames in `lib/`. The three full-library lists cover
11 libdb C files, 30 libm IEEE C files, and 17 Objective-C runtime units
(including dispatch assembly). Seven libc component lists cover 171 C files.
The next/sys target covers C support only; its syscall assembly needs a
dedicated preprocess/assemble recipe. Generated version stamps and profiling
variants are outside this source-acceptance milestone. Component compilation
is not acceptance of a complete or replacement runtime.

Header mappings use unchanged original SDK headers: the older diff sources'
`sys/loader.h` name maps to `mach-o/loader.h` in a build-directory include
overlay; Objective-C sources also search the SDK's objc/mach/mach-o namespaces.
cat searches the SDK's mach namespace for its original `<mach.h>` include.
`dbLock.c` receives an explicit original `errno.h` declaration that its older
transitive includes assumed. libc components use their archived public headers.
No host system headers or invented runtime stubs substitute for missing inputs.

The first larger pass exposes native FPU constraints, old GNU lvalue casts,
source/header declaration conflicts, missing private Mach headers, and legacy
assembler syntax. libm keeps its original INLINE_MATH/NeXT FPU branches, so its
unsupported native instructions remain visible. See
[source acceptance #82](https://github.com/ChickenParts/llvm/issues/82) and
[native FPU #83](https://github.com/ChickenParts/llvm/issues/83).
