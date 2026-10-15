# Original NeXTSTEP source build overlay

This standalone CMake overlay reads an external NeXTSrc archive and the
original NeXTSTEP SDK. The source archive and SDK are read-only. The supported
graph does not rewrite consumer C, headers, generated C, or assembly. Assembly
preprocessing remains the normal compiler preprocessing step with the archived
Makefile definitions and flags.

Configure with Ninja and the pinned SDK/toolchain:

```sh
OVERLAY=/mnt/build/llvm/metachicken-source/llvm/utils/nextstep/original
BUILD=/mnt/build/llvm/nextstep-bringup/original-cmake/build
cmake -G Ninja -S "$OVERLAY" -B "$BUILD" \
  -DCMAKE_TOOLCHAIN_FILE="$OVERLAY/NeXTSTEPToolchain.cmake" \
  -DNEXT_SOURCE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc \
  -DNEXT_SYSROOT=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31 \
  -DNEXT_TOOLCHAIN=/mnt/build/llvm/metachicken-llvm \
  -DNEXT_LEGACY_DIAGNOSTICS=OFF \
  -DNEXT_OPTIMIZATION_LEVEL=0
```

The configured graph contains the original utility targets, exact-byte libdb
staging and identity test, the independent M68k division/remainder fixture,
and the source/toolchain receipt target. `nextstep-original-source-identity`
checks that staged libdb C and headers match the archived bytes. `next_libdb`
compiles the original files directly from that identity stage and currently
reports the original `errno` diagnostics when native cast-lvalue support is
selected. A failed consumer compile remains a failure; there is no source
adapter option.

The native Clang compatibility flag `-fgnu-lvalue-casts` is default-off.
Select it explicitly for these historical C inputs at configuration time:

```sh
cmake -S "$OVERLAY" -B "$BUILD" -DCMAKE_C_FLAGS=-fgnu-lvalue-casts
ninja -C "$BUILD" next_libdb
```

This compiles the unchanged cast expressions using the bundled GCC frontend
semantics. It does not inject missing declarations, alter the SDK, or imply
that the complete library passes acceptance. Without this flag, Clang keeps
its ordinary C diagnostics for assignment to casts.

The previous C, header, generated-source, assembly, and SDK compatibility
rewriters have been removed from this overlay's supported graph. Targets that
depended on those transformations are unavailable until the compiler, SDK, or
assembler accepts the original inputs. The archived RPCGEN/MIG and `make
interface` Makefiles and source/input pins remain verifiable without running a
substitute generator. The existing generated-output hash file is retained as
a historical adapter-output fingerprint only; it is excluded from source-
faithful validation. The
`nextstep-original-libc-generator-recipes` target performs that read-only
verification; `nextstep-test-original-libc-generator-recipes` tests the pin
checks. `nextstep-original-libc-generated` intentionally fails with a missing
pinned-original-generators diagnostic. It does not modify the source archive or
produce generated consumer files. Generated libc sources and runtime targets
are therefore unavailable, not supported by this source-identity graph.

Guest receipts for adapter-dependent targets describe earlier adapted builds
and are not source-identity acceptance evidence. Independently byte-qualified
direct utility, SDK, and native div/rem evidence remains scoped to those
specific inputs and checks.

Build only the bounded checks required for the current source-identity state:

```sh
ninja -C "$BUILD" nextstep-original-source-identity
ninja -C "$BUILD" nextstep-original-libc-generator-recipes
ninja -C "$BUILD" nextstep-test-original-libc-generator-recipes
ninja -C "$BUILD" nextstep-original-receipt
```

The `nextstep-original-libc-generated` target is an explicit unavailable
target, not a passing build check: it reports that the exact original RPCGEN
and MIG executables are not pinned or provisioned. No host RPCGEN/MIG, patched
generator, or edited generated output is accepted as a replacement.

`NEXT_OPTIMIZATION_LEVEL` accepts `0`, `1`, `2`, `3`, `s`, or `z` for the
utility and independent fixture targets. Build directories must remain below
`/mnt/build/llvm` and must not overlap the source archive, SDK, toolchain, or
shared LLVM source tree. See `SOURCE-IDENTITY-AUDIT.md` for the removed rewrite
classes and their known compiler barriers.
