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

- [x] Audit exact recipe/dependency/header inputs and existing target overlap.
- [x] Write meaningful mutation checks first; implement the bounded profile.
- [x] Build O0/O1 with the shared compiler read-only; verify source identity,
  expected definitions/externals, default-off isolation and actual object paths.
- [x] Independently review implementation and run root acceptance.
- [x] Link a separate raw diagnostic candidate with the previously qualified
  raw CSU/runtime/compiler-rt and execute bounded file/identity/error tests on
  one owned headless pinned source-kernel guest. Preserve the parent and stop
  the guest after semantic completion. This is not final full-library ordering.
- [x] Commit and push every commit; integrate by root-owned rebase; update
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

## Verified syscall result

Root implementation is `3de53024e64a` plus module integration `c01774afd9cd` and
review fix `2830d72edf53`. Actual source/recipe audit selects, in original order:
chown, fchmod, flock, getgid, getuid, lseek, mkdir, read, rename, stat, unlink,
getegid, geteuid. All thirteen are original next/sys SFILES. Four Makefiles,
three local assembly headers and matching kernel next/syscall_sw.h are pinned
along with the sources. No MIG receipt or generated source is involved.

The default-off `NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_SYSCALLS` exposes:

- `nextstep-original-libc-defaults-syscalls`: native CPP/MC object build and exact
  thirteen-definition / sole `cerror` unresolved symbol check.
- `nextstep-original-libc-defaults-syscall-source-identity`: original source,
  recipe and header validation at configure and before preprocessing.
- `nextstep-test-original-libc-defaults-syscalls`: 15 tests / 48 assertions.
- `libc-defaults-syscalls/objects.json`: actual object paths in filtered SFILES
  order, not a historical archive result.

Root O0/O1 builds and mutation suites pass. All thirteen assembly hashes match
each other and the agent build outputs. Default-off root configuration works
without a kernel root and exposes none of the new targets. Independent review
caught incomplete output/toolchain overlap protection; the fixed module checks
both containment directions against canonical source, kernel and toolchain
roots. Two isolated fake-toolchain CMake regressions cover both directions
without writing inside the shared toolchain. Review of the fix found no blockers.

Before adding the objects, the authored fixture's partial link has exactly the
thirteen expected undefined syscall names. Adding the objects to the previously
qualified 157-member raw inputs yields separate **170-member diagnostic raw**
archives with no member/ownership overlap. Both final executables have no
undefined symbols, pass static format checks and carry no fixed-VM shared-library
dependency. This is source-list order and does not qualify final historical
lorder/tsort, indexing or indirection. The prior two approved source repairs are
inherited from the qualified base; this batch adds no source repair.

A single owned headless guest booted the pinned source kernel and passed the
baseline and both O0/O1 syscall executables. The fixture exercises all thirteen
new entry points: distinct real/effective UID and GID pairs using the existing
raw syscall implementation, restoration to root, directory creation/stat,
EEXIST, file creation/write, seek/read/EOF, chmod/chown and stat ownership/mode,
competing descriptor locks with EWOULDBLOCK then successful release/reacquisition,
rename, unlink, ENOENT and EBADF paths, and guards around the original stat
structure. The guest shell removes the empty test directories and records both
cleanup exits as zero; this harness cleanup uses retained guest tools and is not
a claim that the new archive supplies rmdir. All stderr files are empty. Four
transferred files are extracted and rehashed; both program bytes match their
host-linked candidates. The kernel hash is verified during read-only NBD
extraction. The guest exits; host-visible checks find no remaining M68k QEMU and
the parent overlay is unchanged.

Receipt: `/mnt/build/llvm/next217-defaults-syscalls-20261025/ACCEPTANCE.json`,
SHA-256 `bb6a9ed8a534195df40af5e0648cbc0b940a6b5fe620325d5419c873ca775966`.
Extracted result tar SHA-256:
`0a512c6201004ef2c122c182aa65fbfaa5831bb2953821d09088177bc5d21ae1`.
The receipt binds tested code, original input manifest, fixture/build commands,
object/program hashes, configuration isolation, guest inputs/results and kernel.
Shared compiler `98f228e887b5` was used read-only; no compiler rebuild is needed.

## Remaining dependency measurement

For both O0/O1 libdb archives, 37 of fifty direct external names now have providers
in the measured raw archive/CSU/compiler-rt pools; **thirteen remain**, down from
26: NXCopyStringBuffer, getenv, getpwnam, getpwuid, getwd, mkstemp, random, sleep,
strcat, strncat, strrchr, strtok and syslog. This is independent symbol-set
inventory, not a full libdb link or runtime acceptance. Actual measured pools
are in `dependency-inventory.json` beside the receipt. Compiling whole provider
objects exposes further transitive requirements; thirteen is not the remaining
translation-unit count.

The parallel unchanged-source/recipe audit recommends three bounded measurement
groups next: fourteen gen C files (the six direct providers plus opendir,
readdir, closedir, time, ctime, ctime_data, signal and alarm), five selected string
providers (machine strcat/strncat/strchr and late compat-sys5 strrchr/strtok), and
the original hashtable/globaltext pair. Exact transitive symbols must then be
measured from objects. Getwd adds lstat/getdirentries; syslog adds socket/signal
syscalls and its original index macro resolves to strchr. Sleep needs existing
Mach/MIG port_allocate/port_deallocate. Ctime's NetInfo/YP/RPC path is disabled by
original `#ifdef notdef`; do not expand to that path or unrelated port_listen.
NetInfo account lookup remains a separate original generated-source closure.
The detailed read-only report is
`/mnt/build/llvm/next217-ansi-providers-20261024/defaults-audit/dependency-closure/remaining-provider-audit.md`.
No fresh compile, link or runtime acceptance is claimed for these next groups.

## Integration checkpoint

The tested provider batch is rebased into and pushed to canonical `metachicken`
through `0cec80116a24`; the shared source is updated to that tested code. Issue
#217 comment `6394697755` records acceptance and remaining gates. This checkpoint
changes documentation only. Shared compiler `98f228e887b5`, its configuration,
and the frozen runtime remain unchanged. No LLVM rebuild was required.

Space cleanup reclaimed 456,667,136 bytes (about 436 MB) from four unused private
LLVM tools and five obsolete Kaleidoscope tutorial executables in the idle
`next82-byte-sext-build` tree. They remain rebuildable through Ninja. Source,
object inputs, build configuration, compiler/linker binaries, shared toolchain,
and acceptance evidence were preserved. Exact output/hash manifests are
`/mnt/build/llvm/cleanup-unused-next82-tools-20261025.json` and
`/mnt/build/llvm/cleanup-unused-next82-examples-20261025.json`.
