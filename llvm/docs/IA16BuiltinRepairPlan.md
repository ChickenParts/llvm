# IA-16 builtin repair batch — 2026-09-09

The integration base is `a4d9aaa9cd3f`. Issues #32–36 report new failures;
#11–15 remain separate platform projects. Preserve the existing 8086 CPU
floor and the published entry/callback contracts.

## Bit counts (#32, #33 and the CTLZ part of #35)

- [x] Reproduce the five Clang bit-count failures with the maintained compiler.
- [x] Add IR coverage for 8/16/32/64-bit counts, including defined-zero and
  zero-poison forms, with object emission across historical CPUs.
- [x] Select legal word-sized generic expansions on IA-16; retain native
  BSF/BSR word operations only where the CPU supports them.
- [x] Execute boundary and randomized inputs against an independent oracle.
- [x] Run IA-16 and broad X86 regression suites before integration.

## Floating-to-wide-integer conversions (#34)

- [x] Reproduce signed/unsigned float/double conversions at 32 and 64 bits.
- [x] Repair operand legalization without introducing illegal register types.
- [x] Check soft-float helper selection and applicable hardware-float paths.
- [x] Integrate the isolated, reviewed patch and run its regression tests.

## Zero materialization (#36)

- [x] Reproduce MOV-immediate zero under size optimization.
- [x] Restore the two-byte word XOR only where EFLAGS may be clobbered.
- [x] Test FLAGS-live cases and preserve memory zero stores.
- [x] Integrate the isolated, reviewed patch and check actual encodings.

## Integration and remaining work

Parent owns all compiler builds. Agents use sparse worktrees and never rebuild
the shared compiler. Patty gets bounded local/free/cheap/paid work with mechanical
acceptance; reject unverified output and report reproduced harness defects to
ChickenParts/Patty. No new PR or contributor-branch retargeting is needed.

Commit reviewed fixes to the working branch, fast-forward `metachicken`, push,
and synchronize the original checkout. Close only issues whose acceptance is
actually satisfied. Atomic-RMW fallback in #35 requires separate validation;
passing bit-count tests alone does not close that issue. #29 still needs 8088
boot acceptance, #30 private-stack interrupt/chaining, and #26 Microsoft LINK.

## Verification evidence

The four focused tests passed, including EFLAGS-live/dead MIR and memory zero
stores. Clang emitted objects for 36 combinations of six historical CPUs,
O0/O2/Oz, and default/soft float. The maintained runtime fixture passed six
8086/386 arithmetic lanes and its deliberate negative control. MC confirms
`xorw %ax, %ax` encodes as `31 c0`, versus `b8 00 00` for the immediate move.

The 1,800-cell compiler matrix passed. Broad scalar-storage-order, X86 MC,
M68k CodeGen and TableGen tests passed. The original X86 run exposed one stale
assembly expectation: the zero is now selected after a branch as XOR. The
updated test retains the byte-extension/copy-propagation correctness checks.
The final X86 suite passed 5,715 tests with 15 expected failures and no
unexpected failures; it is recorded separately from that original run.

Patty baseline was 0.88.1 (948a28d), with release-test working-tree edits.
A subsequent clean 0.89.0 (6b4ce2f) trial was recorded separately. Paid Muse
and cheap DeepSeek each produced a helper passing 66,504 independent checks;
free output truncated and local inference timed out. Muse's helper generated
the runtime expectations. Missing cost accounting on a known Muse model was
reported as ChickenParts/Patty#47 and reproduced on 0.89.0. Published-price
estimates are not billing evidence. Truncation diagnostics improved (#44).
