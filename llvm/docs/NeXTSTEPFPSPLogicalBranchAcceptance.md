# Native FPSP logical immediates and FPU branches

This #190 slice follows [transfer qualification](NeXTSTEPFPSPTransferAcceptance.md)
and preserves original NeXT sources, generated assembly and execution receipts.

## Native scope

Dedicated ANDI byte/word Dn forms fill missing immediate opcodes. ANDI/ORI Dn
forms at all three integer widths now use explicit parser match classes that
accept signed-negative or unsigned-positive values fitting the encoded field,
and preserve unresolved symbolic operands. Overflowing absolute constants are
rejected instead of silently truncated. Generic immediate parsing is unchanged.

Explicit ANDI/ORI byte/word/long spellings now accept address-register indirect
`(An)` and displacement `d16(An)` destinations. These are parser-only records with empty code-generation
patterns: existing AND/OR records already own the same encodings and retain
canonical memory disassembly and instruction selection. The immediate precedes
the EA extension; byte immediates occupy the low byte of a zero-padded word.
New matchers preserve relocation widths. Other EAs and generic immediate
range checking are outside this bounded change; #192 tracks remaining generic
immediate truncation. #191's separate AND legality audit is not changed.

MC-only FPU branch records cover the six FPSP predicates FBEQ, FBGE, FBGT,
FBLE, FBLT and FBNE, plus ordered-comparison controls FBOGE, FBOGT, FBOLE
and FBOLT. Word and long forms use FPU ID 1 and the native PC+2 origin.
Unsuffixed spellings choose word; concatenated `l` spellings choose long.
Signaling FBGE uses condition 0x13, distinct from ordered FBOGE's 0x03.
Both widths require 68881 support, including long forms on M68000 plus 68881.
Other FPCC predicates, branch relaxation and code-generation policy are outside
this slice. Existing native PC-relative fixups and object writers are reused.

References are Motorola's
[M68000 Family Programmer's Reference Manual](https://www.nxp.com/docs/en/reference-manual/M68000PRM.pdf)
(ANDI, ORI and FBcc) and the independent
[GNU opcode table](https://raw.githubusercontent.com/RTEMS/sourceware-mirror-binutils-gdb/master/opcodes/m68k-opc.c).

## Unchanged consumer results

All 36 original streams preprocess. **11/36 FPSP objects** now assemble as
inspected MC68040 Mach-O relocatables, adding `sasin.o` and `x_unsupp.o` to
the previous nine. The remaining 25 rules report **128 diagnostics**, down
from 195, with **zero assertions**. The original-order aggregate remains absent;
#190 stays open. Remaining groups include bit-field EAs, dynamic FMOVEM,
CMP2, ROXR, integer-format FMOVE and other arithmetic/operand forms.

Locore still assembles with exact object SHA256
`3dd10f45933e3421897c9180de0ee5780d1c0c172f005a2ea6abd35b30f9e597`.
Converter/genassym binaries, all 37 copied FPSP outputs and all 809 original
kernel inputs retain verified hashes. No execution receipt was modified or
bypassed. No original/staged/generated text was changed, and no source adapter,
semantic shim, injected consumer/generated machine bytes or diagnostic masking
was used. Aggregate/kernel
linking, FPSP runtime and source-built kernel boot remain separate gates.

## Evidence

All **317 feature M68k MC tests** and **15 independent reference encoding/
object-disassembly checks** pass. All 15 probes failed with the previous shared
compiler. Tests verify signed/unsigned logical-immediate boundaries, overflow
rejection and symbolic widths; FPU branch local forward/backward bytes, signed
word-displacement endpoints/overflows, ELF/Mach-O relocations, aliases and CPU
gates. Independent review approved the bounded source changes and the
parser-only resolution of duplicate memory decoder records.

Commits `49ed62118b3a` (logical immediates) and `b63a45e1d707` (FPU branches)
were pushed individually and rebased into `metachicken`.

Evidence is `/mnt/build/llvm/next-fpsp-logical-branches-20261018/`, including
15 failing baseline probes, compiler logs, MC fixtures, independent oracle,
unchanged-consumer logs, object headers and `RESULT.json`.

The shared compiler `/mnt/build/llvm/metachicken-llvm` now reports
`b63a45e1d7074dca5e6f33b8d6eb32a24c4eabff`, with Clang SHA256
`3ea36d278a17fd2d4bdebc0fd2716eb9253d7d5769ce64d8f3e731e2d4f01f35`.
Its incremental tools build completes in 67 Ninja steps. All **317 shared
M68k MC tests**, the same **15 reference encoding/disassembly checks**, and the
maintained IA16/NeXTSTEP builtins targets pass. Shared Clang reproduces locore's
exact object hash. The existing build and configuration were preserved.
