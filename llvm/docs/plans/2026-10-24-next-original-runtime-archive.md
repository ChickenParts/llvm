# Original NeXT runtime archive plan

Goal: assemble the currently qualified original runtime objects using the
historical extraction, ordering, indirection and indexing recipe, then repeat
the startup/allocation/port-state tests and resume the original WindowServer
link. This implements the next gate in #217; it does not declare every libc
source group built or complete #98/#217 on a fixture pass.

The approved source-preservation and archive design remains in
`2026-10-21-next-mach-runtime-closure.md`. Use original `libc/Makefile` SUBDIR
order and basename replacement, original `lorder`, `tsort`, `ar`, `nm`,
`ranlib` and `indr`, and the original `ANSI_TEST.c`-derived list. Do not invoke
the archived helper's alias/object rewriting code. Generators may write their
normal generated outputs; original C, shell, headers and assembly stay intact.

## Work units

- [ ] Audit accepted component members against original source/Makefile groups.
  Normalize only object filenames (`name.c.obj` to historical `name.o`), retain
  bytes, record every later-group override, and reject unexplained duplicates.
  Record unavailable groups explicitly. Name the result a runtime subset until
  complete source coverage is independently qualified.
- [ ] Build unchanged original archive tools and `tsort` from source through
  Ninja; execute original `lorder.sh` and `vers_string.csh`. Record bootstrap
  SDK dependencies separately from the runtime under test. Keep warnings
  visible; use only already-qualified compiler modes when needed by actual
  source diagnostics. Preserve original version metadata and the authorized
  additional Git identity in generated version data.
- [ ] Compile unchanged `ANSI_TEST.c` with `-femit-all-decls`, checking its
  parenthesized ANSI function references survived. The generator fixture is
  not a runtime program. Derive `tmp-ansi1` and `tmp-ansi3` from the original
  recipe and their symmetric difference as this archive's `IND_LIST`; never
  borrow an old list from another source profile.
- [ ] Stage pinned original objects/tools/scripts for one owned headless
  disposable source-kernel guest. Run original ordering/archive/index steps,
  genuine library `indr`, and matching CSU `indr -n`. Extract the generated
  archive/startup and text exit-status receipts, verifying staged object bytes
  and the generator/recipe identity. Stop the guest after its work.
- [ ] Add default-off maintained Ninja preparation/import/check targets for
  this source profile. Test identity, coverage and override checks with
  license-free synthetic inputs, including stale/mismatched generated receipts.
  No input adapter, invented alias/global, ignored undefined or duplicate
  suppression is permitted.
- [ ] Link the maintained startup, allocation/thread and full port-state
  fixtures against the generated archive and queried compiler-rt, without a
  retained shared libc. Run headless guest acceptance, extract exact binaries
  and text receipts, and compare hashes. Preserve the prior O0 bus error and
  the guarded original machine-thread O1 profile as separate evidence.
- [ ] Inspect the current unchanged WindowServer link using the qualified
  runtime; implement bounded source-provider/compiler fixes for actual missing
  dependencies and report the remaining #98/#167/#147 gates honestly.

Root coordinates source/build integration and guest ownership. Luna xhigh
handles independent #172 alignment work and the member audit. New builds and
artifacts stay under `/mnt/build/llvm/`; no full checkout or rebuild is needed.
Every commit is pushed immediately; integration uses rebasing and no PR.
