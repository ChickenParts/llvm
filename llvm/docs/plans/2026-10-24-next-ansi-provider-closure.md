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

- [ ] Independently verify original recipe selection, per-input before/after
  hashes, O0/O1 compilation, expected definitions, true unresolved references,
  and default-off isolation for each provider unit.
- [ ] Respect original group extraction/filename override rules when replacing
  the existing ANSI atexit/raise objects. Preserve original CSU/init/global
  ownership, and use genuine original indirection processing for a new final
  library rather than mixing raw symbols into the frozen final archive.
- [ ] Create a separate raw-runtime candidate and link representative fixtures
  with explicit providers and maintained compiler-rt. Report remaining link
  dependencies precisely; no forced undefineds, duplicate suppression, invented
  aliases/globals/stubs or retained-libc dependency in a claimed static closure.
- [ ] Qualify meaningful memory/string, file/error/errno and resource/time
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
