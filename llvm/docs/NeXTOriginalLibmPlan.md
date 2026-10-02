# Original NeXT libm acceptance plan (#83)

Goal: compile and link all thirty original libm-11 units with IEEE, NeXT_MOD,
and INLINE_MATH intact, preserving the NeXT scalar ABI, then execute the
archive's implementations and representative boundary cases in NeXTSTEP at
O0 and O1. Original sources, SDK, and makefiles remain external and read-only.

The accepted native-FPU foundation is c67de27b0188. The next work extends the
compiler and assembler only as demonstrated by original inputs. Hardware
capability and emulated 68881/68882 operations must be explicit: an M68040
QEMU guest executing a transcendental instruction does not prove native
M68040 support or a real operating-system exception-emulation path.

1. Inventory original assembly and reproduce compiler, assembler, and source
   compatibility failures before changing behavior. Preserve failure logs.
2. Add regression tests and root-cause compiler/MC fixes for the required
   spellings, operand forms, status-register access, and scalar operations.
   Preserve soft-float defaults, stack arguments, D0/D0:D1 results, and full
   extended-precision callee saves. Diagnose unsupported instruction/CPU
   combinations; any emulation profile must require explicit opt-in.
3. Separate common historical C flags from the default soft-float policy.
   Add an explicit native-FPU profile for next_libm. Keep every archived unit
   and define; record any bounded compatibility adapter instead of silently
   replacing branches or erasing qualifiers throughout original inputs.
4. Add a maintained CMake/Ninja archive and acceptance executable at O0/O1.
   Check local defined symbols and a link map to establish that tested math
   comes from the original archive rather than SDK shared-library exports.
5. Independently review the numerical oracle against original semantics.
   Cover arithmetic and transcendentals, domain/range behavior, signed zero,
   NaN/infinity, and relevant rounding/status behavior. Distinguish exact
   bit-pattern assertions from justified numerical tolerances.
6. Run original-source input preservation checks, LLVM/Clang regressions,
   format/link provenance checks, and the pinned guest acceptance. Commit and
   immediately push every accepted change, integrate by rebase, and update
   the shared source/compiler incrementally with Ninja only after acceptance.
7. Record actual results and limitations on #83. Close it only when its
   original-library acceptance criteria are met; larger original userspace
   work remains tracked separately in #82.

Compiler work owns a separate feature source and build. Acceptance overlay
work owns llvm/utils/nextstep/original. The coordinator exclusively owns the
canonical shared source/build and guest operations. Independent review does
not mutate either build. Patty dogfooding uses the existing approved
meta/contributor route and remaining NeXT budget, with bounded writable paths
and independent acceptance; failed receipts are judged against actual diffs.

## Accepted 2026-10-02

The shared toolchain at `/mnt/build/llvm/metachicken-llvm` was updated
incrementally from integrated revision `8dd2c3609887`. Its compiler builds all
30 original units at O0 and O1 with IEEE, NeXT_MOD, and INLINE_MATH intact.
The executable provenance gate finds 26 required defined math functions and
18 original archive members. All 870 inventoried original source/SDK inputs
retain their recorded hashes.

Both executables passed `LLVM-NEXTSTEP-LIBM-SMOKE-PASS checks=87` with shell
exit status 0 in the pinned NeXTSTEP 3.1 guest. Fresh builds using the shared
compiler produced byte-identical executables (SHA256):

- O0: `b3139621f22ce984ab17f557b54341b23b9a36cefa7a920502f6d0446654b388`
- O1: `3ee7fd7d90ff6dfcdf776186e47605fb49738a69da681ef8ab33400d9605da35`

The archive and SDK inline fixture use explicit native-FPU/emulation features.
The archive caller uses the normal soft-float NeXT scalar ABI; integer-only
FPSR read/clear helpers live in the native fixture. This prevents caller-side
FPU argument preparation from clearing the current exception flags before a
probe. The compiler's ordering contract covers explicit native inline assembly
and status/control transfers; it is not a general C floating-point environment
implementation.

Acceptance includes overflow values, errno, current/accrued FPSR flags,
domain errors, signed zeros, NaNs, and SDK FINT rounding modes. Historical
`fmod` sign behavior and the archived C `rint` helper's default rounding remain
explicit limitations. QEMU executes emulated operations directly, so this
acceptance does not establish a physical M68040 FPSP exception path. Broader
libc and Objective-C acceptance remains tracked by #82.
