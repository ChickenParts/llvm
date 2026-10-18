# Original Mach scoped implicit-function acceptance

Compiler commit `503a22370e1a`, qualified 2026-10-18, implements the separately
approved default-off `-fgnu-implicit-function-redeclarations` mode. It is pushed
on `metachicken`. No original, staged, or generated NeXT source was rewritten.

## Compatibility boundary

The option applies to C and Objective-C. A call-created, non-builtin implicit
`int` no-prototype declaration in a different scope can be separated from a later
external declaration. The earlier call retains its own type and default argument
promotions; subsequent calls use their visible explicit declaration. Explicit
declarations, mixed implicit/explicit redeclaration chains, same-scope conflicts,
builtins and static linkage remain subject to checking. The option does not
disable implicit-declaration warnings or enable traditional C. C++/Objective-C++
reject its positive form. Negative/last-option handling and PCH compatibility
are tested, including an actual implicit declaration serialized through PCH.

Clang adjusts local extern declarations to translation-unit semantic contexts,
so scope decisions use their lexical contexts and current scope. Both ordinary
lookup and hidden local-extern recovery are covered. Recovery scans past eligible
implicit candidates without losing explicit declarations; mixed chains retain
their explicit declaration for checking. The disabled option preserves the
existing first-candidate behavior. One regression records a pre-existing hidden
lookup case accepted by default but diagnosed in the explicit compatibility mode;
the ordinary compiler's behavior was not changed to fix that separate blind spot.

New declarations are checked through storage class and explicit internal-linkage
attributes before merging, rather than prematurely querying/caching formal
linkage. Initial validation exposed a linkage-cache assertion in an unrelated
static-prototype/later-definition pair in original `sd.c`; the final source
compiles that case successfully. Failed builds and tests remain in the evidence
directory rather than being reported as passing acceptance.

## Historical and independent evidence

The prior qualification used archived GNU C1.36 to accept the three isolated
kernel patterns, with 20 default/traditional boundary outcomes recorded in
`kernel-closure-20261018/modes-qualification/CC1-PROBES-RESULT.json`. See the
[approved design](plans/2026-10-18-scoped-implicit-function-design.md) for the
binary identity, scope boundaries, and deliberately narrower compatibility policy.

All five focused Sema, diagnostic, CodeGen, Driver and PCH tests pass. The broader
isolated batch discovers 568 tests: **564 passed, four unsupported, no failures**.
It includes related declaration, builtin, GNU C mode, conditional-expression and
C++ tests, plus the complete M68k MC/CodeGen suites. Spec and quality reviews are
clear after the scope/recovery/linkage fixes.

M68k IR checks retain the early implicit `i32` return/default-promoted arguments
and later explicit short/pointer signatures at O0/O1/O2, including the existing
K&R call mode. A K&R definition's short parameter correctly arrives as promoted
`i32` and truncates in the body; the tests check this actual ABI rather than
assuming an incoming `i16`. Three independent native runtime executables also
pass at O0/O1/O2, exercising the earlier ignored implicit result and later typed
pointer result with correctly received parameter values.

These checks qualify compilation and selected ABI behavior. They do not repair
historical mismatched declarations or establish full kernel runtime correctness.

## Complete original RELEASE object checkpoint

`/mnt/build/llvm/kernel-scoped-20261018/consumer` uses the corrected, previously
qualified RELEASE configuration with the new option appended to its existing
explicit GNU C compatibility profile. Its original config, MIG and offset tools
were rebuilt with the isolated compiler and executed in an owned NeXTSTEP guest.
All six MIG/offset execution/comparison statuses and both config statuses are zero.

The repeated config generation verifies all 21 original inputs and reproduces all
73 previously qualified RELEASE outputs byte-for-byte. Its separate repeat receipt
records the new tool and compiler hashes without relabeling the original RELEASE
receipt. New MIG/offset receipts genuinely match that corrected configuration,
current compiler, tool executables, original inputs and preprocessed streams.
Offset provenance pins 107 dependencies and repeated identical output. The three
MIG streams plus the original Makefile's renaming-header recipe produce 64 files,
all matching the preceding qualification. Existing provenance guards remain intact.

The maintained Ninja build succeeds for:

- **250/250 selected C objects**, including unchanged `sd.c`, `st.c` and
  `vfs_syscalls.c`.
- **3/3 selected assembly objects** and regenerated `ioconf.o`.
- The original offset-driven `locore.o` and 36-stream FPSP relocatable aggregate.

All 256 resulting inputs in this checkpoint are verified MC68040 Mach-O
relocatable objects. The earlier 247/250 checkpoint and its old receipts remain
preserved. The owned guest was synced and stopped; only its temporary raw
extraction image was removed after recording its hash and retaining extracted
outputs. The guest still runs retained mk-108.28, not a source-built mk-108.1.

## Shared publication and remaining work

The clean shared source was rebased onto the tested compiler commit and rebuilt
incrementally with Ninja (910 steps). The shared Clang reports
`503a22370e1ad7603f2f428d69d79e369e80753e`; its SHA256 is
`510aae395d9a8838639bca6871bc9106a0a8d82a9addfaac49e23467eaec8d6b`.
Its corresponding 568-test batch passes **566 tests, two unsupported, no
failures**. The shared target configuration accounts for the additional supported
tests. All three native runtime executables pass at O0/O1/O2. Maintained
`builtins-ia16-none-elf` and `builtins-m68k-next-nextstep` Ninja targets pass.

A separate shared-compiler consumer builds original `sd.c`, `st.c`,
`vfs_syscalls.c`, `pmap.c`, `machdep.c`, `od.c` and regenerated `ioconf.c`.
All seven objects are verified M68k Mach-O relocatables. This smoke check does
not borrow the isolated compiler's MIG/offset receipts or claim a second full
shared-compiler kernel graph qualification. The mode remains explicitly enabled
by consumer flags; the ordinary toolchain defaults stay strict.

This clears #187's selected C compilation gate. Final version/swap/link targets,
a source-built kernel executable and its boot acceptance remain under #97/#82.
No complete kernel link, kernel boot or complete OS acceptance follows from the
successful object checkpoint.

## Evidence

`/mnt/build/llvm/kernel-scoped-20261018/` retains baseline/failing/final compiler
and test logs, `lit-regression-final.log`, independent runtime sources/Ninja
targets, `consumer-three-final.log`, `kernel-full-build.log`, all 256 object
headers, shared compiler/test/runtime/builtins/consumer logs,
`CONFIG-REPEAT-RECEIPT.json`, fresh `guest-output/receipt.json` and
`mig-generated/receipt.json`. The owned run and screenshots are under
`/mnt/build/llvm/nextstep-bringup/guest-runs/kernel-scoped-20261018/`.
