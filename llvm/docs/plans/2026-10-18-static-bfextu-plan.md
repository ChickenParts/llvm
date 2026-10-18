# Static BFEXTU native operand slice

Continue #188/#190 using unchanged original sources. Add native MC support, not
new language flags or source transformations. Reference: Motorola M68000 Family
Programmer's Reference Manual, BFEXTU pp.4-40–4-42 (PDF143–145):
https://www.nxp.com/docs/en/reference-manual/M68000PRM.pdf

- [ ] Reproduce failing original `bfextu d2{#0:#3},d1` and
  `bfextu sp@(74){#0:#4},d0`; establish canonical existing controls.
- [ ] Luna xhigh implements static Dn source operand/encoding/printer/decoder
  and Sun d16(An) static-selector spelling, preserving existing canonical and
  dynamic forms. Keep unsupported mixed/dynamic forms strict. No parser
  backtracking that consumes unrelated operands; no codegen changes required.
- [ ] Add failing encoding/disassembly/roundtrip, malformed selector/base/range,
  prefix-mode and M68000/M68010 CPU-gating tests before implementation. Offset
  0..31, width1..32 with encoded zero for32; signed16 displacement only.
- [ ] Root incrementally builds feature compiler/tools, runs all M68k MC tests,
  independently verifies bit packing against primary manual and accepted old
  controls, and attempts original FPSP and locore without editing their text.
- [ ] Independent review; correct findings. Commit/push immediately, integrate
  by rebase and push metachicken. Update shared compiler with Ninja, run relevant
  tests/builtins, document actual revision/consumer coverage and remaining gaps.
