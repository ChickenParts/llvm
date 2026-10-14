# Unchanged NeXT compiler compatibility results

## Historical GNU cast-lvalues (#153)

Integrated on `metachicken` as `06272ee5d580`. The shared compiler at
`/mnt/build/llvm/metachicken-llvm` includes native assembler batch
`8857f78dc59c` and fixup diagnostic repair `a5c9ccfcb86e`, built from tested
`4103ce618121` incrementally with Ninja. Current Clang SHA256 is
`db13b4d72e4f6a1d171e0a8590ff3386c00a96d1c36873fb16ca58498627eba4`.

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

Explicit indexed-PC base-displacement `:w/:l` forms remain tracked in #155
(no uses found in the four current consumer trees). The separate pre-existing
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
These require separately tested, explicit compatibility support; default modern
language behavior must remain unchanged. Libdb's missing `errno` declaration
remains an original source/header omission, not a compiler compatibility rule.

Evidence: `/mnt/build/llvm/next-compiler-compatibility-20261014/`, including
`windowserver-header-profile-manifest.log`, `windowserver-header-profile-build.log`,
owned compatibility fixtures, and `evidence/review/source-profile-findings.md`.
