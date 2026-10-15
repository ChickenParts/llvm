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
  '-DNEXT_FIRMWARE_C_FLAGS=-fgnu-lvalue-casts -fgnu-import-reinclude -fgnu-static-redecl -fnext-pointer-target-qualifier-compat -fgnu-block-scope-static-function-decl -fgnu-object-redecl-qualifiers' \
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

The direct-source checkpoint on 2026-10-13 passed the identity target for 60
compiler commands and 60 distinct inputs. The maintained helper tests passed:
firmware 20 tests/76 assertions, preload 10/18, ROM packaging 8/78, PROM
capacity 4/25, and standalone runtime 7/34. The O0 build command reached 62 of
66 planned Ninja actions, produced 40 object files, and failed 19 compile
actions with 1,221 diagnostics across 36 source/message pairs. No final boot,
diagnostics, or RELEASE040 image linked. The complete log and grouped
diagnostic receipt are kept outside the source tree at:

```text
/mnt/build/llvm/nextstep-firmware-source-rollback-20261013/build/original-source-ninja.log
/mnt/build/llvm/nextstep-firmware-source-rollback-20261013/build/original-source-build-result.json
/mnt/build/llvm/nextstep-firmware-source-rollback-20261013/build/source-input-identity.json
```

The failures are genuine original-source/toolchain incompatibilities, not
staging failures. The C diagnostics include incomplete `struct u_char`
declarations in original `stand/en.c` and `dev/en.c`, a conflicting `dlook`
declaration in `stand/sys.c`, unsupported lvalue-cast assignments in ROM
`dev/km.c` and `subr/prf.c`, and inline assembly rejected in `sys/main.c`.
The largest group is historical Sun/M68k assembler syntax rejected by the
integrated assembler: ROM `sys/locore.s` (393 diagnostics), NeXTMach
`next/libc.s` (228), ROM `subr/libc.s` (175), and additional standalone,
NeXTSrc `memcpy.s`, and POT assembly units. The grouped receipt records every
diagnostic. These failures must be addressed in the compiler or by using an
assembler that accepts the original source; this build does not translate or
rewrite those inputs.

The old adapter-based object, boot, PROM, and guest results do not establish
acceptance for this direct-source build. Firmware output, PROM packaging from
the original monitor, and guest boot remain unaccepted until the original
inputs compile and link successfully.
