# Native locore TAS and bit-field operands

Continue #188 and overlapping #190 on unchanged original NeXT inputs.

- [x] Reproduce `tas global_lock`, mixed-selector `bfclr a1@{d1:#1}` /
  `bfset a1@{d1:#1}`, static Dn BFFFO and absolute-symbol BFFFO failures using
  the published compiler. Preserve failing controls before implementation.
- [x] Luna xhigh TAS implementation: reuse width-aware absolute matching for
  unqualified symbols/constants while retaining explicit widths, range checks,
  invalid destination rejection and M68000 support. Own atomics TD and tests.
- [x] Luna xhigh bit-field implementation: add the native forms needed by
  locore with encoding, selector/range, CPU, relocation and roundtrip tests.
  Own bit-field/parser/printer/operand definitions and tests; preserve existing
  BFEXTU/BFINS paths and report newly exposed gaps instead of masking them.
- [x] Root builds the feature compiler incrementally with Ninja; run complete
  M68k MC tests, independently check encoding bytes against the Motorola PRM,
  and retry original FPSP and locore targets sequentially. Verify generator,
  original-source and copied-output identities and actual object files.
- [x] Independent review, resolve findings, commit and immediately push each
  fix. Integrate via rebase, update the shared toolchain incrementally and run
  shared MC/reference tests and maintained runtime targets.
- [x] Record exact results and remaining blockers in acceptance docs and
  #188/#190/#97. No original-source edits, opcode injection, emitted-output
  rewriting, configuration experiments in the shared build or paid model runs.

Resolved checkpoint: the first unchanged-consumer retry cleared bit-field/TAS
failures and left four adjacent `andl _intr_mask,d0` failures in the IPL macros,
already present beside the original BFFFO diagnostics. Commit `8911a4350ca2`
adds the bounded MC-only AND absolute-short/long source slice with independent
address/data widths, relocation/range tests and roundtrip. Final maintained
locore assembly passes; shared Clang produces the same object byte-for-byte.
All 291 MC tests and 20 reference vectors pass in feature/shared builds. #188
is closed; #190/#97 retain FPSP and full-kernel link/runtime acceptance.
