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

- [x] Audit accepted component members against original source/Makefile groups.
  Normalize only object filenames (`name.c.obj` to historical `name.o`), retain
  bytes, record every later-group override, and reject unexplained duplicates.
  Record unavailable groups explicitly. Name the result a runtime subset until
  complete source coverage is independently qualified.
- [x] Build unchanged original archive tools and `tsort` from source through
  Ninja; execute original `lorder.sh` and `vers_string.csh`. Record bootstrap
  SDK dependencies separately from the runtime under test. Keep warnings
  visible; use only already-qualified compiler modes when needed by actual
  source diagnostics. Preserve original version metadata and the authorized
  additional Git identity in generated version data.
- [x] Compile unchanged `ANSI_TEST.c` with `-femit-all-decls`, checking its
  parenthesized ANSI function references survived. The generator fixture is
  not a runtime program. Derive `tmp-ansi1` and `tmp-ansi3` from the original
  recipe and their symmetric difference as this archive's `IND_LIST`; never
  borrow an old list from another source profile.
- [x] Stage pinned original objects/tools/scripts for one owned headless
  disposable source-kernel guest. Run original ordering/archive/index steps,
  genuine library `indr`, and matching CSU `indr -n`. Extract the generated
  archive/startup and text exit-status receipts, verifying staged object bytes
  and the generator/recipe identity. Stop the guest after its work.
- [ ] Add default-off maintained Ninja preparation/import/check targets for
  this source profile. Test identity, coverage and override checks with
  license-free synthetic inputs, including stale/mismatched generated receipts.
  No input adapter, invented alias/global, ignored undefined or duplicate
  suppression is permitted.
- [x] Link the maintained startup, allocation/thread and full port-state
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

## Qualified archive pass, 2026-10-24

Evidence root: `/mnt/build/llvm/next217-archive-20261024/`.
`ORIGINAL-ARCHIVE-RUNTIME.json` records transferred inputs, object bytes,
archive/CSU hashes, launch identity and guest-extracted executable receipts.
`record-acceptance.rb` independently checks those artifacts. All 123 staged
inputs match the extracted guest inputs. All 110 raw archive members match
their staged object bytes and the original tool's ordering.

The nine component archives contribute 113 objects, plus the receipt-backed
original version member. Actual original `lorder` omits four symbol-free
assembly objects (`csw.o`, `ipc.o`, `spin.o`, `unix.o`); no replacement graph
nodes were invented. Original `tsort` reports and breaks cycles, returns zero,
and its diagnostics and complete 110-member output are preserved. Original
`ar` and `ranlib -s` construct the raw archive. Its `ar t` text has trailing
bytes after the full-width `__.SYMDEF SORTED` index name; independent LLVM
archive parsing and all member-byte comparisons pass. This listing caveat
does not justify editing original source or treating that text as an archive
identity check.

Independent structural review finds 424 entries in the raw sorted archive
index and 613 in the final index, with valid string starts, actual archive
member offsets, sorted names and no trailing archive bytes. The final archive
contains 299 object members, including 189 genuine `INDRxxxxx.o` members.
`llvm-nm --print-armap` reports an unexpected EOF on these original sorted
indexes, although it continues listing member symbols. That inspection path
is not used as index validation; structural checks and the actual LLD links
are the evidence. Track the tool compatibility failure separately.

The unchanged ANSI_TEST has all 141 required parenthesized function references
among 146 undefined symbols. Native original `nm -g`, the exact Makefile's
TUDCB/name filter, and sorted symmetric difference yield 189 IND_LIST names.
The partial link uses raw CSU, ANSI_TEST and the raw archive. Original `indr`
then produces the library and matching `indr -n` CSU; original indexing and
all extracted exit statuses pass. `indr` deliberately clears `environ`, so
source-built `ar` and `ranlib` were installed in `/usr/bin` only in the owned
disposable child. No original input was adapted. Retained SDK libc and guest
shell/text utilities bootstrap the tools; the tested runtime binaries do not
link retained shared libc.

Hashes:

- Raw archive: `ad5bb8a1b051b694de721e77144b6b7e95d3cd982ec68302df9348f702823583`.
- IND_LIST: `789263a42292cef6394348469192fe6c05cd08d7b3efaf834d3f9a607dc83424`.
- Final runtime subset: `ccd49938fa677169c3889cd0c3100d8a37da1a8991f7588b17823fc03cdd30eb`.
- Matching CSU: `2e3d3ca3411f716504ea66f935bd40fa4dd1eee9227e1167eccdd4b84cf4f5c5`.

Three host-linked, guest-extracted static executables match by SHA256, have no
retained shared-library load commands, and return zero for startup/exit,
allocation/thread/port operations, and the maintained full port-state fixture.
The existing source-preserving one-file O1 thread profile and its ABI guard
remain required. This does not remove the original missing-return warning.
The one owned guest used `-display none`, was stopped after receipt extraction,
and host-visible process inspection confirmed it gone.

Provenance correction: `order-inputs.json` was generated before removing a
redundant explicit version-object argument from the authored staging script.
The actual transferred scripts always used the correct single inclusion via
the original ordering. The old manifest is preserved; `order-inputs-final.json`
and the acceptance JSON verify every actual staged/transferred input. The
scratch staging helper now also matches the transferred script.

Maintained Ninja preparation, bootstrap-tool, ANSI-reference and version-object
targets pass; Ruby suites total 28 tests and 230 assertions. The shared
compiler at `9da9064e852f` passes 27 IA16/legacy-mode regressions, including the
approved volatile block-extern extension and the IA16 emulated-TLS LTO driver
link. The full original ANSI target and its reference checker pass with that
shared compiler. These are bounded acceptance results, not full libc coverage.

Remaining: maintained final archive bundle/import/check targets, broader source
groups, then WindowServer link/startup/event ABI and runtime acceptance. Keep
#217 open; #218's fixed-VM shared-runtime pair remains a separate gate.
