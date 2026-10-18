# FPSP transfer and in-place unary qualification

Continue #190 from the unchanged-source scalar-EA checkpoint: all 36 streams
preprocess, 3 objects assemble, 259 diagnostics and zero assertions remain.

- [ ] Capture baseline failures and canonical controls with the current tools.
- [ ] Luna xhigh Data.td task: fill bounded static FMOVEM.X indirect/absolute
  transfer EAs and scalar FPSYS update EAs needed by original FPSP. Preserve
  mask ordering, legal direction, feature gates and existing codegen patterns.
- [ ] Luna xhigh parser task: diagnose and repair legacy `fmoveml` parsing;
  coordinate faithful legacy in-place `fabsx` handling with unary test task.
  Diagnose dynamic FMOVEM masks separately without unplanned implementation.
- [ ] Luna xhigh unary task: qualify original one-register `fabsx` against
  documented native FABS.X, with exact bytes and feature/operand controls.
- [ ] Preserve all original NeXT sources, staged/generated text and receipts.
  No source adapters, opcode injection, semantic shims or diagnostic masking.
- [ ] Root incrementally builds existing feature tools with Ninja, runs full
  M68k MC tests and independent encoding checks, then retries original FPSP
  and locore sequentially. Verify generator/source/output identities.
- [ ] Review, resolve findings, commit/push every fix immediately, integrate
  by rebase, update the shared compiler incrementally and qualify MC/reference
  checks plus maintained IA16/NeXTSTEP builtins targets.
- [ ] Publish measured coverage, remaining gaps and evidence in checked-in
  acceptance documentation and #190/#97. No paid model run/new build tree.
