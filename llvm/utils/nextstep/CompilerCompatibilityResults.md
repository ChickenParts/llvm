# Unchanged NeXT compiler compatibility results

## Historical GNU cast-lvalues (#153)

Integrated on `metachicken` as `06272ee5d580`; the shared compiler at
`/mnt/build/llvm/metachicken-llvm` was updated incrementally with Ninja from
that tested source. Clang SHA256 is
`232dd0da799eec47e8cec819da9e67a1ec685c8328b9e950ae973db785e18d11`.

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

The private parser/PC-index checkpoints pass all 333 M68k MC and CodeGen
regressions, preserving existing canonical controls and explicit Sun index
width/scale, PC8/PC32 fixups, CPU gates and branch relaxation. They have not yet
been integrated into the shared compiler. Numeric MOVEM masks and additional
native legacy aliases/directives from the full original `bm34comp.s` retry are
still in progress. Explicit indexed-PC displacement :w/:l support also has
known gaps; no such uses were found in the current four consumer trees.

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
review/, and evidence/review/source-profile-findings.md. Whole-library,
WindowServer and OS/guest acceptance remain under #82/#98/#97.
