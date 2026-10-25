# Original defaults C/string/hashtable qualification

Continue #217's approved source-preserving provider plan after canonical
`2fff7a0d74ff`. Use the shared tested compiler read-only and three independent
object groups; do not rebuild LLVM or change the frozen runtime. Only the two
previously approved atexit/strcmp source exceptions may be inherited from prior
qualified raw inputs; no new source exception is authorized.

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
Source files, headers and assembly remain unchanged, including staged inputs.
No injected declarations, shadow headers, adapters, invented aliases/globals,
ignored undefineds or duplicate suppression. Preserve source/kernel/toolchain
output overlap guards in both directions and default-off isolation.

## Acceptance sequence

- [ ] Pin selected recipes/sources/actual header inputs, run meaningful negative
  identity/membership/order/object/symbol tests and O0/O1 object builds.
- [ ] Review spec compliance, then quality; resolve blockers before publication.
- [ ] Integrate modules in the root feature branch, independently rerun supported
  configurations, source identity and symbol checks; record unqualified inputs
  or compiler/source failures precisely instead of declaring a whole library.
- [ ] Compare provider definitions/undefineds with the accepted raw/CSU/builtins
  pools at O0/O1. Respect genuine original basename replacement ownership.
- [ ] Where a bounded closure links, execute representative string/buffer and
  hashtable/allocator fixtures on one owned headless pinned source-kernel guest;
  retain negative evidence, extract/hash results, stop the guest, verify parent
  and host process cleanup. Compile-only gen measurements need separate labels.
- [ ] Push every commit, integrate tested work by root-owned rebase only, update
  shared source and #217. A full compiler rebuild is unnecessary for overlays.

Record actual transitive dependencies from objects. Directory/signal/socket
syscalls and original Mach/MIG may still be required; account lookup remains a
separate NetInfo/generated-source gate. No full defaults/libc, final historical
ordering/indirection or WindowServer runtime acceptance follows from these
bounded groups alone. All experiments stay under `/mnt/build/llvm/`, using Ruby
and Ninja. No paid-agent allowance is assumed for this batch.
