# M68k IFUNC and multiple-GOT qualification

This implements #289 and #290 on top of `1bcd38e8ea3a`, with the combined
LLVM/LLD implementation qualified at `33e229db3412`. The paired runtime is
ChickenParts/mlibc `feature/m68k-ifunc-runtime`, commit `22263f70`.

## Supported configuration

- `-m m68kchickenos` selects fork-private relocation 43,
  `R_68K_CHICKENOS_IRELATIVE`. It requires the paired loader/startup code;
  ordinary `m68kelf` retains its diagnostic for known IFUNC references.
- `--got=multigot` selects per-input-object GOT partitioning. The single-GOT
  default is preserved. As with GNU's scheme, each function must establish its
  own applicable GOT base; arbitrary code that inherits another object's GP
  does not satisfy that precondition.
- The ChickenOS Meson configuration enables `MLIBC_M68K_CHICKENOS` for its
  M68k runtime. Reconfigure the consumer to include the runtime changes and
  install its new `rcrt1.o` before using static PIE. The existing
  `m68k-linux-gnu` Clang driver selects that startup object for `-static-pie`;
  pass `-Wl,-m,m68kchickenos` with the matching sysroot and linker.
- Static PIE bootstrap currently requires PT_PHDR and RELA; DT_RELR is
  explicitly rejected. Existing eager runtime binding applies to both lazy
  and immediate-binding requests. Resolvers must follow the documented
  restricted startup environment and return their function pointer in A0.

## Execution evidence

The coordinator independently reran eight M68k QEMU user-mode cases using the
combined linker and paired runtime. All exited zero:

1. Dynamic loading with the fixture's RTLD_LAZY and RTLD_NOW requests.
2. The same fixture with LD_BIND_NOW=1.
3. A resolver return-register regression that leaves D0=76 while returning the
   function pointer in A0. The old runtime faults at 0x4c; the new runtime passes.
4. Forced multiple GOTs, checking two input objects' global-data checksums,
   hidden/preemptible IFUNC calls, function-pointer identity and initialized TLS.
5. The forced-table fixture with LD_BIND_NOW=1.
6. A separate fixture with repeated IRELATIVE relocations for cloned slots.
7. A static non-PIE IFUNC/TLS program using the ChickenOS CRT entry convention.
8. A static PIE IFUNC/TLS program using the actual new ChickenOS rcrt1 source.

The forced fixture uses 58 distinct narrow GOT references per object. Its
objects use bases 0x3be4 and 0x3cec in the tested DSO, proving that the runtime
case exercises separate tables. Resolver calls may occur for each physical
IRELATIVE slot; the returned implementation and observable pointer identity
must remain consistent.

These executions use Linux sysdeps and an isolated Debian QEMU user emulator.
They qualify the common resolver/startup code, not the ChickenOS kernel.
The production runtime source hashes match the reviewed mlibc checkout.
The loader retains DF_SYMBOLIC; validation did not keep the temporary
configuration change that removed -Bsymbolic. A maintained compiler-rt PIC
builtins archive supplies the Linux validation toolchain's runtime dependency.

The combined private linker also passed 28 M68k tests across the LLD suites;
the implementation run passed all 27 M68k ELF tests and four cross-target GOT
tests. A standalone system-QEMU fixture executed actual separate-table loads
with both LLD and GNU ld and produced 0x11223344 and 0x55667788.

## Corrections discovered by integration

Review and execution found and corrected EH-frame IFUNC diagnostic coverage,
terminal two-word TLS boundary accounting, local PLTOFF handling, copied TLS
function-pointer relocations, static-PIE GOT range, interpreter load-bias and
initial-stack handling, DF_SYMBOLIC bootstrap acceptance, and resolver A0/D0
return classification.

#291 tracks an additional linker correction: GOTPCREL references to the
built-in `_GLOBAL_OFFSET_TABLE_` must compute the base rather than allocate and
address its own slot. A larger runtime exposed the failure when that slot was
at offset eight; all supported widths and the zero-slot case have regression
coverage, with GNU comparisons.

## Remaining operating-system acceptance

The paired ChickenOS sources have been rebuilt separately from consumer
checkouts. Available prebuilt ChickenOS kernel/loader baselines reached init
or faulted during handoff, and their baseline init programs faulted before main.
The fault also occurs without IFUNC use, so it is not acceptance evidence for
these features. All owned system-QEMU guests were stopped or exited and reaped.

Keep #289 and #290 open for the specified ChickenOS loader/program acceptance.
The paired runtime branch is pushed; the consumer's active mlibc branch has not
been retargeted. LLVM integration and shared-toolchain deployment must report
the actual revision and checks separately from that pending kernel acceptance.
