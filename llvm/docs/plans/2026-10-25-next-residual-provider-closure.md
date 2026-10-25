# Original residual provider closure implementation plan

> Agent workflow: use subagent-driven implementation, followed by independent
> spec and quality reviews and root acceptance before canonical integration.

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

- [x] Create `ResidualDefaultsTargets.cmake`,
  `libc-defaults-residual-manifest.txt`, `check-libc-defaults-residual.rb`, and
  `test-libc-defaults-residual.rb` under `llvm/utils/nextstep/original`.
  Default-off option: `NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_RESIDUAL`.
  Build/test targets: `nextstep-original-libc-defaults-residual` and
  `nextstep-test-original-libc-defaults-residual`; root owns the top-level include.
- [x] Pin unchanged sources: next/sys fcntl.s, getdirentries.s, lstat.s,
  sendto.s, setitimer.s, socket.s, wait.s and fork.s; gen/timezone.c and
  next/gen/index.s. Preserve each original Makefile's filtered source order;
  record cross-group ordering explicitly. Pin actual headers and recipes.
  Audit source-level fork hooks rather than substituting a raw syscall.
- [x] Reproduce the selected original CPP/MC and C recipes with existing common,
  soft-float, O0/O1 and -g policies. No new compatibility flags without measured
  failure; no translated assembly, source repairs, declarations or shadow headers.
- [x] Validate original/managed-output identity at configure/build time, actual
  compiler depfiles and exact global definitions/undefineds. Emit
  `libc-defaults-residual/objects.json`. Reject changed/missing/reordered inputs,
  symbol ownership mismatches, output overlap, symlink and hardlink writes using
  the shared output validation helper. Test default-off configuration isolation.
- [x] Build/test O0/O1 in agent-owned small artifact roots under
  `/mnt/build/llvm/next217-residual-providers-20261025`, using shared tools
  read-only. Commit and push each reviewable change immediately.

## Root acceptance and integration

- [x] Audit fork/wait, directory/socket/timer, and timezone/index semantics and
  original API declarations; write a bounded fixture from those declarations.
  Test cleanup on failure paths, use child exit statuses, and do not use host
  program timeouts or asynchronous GUI guests. Never claim fork child safety
  solely from symbol closure.
- [x] Independently review spec and quality, resolve blockers, then integrate
  agent work using a new root-owned rebase copy. Run root O0/O1 provider checks
  and verify member/symbol ownership against the accepted 190-member input map.
- [x] Add the ten objects to diagnostic raw candidates. Measure unresolved
  whole-provider and direct libdb names independently; fail on unexpected member
  replacement or duplicate ownership. This does not certify all syscall error
  combinations or historical archive/index/indr processing.
- [x] Execute retained baseline and O0/O1 fixture binaries on one pinned owned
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

## Measured checkpoint

Implementation `939becfcf646` passed independent spec and quality reviews and
was replayed on a root-owned integration branch. Agent and root O0/O1 Ninja
builds/checks pass; the mutation suite is 19 runs / 63 assertions in each profile.
Default-off configuration works without a kernel root and exposes no residual
provider targets. The manifest pins five Makefiles, ten sources and thirteen
actual headers. Native assembly preprocessing retains original STD `-O -g`;
timezone.c uses the common/soft-float O0/O1 policy and -g without extra modes.
The original next/gen `-I../..` is relative to STD_OBJS and therefore names
libc/next, not libc. All nine assembly object hashes match agent/root builds;
timezone debug objects vary across build directories, so byte equivalence is
not assumed and actual root-produced binaries are qualified separately.

The module exports twelve names: timezone/tztab, index, seven syscall wrappers,
and fork/vfork. Its nine references resolve through the prior raw runtime.
The two 200-member diagnostic candidates add ten members without replacements
or global definition collisions. Independent O0/O1 inventories find no residual
names across the whole 31-provider group. Both bounded programs link with no
undefineds. These are diagnostic composites, not the historical final archive.

The authored fixture includes genuine libc.h declarations. The existing #170
`-fnext-pointer-target-qualifier-compat` mode is scoped to that fixture for the
known void/volatile-void abort declaration mismatch; the default failure and
mode-enabled success are preserved. No header or original provider is edited.
The original generic syscall performs only symlink fixture setup; lstat itself
uses the newly qualified original wrapper. Directory copyout guards/sentinel,
descriptor sharing, timer arm/disarm/restoration, UDP send acceptance, child
allocator state and original wait status are checked. UDP receipt and fork
resource-exhaustion recovery are not claimed.

Source findings are separate: #251 tracks the audited fork failure path that
appears to skip prepared cthread-lock cleanup (not dynamically reproduced).
#252 tracks index's full-register zero test before char normalization. Ordinary
byte searches pass; wide integer controls fail in the unmodified source. The
strchr approval does not authorize an index edit; a separate one-instruction
proposal is review-only under this batch's artifact `source-proposals/`.

Evidence root: `/mnt/build/llvm/next217-residual-providers-20261025/`.
`root-builds.json`, `dependency-inventory.json`, `libdb-union-inventory.json`,
`acceptance-audit.md` and `next-closure-audit.md` record commands and scope.
The shared compiler remains code `380159f0ce0e` and LLD code `ad2b34e62a89`;
this overlay-only batch does not require a compiler rebuild.

Final fixture revision `40444fc8f9a5` records positive and negative wide-index
arguments independently, avoiding short-circuit omission of the second call.
The owned guest ran five executions: retained baseline and both ordinary O0/O1
fixtures exit 0; both wide controls exit 32 and each reports separate +256 and
-256 failures. All stderr is empty. Four transferred inputs were rehashed after
read-only NBD extraction; actual candidate/provider object hashes still match.
Final results are in `results-final/`, with result tar SHA-256
`68442cb00b8c93b0a2c609b6e91f5025ef4516c1246ea4643e0abd62a16069d1`.
The source-kernel pin is
`81f49bb723a2a27f63a6d70111d877669c8b3dc0ff6611f64a81275d8e87ff26`.
The guest is stopped, host inspection finds no owned NeXT QEMU, and the parent overlay SHA
remains `bd3588ccb55dd726e2867be4f3ff9ccb286e4cc5124c14df5d43f6a2ac497293`.
The initial pass and fixture/input snapshots remain preserved separately.

## Remaining full-runtime gates

The separately qualified 11-member libdb archive still lacks two direct names,
getpwnam/getpwuid, requiring genuine NetInfo/MIG/XDR and fallback closure.
Root's read-only symbol union of that archive with the 200-member raw set has
no definition collisions but leaves seven names: atof, both passwd functions,
and four optional malloc-debug callbacks. It is not a combined archive/link
acceptance. The original NeXT atof selects packed-decimal conversion assembly;
do not substitute the ANSI source or infer ABI coverage from strtod's macro.
Original Makefiles exclude debug_malloc.o from ordinary static/profile archives;
debug callbacks require faithful profile selection rather than invented stubs.
Historical selection/order/index/indr processing and full runtime/WindowServer
acceptance remain open under #217 and its related trackers.
