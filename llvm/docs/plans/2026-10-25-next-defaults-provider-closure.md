# Original defaults provider closure

Continue the approved #217 provider plan using unchanged original sources and
maintained external CMake/Ninja targets. The previous ANSI/direct/libdb batch is
integrated through `ded4cfd3b2a3`; its two separately approved source repairs stay
isolated in their existing default-off profile. No further source change or
compiler semantic change is authorized by this continuation.

## Bounded first stage: thirteen syscall veneers

Use a separate default-off object group for these original next/sys providers:
chown, fchmod, flock, getegid, geteuid, getgid, getuid, lseek, mkdir, read, rename,
stat and unlink. Preserve the filtered original Makefile SFILES order. Reuse the
qualified native CPP/MC recipe and original public/kernel headers; do not require
unrelated MIG-generated inputs for assembly that only includes SYS.h and its
original dependency headers. The existing qualified five-member syscall archive,
seven-member ANSI/direct group and frozen runtime must retain their contracts.

Implementation files belong in `llvm/utils/nextstep/original/`: a dedicated
CMake module, source/recipe/header manifest, Ruby identity/symbol checker, and
mutation suite. Root owns the top-level module include and consumer fixture.
Expose actual object paths in a JSON manifest. Source checks run both at
configure and before compilation. Reject source/recipe/header mutations, wrong
Makefile membership/order, missing/duplicate objects and unexpected symbol sets.
The aggregate is expected to define thirteen public functions and use only the
existing raw cerror implementation; inspect actual results rather than assume.
No source staging, transformation, duplicate suppression or invented glue.

- [ ] Audit exact recipe/dependency/header inputs and existing target overlap.
- [ ] Write meaningful mutation checks first; implement the bounded profile.
- [ ] Build O0/O1 with the shared compiler read-only; verify source identity,
  expected definitions/externals, default-off isolation and actual object paths.
- [ ] Independently review implementation and run root acceptance.
- [ ] Link a separate raw diagnostic candidate with the previously qualified
  raw CSU/runtime/compiler-rt and execute bounded file/identity/error tests on
  one owned headless pinned source-kernel guest. Preserve the parent and stop
  the guest after semantic completion. This is not final full-library ordering.
- [ ] Commit and push every commit; integrate by root-owned rebase; update
  shared source and #217 with measured remaining dependencies and clear limits.

## Parallel read-only audit

Audit the six gen C providers getenv/getwd/mkstemp/random/sleep/syslog, machine
strcat/strncat, late compat-sys5 strrchr/strtok, and original Objective-C
hashtable/globaltext. Identify genuine transitive source and generated-input
requirements, matching headers and existing supported targets before writing
another profile. NetInfo account lookup and its generated RPC/MIG dependencies
remain separate; no substitutes or ignored undefineds.

All artifacts stay under `/mnt/build/llvm/`. Current compiler `98f228e887b5` is
unchanged; no new LLVM build is needed. With the build volume nearly full,
reclaim only inactive reproducible outputs, keep source/configuration/evidence
and use small isolated provider builds rather than another toolchain build.
