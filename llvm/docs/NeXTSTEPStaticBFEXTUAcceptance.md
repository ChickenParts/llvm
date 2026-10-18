# Native Mach bit-field and FPSYS operand qualification (2026-10-18 UTC)

Compiler commits `5fba339727af` (static BFEXTU) and `b43c67854e4c` (immediate
FPSYS loads) extend native MC support for unchanged original Mach/FPSP inputs.
They add no source adapters, emitted-text rewriting or diagnostic suppression.

## Native scope

Static BFEXTU supports Dn sources and Sun displaced-memory spelling, including
absolute displacement expressions checked for signed 16-bit range. Static
selectors remain offset 0..31 and width 1..32, with width 32 encoded as zero.
Both percent-prefixed and bare Sun forms retain existing dialect selection;
bare Dn forms still need optional register prefixes. Canonical displaced and
existing dynamic-indirect forms retain their encodings. Mixed selectors and
other effective-address forms remain outside this slice.

Examples from the original consumers now assemble:

```asm
bfextu d2{#0:#3},d1
bfextu d3{#0:#3},d6
bfextu sp@(74){#0:#4},d0
bfextu a6@(-192 +64){#26:#2},d1
fmovel #0x20,fpcr
fmovel #0,fpsr
```

Immediate-long FMOVE uses the existing effective-address encoder and register
matcher. That matcher accepts FPCR, FPSR and FPIAR; all three transfers are
architecturally valid and tested. Other sizes and reversed immediate operands
remain rejected, with existing FPU predicates unchanged.

Encoding references are Motorola's [M68000 Family Programmer's Reference
Manual](https://www.nxp.com/docs/en/reference-manual/M68000PRM.pdf), BFEXTU
pp.4-40–4-42 and FMOVE system control registers pp.5-80–5-82. Independent root
checks confirm nine manual-derived encoding vectors, including width-32,
negative displacement/immediate boundaries, and all three control selectors.
The original D2 extraction is `e9c21003`; the SP+74 extraction is
`e9ef0004004a`.

## Verification and unchanged consumers

Isolated compiler/tool builds complete incrementally (63 initial, five follow-up
Ninja steps). All **274 M68k MC tests pass**. New tests cover encoding,
object disassembly, canonical reassembly, invalid selectors/bases/displacements,
CPU/FPU gating and prefix behavior. Independent review caught a percent-base
lookahead error and a fixed lookahead-length limit; both have regression tests
and are fixed. The immediate FPIAR negative-test assumption was corrected after
checking the existing matcher and architectural selector, without changing the
implementation to reject a valid instruction.

The maintained consumer build `/mnt/build/llvm/issue185-kernel-20261017` uses
verified original inputs and the feature compiler. All 36 FPSP streams still
preprocess; **2/36 objects** now assemble (`binstr.o`, `tbldo.o`), both inspected
as MC68040 Mach-O relocatable. The remaining 34 rules report **632 diagnostics**,
reduced from 739, with zero assertions. The original FPSP aggregate is absent.

Original locore preprocessing still passes; its native assembly now reports
**22 diagnostics**, reduced from 25. All three original static-displacement
BFEXTU occurrences are cleared. locore.o remains absent. The FPSP converter and
genassym executables retain their previous hashes, so their existing guest
execution receipts remain valid; no receipt was relabeled or bypassed. All 37
copied FPSP inputs and all 809 archived kernel inputs retain their hashes.

Remaining native locore forms are #188; FPSP operands/aggregate link are #190.
This does not qualify a complete FPSP implementation, fresh kernel link/boot,
or the separate #184/#186/#187 source contracts.

Evidence root: `/mnt/build/llvm/next-bitfields-20261018/`. It contains BASELINE.json,
compiler build logs, baseline/review-regression controls, lit-feature-final.log,
reference-encodings.json, feature-REFERENCE-RESULT.json, fpsp-consumer.log,
locore-consumer.log, object-headers.log and RESULT.json. Shared publication
results follow below.

## Shared publication

`metachicken` contains both compiler commits. The clean shared source is rebased
through `b43c67854e4ce09c4aa143ee4b18c59275097794`, and the maintained shared
compiler/tools build completes incrementally in 73 Ninja steps. Shared Clang
reports that revision and SHA256
`2f1f25ad582834059e1470a189db5dd20eb669686d0ddb06d8cd46b0323d504d`.
All **274 shared M68k MC tests pass**, and all nine independent encoding vectors
plus object disassembly pass with the shared tools. Maintained
`builtins-ia16-none-elf` and `builtins-m68k-next-nextstep` targets also complete.
Evidence adds shared-build.log, lit-shared.log, shared-REFERENCE-RESULT.json and
shared-builtins.log under the same artifact root. The shared compiler is ready
for normal consumers; the partial kernel/FPSP acceptance limits above still apply.
