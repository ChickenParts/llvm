# Native quick-memory, MSP and absolute FMOVE acceptance

This #188/#190 slice adds native ADDQ memory destinations, MOVEC MSP and
integer-long FMOVE absolute-long memory loads. Original NeXT sources and
generator outputs remain unchanged.

ADDQ supports byte, word and long operations on indirect, postincrement,
predecrement, displaced, indexed and absolute-short/long destinations. Address
extension width is independent of operation size. Existing width-aware
predicates select short for unqualified signed-16-bit constants and long for unresolved
symbols or larger constants; explicit `:w` and `:l` retain their widths.
Quick values remain 1..8, with eight encoded as zero. PC-relative and immediate
destinations and byte address-register operations remain rejected.

MOVEC MSP uses control number `0x803` in either direction with Dn or An.
Assembly and disassembly require M68020 or later; existing USP and M68010
control-register handling is preserved. Integer-long FMOVE loads use format
000 and absolute-long EA 111/001, with a 32-bit address relocation after the
four-byte opcode/extension. This MC-only slice does not add absolute stores,
other FP formats or absolute-short loads. Small absolute constants need `:l`
for this FMOVE form.

References: Motorola's [M68000 Family Programmer's Reference Manual](https://www.nxp.com/docs/en/reference-manual/M68000PRM.pdf),
ADDQ pp.4-11–4-12, MOVEC pp.6-22–6-23 and FMOVE pp.5-74–5-75.
Twenty independent manual-derived vectors cover quick values, data/address
widths, signed/unsigned boundaries, MSP directions and FP destination fields.
Regression tests also cover fixups, object relocations, CPU/FPU gates,
invalid operands and disassembly/reassembly. Reassembly enables the existing
`llvm-mc -motorola-integers` option for the printer's `$hex` notation.

## Unchanged consumer results

The maintained Ninja targets in `/mnt/build/llvm/issue185-kernel-20261017`
retry the original inputs with the isolated feature compiler. Locore diagnostics
fall from **22 to 13**: the original absolute FMOVE, both MSP transfers and six
absolute ADDQ uses now assemble. Remaining failures involve TAS and bit-field
operands. Locore preprocessing succeeds, but its object remains absent.

All 36 FPSP streams still preprocess. **2/36 objects** (`binstr.o`, `tbldo.o`)
assemble as MC68040 Mach-O relocatables; the remaining 34 files report
**625 diagnostics**, down from 632, with **zero compiler assertions**.
The original-order aggregate is absent. No full kernel/FPSP link or fresh
source-kernel boot is claimed.

The FPSP converter and genassym executables retain their baseline hashes, so
their existing execution receipts still apply. All 37 copied FPSP outputs and
809 original kernel inputs retain their verified bytes; no receipt was changed
or bypassed. Evidence is under
`/mnt/build/llvm/next-quick-msp-20261018/`, including baseline controls,
compiler builds, encoding oracle/results, test logs, consumer logs and object
headers. #188, #190 and the complete-system tracker #97 remain open.

## Shared publication

Compiler commits `6bac55b5e73d` (MSP), `6e7ef6fa6d43` (ADDQ) and
`d498114e8a45` (FMOVE) are pushed on `metachicken`. The isolated build succeeds
in 63 initial and 50 follow-up Ninja steps; all **283 M68k MC tests pass**.
Independent review found no remaining blocking issues. The original failing
controls, intermediate test failures and corrected final checks are preserved.

The shared source is rebased through `d498114e8a45ad5bce3c3bf5bb1ca530f42a3010`.
Its maintained compiler/tools build completes in 73 incremental Ninja steps;
shared Clang reports that revision with SHA256
`8f99797ceafe3c9c9204dd1fd9c28d6de22accf29b0e31e068f3856f7d554048`.
All **283 shared M68k MC tests** and **20 independent encoding vectors** plus
object disassembly pass. Maintained `builtins-ia16-none-elf` and
`builtins-m68k-next-nextstep` targets complete. Shared build, test, reference
and builtins logs are retained alongside `RESULT.json` in the evidence root.
