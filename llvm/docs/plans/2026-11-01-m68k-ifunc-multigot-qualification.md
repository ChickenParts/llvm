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

## ChickenOS acceptance, 2026-11-03

The original kernel-baseline failure is superseded by a successful run using
the current working ChickenOS M68040 kernel and Rooster loader. A baseline
dynamic dash/toybox root passed before installing the candidate runtime in a
private root. No consumer checkout or existing sysroot was changed.

The final run uses shared LLVM `30d76f3a329c` and ChickenParts/mlibc
`feature/m68k-ifunc-runtime-acceptance` at `6b770f91`, based on the consumer's
`d18c2ab1`. The branch contains the paired runtime, static-PIE startup, and a
maintained fixture builder. Prepare its outputs with:

```sh
ruby tests/rtld/m68k-ifunc/acceptance/prepare.rb \
  <llvm-prefix> <private-sysroot> <private-mlibc-build> <new-fixture-directory>
```

Run the printed Ninja command and follow the accompanying README to install
the fourteen executables and four DSOs in a private guest root. All fourteen
executables exited zero under ChickenOS:

| Fixtures | Coverage |
| --- | --- |
| `test`, `abi-test` | dlopen with RTLD_LAZY/RTLD_NOW, hidden/default-visible IFUNC, A0 pointer result independent of D0, initialized TLS and constructor checks |
| `startup-test`, `startup-test-now`, `startup-pie-test`, `startup-pie-test-now` | Dynamic executable and PIE, default/`-z now` binding, executable preinit sees resolved references before DSO constructors |
| `force-test`, `force-test-now`, `force-pie-test`, `force-pie-test-now` | Distinct per-object narrow GOTs, checksums, shared pointer identity, hidden/preemptible IFUNC and TLS data |
| `multi-test` | Three private IRELATIVE relocations, including duplicated slots in different GOTs |
| `preempt-test` | Executable IFUNC overrides DSO IFUNC in ordinary and TLS pointer initializers; hidden implementation remains local |
| `static-test`, `static-pie-test` | Static runtime startup, TLS-ready IFUNC resolution and constructors |

The TLS function-pointer fixture is volatile so optimization cannot remove
the initialized TLS slot. Readelf confirms the corresponding relocation in
PT_TLS. The force fixture uses separate GOT bases, not merely a large table.
Dynamic PIE fixtures have ET_DYN and PT_INTERP; immediate-binding variants
carry BIND_NOW. The existing eager binding policy remains unchanged.

Four further executables, compiled directly by the deployed shared Clang at
`-O0`, `-O1`, `-O2`, and `-Oz`, exercise #293's address-space casts on stack
and global pointers. All preserve pointer bits and cross-space loads/stores,
print `addrspacecast stack=0 global=0`, and exit zero. The original #293 C
reproducer also compiles in all 24 ELF/NeXT, M68000/M68020/M68040 and
optimization-level combinations. Shared regression runs pass all 141 M68k
CodeGen tests and 27 M68k ELF linker tests; shared builtin targets rebuild
successfully.

The final headless guest reported all eighteen PASS markers and was stopped
through its own QMP socket and reaped. The runtime branch is pushed; the
consumer's active mlibc branch has not been retargeted. Its matching loader is
required for the private IFUNC relocation and must be installed when adopting
these optional features.
