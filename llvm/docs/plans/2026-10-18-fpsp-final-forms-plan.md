# Original FPSP remaining forms

Baseline metachicken `2ab6b9696d1b`: 18/36 objects, 53 diagnostics, zero
assertions. Preserve original sources, generated text and execution receipts.

- [ ] Reproduce remaining native operands and capture independent encoding references.
- [ ] Luna xhigh integer arithmetic: ADDI/SUBI and remaining integer memory EAs.
- [ ] Luna xhigh integer data: EXG and missing address-register MOVE forms.
- [ ] Luna xhigh FPU: unary operations and integer/control-register transfers.
- [ ] Root integrates parser requirements, reviews encodings and CPU/EA rules.
- [ ] Incrementally build feature tools; full MC tests and independent probes.
- [ ] Retry maintained original FPSP aggregate and locore; verify identity guards.
- [ ] Commit/push every qualified change; rebase into metachicken.
- [ ] Incrementally update shared tools and qualify MC, runtime and consumer gates.
- [ ] Publish measured acceptance and remaining blockers in #190/#97.

Root owns all Ninja builds, git integration, parser edits and independent
acceptance. Agents own disjoint TableGen sections and new focused tests.
