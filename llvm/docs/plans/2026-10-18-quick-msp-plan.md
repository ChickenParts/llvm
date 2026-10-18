# Native memory ADDQ and MOVEC MSP acceptance

Continue #188/#190 with root-cause native MC support; leave original NeXT and
emitted source text untouched. Two independent Luna xhigh implementations:

- [x] Add missing ADDQ memory forms using existing MxQuickOpMem encodings and
  MxQuickImmediate range checks. Prioritize original long absolute symbols,
  indirect/displaced memory; use existing EA encoders and retain illegal PC,
  immediate-destination and out-of-range quick-value rejection. Test B/W/L
  supported forms where the generic class is reused, including object fixups,
  canonical and Sun spellings, 68000 acceptance and malformed controls.
  Own M68kInstrArithmetic.td and focused MC tests only.
- [x] Add MSP control register 0x803 to MOVEC with parse/encode/decode and
  M68020+ assembly/disassembly gating, following existing CACR handling.
  Preserve MOVEC USP 0x800, implicit MOVE USP and M68010 register controls.
  Own register/parser/disassembler files and focused MC tests; no ADDQ files.
- [x] Root builds feature compiler/tools with Ninja; run all M68k MC tests and
  independently check bytes/fixups against Motorola's manual. Reattempt original
  FPSP and locore through maintained Ninja targets; verify all source/output
  identity guards and inspect actually emitted objects. Do not claim links
  while either native pipeline still fails.
- [x] Independent review, fix findings and rerun affected checks. Commit and
  push each fix immediately, integrate via rebase, push metachicken, update the
  shared compiler incrementally and rerun MC/reference/builtins checks.
- [x] Publish exact results and remaining gaps in checked-in reports and
  #188/#190/#97. No new paid model budget, source shims, timeouts or custom Python.

Primary encoding reference: Motorola M68000 Family Programmer's Reference
Manual https://www.nxp.com/docs/en/reference-manual/M68000PRM.pdf
ADDQ pp.4-11–4-12; MOVEC pp.6-22–6-23 (MSP control number 803).

Third independent slice: native integer-long FMOVE from absolute-long memory to
FPn, clearing original `fmovel _fpu_version,fp0`. Own only M68kInstrData.td and
focused FPU tests. Reuse existing MC-only FMOVE/absolute EA encoder; retain
FPU gating and source-only scope. Test exact bytes, symbol/addend Mach-O
relocations and disassembly/roundtrip. No new parser, EA or codegen policy.
