# IA-16 atomic fallback (#35)

Base: metachicken 4ea991f82208. The bit-count half of #35 is already fixed.

The backend advertises 32-bit inline atomics even when XADD/CMPXCHG are absent.
Match the existing frontend contract: no inline atomic operation set before
486; at most 16 bits on 486 and later. Use the common MC CPU-floor predicate
so CPU aliases, function attributes, and disabled features agree. LLVM's
AtomicExpand pass supplies __atomic_* calls and CAS-library loops. This keeps
atomicity and ordering delegated to the platform runtime rather than inserting
privileged CLI/STI sequences into arbitrary callers. Native exchange alone is
insufficient to advertise the complete operation set.

The generic libcall expansion currently hardcodes i32 memory orders. IA-16
uses C int16; fix that ABI detail alongside the new call path. Segmented
atomics must still be diagnosed before expansion. No platform atomic runtime
or segmented atomic ABI is introduced by this compiler change.

- [x] Reproduce pre-486 fetch-add assembler failure and trace expansion.
- [x] Replace the negative CPU-floor test with positive libcall checks.
- [x] Add IR tests for the libcall ABI, widths, ordering, and CPU attributes.
- [x] Align backend inline width with the frontend; correct ordering types.
- [x] Rebuild tools and check IR/object lowering across historical CPUs.
- [x] Execute separately compiled calls against ABI-checking test helpers;
      use Patty's independently checked integer oracle for expected results.
- [x] Run X86 and atomic-expansion regressions and relevant Clang tests.
- [x] Review, merge into metachicken, push/synchronize, and close #35 only
      when the compiler fallback acceptance passes.

Patty receives a bounded Muse task ($0.05 per-turn ceiling, 180-second active
limit) to create the arithmetic oracle under a declared semantic contract.
Missing prices remain unknown spend, and do not establish a hard dollar cap.

## Validation

The original fetch-add probe failed in the MC encoder before the fix. Both
updated CPU-floor and new libcall-ABI tests failed against the old tools.
The rebuilt compiler passes those tests and segmented-atomic diagnostics.
IR checks cover memory orders, sized and generic calls, native 486 operations,
and function-level CPU/feature overrides. Clang's original user-facing
fetch-add and compare-exchange cases compile through the normal driver.

The X86 CodeGen plus AtomicExpand suites passed 5,731 tests with 15 expected
failures and 48 unsupported tests. Clang lock-free/macro checks passed. A
96-lane object matrix covers eight CPUs, O0/O2/Oz, small/medium memory models,
and ELF/OMF. The runtime fixture passed 8086/386/486 O0/O2 plus a negative
control, checking arithmetic and C library-call ABI without claiming a
production atomic runtime or concurrency proof.

Patty changed from 0.89.0 to 0.89.1 (775b97f) before her turn ran. She wrote
the oracle, which passed 23,100 independent checks. The tool-using turn
reported 60,659 prompt and 6,866 completion tokens across ten inference
attempts, with cost_usd 0.0074391. The caller accidentally blocked the verifier
path; the denial was correct, but its verdict incorrectly claimed an exit-0
vacuous run. That evidence-classification defect is Patty #48. Removing the
incorrect blocked-path rule and running Patty's check runner directly passed
without another model call. Pricing evidence was added to Patty #47.
