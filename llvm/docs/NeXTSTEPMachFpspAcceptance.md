# Original Mach FPSP converter qualification (2026-10-17)

The external CMake/Ninja overlay builds unchanged `mk-108.1/fpsp/conv.c` as an
MC68040 NeXT executable. The original converter is the archived build's intended
Motorola `.sa` translator; it is not a new source adapter. Original C, assembly,
headers and generated converter outputs remain unchanged.

## Maintained build targets

Configure `llvm/utils/nextstep/kernel` with the existing read-only
`NEXT_MACH_ROOT`, `NEXT_SYSROOT`, `NEXT_TOOLCHAIN_ROOT` and
`NEXT_KERNEL_LIBC_HEADERS` (original libc-34.1 `usr.include`) inputs. Then run:

```sh
ninja -C /mnt/build/llvm/issue185-kernel-20261017 \
  kernel-fpsp-source-identity fpsp-converter-target
```

`fpsp-manifest.rb` reads the single literal `SA` assignment from the original
Makefile, pins its 36 entries plus `fpsp.sa`, `conv.c` and the Makefile, and
rejects changed inputs or unsafe paths. It does not execute old make recipes.
The optional module is inactive when original libc headers are not configured.
The original converter compiles at `-O0 -std=gnu89`, retaining five deprecated
non-prototype warnings, and links through the normal NeXT driver with SDK
`crt0.o`/`libsys_s.a`. No diagnostics are suppressed. `llvm-readobj` confirms an
MC68040 Mach-O executable with no undefined symbols.

## Guest execution and provenance

Build: `/mnt/build/llvm/issue185-kernel-20261017`.
Feature compiler: `/mnt/build/llvm/ce-arm-validation-20261011`, qualified source
`57c4beaf18d5802fb148f91c8b1cd40135129167` (built immediately before that commit),
SHA256 `4971b076037808ff9c03acf6ea73df4bee04c433b508b3f2f11c982864792b29`.
Evidence: `/mnt/build/llvm/next-fpsp-generator-20261017/`.

The converter and all original inputs were transferred byte-for-byte through
the owned guest's TFTP root. `conv < fpsp.sa > fpsp.h` and each of the 36 original
`.sa` conversions ran twice in separate directories. All **74 conversions and
37 byte comparisons returned zero**. Extracted executable/input hashes match
host originals; every first/repeat output hash matches. The receipt records all
111 named statuses and all 37 output hashes, not just a screenshot of the tail.

This uses the pinned QEMU M68040/MC68HC68T1 guest, stock v66 firmware and retained
mk-108.28 disk kernel. The guest was synced and stopped before read-only UFS
extraction. The owned temporary raw image was hashed and removed; the base disk,
firmware and unrelated artifacts were preserved.

Evidence includes `source-manifest.json`, `launch.json`, `transfer/run.sh`,
`guest-output/status.log`, `guest-output/{first,repeat}/`, `RESULT.json`,
`verify.rb` and `removed-raw-receipt.json`. Compiler/linker diagnostics are in
`/mnt/build/llvm/issue185-escaped-hash-20261017/fpsp-converter-build.log`.

## Remaining gates

This qualifies converter build and execution only. It adds no consumer targets
for generated FPSP assembly, no replacement translator and no postprocessing.
Next, add verified output consumption, perform original preprocessing and
native MC assembly for all 36 generated streams, then qualify the original
relocatable aggregate link. Unsupported instructions must receive root-cause
compiler fixes rather than source/opcode rewriting. Kernel linking and boot of
a source-built mk-108.1 remain open under #97.
