# Native FPSP operand closure checkpoint

Issue #190, 2026-10-18. This checkpoint advances original Mach FPSP from
11/36 objects and 128 diagnostics to **18/36 objects and 53 diagnostics**,
with zero assertions. All 36 preprocessing stages pass. The original-order
aggregate remains absent; full kernel linking and guest execution remain open.

## Native compiler changes

Commit `62a2f4e4f980` implements bounded static/displaced/register BFCLR,
BFEXTU, BFEXTS, BFINS and BFFFO forms; dynamic Dn FMOVEM.X masks;
absolute-long CMP2.L into Dn; and displaced-memory ROXR.W. Existing static
masks, reserved bits, CPU gates and code-generation encodings are preserved.
This is bounded operand coverage, not a claim of every architectural EA.

Commit `778a5c69a771` fixes #192: generic byte/word/long immediates accept
signed or unsigned encoded-width values and reject overflow. Dedicated fixups
also validate forward absolute `.set`/`.equ` definitions. MOVEQ, LINK and
status-register immediate fields receive the same checks. ELF and Mach-O
external relocations preserve their existing relocation types and addends.
Branch, effective-address and data-directive fixups retain their semantics.

## Verification

- Full M68k MC suite: 338/338 tests pass.
- Independent Motorola PRM/GNU opcode oracle: 14/14 encoding vectors pass,
  including object disassembly. The baseline rejected all 14.
- Independent immediate policy oracle: 20/20 checks pass, including late
  definitions, direct fields and overflow rejection without assertions.
  The baseline matched only 3/20 expected outcomes.
- Maintained original FPSP consumer: 18 objects, 53 diagnostics, zero assertions.
- Original locore assembles unchanged as MC68040 Mach-O and retains SHA256
  `3dd10f45933e3421897c9180de0ee5780d1c0c172f005a2ea6abd35b30f9e597`.
- Feature M68k builtins target passes; `udivsi3.c.obj` and `udivdi3.c.obj`
  were rebuilt with the changed compiler and the archive relinked.
- Luna xhigh implementations were independently reviewed, with root-run
  builds, full tests, byte oracles and consumer qualification.

The converter, 809 archived inputs and all 37 copied outputs retain their
qualified identities. No original source, generated assembly, opcode bytes or
execution receipts were patched. Existing original-source guards remain active.

Evidence: `/mnt/build/llvm/next-fpsp-operand-closure-20261018/`, especially
`RESULT.json`, `lit-feature-qualified.log`, `feature-final-REFERENCE-RESULT.json`,
`feature-IMMEDIATE-RESULT.json`, `fpsp-qualified.log`, `locore-final.log` and
`feature-builtins-recompile.log`.

## Remaining acceptance

Remaining diagnostics include ADDI/SUBI register forms, absolute/displaced
integer memory operations, EXG, address-register MOVE forms, unary FTST/FNEG,
additional FABS memory forms, integer FPU arithmetic/transfers and FPCR memory
transfers. These require native parser/encoding fixes and independent tests.
18/36 objects is an intermediate checkpoint, not complete FPSP acceptance.
#190 remains open for all objects and aggregate linking; #97 retains kernel
and complete source-built-system execution acceptance.

## Shared publication

Both code commits are pushed to `metachicken`; the shared source is at
`778a5c69a771471d5d0ff87659745c6309f064c5`. The existing shared Ninja build
updated incrementally in 67 steps without changing configuration. The shared
compiler passes all 338 MC tests, 14 reference vectors and 20 immediate checks;
shared-built locore has the identical hash recorded above. Maintained
`builtins-ia16-none-elf` and `builtins-m68k-next-nextstep` targets both complete.
The compiler SHA256 is
`58ec8c83f4282d7317eadca16b7760d0a705d4a5fea506a96705544561fa8468`.
See `shared-build.log`, `lit-shared.log`, `shared-REFERENCE-RESULT.json`,
`shared-IMMEDIATE-RESULT.json` and `shared-builtins.log` in the evidence root.
