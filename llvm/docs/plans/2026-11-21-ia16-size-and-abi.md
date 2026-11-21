# IA16 size and ABI corrections (#321–#328)

Baseline: `8551790b3201`. Integration branch: `work/ia16-321-328`.

All original consumer sources remain unchanged. Sources and coordination live
in this repository; generated test/build output belongs under `/mnt/build/llvm/`.
The published compiler remains unchanged until the candidate passes its tests.

## Work allocation

* #321: Luna implementation agent, Clang interrupt builtin lowering and tests.
* #322: Luna implementation agent, calling conventions, driver and ABI tests.
* #328: Luna implementation agent, LLD SEGELF section identity and GC tests.
* #323–#327: coordinator investigation, then independent agent assignments as
  slots become available. These touch related X86 lowering and require explicit
  file ownership to avoid overlapping edits.

Agents share this feature checkout with disjoint file ownership. The coordinator
owns Git integration and private Ninja builds; agents never build or configure
the shared compiler. Each validated commit is pushed, and integration uses rebase.

## Acceptance

For each issue, reproduce the reported failure on the baseline, add a regression
that detects it, fix its cause, and verify the candidate plus adjacent regressions.
Measure code size for optimization reports without treating a guessed ideal byte
count as a semantic contract. Preserve real interrupt clobbers, segmented pointer
semantics, and C ABI guarantees.

* #321: local-frame input/output liveness; all five memory models; arbitrary
  interrupt register changes, segment restoration and observable output values.
* #322: register arguments, mixed widths, overflow arguments, varargs and near/far
  calls; explicit conventions and defaults remain coherent.
* #323: constant-size zeroing for stack/near/far data, odd sizes, volatility and
  correct segment/count widths.
* #324: boolean AND/OR and relational conditions, boolean returns and byte
  comparisons, preserving signedness and flags dependencies.
* #325: repeated far-member accesses with constant offsets; correct 16-bit offset
  wrap and huge-pointer carry semantics; volatile ordering and ES clobbers.
* #326: the supplied outliner reproducer emits valid instructions; an unsupported
  mode must be rejected or excluded safely rather than emit 64-bit calls.
* #327: dense lookup/jump tables use encodable 8086 addressing and correct data/code
  segments; disabling tables remains effective.
* #328: same-named unique sections and companions have exact identity for GC and
  relocation evaluation, including COMDAT and relocatable output cases.

After integration, update the shared compiler incrementally with maintained
Ninja targets. Run the IA16 compiler/linker regressions and maintained DOS runtime
acceptance before reporting publication. Record actual results in the completion
commits and issue comments without exposing local infrastructure details.
