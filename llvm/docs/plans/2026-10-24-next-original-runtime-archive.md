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
- [x] Add default-off maintained Ninja preparation/import/check targets for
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

## Maintained frozen import gate, 2026-10-24

The default-off `NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_ARCHIVE_IMPORT` option now
exposes maintained import and repeatable-check Ninja targets. Explicit inputs
are the accepted `ORIGINAL-ARCHIVE-RUNTIME.json`, the returned `archive217`
directory, and the returned `runtime217` guest-receipt directory. The package
contains the exact final archive, matching CSU, IND_LIST and provenance under
`libc-runtime-archive-import` in the chosen build tree. It neither installs a
system library nor changes another consumer's runtime.

The checked-in profile binds all 123 original/tool inputs, the derived outputs,
110 raw and 299 final members, 189 IND_LIST names, and the three guest binary
receipts. Independent BSD-index parsing checks 424/613 sorted entries, string
starts, ordering and valid member offsets. Raw objects match their staged
inputs; genuine indr intentionally rewrites retained final objects' symbol
tables, so raw-to-final byte equality is not an appropriate check.

Root independently configured the complete original-source overlay with the
option omitted: the synthetic test target is available, while the import
product target is absent. The opt-in configure, real import and repeatable
check pass; the license-free suite passes **13 tests / 53 assertions**,
including stale receipts/artifacts and output-overlap/symlink mutations.
A second code review found no semantic blocker. None of the original source
or guest input files were changed.

All three static fixtures relink against the imported package with zero
undefineds and no retained shared-runtime load commands. Each resulting file
is **byte-identical** to its previously guest-qualified executable above.
This is reuse of that exact acceptance, not a fresh guest run. Root evidence:
`/mnt/build/llvm/next217-return-20261024/NEXT217-IMPORT-ACCEPTANCE.json`.
The package is available at
`/mnt/build/llvm/next217-return-20261024/runtime-import/libc-runtime-archive-import`.

Fresh shared-tool inspection also finds `llvm-nm --print-armap` exits zero and
lists all 424/613 entries on these same archives. The earlier unexpected-EOF
observation does not reproduce with current tool revision `70edf71a07f3`;
no intervening-commit attribution is established. Independent index checks
remain the maintained validator.

The original guest recipe still needs a maintained re-execution/bundle path
before changed component or version bytes can be qualified automatically.
This frozen import rejects such changes. Full original libc coverage remains
open. The unchanged WindowServer cannot yet reach the new-runtime link:
its seven strict call-contract failures, and the isolated existing K&R-mode
probe, are recorded in `2026-10-24-windowserver-runtime-return.md`. Broader
WindowServer/event/desktop gates and #218 remain independent and open.
