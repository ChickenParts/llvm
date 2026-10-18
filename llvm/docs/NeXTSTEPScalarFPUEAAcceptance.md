# Native scalar FPU effective-address coverage

This #190 checkpoint extends native MC support while preserving all original
NeXT sources and original converter output bytes. The existing external
CMake/Ninja overlay verifies input and execution receipts before consumption.

## Native scope

MC-only FADD/FSUB/FMUL/FDIV and FCMP records accept single, double and extended
memory sources through indirect, postincrement, predecrement, displacement,
brief indexed, PC displacement/brief indexed and absolute-word/long EAs.
Source-format selectors remain distinct from register arithmetic's result
rounding opmodes. Full-format PC indexing is outside this slice.

Single-format immediate arithmetic/compare accepts raw 32-bit bit patterns.
A dedicated matcher rejects overflowing absolute values without changing
general immediate matching. Symbol/addend fixups retain their native widths.
Legacy suffix spellings, including `faddd` and `fsubd`, select the corresponding
source-format operation. Existing code-generation patterns remain unchanged.

FMOVE adds missing extended-format indirect/indexed/absolute forms and
single/double absolute-word/long loads and stores. Address width is independent
of data format. Extended transfers retain the 12-byte memory representation;
new records are MC-only. Existing integer-long forms are preserved. Packed
formats, FMOVEM and other FPU families remain separate work.

All additions retain the 68881 FPU feature gate. Tests cover legal direction,
format and address widths, malformed operands, immediate overflow, object
decoding with/without FPU support, ELF/Mach-O relocations and representative
object roundtrips. The M68040 parser's existing GNU PC-index spelling limitation
is not changed: PC displacement/brief-index encoding and disassembly are
checked on M68000 with 68881. Representative roundtrips use supported canonical
spellings.

Encoding references are Motorola's
[M68000 Family Programmer's Reference Manual](https://www.nxp.com/docs/en/reference-manual/M68000PRM.pdf)
and the independently maintained
[GNU opcode table](https://raw.githubusercontent.com/RTEMS/sourceware-mirror-binutils-gdb/master/opcodes/m68k-opc.c).
Normal operation fields are ADD=0x22, SUB=0x28, MUL=0x23, DIV=0x20 and CMP=0x38;
memory source format selectors are S=001, D=101 and X=010.

## Unchanged consumer results

All 36 original FPSP streams preprocess. Native assembly now produces
**3/36 objects**, `binstr.o`, `slog2.o` and `tbldo.o`, all inspected as MC68040
Mach-O relocatables. The remaining 33 files report **259 diagnostics**, down
from 614, with **zero assertions**. The original-order aggregate remains absent;
#190 stays open. Larger remaining groups include FMOVEM/control transfers,
FABS, FPU branches, immediate integer operations and additional bit-field EAs.

Original locore still assembles successfully with its unchanged object SHA256
`3dd10f45933e3421897c9180de0ee5780d1c0c172f005a2ea6abd35b30f9e597`.
The converter/genassym executables, all 37 copied FPSP outputs and all 809
archived kernel inputs retain verified hashes. Execution receipts were not
changed or bypassed. No source adapters, opcode injection, diagnostic masking
or original-source edits were used. Full FPSP runtime, kernel linking and
source-built kernel boot remain open under #97.

All **300 feature M68k MC tests** and **23 independent reference encodings**
plus object disassembly pass. Every initial 21-vector probe failed with the
previous shared compiler. Independent source review found no remaining blocker;
test expectations and an unnecessary full PC-index expansion were corrected
before integration.

## Publication and evidence

Compiler commits `e9b5930158c5` (FMOVE) and `a5ab0723dcfc` (arithmetic/compare)
were pushed individually, then rebased into `metachicken`.
Evidence is `/mnt/build/llvm/next-fpsp-fpu-ea-20261018/`: baseline controls,
compiler logs, intermediate and final lit runs, reference oracle/results,
unchanged-consumer logs, object headers and `RESULT.json`.

The shared compiler `/mnt/build/llvm/metachicken-llvm` now reports
`a5ab0723dcfc58f7005b5df5010876dceeeb4aa1`, with Clang SHA256
`48e27db092f1cdd1804d75eae82df2d43b806371790d1cc677894c21a49eeb36`.
Its incremental tools build completes in 67 Ninja steps. All **300 shared
M68k MC tests** and the same **23 reference encodings/object-disassembly
checks** pass. The maintained IA16 and NeXTSTEP builtins targets complete.
Shared Clang reproduces locore's exact object hash above. Configuration was
preserved; no new compiler build directory was created.
