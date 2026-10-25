# Original residual provider closure implementation plan

**Goal:** Qualify the ten genuine original objects needed by the nine residual
names in #217's current 21-provider group, without changing original inputs.

**Architecture:** Add one default-off object-provider module using the existing
original CMake/Ninja policies and output guards. Keep per-recipe source order,
include roots and flags; report actual object paths. Root builds a diagnostic
raw composite from the accepted 190-member pool and qualifies bounded behavior
on an owned headless source-kernel guest. NetInfo and final historical archive
processing remain separate.

**Tech stack:** CMake, Ninja, Ruby, shared tested Clang/MC/LLD, original libc-34.1
and mk-108.1 headers. Base canonical revision: `2ac1f1d7c114`.

## Provider implementation

- [ ] Create `ResidualDefaultsTargets.cmake`,
  `libc-defaults-residual-manifest.txt`, `check-libc-defaults-residual.rb`, and
  `test-libc-defaults-residual.rb` under `llvm/utils/nextstep/original`.
  Default-off option: `NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_RESIDUAL`.
  Build/test targets: `nextstep-original-libc-defaults-residual` and
  `nextstep-test-original-libc-defaults-residual`; root owns the top-level include.
- [ ] Pin unchanged sources: next/sys fcntl.s, getdirentries.s, lstat.s,
  sendto.s, setitimer.s, socket.s, wait.s and fork.s; gen/timezone.c and
  next/gen/index.s. Preserve each original Makefile's filtered source order;
  record cross-group ordering explicitly. Pin actual headers and recipes.
  Audit source-level fork hooks rather than substituting a raw syscall.
- [ ] Reproduce the selected original CPP/MC and C recipes with existing common,
  soft-float, O0/O1 and -g policies. No new compatibility flags without measured
  failure; no translated assembly, source repairs, declarations or shadow headers.
- [ ] Validate original/managed-output identity at configure/build time, actual
  compiler depfiles and exact global definitions/undefineds. Emit
  `libc-defaults-residual/objects.json`. Reject changed/missing/reordered inputs,
  symbol ownership mismatches, output overlap, symlink and hardlink writes using
  the shared output validation helper. Test default-off configuration isolation.
- [ ] Build/test O0/O1 in agent-owned small artifact roots under
  `/mnt/build/llvm/next217-residual-providers-20261025`, using shared tools
  read-only. Commit and push each reviewable change immediately.

## Root acceptance and integration

- [ ] Audit fork/wait, directory/socket/timer, and timezone/index semantics and
  original API declarations; write a bounded fixture from those declarations.
  Test cleanup on failure paths, use child exit statuses, and do not use host
  program timeouts or asynchronous GUI guests. Never claim fork child safety
  solely from symbol closure.
- [ ] Independently review spec and quality, resolve blockers, then integrate
  agent work using a new root-owned rebase copy. Run root O0/O1 provider checks
  and verify member/symbol ownership against the accepted 190-member input map.
- [ ] Add the ten objects to diagnostic raw candidates. Measure unresolved
  whole-provider and direct libdb names independently; fail on unexpected member
  replacement or duplicate ownership. This does not certify all syscall error
  combinations or historical archive/index/indr processing.
- [ ] Execute retained baseline and O0/O1 fixture binaries on one pinned owned
  headless source-kernel guest. Extract and hash transferred programs/results,
  verify kernel and parent disk identities, stop the guest and inspect host
  processes. Preserve any negative result and file genuine compiler/source bugs
  without masking them.
- [ ] Record supported targets and actual results in README/this plan and #217.
  Push commits, integrate by rebase to metachicken, and update the shared source.
  Compiler rebuilding is only needed if actual compiler code changes.

The existing atexit/strcmp/strchr approved derived profiles remain the only source
exceptions inherited through the prior accepted raw objects. No additional
original-source repair or paid external-model budget is authorized by this plan.
Evidence/audit input:
`/mnt/build/llvm/next217-c-string-hash-20261025/residual-audit/residual-audit.md`.
