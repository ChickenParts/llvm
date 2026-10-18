# Original Mach kernel language-mode acceptance

Qualified on 2026-10-18 without changing original NeXT sources, staged sources,
generated C, or original assembly. Compiler commit `6dcb7e7c8934` implements the
two explicitly approved default-off modes; `d7cbb443a0f1` exposes an explicit
config-generator flag in the maintained CMake overlay. Native STOP support is
commit `1bcdaa3779a6`. All three are pushed on `metachicken`.

## Compiler boundaries

`-fgnu-conditional-lvalues` permits simple assignment to a parenthesized ordinary
conditional whose arms have matching qualified scalar lvalue types, including
bit-fields with different widths. A PseudoObjectExpr saves the RHS value before
evaluating the condition, then performs one ordinary assignment to the selected
arm. RHS conversion, condition and selected base each execute once; native
bit-field stores preserve neighboring fields and truncate to the selected width.
Const, atomic, incompatible, non-lvalue, compound-assignment, increment, address,
and omitted-middle cases remain outside this extension. C++ keeps its existing
behavior.

`-fnext-argument-evaluation-order` evaluates explicit C/Objective-C call arguments
right to left using the existing call-emission policy. Direct, indirect, nested,
variadic, block and Objective-C message paths are covered. Callee/receiver
evaluation stays first and the argument values are restored to their original
ABI positions. C++ and Objective-C++ reject the positive option. Both modes have
negative options, normal last-option handling and PCH compatibility metadata;
normal compilation remains unchanged unless explicitly enabled.

STOP is a native M68000-or-later MC instruction with a 16-bit status-register
immediate, SR definitions and side effects. Tests include range checking, late
fixups, ELF and Mach-O relocation behavior. Original `halt_cpu` now contains
`4e72 0000`; no injected bytes or source replacement was used.

## Tests and shared toolchain

The isolated compiler passed all ten focused new tests, six independent native
runtime executables at O0/O1/O2, and 520 broader tests (three unsupported, no
failures). The broader set covers related GNU C modes, conditional expressions,
C++ evaluation order, and the complete M68k MC/CodeGen suites. Independent
review also identified the separate block-call path, which is covered by the
final implementation and regression tests.

The shared source was rebased to `d7cbb443a0f1` and the compiler rebuilt with
Ninja. `/mnt/build/llvm/metachicken-llvm/bin/clang` reports that revision; its
SHA256 is `54d5a55b6fc739f179b96732cb57e4a981500fcf45131e2bf869653367e34bd0`.
The shared compiler passed 522 of the same 523 discovered tests (one unsupported,
no failures), all six independent runtime checks, and four independent STOP
encodings. Maintained IA-16 and M68k builtins targets also completed successfully.

A separate shared-compiler consumer compiled original `pmap.c`, `machdep.c`,
`od.c` and the newly generated `ioconf.c`. It does not relabel or consume the
feature compiler's MIG/offset receipts.

## Original generators and consumer objects

The unchanged eight-unit M68k config generator was rebuilt through its maintained
Ninja target with `NEXT_CONFIG_C_FLAGS=-fnext-argument-evaluation-order`. In the
owned NeXTSTEP guest, the original `doconf.csh` and config tool both exited zero.
All 21 original configuration inputs were SHA256-verified before recording a new
RELEASE receipt. Of the 73 generated outputs, only `ioconf.c` differs from the
previous qualification. Old outputs and receipts remain untouched.

The regenerated table has three controller rows and 17 device rows: floppy
uses `fcdriver`, SCSI disks/tapes/generic devices use `scdriver`, and optical
units use `ocdriver`. Controllers, slaves and device names occupy their intended
fields; optical slaves are 0 and 1 and SCSI wildcard slaves remain `'?'`.
The maintained `kernel-release-ioconf-object` target compiles this unmodified
output successfully. `NEXT_CONFIG_C_FLAGS` is explicit and empty by default;
it affects target config units, including original parser/scanner outputs,
without changing host tools.

Freshly rebuilt original MIG and offset generators also ran in the guest.
All six execution/comparison statuses were zero. Offset receipts pin 107 input
dependencies and repeated identical output. The three original MIG streams and
original Makefile's renaming-header recipe produced 64 files, all identical to
the previous qualification. Compiler, generator, stream and source hashes are
retained in new receipts; the existing provenance guards were not relaxed.

The main kernel checkpoint uses the previously qualified RELEASE configuration
with these fresh matching MIG/offset receipts. Its explicit kernel C flags add
the two approved modes to existing `-fgnu-knr-calls` and the existing optional
register-prefix setting for inline assembly. It now compiles **247/250 C and
3/3 assembly objects**, including unchanged `pmap.c`. A separate configuration
qualifies the new RELEASE `ioconf.c` without claiming that the old RELEASE MIG
and offset receipts apply to the new RELEASE path.

## Remaining gates

This section records the earlier 247/250 checkpoint. The subsequent
[#187 acceptance](NeXTSTEPScopedImplicitFunctionAcceptance.md) clears all three
declaration failures and qualifies 250/250 C objects against the corrected
RELEASE configuration with fresh matching MIG/offset receipts. Final kernel
linking and boot remain separate gates.

The only remaining selected C failures are `sd.c` (`checksum_16`), `st.c`
(`st_rw`) and `vfs_syscalls.c` (`strcpy`), tracked by #187. Archived GNU C1.36
accepts isolated versions of all three patterns in default mode, so the earlier
source-only inference that they necessarily require source fixes is withdrawn.
Any additional scoped implicit-declaration mode needs its own design and
approval; neither approved mode relaxes these declaration checks.

Full use of the new RELEASE configuration still requires fresh matching MIG and
offset qualification. Final version/swap/link targets, a source-built kernel
image, and its boot acceptance remain open under #97/#82. The generator guest
boots retained mk-108.28; its successful execution is not a new kernel boot.

## Evidence

`/mnt/build/llvm/kernel-closure-20261018/` retains focused/broader lit logs,
independent oracle sources and Ninja targets, shared build/test/builtins logs,
`modes-kernel-build.log`, `ioconf-build.log`, `shared-consumer-build.log` and native
STOP encodings. `modes-qualification/` contains extracted guest outputs, fresh
MIG/offset/RELEASE receipts, the original generator outputs and separate ioconf
and shared consumer builds. The owned guest and screenshots are under
`/mnt/build/llvm/nextstep-bringup/guest-runs/kernel-modes-20261018/`.
