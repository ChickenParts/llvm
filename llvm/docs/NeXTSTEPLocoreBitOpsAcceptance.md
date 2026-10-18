# Native Mach locore operand closure

This #188/#190 slice preserves original NeXT sources and generated text while
extending native MC assembly support. External CMake/Ninja targets continue to
verify original inputs and generator execution receipts before consumption.

## Native scope

TAS uses the shared width-aware absolute address operands. Unqualified symbols
default to absolute-long; unqualified signed-16-bit constants select short.
Explicit `:w` and `:l` preserve address widths and retain their existing signed
or unsigned range checks. The byte operation size does not restrict the address
range. Other data-alterable EAs and M68000 availability remain unchanged.

BFCLR/BFSET add address-register indirect memory with a data-register offset
and immediate width 1..32. Width 32 encodes as zero. BFFFO adds static Dn
selectors and absolute-long memory sources, with offset 0..31 and width 1..32.
These MC-only forms require M68020 in assembly and disassembly. Other bit-field
address/selector combinations remain outside this slice. Existing BFINS and
BFEXTU operand layouts remain intact. Canonical and original Sun spellings,
malformed selectors/reserved bits, long expressions and object roundtrips have
focused regressions.

The absolute BFFFO parser checks 32-bit address range and preserves symbol
addends in a four-byte fixup following the opcode/selector word. An expanding
lookahead preflight scans one complete token buffer, retaining long expressions
without duplicating partial prefixes. It leaves ordinary operands untouched
when there is no selector brace.

AND adds MC-only absolute-short/long memory sources to Dn across byte, word
and long operations. It reuses the existing EA-to-Dn encoder with `Pattern=[]`,
preserving instruction-selection policy. Address width is independent of data
width; ELF and Mach-O symbol/addend relocations and existing immediate and
PC-relative sources are checked. A pre-existing generic record incorrectly
accepts An sources; that separate assembly/decoder/codegen audit is #191,
reproduced with the previously published compiler.

Encoding references are Motorola's
[M68000 Family Programmer's Reference Manual](https://www.nxp.com/docs/en/reference-manual/M68000PRM.pdf)
and the independently maintained
[GNU binutils opcode table](https://raw.githubusercontent.com/RTEMS/sourceware-mirror-binutils-gdb/master/opcodes/m68k-opc.c).
The PRM's BFFFO bitmap on p.4-43 prints the BFEXTU operation field E9C0;
binutils distinguishes BFFFO EDC0, which is used and independently checked
here. BFCLR and BFSET use ECC0 and EEC0 respectively. Reference snapshots and
hashes are retained with the encoding oracle.

## Unchanged consumer acceptance

`kernel-locore-object` now succeeds with **zero native operand diagnostics**,
down from 13 at the preceding checkpoint. The result is an inspected MC68040
Mach-O relocatable with object SHA256
`3dd10f45933e3421897c9180de0ee5780d1c0c172f005a2ea6abd35b30f9e597`.
The disassembly confirms representative TAS,
BFCLR/BFSET and all four original register BFFFO forms. This satisfies #188's
unchanged native locore assembly gate, not kernel linking or boot acceptance.

The first retry cleared TAS and bit-field errors but retained four errors at
`andl _intr_mask,d0` in the IPL macros. Those failures were already adjacent
to BFFFO in the prior log; the final AND slice clears them. Original sources,
staged assembly and generated text were not changed to obtain this result.

All **36 FPSP streams preprocess**. `binstr.o` and `tbldo.o` remain the only
**2/36 assembled objects**, both inspected MC68040 Mach-O relocatables.
The remaining 34 report **614 diagnostics**, down from 625, with zero assertions.
The original-order aggregate remains absent; #190 stays open. The next larger
gaps are scalar FPU arithmetic/move addressing and format coverage, followed
by FMOVEM/control transfers and other native operand families.

The converter and genassym executables retain their baseline hashes, all 37
copied FPSP outputs match the qualified guest receipt, and all 809 original
kernel inputs retain their bytes. No receipt was changed or bypassed.
All **291 feature M68k MC tests** and **20 independent reference encodings**
plus object disassembly pass. Independent source review found no blocking
issues; review findings about lookahead and test expectations are resolved.

## Evidence

The evidence root is `/mnt/build/llvm/next-locore-bitops-20261018/`.
It preserves failing baseline controls, compiler builds, intermediate failed
checks, final MC/reference results, unchanged consumer logs and inspected
object headers. Compiler fixes are committed and pushed individually before
integration by rebase. Full kernel linking and runtime acceptance remain
separate gates under #97.

## Shared toolchain publication

Compiler commits `253e18e551cb` (TAS), `e20d16da3c89` (bit fields) and
`8911a4350ca2` (AND) are pushed and rebased into `metachicken`.
The shared compiler/tools build completes incrementally in 73 Ninja steps.
Shared Clang reports `8911a4350ca29243cb40f8eb67444feefbc5d112` and SHA256
`372cc8a44195074791c2cf05b873a11e12936b2148df2637af18d10103ce29bd`.
All **291 shared M68k MC tests** and **20 independent reference encodings**
plus object disassembly pass. Maintained IA16 and NeXTSTEP builtins targets
complete. Shared Clang also assembles the same verified original locore stream
to a byte-identical object with the object hash recorded in consumer acceptance.
