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
