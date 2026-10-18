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

## Verified native assembly follow-up

The optional `NEXT_KERNEL_FPSP_DIR` selects an execution root with `RESULT.json`
and `guest-output/`. `generated-fpsp.rb` verifies the pinned source manifest,
actual transferred original inputs and converter, both exact 37-file output sets
and hashes, and the exact ordered 111 zero statuses. Its read-only mode makes no
writes. Copy mode confines output beneath `/mnt/build/llvm`, rejects symlinks,
overlapping inputs and unexpected entries, and copies bytes without rewriting.
Matching files keep their timestamps; changed copied inputs are restored before
any consumer can run, including direct Ninja file targets.

```sh
cmake -G Ninja \
  -S /mnt/build/llvm/issue85-i386-bswap/llvm/utils/nextstep/kernel \
  -B /mnt/build/llvm/issue185-kernel-20261017 \
  -DNEXT_KERNEL_FPSP_DIR=/mnt/build/llvm/next-fpsp-regenerated-20261017
ninja -C /mnt/build/llvm/issue185-kernel-20261017 kernel-fpsp-preprocess
ninja -C /mnt/build/llvm/issue185-kernel-20261017 -k0 kernel-fpsp-relocatable
```

These commands reuse the existing original-source/SDK/header configuration.
Targets `kernel-fpsp-identity` and `kernel-fpsp-inputs` guard consumption;
`kernel-fpsp-preprocess` uses original `-g`/NeXT definitions and explicit ASM
flags; `kernel-fpsp-objects` performs native assembly. The aggregate target uses
the original 36-object order with `ld64.lld -arch m68k -r`; it cannot run until
all required objects exist. No fake aggregate or substituted object is emitted.

Compiler commit `dc8de6df927a319f8be1087d32a2aa2e14e99f9e` fixes #189: unknown
FP-prefixed identifiers now follow ordinary symbol/error parsing instead of
asserting. Explicit invalid registers remain rejected in both prefix modes;
valid data/control registers and aliases retain their encodings. Independent
review passed, and **all 268 M68k MC tests pass** in both isolated and shared
builds. The shared compiler is incrementally built from this revision, with
Clang SHA256 `55950664e42ec6cceb1cf1d72d5039bbb441b7a0212b6f0d6b91e3fcc6cd505d`;
maintained IA16 and NeXTSTEP builtins targets also complete.

The rebuilt converter is byte-identical to the earlier executable. A fresh
guest run still repeats all 37 conversions: **all 111 statuses are zero**, with
input/converter/output hashes verified. Its separately preserved receipt is
`/mnt/build/llvm/next-fpsp-regenerated-20261017/RESULT.json`; it pins compiler
dc8de6df927a and the actual isolated compiler hash. The guest was synced/stopped
before read-only extraction, and its owned temporary raw image was removed.

Maintained targets now pass **36/36 preprocessing steps**. Native assembly
produces **1/36 objects**, `tbldo.o`, verified MC68040 Mach-O relocatable.
The other 35 report **739 operand diagnostics with zero parser assertions**.
Before #189, ten streams hit the parser assertion. The original-order aggregate
does not exist and has not been qualified.

Source/quality review approved the overlay. Eleven verifier checks pass,
covering the positive read-only/copy paths, modified status/input/converter/
first/repeat outputs, extra output, symlink output, outside-build destination,
and copied-input restoration. A direct Ninja preprocessing target also restores
an intentionally modified copied stream before compiler execution; all 37 copied
input hashes match the guest receipt afterward. The 809 original kernel inputs
retain their hashes.

Evidence: `/mnt/build/llvm/next-fpsp-assembly-20261017/`, including `RESULT.json`,
`VERIFIER-CHECKS.json`, `consumer-configure-final.log`, `consumer-preprocess.log`,
`consumer-assembly-final.log`, `copied-input-restore.log`, `tbldo-header.log`,
`lit-{feature,shared}-m68k.log`, `shared-build.log` and `shared-builtins.log`.
Initial failed controls are retained separately from passing final results.

## Static BFEXTU and FPSYS follow-up (2026-10-18 UTC)

Native static Dn/Sun-displaced BFEXTU and immediate-long FPSYS loads are now
qualified in [NeXTSTEPStaticBFEXTUAcceptance.md](NeXTSTEPStaticBFEXTUAcceptance.md).
Current FPSP coverage is **2/36 objects** (`binstr.o` and `tbldo.o`), with
**632 operand diagnostics** across the remaining 34 files and zero assertions.
All 36 preprocessing steps pass. The converter is byte-identical, and all
37 copied inputs still match the independently qualified guest receipt.
The original aggregate remains absent. This supersedes the earlier 1/36,
739-diagnostic checkpoint without changing its historical evidence.

## Quick-memory follow-up (2026-10-18 UTC)

Native memory ADDQ support reduces FPSP diagnostics from 632 to **625**, with
the same **2/36 objects** and zero assertions. All 36 streams preprocess and
the original converter, generated outputs and kernel source identities remain
verified. The aggregate remains absent. See
[NeXTSTEPQuickMSPAcceptance.md](NeXTSTEPQuickMSPAcceptance.md) for encoding,
relocation, review, consumer and shared-toolchain results, including the MSP
and absolute FMOVE fixes that reduce locore to 13 diagnostics.

## Locore bit-field follow-up (2026-10-18 UTC)

Native BFFFO and bounded BFCLR/BFSET support reduces FPSP diagnostics from
625 to **614**, with zero assertions and the same **2/36 objects**. All 36
preprocessing outputs and all identity guards remain valid; the aggregate is
still absent. Original kernel locore now assembles as MC68040 Mach-O after
the related TAS and AND absolute-memory fixes. See
[NeXTSTEPLocoreBitOpsAcceptance.md](NeXTSTEPLocoreBitOpsAcceptance.md) for
the scoped native support, shared toolchain checks and #188 closure.

## Scalar FPU EA follow-up (2026-10-18 UTC)

Native scalar arithmetic/compare S/D/X memory sources, single-format raw
immediates, missing extended FMOVE forms and S/D absolute transfers reduce
diagnostics from 614 to **259**, with zero assertions. **3/36 objects** now
assemble (`binstr.o`, `slog2.o`, `tbldo.o`); all 36 preprocessing stages and
source/generator/output identity guards pass. Locore remains byte-identical.
The original-order FPSP aggregate remains absent. See
[NeXTSTEPScalarFPUEAAcceptance.md](NeXTSTEPScalarFPUEAAcceptance.md) for the
bounded native scope, encoding/feature checks, review and publication evidence.

## Transfer and in-place FABS follow-up (2026-10-18 UTC)

Native static FMOVEM transfer EAs, scalar control-register update EAs, legacy
`fmoveml` parsing and documented one-register `fabsx` reduce diagnostics from
259 to **195**, with zero assertions. **9/36 objects** assemble; all 36 streams
preprocess. Locore remains byte-identical, and generator/source/output identity
guards pass without changing execution receipts. The aggregate remains absent.
See [NeXTSTEPFPSPTransferAcceptance.md](NeXTSTEPFPSPTransferAcceptance.md) for
scope, encoding/CPU/decoder checks and publication evidence.

## Logical immediates and FPU branches (2026-10-18 UTC)

Native dedicated logical-immediate forms and bounded FPU branch coverage reduce
diagnostics from 195 to **128**, with zero assertions. **11/36 objects** assemble,
adding `sasin.o` and `x_unsupp.o`; all 36 streams preprocess. Locore remains
byte-identical, and all generator/source/output identity guards pass. The
original-order aggregate remains absent. See
[NeXTSTEPFPSPLogicalBranchAcceptance.md](NeXTSTEPFPSPLogicalBranchAcceptance.md)
for native scope, range/relocation/CPU checks and shared publication. #192 tracks
generic immediate truncation discovered outside the new strict logical forms.

## Bit-field and dynamic transfer follow-up (2026-10-18 UTC)

Native bit-field operands, dynamic Dn FMOVEM.X, CMP2.L and ROXR.W reduce
FPSP diagnostics from 128 to **53**, with **18/36 objects** and zero assertions.
All preprocessing and source/generator/output identities pass. Locore remains
byte-identical; the original aggregate remains absent. Generic immediate
truncation #192 is fixed with direct and forward-definition checks. See
[NeXTSTEPFPSPOperandClosureAcceptance.md](NeXTSTEPFPSPOperandClosureAcceptance.md)
for scope, tests and remaining gates.

## Complete original FPSP assembly (2026-10-18 UTC)

All **36/36 objects** and the **original-order relocatable aggregate** now
build with zero diagnostics/assertions. Feature and shared aggregates are
byte-identical; locore and all source/generator/output identities remain
unchanged. Both compilers pass 477 MC/code-generation tests, 28 independent
encoding/disassembly probes and 20 immediate checks. See
[NeXTSTEPFPSPCompleteAssemblyAcceptance.md](NeXTSTEPFPSPCompleteAssemblyAcceptance.md).
This completes #190's assembly/link gate, not FPSP runtime or full kernel boot.

## Remaining gates

#190's original native assembly and relocatable-link gate is complete. Broader
architectural operand coverage remains incremental; unsupported instructions
require root-cause compiler fixes and encoding/CPU tests rather than source
or opcode rewriting. Full FPSP runtime acceptance and kernel linking
and boot of a source-built mk-108.1 remain open under #97.
