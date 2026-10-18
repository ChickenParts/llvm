# Native locore TAS and bit-field operands

Continue #188 and overlapping #190 on unchanged original NeXT inputs.

- [ ] Reproduce `tas global_lock`, mixed-selector `bfclr a1@{d1:#1}` /
  `bfset a1@{d1:#1}`, static Dn BFFFO and absolute-symbol BFFFO failures using
  the published compiler. Preserve failing controls before implementation.
- [ ] Luna xhigh TAS implementation: reuse width-aware absolute matching for
  unqualified symbols/constants while retaining explicit widths, range checks,
  invalid destination rejection and M68000 support. Own atomics TD and tests.
- [ ] Luna xhigh bit-field implementation: add the native forms needed by
  locore with encoding, selector/range, CPU, relocation and roundtrip tests.
  Own bit-field/parser/printer/operand definitions and tests; preserve existing
  BFEXTU/BFINS paths and report newly exposed gaps instead of masking them.
- [ ] Root builds the feature compiler incrementally with Ninja; run complete
  M68k MC tests, independently check encoding bytes against the Motorola PRM,
  and retry original FPSP and locore targets sequentially. Verify generator,
  original-source and copied-output identities and actual object files.
- [ ] Independent review, resolve findings, commit and immediately push each
  fix. Integrate via rebase, update the shared toolchain incrementally and run
  shared MC/reference tests and maintained runtime targets.
- [ ] Record exact results and remaining blockers in acceptance docs and
  #188/#190/#97. No original-source edits, opcode injection, emitted-output
  rewriting, configuration experiments in the shared build or paid model runs.
