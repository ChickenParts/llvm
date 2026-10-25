# Original defaults C/string/hashtable qualification

Continue #217's approved source-preserving provider plan after canonical
`2fff7a0d74ff`. Use the shared tested compiler read-only and three independent
object groups; do not rebuild LLVM or change the frozen runtime. Only the two
previously approved atexit/strcmp source exceptions may be inherited from prior
qualified raw inputs. The initial plan authorized no new source exception;
Bryce subsequently explicitly approved the exact #249 strchr repair described
below, in its own opt-in profile.

## Implementation units

1. Gen C: original getenv, getwd, mkstemp, random, sleep, syslog, opendir,
   readdir, closedir, time, ctime, ctime_data, signal and alarm in the actual
   Makefile's filtered CFILES order. Add default-off maintained CMake targets,
   exact source/recipe/header identity checks, real object-path JSON and Ruby
   mutation tests. Existing compatibility modes may be applied only to measured
   source needs and scoped to individual files, with original ABI/linkage checks;
   do not extend compiler semantics or suppress diagnostics to force a build.
2. Strings: original next/gen strcat/strncat, next/ansi strchr and the final
   compat-sys5 strrchr/strtok choices. Preserve each recipe's include order,
   native CPP/MC pipeline and the original top-level archive overwrite rule.
3. Original objc-34 hashtable.m and objc-globaltext.m: C APIs/tables from the
   original Objective-C library, not the full Objective-C runtime. Pin ordinary
   CFLAGS/COMMONFLAGS and empty OBJCFLAGS; PROFCFLAGS=-pg -O is a separate
   profile and must not be selected for this static O0/O1 qualification.

Root owns top-level module integration, authored fixtures, final dependency
inventory, review, guest acceptance and canonical integration. Implementers use
separate existing checkouts/branches and own only their modules/manifests/checks.
Source files, headers and assembly remain unchanged, including staged inputs,
except for that explicitly approved, verified derived strchr profile.
No injected declarations, shadow headers, adapters, invented aliases/globals,
ignored undefineds or duplicate suppression. Preserve source/kernel/toolchain
output overlap guards in both directions and default-off isolation.

## Acceptance sequence

- [x] Pin selected recipes/sources/actual header inputs, run meaningful negative
  identity/membership/order/object/symbol tests and O0/O1 object builds.
- [x] Review spec compliance, then quality; resolve blockers before publication.
- [x] Integrate modules in the root feature branch, independently rerun supported
  configurations, source identity and symbol checks; record unqualified inputs
  or compiler/source failures precisely instead of declaring a whole library.
- [x] Compare provider definitions/undefineds with the accepted raw/CSU/builtins
  pools at O0/O1. Respect genuine original basename replacement ownership.
- [x] Where a bounded closure links, execute representative string/buffer and
  hashtable/allocator fixtures on one owned headless pinned source-kernel guest;
  retain negative evidence, extract/hash results, stop the guest, verify parent
  and host process cleanup. Compile-only gen measurements need separate labels.
- [x] Push every commit, integrate tested work by root-owned rebase only, update
  shared source and #217. A full compiler rebuild is unnecessary for overlays.

Record actual transitive dependencies from objects. Directory/signal/socket
syscalls and original Mach/MIG may still be required; account lookup remains a
separate NetInfo/generated-source gate. No full defaults/libc, final historical
ordering/indirection or WindowServer runtime acceptance follows from these
bounded groups alone. All experiments stay under `/mnt/build/llvm/`, using Ruby
and Ninja. No paid-agent allowance is assumed for this batch.

## Linker dependency #246

The unchanged C group compiles with matched original MIG headers; mixing SDK
Mach typedef headers with mk-108 instead fails with duplicate definitions, and
that negative header-profile evidence is retained. Existing compatibility modes
are needed only for getenv's static redeclaration and syslog/closedir's historical
qualifier mismatches. The root O0/O1 replay passes the 14-object source/MIG/symbol
checks and 19-test / 62-assertion mutation suite.

The authored bounded gen fixture then exposed a genuine linker limitation:
`ld64.lld -arch m68k -r` rejects its valid `__TEXT,__cstring` literal section,
even under the original writable-string profile. Clang may legitimately emit
such a section for constant data backing a local array initializer. This is
LLVM #246, not a reason to rewrite original or fixture sources.

The fix is scoped to NeXT M68k relocatable output: retain valid literal-section
bytes as noncoalescing input sections, preserving type flags, alignment, symbol
and interior-label offsets and relocation mappings. Ordinary final-link string
merging and other architectures retain their existing paths. Reject malformed
literal data and deliberately unsupported metadata rather than dropping it.
Native MC regressions must first reproduce failure, then cover duplicate/suffix
strings, local/external references, multiple objects/archive selection, repeated
partial links and final static consumption, with unchanged rejection controls.
A private Ninja harness may compile only changed LLD objects against the existing
shared headers/libraries and relink a private LLD archive/binary; it must not run
or reconfigure a competing shared build. After review and qualification, integrate
by root-owned rebase and update the shared linker incrementally with Ninja.

Failure evidence: `/mnt/build/llvm/next217-c-string-hash-20261025/gen-probe-link.log`
and `gen-probe-inputs.json`; private candidate artifacts belong under
`/mnt/build/llvm/issue246-m68k-cstrings-20261025`. No new full LLVM build or source
checkout is needed. The first attempted delegation checkout was removed after
it exhausted remaining space; the existing sparse checkout is reused instead.

## Qualification checkpoint, 2026-10-25

The 21 original provider objects are implemented and independently reviewed:
14 gen C objects, five string objects, and the two objc-34 hashtable/table
providers. Root O0/O1 checks pass 19/62 gen, 27/145 strings and 25/124 hash
mutation tests/assertions, plus 14/57 for the approved strchr profile.
The generic output guards reject symlinks and hardlinks before generated
configuration, compilation or assembly writes; original inputs remain pinned.

Qualification exposed and fixed #246 (CString partial links), #247 (legacy
__OBJC regular sections), and #248 (high-alignment MH_OBJECT extents, with
zero-fill controls). Spec/quality review and root 34-test replays pass on both
private and incrementally updated shared LLD. Canonical linker revision is
`ad2b34e62a89`. Raw CString symbol reads now reject signed-addend underflow,
overflow and unterminated/out-of-range strings; category merging remains an
explicitly unsupported M68k -r option, while conflict checking is supported.

For #249, Bryce approved only the proposed `andl #255,d0` normalization in
original strchr.s, staged by default-off
`NEXT_ENABLE_APPROVED_STRCHR_CHAR_REPAIR`. The archived original SHA-256 stays
`b949707da3743578508a4a1afbc452918de4f1a0cc3913c99ffea6f209875dbe`;
the derived file is
`0c635758e9a2c121ee0f47508097bcd1beda71d6c295326f978d45f85bb98e16`.
Same-root OFF-to-ON comparisons at O0/O1 change only strchr.o among 21 objects;
the two 190-member diagnostic raw archives likewise differ only in that member.
The profile has separate spec/quality approval and is independent of the older
atexit/strcmp option.

One owned headless source-kernel guest executed 13 checks: retained baseline,
O0/O1 gen, strings and hash, repaired wide strchr, and unmodified byte/wide
controls. All ordinary and repaired executions exit 0; both original wide
controls exit 32 as expected. The stronger wide fixture checks 768 byte aliases,
the original zero-byte cases and integer extrema. Ordinary strings retain 1,008
strcat and 8,064 strncat guard/alignment cases. Transferred executable hashes
were verified after read-only NBD extraction. The guest is stopped, host process
inspection finds no QEMU, and the parent overlay is unchanged.

Evidence root: `/mnt/build/llvm/next217-c-string-hash-20261025/`.
`results/root-strchr-profile-acceptance/` contains same-root comparisons;
`results-fix249/` holds the extracted results and validation. Result tar SHA-256
is `fadf7adb41cead26512c2657cec0b6a2d9a4994629f895dc3ec64a88f03e277a`;
source-kernel SHA-256 is
`81f49bb723a2a27f63a6d70111d877669c8b3dc0ff6611f64a81275d8e87ff26`.
The shared fixture compiler reports `380159f0ce0e`; #250's separate SSO
diagnostic fix passed 45 tests before and after shared rollout.

This is a diagnostic raw composite, not a new frozen runtime or the historical
archive/index/indr pipeline. Independent O0/O1 symbol inventories cover 48 of
libdb's 50 direct external names: getpwnam/getpwuid still require genuine
NetInfo/generated-source closure. Whole-provider bodies retain fcntl,
getdirentries, lstat, sendto, setitimer, socket, tztab, vfork and wait. A read-only
audit identifies ten original objects for that next bounded qualification:
seven syscall wrappers, fork.s, timezone.c and index.s. No substitutes or aliases
are authorized. #217 stays open.
