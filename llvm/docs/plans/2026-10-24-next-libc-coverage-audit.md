# Original libc coverage after the frozen runtime import

The pinned `libc-static-archive-manifest.txt` inventories **22 original groups
and 551 listed C/assembly entries**, before original duplicate/override
resolution. This is an input inventory, not runtime acceptance.
The current frozen runtime package maps **113 component members** to nine
groups (plus its separately generated version object):

| Group | Profile members / original units |
| --- | ---: |
| ansi | 2 / 42 |
| gen | 10 / 71 |
| stdio | 38 / 38 |
| next/gen | 11 / 35 |
| next/stdio | 1 / 1 |
| next/sys | 18 / 131 |
| next/ansi | 2 / 10 |
| mach | 17 / 17 |
| threads | 14 / 14 |

The other thirteen groups have no members in this package. Matching a group's
inventory count does not extend its measured runtime checks to every API or
establish complete OS coverage. The archive's checked-in preparation manifest
and original Makefile pins are the source/coverage contract for this profile.

## Historical checkpoints that must not inflate original-source coverage

Read-only audit found that several older component results are adapter-backed:

- The old 42-unit ANSI target compiles modified `localeconv.c` and
  `strftime.c` from `prepare-libc-ansi.rb` outputs.
- The old 71-unit gen target uses staged sources modified by
  `prepare-libc-gen.rb`, including `random.c`, and copied SDK headers.
- The old DES target modifies/stages `des_soft.c`.
- The old full 127-SFILES next/sys checkpoint compiles translated assembly.

Those historical outcomes remain evidence for those transformed profiles.
They are not byte-preserved original-group acceptance, must not be folded into
this runtime profile, and do not authorize restoring the removed adapters.
The primary issue83 worktree and its branch were read only and left untouched.

The independent six-unit inet checkpoint is different: its preserved guest
receipt hashes the original Makefile and all six direct C inputs and records
O0/O1 runtime checks. It is still outside the current frozen runtime profile.
NS used direct original paths and has runtime checks, but its preserved receipt
lacks a per-source hash list; do not claim the stronger byte-preserved receipt
contract without fresh verification.

## Next coherent source-group gate

A fresh, source-preserving ANSI bringup is a candidate next unit: exactly the
42 CFILES from the original Makefile, compiled from read-only original paths,
with per-input hashes, exact archive membership/order, then link-map and O0/O1
guest checks. It is **not** promotion of the old adapted ANSI archive. Adding
its bytes to a larger runtime requires the original ordering/override rules,
fresh genuine indr processing, and new runtime receipts rather than changing
the frozen profile's pins.

At the initial audit, canonical `original/CMakeLists.txt` exposed neither `next_libc_ansi`
nor `nextstep-original-libc-ansi`; the default-off Ninja graph confirms this.
The old configure text saying that a 42-unit archive remained buildable was
stale and has been corrected. A cached SDK import archive does not itself
define an ANSI source-build target.

The WindowServer compile boundary remains #167; these inventory findings do
not establish a missing libc provider as its immediate blocker. #217 remains
open for broader original coverage and maintained guest recipe re-execution.

## Fresh ANSI compile probes

The disposable Ninja probe attempted all 42 original CFILES at O0 and O1 with
the current shared compiler. Forty compile in each base profile; no complete
archive was produced. `localeconv.c` initially lacked `sys/time_stamp.h`, while
`strftime.c` reports eight conflicting declarations for the string-cache arrays
(`char *[...]` definitions versus `const char *[...]` declarations).

The matching original `mk-108.1/sys/time_stamp.h` is available. A separate
`-idirafter` kernel-header profile resolves that include without replacing SDK
or original headers. It exposes the original `void abort(void)` / `volatile
void abort(void)` pair already qualified under #170. Selecting the existing
`-fnext-pointer-target-qualifier-compat` mode then compiles original
`localeconv.c` at O0 and O1; all thirty original warnings remain visible.
Root independently replayed both compiles. Each profile's fifty inputs retain
their before/after hashes.

Thus there are **41 distinct compile candidates per optimization level across
these explicit profiles**, not a complete 42-member archive or group runtime
acceptance. No array-type relaxation, source/header edit, adapter, generated
shadow header, or guest run was introduced. The remaining `strftime.c` object
redeclares pointer-target constness in arrays; do not silently expand the
separately bounded object-redeclaration mode to make it compile.

Receipts and reproducible Ninja inputs are under
`/mnt/build/llvm/next217-return-20261024/ansi-original-probe/` and
`ansi-qualified-void-probe/`; the matching-header-only failure is preserved in
`ansi-kernel-header-probe/`. These probes identify the next source/compiler
contract gate; they do not alter the frozen 113-member runtime profile.

## Remaining strftime declaration gate: independent source audit

The original `strftime.c:7` includes `strftimeprivate.h`. Its eight declarations
at header lines 9–16 are `extern const char *[N]`; the matching definitions at
`strftime.c:39–46` are initialized `static char *[N]` arrays. This has two
independent compatibility requirements: pointer-target qualifiers nested in
array elements, and external declaration followed by an internal definition.
The existing pointer-target compatibility mode handles the authored type-only
array control; it does not authorize changing object linkage. The existing
`-fgnu-static-redecl` mode handles functions, and the independently bounded
object-qualifier mode does not admit this nested-type/storage pattern.

Read-only analysis of `cc-31.1/cc/` identifies the historical behavior:

- `config/tm-next.h:42` predefines `NeXT`; `version.c:1` identifies GCC 1.36.
  `toplev.c:300` defaults `pedantic` to zero; the original ANSI Makefile uses
  `-O -g` without `-pedantic`.
- `c-typeck.c:352–360` strips pointed-to main variants for nonpedantic NeXT
  pointer compatibility. Its array comparison at lines 371–395 recurses to
  elements and accepts matching bounds.
- `c-decl.c:1261–1275` permits a top-level object redeclaration when either
  declaration is external. For the initialized static definition,
  `start_decl:1898–1916` clears external storage before `pushdecl`.
  `duplicate_decls:899–924` adopts that definition's static/nonpublic storage,
  and lines 946–948 copy its declaration fields over the earlier declaration.
- The identifier node can retain historical public state, but emitted linkage
  follows declaration-level `TREE_PUBLIC`: `varasm.c:516–519,523–527` emits
  local/common storage or globalizes an initialized definition accordingly.
  These eight initialized definitions therefore remain internal.

An independent agent audited that path, and root separately inspected the
storage merge and emission code. This is **source-path inference**, not a run
of the archived compiler. No compatibility extension is approved or implemented
by this audit. A design draft is local at
`strftime-oracle/DESIGN.md`; its proposed mode and type restrictions still need
review before any implementation or promotion to a supported build profile.
Current authored probes and hashes remain in `strftime-oracle/receipt.json`.
Original header/source SHA-256 values are respectively:

```text
794dc0d866c56aebead581d397acc531fdca71dcf0545a346a885b448869aa38
566480db19a9e58cd7ab72abbf87b7afae8a8955215831f5e2c1dde87184655b
```

Acceptance still requires an approved bounded compiler contract, default/C++
negative controls, internal-linkage IR checks and unchanged original O0/O1
compilation before constructing and qualifying a complete ANSI archive.

## Follow-up: original ANSI compile gate cleared

LLVM `98f228e887b5` extends the existing default-off `-fgnu-static-redecl` mode
to compatible file-scope fixed-bound arrays following an explicit extern-only
declaration chain. Review of the earlier local draft removed unnecessary
initializer/character-type restrictions and the proposed separate flag.
The archived storage rule also accepts tentative definitions; type compatibility
remains an independent ordinary merge, controlled separately by the existing
NeXT pointer-target option where needed. Defaults, scalar conflicts, prior
definitions, incomplete bounds, TLS, C++ and pedantic controls remain strict.

All 20 related regression tests pass on both the candidate and the updated
shared compiler at `98f228e887b5`. Original `strftime.c`
compiles at O0/O1 with eleven measured inputs unchanged; all eight cache symbols
are local. LLVM scalarizes three single-element caches at O1 and adds `.0`
symbol suffixes. The complete 42-file ANSI candidate then compiles at both
optimization levels, with 96 measured inputs unchanged in each profile. Options
are selected only for the two affected files; no source/header adapter, rewrite
or diagnostic demotion was used.

This supersedes the earlier 41-file compile boundary, but does not alter the
frozen 113-member runtime profile. The candidate archives use CMake source-list
order, whereas the original Makefile uses `lorder | tsort`. Maintained canonical
ANSI targets, historical ordering/indexing/indirection and coherent O0/O1 guest
acceptance remain open. See
[the implementation and acceptance plan](2026-10-24-next-static-array-redeclaration.md)
and `/mnt/build/llvm/next217-static-array-20261024/` for exact commands and hashes.

## Follow-up: maintained ANSI group and original archive order

The new default-off `NEXT_ENABLE_ORIGINAL_LIBC_ANSI_GROUP` exposes
`nextstep-original-libc-ansi-group` and its identity/mutation test targets.
It compiles all 42 pinned original CFILES at O0/O1 through separate 40/1/1 object
libraries, with the two files' compatibility options isolated. The objects match
the prior compile gate byte for byte; original source/SDK hashes remain intact.

A fresh headless source-kernel guest executed the original lorder/tsort/ar
recipe for each profile. Both archives contain all 42 unchanged objects in the
actual historical tool order, which differs from the diagnostic source-list
order. Separate supplemental original-ranlib indexing passes independent
45-entry symbol/offset/member-byte checks. The guest is stopped and its parent
overlay unchanged. Source-contract tests pass 6/19 assertions, and independent
spec/quality reviews found no blockers.

See [the maintained-group and archive acceptance record](2026-10-24-next-ansi-group-archive.md).
This clears this group's ordering gate; the frozen 113-member runtime remains
unchanged. Combining the larger ANSI group into a coherent runtime, final
indirection/index processing and program guest acceptance remain open under #217.
