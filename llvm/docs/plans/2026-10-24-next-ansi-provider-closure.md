# Original ANSI provider closure plan

Goal: build original providers for the nine newly exposed ANSI references,
resolve their genuine transitive dependencies and prepare a coherent raw runtime
candidate without changing the accepted frozen runtime or original sources.
The user approved continuing this stage after the maintained ANSI group and
original-tool archive acceptance under #217.

## Independent implementation units

1. Seven direct libc providers: `gen/atoi.c`, `next/gen/strcmp.s`,
   `next/ansi/memcpy.s`, `next/ansi/remove.s`, and
   `next/sys/{access,getrusage,open}.s`. The original Makefiles select these
   entries; `compat-sys5/memcpy.c` is present on disk but is not in its CFILES,
   so it is not the selected late override. The machine strcmp overrides the
   generic gen/strcmp object. Compile original assembly using the existing
   original preprocess recipe (`__GNU__`, ASSEMBLER and escaped-hash mode) and
   native MC. Preserve all source/header/assembly bytes. Expose a default-off
   `NEXT_ENABLE_ORIGINAL_LIBC_ANSI_PROVIDERS` module and object-path JSON,
   source/recipe identity checks and meaningful mutation tests. Do not change
   existing qualified provider archives or compiler configuration.
2. Defaults APIs: audit `def-10.0.2` versus `libdb-25` against original libc
   IND_LIST and libsys recipes. Initial source and compile evidence selects
   `libdb-25/defaults.c`; def is the tools' private copy. Build the original
   library's necessary C dependencies, not invented API implementations. Record
   actual headers, original recipe flags and remaining references. If a genuine
   compiler/SDK/source defect is encountered, preserve its reproducer and report
   it; do not patch source, inject compatibility declarations or mask errors.

Both units use the shared tested compiler as a read-only tool. Keep overlays
default off and source checks active at configure/build time; no global legacy
diagnostic policy or compatibility flags. Small object/provider archives are
build intermediates, not claims of final historical libc ordering/indexing.
Use separate branches and sparse/existing checkouts under `/mnt/build/llvm`.
Ruby helpers and Ninja targets only; no new LLVM compiler build is needed.

## Root integration and acceptance

- [x] Independently verify original recipe selection, per-input before/after
  hashes, O0/O1 compilation, expected definitions, true unresolved references,
  and default-off isolation for each provider unit.
- [ ] Respect original group extraction/filename override rules when replacing
  the existing ANSI atexit/raise objects. Preserve original CSU/init/global
  ownership, and use genuine original indirection processing for a new final
  library rather than mixing raw symbols into the frozen final archive.
- [x] Create a separate raw-runtime candidate and link representative fixtures
  with explicit providers and maintained compiler-rt. Report remaining link
  dependencies precisely; no forced undefineds, duplicate suppression, invented
  aliases/globals/stubs or retained-libc dependency in a claimed static closure.
- [x] Qualify meaningful memory/string, file/error/errno and resource/time
  behavior in an owned headless pinned source-kernel guest. Distinguish limited
  API coverage from full ANSI/libc compliance, especially historical source
  behavior. Stop the guest and verify cleanup against host-visible processes.
- [ ] Independently review implementations and claims, commit and push every
  commit, integrate tested work through root-owned rebased branches, update
  #217 and checked-in coverage/acceptance records. Keep uncompleted gates open.

The preceding raw symbol inventory is a starting dependency set, not proof
that only nine functions remain for a complete library. Whole-provider objects
may expose additional dependencies. No source patch, compiler semantic change,
paid-agent allowance or full-library/runtime completion is authorized or claimed
by this plan.

## Bounded provider acceptance and defaults inventory (2026-10-25)

The combined maintained overlay builds 42 ANSI C translation units, seven direct
providers, and all eleven original libdb-25 CFILES at both O0 and O1, using shared
compiler `98f228e887b5`. The compiler itself was not changed or rebuilt. The
original libdb public headers, followed by the matching kernel headers, supply
the declarations expected by the sources. Libdb's two compatibility options stay
scoped to that library. No injected declarations or diagnostic demotion is used.

The default-off `NEXT_ENABLE_ORIGINAL_LIBDB_PROFILE=ON` selects the existing
`next_libdb` target. Its manifest pins the ordered CFILES, Makefile and three
headers. Configure validates originals before staging; the build guard validates
all fourteen staged C/header files, rejecting missing, changed or symlinked inputs
before compilation. Root reproduced the previous altered-stage acceptance, then
confirmed rejection after the fix and acceptance after exact restoration. The
Ruby suite passes 10 tests / 31 assertions; an independent review also rejected
all 42 missing/modified/symlink mutations across the fourteen staged files. The
direct-provider suite passes 13 tests / 43 assertions. Original input bytes remain
unchanged.

A separate **157-member diagnostic raw archive** replaces the original `atexit.o`
and `raise.o` once each and adds the other ANSI/direct objects. It links with
accepted raw CSU and maintained compiler-rt, without undefined symbols or retained
shared-library load commands. It is in LLVM source-list order: it is not the final
historically ordered/indirected runtime and does not replace the frozen library.

One pinned headless source-kernel guest ran both O0/O1 programs. Both passed 1,056
memcpy alignment/length/guard cases, bounded ASCII strcmp and atoi checks, file
creation/write/removal/access with ENOENT/errno, and getrusage checks. The baseline
also exits zero. Separate diagnostics preserve two genuine original-source
failures: high-bit strcmp exits 23; atexit's return check exits 10 while its
registered callback still executes. These are #245 and #244 respectively, not
LLVM miscompiles. The guest was stopped and its parent overlay stayed unchanged.

Unmodified-source acceptance receipt:
`/mnt/build/llvm/next217-ansi-providers-20261024/ACCEPTANCE.json`, SHA-256
`ef9d1942021ca419714a817a8a22122c0df83173567609d87ea70bbeac5438bb`.
Round-one and round-two negative guest evidence is retained alongside that receipt.
The subsequent guard rebuilds and root rejection/restoration logs are in the same
artifact directory; they do not replace those executed program bytes.

Libdb compiles; its full dependency/runtime closure remains open. Of fifty unique
external references, the measured raw/CSU/ANSI/direct provider pools cover 24.
The remaining 26 include thirteen original syscall veneers, six gen C providers,
the selected original strcat/strncat/strrchr/strtok providers, NetInfo account
lookup, and NXCopyStringBuffer. Inventory is not a combined-link failure.
Original `objc-34/hashtable.m` compiles unchanged at O0/O1; its sole reference outside
the measured pools is NXStrPrototype, defined by original objc-globaltext.m. Its
allocator entry points already exist in the raw runtime: this observation does
not establish a need to build the entire Objective-C runtime. NetInfo/RPC and
other transitive dependencies still require source/recipe audit and qualification.
The detailed inventory is under `defaults-audit/dependency-closure/` in the artifact
directory.

## Specifically approved source repair profile

Bryce approved two exact repairs on 2026-10-25: return zero after successful atexit
registration, and zero-extend both strcmp mismatch bytes before subtraction.
Original archive files remain untouched. The implementation must use a separate,
default-off profile with pinned original and derived bytes, reject altered staged
inputs, preserve the unmodified comparison profile, and qualify O0/O1 behavior.
No allocation-failure repair or general source adapter is authorized. Review
patches and original/output hashes are retained in `source-proposals/`.

The authored high-bit fixture now checks all 256-by-256 byte pairs, both directly
and after a common prefix (131,072 comparisons). The earlier one-pair failure
binaries and outputs remain preserved. Guest acceptance of the repaired profile
passed as recorded below; #217 remains open for the larger runtime closure.

### Approved repair qualification result

Implementation `21697f4a9e0c` adds default-off
`NEXT_ENABLE_APPROVED_LIBC_SOURCE_REPAIRS`. It requires both original ANSI group
and direct-provider options. The exact readable approved patches, original
hashes and derived hashes are checked in. Configure stages only the two named
files outside the source archive; configure/build checks reject wrong originals,
patches, profile records, changed/extra staged files and symlinked output paths.
Existing changed outputs are rejected without repair. The mutation suite passes
8 tests / 33 assertions, including rejection without overwrite and a symlinked
output-parent regression. Independent quality review found no blockers.

Root rebuilt the combined graph at O0/O1 and ran all four suites: ANSI group
6/19, direct providers 13/43, repair profile 8/33, libdb profile 10/31. Altering
either staged repaired file and invoking only the identity target fails before
compilation; exact restoration passes. Across all 49 ANSI/direct objects at
each optimization level, only `atexit.c.obj` and `strcmp.o` differ from the
unmodified profile. Archived original hashes remain unchanged.

One owned headless child booted the same pinned source kernel and ran thirteen
checks: baseline, and bounded providers / exhaustive byte ordering / atexit status
and callback for each unmodified and repaired O0/O1 executable. The unmodified
controls retain high-bit exit 23 and atexit exit 10; all repaired cases exit zero
with the expected PASS markers. Both callbacks execute. Every stderr file is
empty. All six transferred payload files were extracted and rehashed; executable
bytes match the linked host candidates. Static format checks pass with no
undefined symbols or fixed-VM shared-library dependencies. Read-only NBD extraction
also revalidates the running kernel hash. The guest exited and host-visible
process checks found no remaining M68k QEMU; its pinned parent is unchanged.

Receipt:
`/mnt/build/llvm/next217-ansi-providers-20261024/approved-repairs-20261025/ACCEPTANCE.json`,
SHA-256 `b7c47cf8015e02bc35f477069eba5fa528aa9d0b027a6f42645c57d1bf66cadd`.
Extracted result tar SHA-256:
`f67f8f8dfc6136c761138d9adfe6992a491b28b76e11e3dc22af39f15dc52fdc`.
The receipt binds tested source revision, configuration/Ninja commands, the
approved source profile, exact program hashes, transfer hashes and guest statuses.
Original-source failure receipts remain intact. The shared compiler binary stays
at `98f228e887b5`; this changes build overlays, not LLVM compiler code.

This closes the specific repaired-profile behavior in #244/#245. It does not
establish allocation-failure handling, complete libc/ANSI compliance, final
historical ordering/indirection of the 157-member raw candidate, full defaults
closure, or WindowServer startup. Continue #217 with genuine missing providers
and the final original archive pipeline; preserve the frozen runtime until that
larger acceptance gate passes.
