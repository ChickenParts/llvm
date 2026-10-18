# Native FPSP transfers and in-place FABS

This #190 checkpoint preserves original NeXT sources, generated assembly and
execution receipts while fixing native MC operand gaps. It follows
[scalar FPU EA qualification](NeXTSTEPScalarFPUEAAcceptance.md).

## Native changes

`fmoveml` now selects `fmovem.l` through the existing legacy mnemonic path,
so prefixless Sun operands and FPCR/FPSR/FPIAR lists reach the native matcher.
The alias is case-insensitive and does not scan through instruction boundaries.
Legacy one-register `fabsx FPn` now duplicates FPn into both native register
fields, using the existing FSQRTX mechanism. Two-register operands remain
distinct; integer registers do not gain acceptance. No arithmetic TableGen or
code-generation change was needed for FABS.

Static FMOVEM.X gains indirect and absolute-word/long memory EAs in both
directions. New records reuse existing mask encoders and are MC-only. Control
and postincrement forms encode FP0 at mask bit 7; predecrement encodes FP0 at
bit 0. Existing predecrement stores and postincrement loads remain intact.
Invalid predecrement loads and postincrement stores stay rejected. Dynamic
Dn-selected masks and other effective-address combinations remain separate.

Scalar FMOVE.L control transfers gain postincrement sources and predecrement
destinations, with explicit empty code-generation patterns and memory effects.
The existing FMOVEM.L update records move into the existing fallback decoder
table: single FPCR/FPSR selections retain scalar FMOVE disassembly, while
multi-register masks decode as FMOVEM. No alternate decoder or opcode rewriting
is introduced. All additions retain the 68881 assembly/disassembly feature gate.

References are Motorola's
[M68000 Family Programmer's Reference Manual](https://www.nxp.com/docs/en/reference-manual/M68000PRM.pdf)
(FABS, FMOVE control registers and FMOVEM) and the independent
[GNU opcode table](https://raw.githubusercontent.com/RTEMS/sourceware-mirror-binutils-gdb/master/opcodes/m68k-opc.c).
FABS uses opmode 0x18 with both source/destination register fields. The FMOVEM
control all-register selector produces extension BC00 for stores and 9C00 for
loads; scalar FPCR uses B000 and 9000 respectively.

## Unchanged consumer qualification

All 36 original streams preprocess. **9/36 FPSP objects** assemble as inspected
MC68040 Mach-O relocatables: `binstr.o`, `scosh.o`, `slog2.o`, `ssinh.o`,
`tbldo.o`, `x_bsun.o`, `x_ovfl.o`, `x_snan.o` and `x_unimp.o`.
The remaining 27 rules report **195 diagnostics**, down from 259, with
**zero assertions**. The original-order aggregate remains absent; #190 remains
open. Remaining families include bit-field EAs, integer immediate operations,
FPU branches, dynamic FMOVEM and integer-format FMOVE.

Original locore still assembles with identical object SHA256
`3dd10f45933e3421897c9180de0ee5780d1c0c172f005a2ea6abd35b30f9e597`.
Converter/genassym binaries, all 37 copied FPSP outputs and all 809 archived
kernel inputs retain verified hashes. Existing execution receipts are unchanged.
No original source, staged input or generated text was patched, and no semantic
shim, diagnostic masking or opcode injection was used. Aggregate/kernel linking,
FPSP runtime and source-built kernel boot remain separate acceptance gates.

All **307 feature M68k MC tests** pass, including seven new test files.
All **11 independent reference encodings** and object-disassembly checks pass;
ten new-operand baseline probes failed with the prior shared compiler while
the canonical two-register FABS control passed. Tests also cover relocation
addends, illegal directions, mask overflow, FPU-off decoding and scalar/list
decoder priority. Independent review found no remaining concrete blocker.

## Publication and evidence

Commits `0938193b7c62` (legacy parsing) and `2cb06f4f8642` (transfer EAs and
decoder priority) were pushed individually and rebased into `metachicken`.
Evidence is `/mnt/build/llvm/next-fpsp-transfers-20261018/`, including baseline
controls, build/lit logs, independent oracle, unchanged-consumer logs,
object headers and `RESULT.json`.

The shared compiler `/mnt/build/llvm/metachicken-llvm` now reports
`2cb06f4f8642356a0eeac947b7291ad8907a439e`, with Clang SHA256
`523c26985b31768b56bc1d5242ac5d88042dd4b012404e65b98622a42d29d4bc`.
Its incremental tools build completes in 67 Ninja steps. All **307 shared
M68k MC tests**, the same **11 independent encoding/disassembly checks**, and
the maintained IA16/NeXTSTEP builtins targets pass. Shared Clang reproduces
locore's exact object hash. No new compiler build directory or configuration
change was needed.
