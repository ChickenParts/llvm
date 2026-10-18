# FPSP immediate logical operations and FPU branches

Continue #190 from 9/36 original objects, 195 diagnostics, zero assertions.

- [x] Check current coordination issues/branches and capture red native controls.
- [x] Luna xhigh arithmetic task: bounded ANDI B/W Dn and ANDI/ORI B/W/L
  indirect/displaced memory forms, retaining native widths, legal directions
  and existing code-generation patterns. Keep #191's separate AND audit out.
- [x] Luna xhigh control/parser task: native FP conditional branches used by
  FPSP, faithful condition codes, word/long displacement origins, fixups,
  feature gates and legacy spellings. Diagnose object-writer limitations.
- [x] Independent Luna xhigh architecture/source review; resolve findings.
- [x] Root incrementally builds existing feature tools with Ninja, runs full
  M68k MC and independent encoding checks, retries original FPSP/locore targets
  sequentially and verifies source/generator/output identities.
- [x] Preserve original NeXT sources, staged/generated text and execution
  receipts. No source adapters, shims, opcode injection or diagnostic masking.
- [x] Commit/push each verified fix immediately, integrate by rebase, update
  the shared compiler incrementally, qualify tests and maintained builtins.
- [x] Record measured coverage, remaining limitations and evidence in checked-in
  acceptance documentation and #190/#97. No paid runs/new compiler build tree.
