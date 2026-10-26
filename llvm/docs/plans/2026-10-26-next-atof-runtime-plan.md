# Original atof runtime qualification plan

**Goal:** Make the two unchanged original atof providers available through
guarded maintained Ninja targets and qualify their direct exported-function
behavior on the pinned source-kernel guest. #217 remains the larger tracker;
#254 is an original-source finding, not authorization to repair it.

**Architecture:** Follow ResidualDefaultsTargets.cmake's default-off provider
pattern, common/soft-float C policy, native CPP/MC assembly and identity/output
guards. Keep the authored numeric fixture separate from original providers.
Use existing qualified raw runtime/CSU/builtins and a new disposable guest child
overlay; do not reconfigure the shared compiler or change original inputs.

**Execution:** Independent module implementation and root numeric/guest work;
root review and tests precede committing the implementation. Push every commit.

- [ ] Add `original/AtofTargets.cmake`, included by `original/CMakeLists.txt`.
  Option `NEXT_ENABLE_ORIGINAL_LIBC_ATOF` defaults OFF and adds
  `nextstep-original-libc-atof` plus `nextstep-test-original-libc-atof`.
  Compile original next/gen/atof.c with existing common/soft-float policies at
  selected O0/O1; preprocess original _pdfptodbl.s with its original STD recipe
  and assemble natively. Emit a two-object JSON inventory. Do not add an archive,
  injected declarations, new compatibility modes or source translations.
- [ ] Add `original/libc-atof-manifest.txt`, `check-libc-atof.rb` and
  `test-libc-atof.rb` using the existing provider guard conventions. Pin the
  two original sources, actual Makefile and relevant original/kernel/SDK
  headers. Reject changed bytes, missing inputs, source/output overlap and
  output symlink escapes. Validate actual object ownership with native nm:
  `_atof` and `__pdfptodbl`, with ordinary local packmantissa allowed.
  Mutation checks must exercise source drift and output escape rather than
  merely mirror the implementation. Verify option-OFF configure separately.
- [ ] Add `original/libc-atof-smoke.c`: call exported `(atof)` through its real
  original declaration, bypassing the stdlib macro. Check exactly representable
  zero/signed zero, signed integers, fractions, exponent notation and infinity
  bits without assuming decimal rounding beyond these cases. Isolate positive
  and negative exponent-overflow controls in a separate invocation so #254
  does not conceal ordinary conversion results. Print actual binary64 words
  and errno, and return failure if either sign disagrees with expectation.
- [ ] Root-build maintained object targets and fixture at O0 and O1. Link each
  fixture using those actual two objects and qualified raw runtime, raw CSU
  and matching compiler builtins. Require zero undefined symbols for executables
  and retain command/input/object/program hashes. Preserve historical warnings.
- [ ] Validate the retained baseline and new programs in a single owned
  headless source-kernel guest using the already pinned ROM/QEMU/kernel/parent
  profile. Capture O0/O1 normal and overflow exits independently. Extract and
  rehash programs/results; verify kernel/parent identities and stop the guest.
  If packed-decimal execution fails, preserve evidence and investigate the
  compiler/emulator boundary without substituting strtod or changing sources.
- [ ] Review the module independently, record exact build and guest outcomes
  in overlay README and qualification ledger, and update #217/#254. Integrate
  tested work by rebasing to metachicken, coordinating with the shared-build
  PowerPC owner. This overlay change alone needs no compiler rebuild.

Initial host-only evidence and exact source hashes are in
`2026-10-26-next-atof-provider-qualification.md`. Evidence for this batch stays
under `/mnt/build/llvm/next217-atof-20261026/`. No paid Patty allowance is assumed.
