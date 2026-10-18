# FPSP operand closure and immediate validation

Continue #190 from 11/36 objects, 128 diagnostics and zero assertions.

- [ ] Refresh coordination issues and capture native failing controls.
- [ ] Luna xhigh bit-field task: bounded original BFCLR/BFEXTU/BFEXTS/BFINS
  operand forms with native selectors, EAs and 68020 predicates. Own bit-field
  TableGen/parser sections only; preserve existing accepted forms/codegen.
- [ ] Luna xhigh transfer task: dynamic Dn FMOVEM.X masks for original EAs,
  preserving static masks, direction restrictions, reserved fields and FPU gates.
  Own Data.td and FPU-mask parser sections, separate from bit-field edits.
- [ ] Luna xhigh integer task: bounded CMP2.L and memory ROXR.W, with native
  widths, condition-code effects, legal EAs and distinct CPU availability.
- [ ] Follow up #192's generic immediate truncation through actual parser
  width checks and regression tests, without altering bit-field selectors,
  shifts or branch displacement semantics. Coordinate shared-file sections.
- [ ] Root reviews architecture/bytes, incrementally builds existing feature
  tools, runs full M68k MC and independent checks, retries original FPSP/locore
  sequentially and verifies generator/source/output identities.
- [ ] Preserve original NeXT files, staged/generated text and execution receipts.
  No adapters, semantic shims, injected bytes or diagnostic masking.
- [ ] Independently review, commit/push every verified fix immediately, integrate
  by rebase and incrementally update/qualify shared compiler and builtins.
- [ ] Publish measured results/remaining gates and update #190/#97/#192.
