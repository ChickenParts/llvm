# Unchanged NeXT compiler compatibility results

## Historical GNU cast-lvalues (#153)

Integrated on `metachicken` as `06272ee5d580`. The shared compiler at
`/mnt/build/llvm/metachicken-llvm` includes native assembler batch
`8857f78dc59c`, fixup diagnostic repair `a5c9ccfcb86e`, and the additional
native compatibility batches below, built from tested `10b69cb5401b`
incrementally with Ninja. Current Clang SHA256 is
`dc1f177a6b1531ad199dfb196de2abd1276bebfa5ff8ef95031a80e93a1e6054`.

Select native `-fgnu-lvalue-casts` explicitly for C/Objective-C. The original
CMake overlay accepts `-DCMAKE_C_FLAGS=-fgnu-lvalue-casts`; ordinary C and C++
retain their normal semantics. Five focused maintained Sema/Driver/CodeGen
regressions pass on both the private and shared compiler. Six existing C
expression/cast tests pass. Independent host executions pass at O0 and O2;
independent const/address/volatile IR probes and native M68k byte-store code
generation pass. The bundled GCC frontend, rather than conflicting manual
wording, defines simple-assignment nested conversion order.

## Source-faithful consumer attempts

Clean maintained Ninja attempts use byte-identical archived libdb and
WindowServer inputs. The libdb identity target passes. All 339 staged
WindowServer archive-input copies match their source bytes, including the
PS.VM copies mapped from the archive root; overlay `stage-status.json` is
metadata and is excluded from that comparison.

Libdb now has no cast-lvalue errors. Four object rules remain blocked by
undeclared `errno`; the source files do not include its declaration, and
neither the archived nor SDK `libc.h` supplies it. No declarations or includes
were injected. The library and guest fixture are not accepted.

The full fresh WindowServer archive attempt reports 51 failed object rules
and 712 compiler errors, with zero cast-lvalue errors. The original
`bitmap/bm34comp.c` object compiles unchanged, including its native inline
assembly. Remaining errors include old implicit/nonstatic-to-static function
declarations, prototype differences, and mixed Mach headers. These counts
come from a fresh output tree and must not be compared as a performance or
regression metric with earlier trees containing cached objects.

The duplicate Mach types arise when archived public headers import original
`mk-108.1/kern/mach_types.h`, but the overlay flat Mach include path selects
SDK `mach_interface.h`. A read-only probe preferring matching original kernel
interface headers removes the duplicate-type errors but exposes undeclared
TRUE/FALSE and a return diagnostic. This is an unaccepted profile candidate,
not permission to edit headers or assert ABI/runtime acceptance.

## Native assembler dialect (#154)

Integrated and pushed as `8857f78dc59c`. All 342 M68k MC/CodeGen regressions
pass; the shared compiler passes these plus the five cast-lvalue tests (347
total). Coverage includes native Sun syntax, explicit index width/scale,
PC8/PC32 fixups, CPU gates, branch relaxation, literal MOVEM physical masks and
printing/reassembly, CLR/LINK/arithmetic aliases, `.even`/16-bit `.word`, and
the required native AND/NOT/word-multiply memory encodings. Canonical controls
remain unchanged. No assembly translators or opcode replacement patches were
used.

The complete original `bitmap/bm34comp.s` now assembles through the bounded
`original-bm34comp` Ninja target into a 32-bit M68k Mach-O object using the
shared compiler. Select the existing bare-register option explicitly for
full historical standalone assembly: Clang accepts
`-mllvm -m68k-register-prefix-optional`; llvm-mc accepts
`-m68k-register-prefix-optional`. The default remains unchanged so canonical
symbol names are not globally reinterpreted as registers. Original source
SHA256 is `88c9f0e752ee705569cfbbd7e2933890b77a8179ea7a676d443b053a8847ab19`;
object SHA256 is `e5d1607a15e2e790c3ad811cb3882462dcdb089cfb81f009d5627ba9c560403f`.
This qualifies object assembly, not complete WindowServer or guest execution.

## Fixup acceptance (#156) and remaining cases

The complete assembly attempt exposed a crash and ELF misrelocation when a
label difference already denoting an indexed-PC displacement was treated as
an absolute PC target. The fix is included in `8857f78dc59c`: a dedicated
indexed-displacement fixup retains displacement 6 at padded positions, with
Mach-O/ELF byte, relocation and signed-range controls. Direct symbol targets
and branch-expression paths retain their existing behavior.

Explicit indexed-PC base-displacement `:w/:l` forms are now supported by #155
as described below (no uses found in the four current consumer trees). The separate pre-existing
canonical Mach-O padded external-PC8 assertion in #157 is now repaired as
described below; it was not fixed by the #156 test-layout adjustment.

## Unrepresentable Mach-O PC-relative relocation addends (#157)

Integrated and pushed as `a5c9ccfcb86e`. The Mach-O writer now diagnoses an
unrepresentable signed PC-relative relocation addend before the backend's
field-width assertion. This is not a byte truncation repair: the linker
sign-extends the stored field and adds the full input PC to recover the
expression addend, so truncation would silently change the target. Both NeXT
and generic M68k Mach-O profiles are covered; ELF's separate addend is unchanged.

Independent review and private tests cover signed 8/16/32-bit boundaries,
adjacent overflows without assertions, and linked external, defined, local,
cross-section and representable late-position references. The shared build
passes all 342 M68k MC/CodeGen tests, 13 M68k Mach-O linker tests and five
cast-lvalue tests (360 total). The complete unchanged original `bm34comp.s`
assembles again with the same source and object hashes recorded above.

Evidence: `/mnt/build/llvm/next-compiler-compatibility-20261014/`, including
`issue157-shared-ninja.log`, `issue157-shared-lit.log`,
`issue157-shared-receipt.json`, and `issue157-original-bitmap-ninja.log`.

## Review and evidence

Patty 0.122.0 was invoked within the authorized $0.25. The first sandboxed
attempt made no provider calls because its local budget storage was read-only.
The authorized retry used normal writable session/budget storage. Henshaw then
hit its monthly spend cap after $0.00073423. No Patty review or source edits
were produced. Independent Luna review and mechanical oracles supplied the
review evidence; no route or gateway-budget changes were made.

Evidence: `/mnt/build/llvm/next-compiler-compatibility-20261013/`, including
shared-cast-lit.log, shared-cast-receipt.json, cast-existing-lit.log,
libdb-raw-build.log, windowserver-raw-build.log, windowserver-source-identity.json,
assembler-final-lit.log, shared-final-lit.log, shared-final-receipt.json,
bm34comp-shared-ninja.log, review/, and evidence/review/source-profile-findings.md.
The committed validation snapshot is `74230ddfba30`; its current checkout was
rebased onto `8857f78dc59c`, dropping the already-integrated duplicate patch.
Whole-library,
WindowServer and OS/guest acceptance remain under #82/#98/#97.

## Matching archived Mach header profile (2026-10-14)

The WindowServer overlay now resolves flat `mach_interface.h`/`mach_host.h`
from the archived kernel's `kern` directory, alongside the archived
`kern/mach_types.h`. Its explicit SDK flat-Mach include directory is removed;
the ordinary SDK sysroot remains available. This corrects the mixed-generation
include profile without modifying any consumer source or header.

The maintained Ninja manifest/staging/provenance/link/bundle tests pass. The
original archive build was rerun and still fails (37 object rules, 328 errors),
but the duplicate Mach type errors are gone. The remaining redefinition is a
distinct `ipcStmProcs` constness conflict. Counts describe this attempt and are
not a build-performance or full-acceptance metric.

Independent original-frontend investigation identifies three bounded historical
compiler behaviors: ordinary include reentry after import (#158), static
overriding non-static function linkage (#159), and NeXT non-pedantic pointer
target qualifier compatibility (#160). Microsoft extensions accept the linkage
fixture but emit external linkage, so they do not provide semantic parity.
The first two now have separately tested, explicit compatibility support
described below; pointer-target qualification remains #160. Default modern
language behavior remains unchanged. Libdb's missing `errno` declaration
remains an original source/header omission, not a compiler compatibility rule.

Evidence: `/mnt/build/llvm/next-compiler-compatibility-20261014/`, including
`windowserver-header-profile-manifest.log`, `windowserver-header-profile-build.log`,
owned compatibility fixtures, and `evidence/review/source-profile-findings.md`.

## Native width and historical compiler modes (2026-10-14)

Three reviewed feature commits were rebased into `metachicken` and pushed:

- `70e444e3b0f9` (#155): explicit Sun indexed-PC base `:w/:l`, independently
  preserving index width/scale across existing MC families. These spellings
  use the original GAS absolute relocation semantics; canonical/default
  PC-relative behavior remains unchanged. Dedicated fixups check physical
  widths after layout and object-writer adjustment, including forward
  differences and unresolved Mach-O fields. ELF RELA addends remain deferred.
- `fcf0a722cd78` (#158): default-off `-fgnu-import-reinclude` for C/Objective-C.
  Ordinary include can re-enter an imported file; repeated imports, pragma
  once, and controlling guards retain their behavior. C++ and modules reject
  the option. The original guarded Mach boolean header exports TRUE/FALSE.
- `009b3e37ad8e` (#159): default-off `-fgnu-static-redecl` for C/Objective-C.
  A compatible static function definition overrides prior external
  declarations, with earlier calls/addresses bound to the internal symbol.
  Variables, prototype-only conflicts, prior definitions and incompatible
  types retain their diagnostics. Native M68k object inspection confirms
  local `t _f` and public `T _call`; Microsoft extensions were not substituted.

The shared compiler passes all 376 selected tests: 348 M68k MC/CodeGen,
13 M68k Mach-O linker, five cast-lvalue and ten new Clang mode tests.
Independent review caught late fixup truncation and Mach-O overflow paths;
both now diagnose without assertions. The original complete bitmap assembly
still produces the recorded identical object hash. No archived or staged
consumer source/header/assembly was modified.

A fresh WindowServer output tree uses the shared compiler directly, with:

```sh
cmake -G Ninja -S "$OVERLAY" -B "$BUILD" \
  -DCMAKE_TOOLCHAIN_FILE="$OVERLAY/cmake/NeXTSTEPToolchain.cmake" \
  -DCMAKE_C_FLAGS="-fgnu-lvalue-casts -fgnu-import-reinclude -fgnu-static-redecl" \
  -DCMAKE_ASM_FLAGS="-mllvm -m68k-register-prefix-optional"
ninja -C "$BUILD" nextstep-windowserver-archives
```

All 339 staged archive inputs match the originals byte for byte, and maintained
manifest/staging/provenance/link/bundle checks pass. The full archive target
still fails: 27 object rules and 118 compiler diagnostics, with zero remaining
cast-lvalue, static-linkage or TRUE/FALSE errors. These counts describe this
fresh attempt, not full acceptance. Remaining qualification is #160 plus
native STABS (#161), bare data-register pairs (#162), and conditional jump
aliases ending in `s` (#163), alongside source/header mismatches and return
diagnostics. Full libraries, WindowServer, runtime/ABI and OS gates remain open.

Evidence in `/mnt/build/llvm/next-compiler-compatibility-20261014/`:
`next-compiler-combined-private-lit.log`, `next-compiler-combined-shared-lit.log`,
`next-compiler-shared-receipt.json`, `shared-original-header-linkage-probes.log`,
`windowserver-shared-build.log`, `windowserver-shared-summary.json`,
`windowserver-shared-source-identity.json`, and
`windowserver-shared-manifest-tests.log`. The shared build stays at tested
`009b3e37ad8e`; subsequent acceptance documentation does not require rebuilding.

After integration, three completed, clean worker checkouts were removed,
reclaiming approximately 8.09 GB. Their exact commits were verified on GitHub
and their branch references preserved. Compiler builds, original archives,
evidence and unrelated in-progress work remain intact. Cleanup receipt:
`completed-worker-cleanup.json` in the evidence directory above.

## Original floating-point assembly and CPU limits (#162–#165)

Rebased and pushed to `metachicken`, ending at `dd721ec839ec`. The shared
compiler was updated incrementally in 68 Ninja steps. Private and shared
compilers each pass all 391 maintained regressions: M68k MC/CodeGen, M68k
Mach-O LLD, and the earlier Clang cast-lvalue/import/static-linkage modes.
No original consumer source, staged copy, or header was changed.

- #162 recognizes bare data-register pairs under the existing optional-prefix
  or contextual Sun policy. Scalar fallback, default-mode symbols, register
  ordering, malformed/non-data operands, and CPU gates remain covered.
- #163 matches full conditions before ignoring an extra final `s`, fixing
  `jvs`, `jcs`, `jls` and case normalization. Archived NeXT GAS explicitly
  ignores this extra mnemonic suffix; canonical `.b`/`.s` remain forced-byte
  controls with PC8 relocations.
- #164 maps immediate `eorb` to native `eori.b`, recognizes contextual `cc` as
  CCR, and aliases `fintd` to existing `fint.d`. Default `jmp cc` remains a
  symbol. This adds spellings for existing instruction forms, not additional
  FINT effective-address families or an M68040 emulation runtime.
- #165 caps every relaxable branch family at word width on M68000/M68010;
  previously only BSR had that cap. Canonical and Sun tests check PC16 there,
  PC32 on M68020, local encoding, resolved overflow, and forced-byte behavior.

Both complete original `fp/dpintmach.030.s` and `fp/fixedmach.030.s` now build
through their maintained WindowServer Ninja object targets using the shared
compiler. The manifest/staging/provenance/link-recipe/bundle script tests pass.
All 339 staged inputs remain byte-identical to the archive. This is object and
build-recipe acceptance; no full server or guest execution is claimed.

The incremental archive retry still fails 25 object rules with 100 compiler
diagnostics. Its remaining assembly errors are four unsupported `.stabs`
directives (#161) and four unsuffixed FMOVEM mask forms in unchanged
`pslib/setjmpmach.s` (#166). C qualification/prototype/return and SDK/source
mismatches remain; #160 must establish historical type semantics before any
compatibility change. These incremental counts are not a performance metric
against earlier fresh or differently cached build trees.

Evidence and exact binary/object hashes:
`/mnt/build/llvm/next-native-parser-20261014/shared-receipt.json`,
`combined-private-lit.log`, `shared-lit.log`, `shared-ninja.log`,
`shared-original-fp-and-manifest.log`, `shared-archives.log`, and
`source-identity-final.json` in the same directory. Original floating-point
source hashes are recorded in `original-fp-private-receipt.json`.

## Native FMOVEM, STABS, and NeXT pointer qualification (#160/#161/#166)

The three fixes are integrated by rebase, with no consumer source or staged
input edits. The explicit C/Objective-C opt-in is
`-fnext-pointer-target-qualifier-compat`; keep ordinary modes unchanged and
combine it with the existing external recipe's GNU lvalue-cast, import, and
static-redeclaration flags. Pedantic and pedantic-errors modes retain ordinary
compatibility. Conversion/assignment qualifier diagnostics remain enabled.
The maintained language-extension documentation describes conditional composite
CV selection and the retained Clang function-parameter canonicalization limit;
this is not a complete historical GCC type-system emulation.

Unsuffixed Sun FMOVEM classifies the control/data mask and selects long/extended
format without scanning beyond the current statement or confusing an effective
address's symbol with a register mask. Tests cover canonical bytes, both operand
orders, adjacent differing masks, symbols, CPU gates, malformed masks, and
round trips. The complete original `pslib/setjmpmach.s` builds unchanged.

Native Mach-O `.stabs` supports the required N_SO/N_FUN records, forward symbols,
checked aliases/addends, target-endian nlist values, and correct ordinary symbol,
relocation, and indirect-table indices. Unsupported record kinds, output formats,
and malformed expressions remain diagnostic. LLD retains these records through
relocatable and final linking, updates live section addresses, honors stripping,
and does not use metadata to keep dead code live. Exact text-section end markers
remain valid; end offsets into string/literal sections are diagnosed before
liveness/address lookups. Raw records for dead/coalesced/ICF-folded sections are
omitted; `--keep-icf-stabs` retains its existing synthesized-record behavior, not
new raw-record ICF guarantees. This does not establish debugger parity.

Original `device/blacktrap.030.s`, `device/whitetrap.030.s`, `pslib/setjmpmach.s`,
and `bintree/drivers.c` compile in the maintained DEVELOP/O0 profile. A partial
link of the three assembly objects retains four original N_SO/N_FUN records;
BlackTrapsMark and WhiteTrapsMark are rebased to their linked section addresses.

Remaining original declaration/representation mismatches are tracked separately
in #167. These include non-void bare returns, callback declarations qualifying
void return types, and Fixed-to-float tracing arguments. No source repair,
diagnostic suppression, stage switch, or compatibility adapter is authorized.
Full WindowServer linking, PS.VM generation, and guest execution remain open.

The shared toolchain is built from `173a8ec20893` in 1,150 incremental Ninja
steps, reusing the existing build/configuration. All **588 maintained tests
pass** there, including M68k MC/CodeGen, Mach-O MC, M68k linking, existing modern
STABS linking, the new STABS cases, Clang compatibility tests, and ordinary
pointer/conditional controls. The private build passed 571 and skipped 17 tests
requiring its unavailable AArch64 target. The shared build runs all 588.

The maintained original object targets, partial link, and manifest/staging/
provenance/link/bundle tests pass on the shared compiler. All 339 staged archive
inputs still match the originals byte for byte. The archive retry remains
blocked at **21 object rules and 88 emitted compiler error diagnostics**, with
no remaining FMOVEM or `.stabs` failures. Two diagnostics are error-limit notices;
the count is not an exhaustive defect inventory or a comparison of build speed.
Remaining classes include the #167 findings, distinct pointer/base/depth types,
block-scope static function declarations, `abort`/SDK declarations, and the
`ipcStmProcs` const mismatch. These require separate historical/source/SDK
qualification; they are not all established compiler bugs or authorized source
repairs. #140/#147/#152 remain separate runtime/ABI gates.

Evidence: `/mnt/build/llvm/next-stabs-types-20261014/shared-receipt.json`,
`final-private-lit.log`, `shared-lit.log`, `shared-ninja.log`,
`shared-original-and-manifest.log`, `shared-original-link.log`,
`shared-original-link-symbols.log`, `shared-archives.log`,
`source-identity-final.json`, and `integration-tree-identity.txt`. Nine completed
clean worker checkouts were removed only after their exact heads were verified
published; branch refs, compiler builds, and evidence remain. Cleanup identities
are in `completed-worker-cleanup.json` in the same directory.

## C90 returns and bounded GNU declarations (#168–#171)

Rebased and pushed to `metachicken` through `10b69cb5401b`. The shared compiler
is updated in 999 incremental Ninja steps with its existing configuration and
build state. All **616 maintained regressions pass**, including the earlier
M68k MC/CodeGen/Mach-O suite, native compatibility controls, return tests, and
scalar-storage-order redeclaration controls. Private validation passed 599 and
skipped 17 unavailable-AArch64 tests; the shared build runs all 616.

- #168 (`25f12691062f`): default-off
  `-fgnu-block-scope-static-function-decl` permits nonpedantic C/Objective-C
  block declarations with normal internal linkage and lexical scope. Existing
  static/external linkage conflicts remain diagnostic; nested definitions and
  full historical declaration-binding parity are not enabled.
- #169 (`7bdd537b7f20`): C90/gnu89 bare returns from non-void functions produce a
  visible warning rather than a default error. C99+/C++ errors and existing
  warning controls remain. This is a language-version correction, not a
  consumer suppression flag. No result is fabricated. Scalar, pointer and
  aggregate IR tests pass; native discarded-result side effects pass at O0/O2.
  WG14 N739 (1997), Item14, documents the proposed later constraint and earlier
  C90 rule: <https://open-std.org/JTC1/SC22/WG14/www/docs/n739.htm>.
- #170 (`1806d53481ef`): the existing explicit
  `-fnext-pointer-target-qualifier-compat` also accepts CV-only void result
  differences in otherwise-compatible callback types. Direct volatile-void
  declarations acquire the historical nonreturning contract; indirect callbacks
  acquire neither noreturn nor purity. Ordinary modes and incompatible
  parameters/returns/variadic/calling-convention cases remain covered.
  Qualified-void function definitions and wider old GNU grammar remain outside
  this bounded declaration support.
- #171 (`10b69cb5401b`): default-off `-fgnu-object-redecl-qualifiers` allows an
  explicit unqualified extern declaration followed by an otherwise-identical
  const definition/tentative definition, while retaining readonly IR storage
  and write errors. The prior chain must contain only declarations; earlier
  definitions, volatile/non-CV/nested differences and linkage conflicts remain
  errors. Both new flags reject other language modes and retain pedantic and
  pedantic-errors behavior.

All 14 affected original C object targets pass through the maintained Ninja
build with the shared compiler: `graphics/stroke.c`,
`mousekeyboard/routines.c`, `fonts/cicache.c`, `fonts/debug.c`,
`graphics/maketrap.c`, `language/dict.c`, `language/stack.c`,
`product/mouse_driver.c`, `product/windowgraphics.c`, `product/wbcontext.c`,
`mp/moverect.c`, `product/init_table.c`, `product/nscontexts.c`, and
`product/ipcstream.c`. Manifest/staging/provenance/link/bundle checks pass. All
339 staged inputs remain byte-identical; no source, header, diagnostic,
assembly, or stage adapter was introduced. The external recipe stays DEVELOP/O0
and adds the two explicit flags to its previously documented compatibility modes.

The archive retry now fails **7 object rules with 16 compiler error
diagnostics** (counted by diagnostic prefixes, excluding printed source strings):

| Original unit | Remaining disposition |
| --- | --- |
| `fonts/cacheimpl.c` | Two calls omit a required cache argument; pointer conversion cannot supply it. |
| `fonts/fontshow.c` | A matrix-storage pointer is passed at the wrong indirection level; the callee writes a full matrix. |
| `graphics/pathpriv.c` | DEVELOP tracing passes fixed16.16 coordinates where floating coordinates are expected. |
| `graphics/strokeops.c` | Declared-pointer mismatch in an address-preserving opaque callback context. |
| `device/mark.c` | Declared-pointer mismatches in opaque callback contexts. |
| `vm/arguments.c` | Wrong-level typed-null argument; subsequent null+1 arithmetic remains unresolved. |
| `product/machportdevice.c` | First-member message-header pointer conversion remains a strict type mismatch. |

#167 records these findings and the separate TestMouseRect path that consumes a
missing return value. The initial blanket bare-return and callback
classifications were refined using the standard and original frontend; compiler
acceptance does not repair genuine runtime defects. The available GCC1.36 source
is an oracle, not proof of which compiler built ps45.8. No blanket pointer-type
relaxation or consumer source repair was applied. Full archives, server linking,
PS.VM generation and guest execution remain unaccepted; #140/#147/#152 remain
separate runtime/ABI gates.

Evidence: `/mnt/build/llvm/next-source-qualification-20261014/shared-receipt.json`,
`final-private-lit.log`, `shared-lit.log`, `shared-ninja.log`,
`shared-original-and-manifest.log`, `shared-archives.log`,
`source-identity-final.json`, `integration-tree-identity.txt`, and the read-only
`source-defects.md`, `pointer-conversions/remaining-pointer-conversions.md`,
`object-qualifiers/README.md` reports in that directory. Root independently
reproduced the overbroad object-definition acceptance before adding the guard
(`object-pre-guard-focused-lit.log`); guarded cases pass in the final suite.
Four completed clean worker checkouts were removed after verifying each exact
head was published; branches, private/shared builds and evidence remain.

## Targeted block-scope volatile object redeclaration

The existing default-off `-fgnu-object-redecl-qualifiers` mode now also covers
the unchanged `ANSI_TEST.c` case: file-scope `extern int errno;`, followed by
block-scope `extern volatile int errno;` in `kludge`. The pinned GCC 1.36-derived
m68k `cc1` (SHA256
`498cd83c165bdc7d6e72bb10e3019b315c252972c5a884b88f7d6a36881bbcdb`) accepts
the normalized case at O0 and O1. Its optimized reduced read/write/read probe
retains a load, store, and load through the volatile declaration. The
compatibility rule is intentionally limited to that declaration shape and
preserves the unqualified file-scope type. The broader oracle probes are
boundary evidence, not a claim of complete GNU 1.36 redeclaration parity.

Oracle assembly and statuses are under
`/mnt/build/llvm/next217-archive-20261024/qualifier-oracle-final/results/`.
This records the targeted compiler behavior; it does not claim full archive or
guest-runtime acceptance.
