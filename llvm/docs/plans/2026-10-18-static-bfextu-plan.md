# Static BFEXTU native operand slice

Continue #188/#190 using unchanged original sources. Add native MC support, not
new language flags or source transformations. Reference: Motorola M68000 Family
Programmer's Reference Manual, BFEXTU pp.4-40–4-42 (PDF143–145):
https://www.nxp.com/docs/en/reference-manual/M68000PRM.pdf

- [x] Reproduce failing original `bfextu d2{#0:#3},d1` and
  `bfextu sp@(74){#0:#4},d0`; establish canonical existing controls.
- [x] Luna xhigh implements static Dn source operand/encoding/printer/decoder
  and Sun d16(An) static-selector spelling, preserving existing canonical and
  dynamic forms. Keep unsupported mixed/dynamic forms strict. No parser
  backtracking that consumes unrelated operands; no codegen changes required.
- [x] Add failing encoding/disassembly/roundtrip, malformed selector/base/range,
  prefix-mode and M68000/M68010 CPU-gating tests before implementation. Offset
  0..31, width1..32 with encoded zero for32; signed16 displacement only.
- [x] Root incrementally builds feature compiler/tools, runs all M68k MC tests,
  independently verifies bit packing against primary manual and accepted old
  controls, and attempts original FPSP and locore without editing their text.
- [x] Independent review; correct findings. Commit/push immediately, integrate
  by rebase and push metachicken. Update shared compiler with Ninja, run relevant
  tests/builtins, document actual revision/consumer coverage and remaining gaps.

Independent parallel slice (#190): native immediate-long FMOVE to FPCR/FPSR/FPIAR.
Own only M68kInstrData.td and focused FPU tests, avoiding bit-field files.
Reuse existing immediate EA and control-register encoding, no parser/codegen
expansion. Verify exact fields/roundtrips and CPU/no-FPU/malformed controls
against manual pp.5-80–5-82, then include in the same independent build and
consumer acceptance. Other addressing modes remain outside this slice.
