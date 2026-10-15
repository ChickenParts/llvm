# NeXT firmware source build

This CMake/Ninja project builds the archived NeXTMach standalone firmware and
NeXTROM RELEASE040 inputs with the configured LLVM M68k toolchain. Original
source and SDK files remain read-only. The build passes original C and assembly
paths directly to Clang; assembly uses the original Makefile-style
`-DASSEMBLER -x assembler-with-cpp` preprocessing path. There are no source
adapters, instruction translators, compatibility headers, or semantic shims in
the active build graph. The only generated C inputs are the original
`genassym.c`-derived RELEASE040 `assym.h` and the version files carrying the
approved Git revision suffix in the existing build-number string.

Configure an isolated O0 build with the archived source roots and SDK:

```sh
LLVM_SOURCE=/path/to/metachicken-source
BUILD=/mnt/build/llvm/nextstep-firmware-original-20261013/build
cmake -G Ninja \
  -S "$LLVM_SOURCE/llvm/utils/nextstep/firmware" \
  -B "$BUILD" \
  -DNEXT_MACH_ROOT=/path/to/NeXTMach/mk-108.1 \
  -DNEXT_ROM_ROOT=/path/to/NeXTROM \
  -DNEXT_LIBC_ROOT=/path/to/NeXTSrc/libc-34.1/libc \
  -DNEXT_SYSROOT=/path/to/sdk-nextstep31 \
  -DNEXT_TOOLCHAIN_ROOT=/mnt/build/llvm/metachicken-llvm \
  '-DNEXT_FIRMWARE_C_FLAGS=-fgnu-lvalue-casts -fgnu-import-reinclude -fgnu-static-redecl -fnext-pointer-target-qualifier-compat -fgnu-block-scope-static-function-decl -fgnu-object-redecl-qualifiers -fgnu-incomplete-extern-arrays -fgnu-knr-calls -femit-all-decls' \
  '-DNEXT_FIRMWARE_ASM_FLAGS=-mllvm -m68k-register-prefix-optional' \
  -DNEXT_OPTIMIZATION_LEVEL=0
ninja -C "$BUILD" original-source-identity
ninja -C "$BUILD" helper-tests
ninja -C "$BUILD" -j4 -k0 boot diagnostics release040
```

`original-source-identity` first generates only `bootvers.c` and `diagvers.c`;
it does not build their objects or any other firmware objects. It checks the
Ninja compiler-input graph against the standalone and RELEASE040 source
manifests, verifies the pinned NeXTSrc `memcpy.s`, and requires each generated
version file to match the exact `NextFirmware.version_source` result for the
archived file and configure-pinned Git revision/dirty state. The receipt records
both original and generated hashes, compile arguments, original Makefile
hashes, and the command-graph hash. Missing or otherwise modified generated
files fail the gate.
`helper-tests` runs the manifest, packaging, capacity, preload, compiler-rt
lookup, and source-identity checks. Configure a separate build directory with
`NEXT_OPTIMIZATION_LEVEL=1` to inspect the O1 profile; that profile has not yet
been accepted with direct original-source compilation.

`NEXT_FIRMWARE_C_FLAGS` and `NEXT_FIRMWARE_ASM_FLAGS` are default-empty cache
strings. CMake parses each as a native command line and routes C flags to
original C, generated version C, and the RELEASE040 `genassym.c` IR compile;
assembly flags go to original `.s` inputs, including NeXTSrc `memcpy.s`. The
example above selects the native historical C declaration and cast rules and
the explicit Sun/M68k bare-register policy while keeping the firmware at O0.
The common compile flags keep strict return and conversion diagnostics enabled.
The command-graph configure test checks the empty defaults and verifies C and
assembly flags reach their respective original-source compile commands.

The direct-source checkpoint on 2026-10-15 uses native compiler fixes through
`ec667e177615` in `/mnt/build/llvm/metachicken-llvm`. All 675 selected compiler
regression tests pass. Original sacrt0, MemoryTest, POTUtils, fpu_utils and
RELEASE040 locore now assemble unchanged, including Sun expressions, FPU
syntax, MOVEC/USP and dynamic bitfields. No assembly errors remain in the
full firmware retry.

The explicit `-fgnu-incomplete-extern-arrays` C option also accepts the two
unused incomplete-record extern-array declarations in original `en.c` inputs.
Both original files compile without modification, and neither object emits
the unused symbol. This historical extern-declaration rule does not relax
initializers, storage definitions or layout-dependent uses before completion.

The explicit, default-off `-fgnu-knr-calls` option restores default argument
promotions for calls through no-prototype types to visible K&R definitions.
Written and inherited prototypes remain strict, including prior redeclaration
chains. Arity and no-prototype deprecation warnings remain enabled. This
matches the archived cc-31.1 frontend's GCC 1.36-based call policy; the archived
compiler was inspected, not executed. Mismatched actual/formal types can still
be undefined in ISO C. The mode neither supplies missing arguments nor proves
runtime correctness; it is qualified here for firmware only, not WindowServer.

The identity target passes for all 60 compiler commands and 60 distinct inputs;
the maintained helper tests also pass. All seven formerly failing C objects
now compile directly from their original paths. At O0, standalone boot and
diagnostics link as MH_PRELOAD at 0x4380000 and 0x4340000 respectively; each
passes its image check with a 90112-byte payload. Guest execution is unchecked.

The example's existing `-femit-all-decls` flag retains the unused static
`intrSetUp()` carrier for original inline-assembly interrupt labels at O0.
Without it, the ROM link has three undefined handler symbols. With it, the ROM
links but the maintained 131072-byte allocation gate rejects 149904 loadable
bytes (120640 text + 29264 data). No deployable PROM is accepted. A private O1
retry links boot/diagnostics but drops the unused carrier despite
`-femit-all-decls`, leaving the same ROM symbols undefined. #180 tracks native
optimized retention; ROM fit and guest boot remain separate gates.

Frozen evidence, including compiler/object hashes, source identity, exact
remaining failures and build/test logs:

```text
/mnt/build/llvm/next-firmware-knr-audit-20261015/shared-receipt.json
/mnt/build/llvm/next-firmware-knr-audit-20261015/shared-firmware-build.log
/mnt/build/llvm/next-firmware-knr-audit-20261015/shared-retention-build.log
/mnt/build/llvm/next-firmware-knr-audit-20261015/shared-source-input-identity.json
```

The old adapter-based object, boot, PROM, and guest results do not establish
acceptance for this direct-source build. PROM packaging from the original
monitor and guest boot remain unaccepted;
standalone image-format checks do not establish runtime acceptance.
