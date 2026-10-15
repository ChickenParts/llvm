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

Configure an isolated O1 build without inlining with the archived source roots and SDK:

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
  '-DNEXT_FIRMWARE_C_FLAGS=-fgnu-lvalue-casts -fgnu-import-reinclude -fgnu-static-redecl -fnext-pointer-target-qualifier-compat -fgnu-block-scope-static-function-decl -fgnu-object-redecl-qualifiers -fgnu-incomplete-extern-arrays -fgnu-knr-calls -fkeep-static-functions -fgnu-register-asm-outputs -fgnu-volatile-pointer-accesses -fno-inline' \
  '-DNEXT_FIRMWARE_ASM_FLAGS=-mllvm -m68k-register-prefix-optional' \
  -DNEXT_OPTIMIZATION_LEVEL=1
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
lookup, and source-identity checks. The qualified O1 profile uses
`-fno-inline` to fit the configured ROM capacity; ordinary O1 remains too large.

`NEXT_FIRMWARE_C_FLAGS` and `NEXT_FIRMWARE_ASM_FLAGS` are default-empty cache
strings. CMake parses each as a native command line and routes C flags to
original C, generated version C, and the RELEASE040 `genassym.c` IR compile;
assembly flags go to original `.s` inputs, including NeXTSrc `memcpy.s`. The
example above selects the native historical C declaration and cast rules and
the explicit Sun/M68k bare-register policy, static-function retention and O1
optimization without inlining.
The common compile flags keep strict return and conversion diagnostics enabled.
The command-graph configure test checks the empty defaults and verifies C and
assembly flags reach their respective original-source compile commands.

The direct-source checkpoint on 2026-10-15 uses native compiler fixes through
`8baeb1833268` in `/mnt/build/llvm/metachicken-llvm`. All 686 selected compiler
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

The default-off `-fkeep-static-functions` option retains defined free functions
with effective internal linkage, including static inline and inherited-static
linkage, in C/Objective-C. It forces frontend emission and registers the
functions in the target-appropriate LLVM used list, while preserving normal
optimization inside their bodies. C++, Objective-C++ and OpenCL are rejected.
The option is selected only for firmware qualification; defaults are unchanged.
There is no assembly parsing, injected attribute or source-specific symbol rule.

### Current native runtime checkpoint (2026-10-15)

The recipe above includes default-off `-fgnu-volatile-pointer-accesses` for
firmware qualification. It gives pointer-derived accesses volatile semantics
without source-type/ABI changes, restoring longword SCC CSR reads and retaining
sequenced writes. Normal compiler defaults, direct objects and explicit
builtin/library contracts are preserved. See the user manual for full scope.

The shared compiler `cea88abe2584` passes all 711 selected regressions. Original
firmware passes 60 input identities, 52 helper tests / 243 assertions, image,
reset/CRC and original capacity gates; ROM allocation is 106064 of 131072 bytes.
Both fresh source-ROM RTC profiles boot the original disk to interactive root
shells and execute the marker command. Full POST passes on MC68HC68T1; the
MCS1850 RTC error 91 remains #125. This executes the original disk's OS and
bootloader, not newly built replacements. No source/ROM/QEMU/guest patches.

Current receipts and frozen outputs are under
`/mnt/build/llvm/next119-volatile-pointers-20261015/` (`shared-receipt.json`,
`RESULT.json`, `qualified-cea88abe2584/`). Use raw `mon.bin` for QEMU `-bios`;
`.prom`/`.srec` are S-record text. See
`llvm/docs/NeXTSTEPVolatilePointerAcceptance.md` for full evidence and limits.
Earlier #180/#181 evidence below is retained as historical context.

### Historical #180/#181 checkpoints

The identity target passes for all 60 compiler commands and 60 distinct inputs;
the maintained helper tests also pass. All original firmware C and assembly
inputs now compile. With `-O1 -fno-inline -fkeep-static-functions`, original
standalone boot and diagnostics link as MH_PRELOAD at 0x4380000 and 0x4340000,
respectively, with a 57344-byte payload each. Their image checks pass.

The original ROM's unused static `intrSetUp()` carrier, its five assembly
interrupt labels and all five assembly-called static helpers survive at O1.
`-femit-all-decls` is no longer needed. Ordinary O1 links but its 132784-byte
loadable allocation exceeds the configured 131072-byte gate. The qualified
`-fno-inline` profile reduces allocation to 104336 bytes, with 104304 payload
bytes, and passes the unchanged gate. The maintained packager generates a
131072-byte raw `mon.bin`, S-record text outputs and CRC receipt; reset-entry
and original host-tool source identity checks pass. No original source edits or capacity changes occur.

The default-off C/Objective-C `-fgnu-register-asm-outputs` mode selects a
target-valid register-only constraint for eligible scalar local variables
explicitly declared `register`. This qualifies the original `=dm` SR saves;
ordinary variables, memory-only outputs, explicit hard-register declarations,
and unsupported general/comma-separated forms retain existing handling. It does
not make arbitrary partially written asm outputs fully defined.

Build, image-format and packaging checks pass. With this mode, hardware
breakpoints record the original SR round trip as 0x2710 with unchanged SP.
Fresh guest execution then exposes the SCC DMA CSR byte-read fault in reopened
#119 on both RTC profiles; no candidate POST, disk boot or full-system
acceptance is claimed. The older adapter-based runtime claims do not establish
acceptance for these unchanged-source outputs.

Previous #181 compiler/image receipt and frozen outputs:
`/mnt/build/llvm/next181-register-asm-20261015/shared-receipt.json` and
`/mnt/build/llvm/next181-register-asm-20261015/qualified-69b3481426d6/`.
Use that directory's raw `mon.bin` for QEMU; `RESULT.json` records runtime
qualification separately from package CRC checks. Older evidence below is
preserved for the preceding #180 compiler checkpoint.

Frozen evidence, including compiler/object/image hashes, original-source
identity, optimized symbols, build/test logs and packaging results:

```text
/mnt/build/llvm/next180-static-retention-20261015/shared-receipt.json
/mnt/build/llvm/next180-static-retention-20261015/shared-noinline-firmware-build.log
/mnt/build/llvm/next180-static-retention-20261015/shared-noinline-firmware-o1/rom/RELEASE040/package/package-receipt.json
/mnt/build/llvm/next180-static-retention-20261015/shared-noinline-firmware-o1/rom/RELEASE040/package/mon.bin
```

A frozen copy of the qualified boot, diagnostics and PROM files, with their
receipts, is available at
`/mnt/build/llvm/next180-static-retention-20261015/qualified-8baeb1833268/`.

Use `mon.bin` for QEMU `-bios`. `mon.prom` and `mon.srec` are Motorola S-record
text, not raw ROM files. The corrected candidate bundle, including the raw
image, is `/mnt/build/llvm/next180-guest-acceptance-20261015/candidate-8baeb1833268/`.
At that earlier checkpoint stock controls passed POST/disk boot, while the
source-built candidate failed at the SR restore in #181. The current result
above supersedes that runtime outcome; see
`llvm/docs/NeXTSTEPOriginalROMRuntime.md` for both sets of evidence.
