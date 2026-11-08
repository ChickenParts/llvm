# Raster compiler targets (ChickenParts fork)

Raster has **two x86_64 userland personalities** and one existing freestanding
kernel build. The two userlands share X86 instruction selection and the ELF
intermediate object format, but **not** the startup ABI, libc or final
executable format. This is deliberately separate from ChickenOS support.

| Triple | Runtime and output |
| --- | --- |
| `x86_64-unknown-raster-mcxe` | Native BEAM/MCXE apps/servers: Clang/LLD builds an ELF intermediate, then Raster's `mcxe_pack` produces a RIFF/MCXE bundle |
| `x86_64-unknown-raster-mlibc` | POSIX: Raster mlibc + POSIXd, conventional ELF executable with `/lib/ld.so` |
| `x86_64-unknown-none-elf` | Freestanding Raster kernel: unchanged, not a userland profile |

Use **`-mcxe`** for both native Raster *applications* and system *servers*.
The native app CRT (`start_app_x86_64.S`) calls
`BEAMInit() → main() → BEAMQuit()`. Native servers instead use
`start_x86_64.S` and do not link the ROM/BEAM lifecycle automatically.
Select the server startup profile explicitly using `-nostdlib` and your
server CRT/linker script; a separate LLVM OS target for server processes
would duplicate an otherwise identical x86_64 native ABI.

## Driver contract

Both triples use Clang's C23 front end, LLVM's existing X86 code generator,
ELF object files, and LLD. There is **no new CPU backend**.

For `-mlibc`, Clang reuses the fork's established mlibc linker
implementation through the Raster toolchain, but **does not use**
the ChickenOS-specific LLD emulation or `ELFOSABI_CHICKENOS=42`. It
chooses `crt1.o`/`crti.o`/`crtn.o`, `-lc`, compiler-rt, and
`/lib/ld.so`; the Rust/Clang POSIX runtime path remains in Raster's
mlibc fork. Raster's SDK currently exports `<sysroot>/include` and
`<sysroot>/lib` rather than relying solely on Linux's
`<sysroot>/usr/include`. No host glibc is selected.

For `-mcxe`, the default executable link uses the **native app** CRT,
`linker_app_x86_64.ld`, `libservers_runtime.a`, and `libROM.so`,
with **no POSIX dynamic interpreter and no mlibc**. The driver produces
an ELF link *input*; run Raster's `mcxe_pack` as a separate build step
to generate a `.app` bundle or `.mcxe`. This avoids claiming that
LLD itself understands RIFF/MCXE. To select a server or test-specific
link profile, pass `-nostdlib` and provide the appropriate Raster
startup object, linker script and explicit libraries.

The default driver link expects an SDK populated with those native
objects/scripts and the corresponding compiler-rt builtins. As of this
initial target registration, the current Raster bootstrap only stages
the **POSIX mlibc** sysroot. The native SDK staging/install process
must be qualified **before** the new native link can succeed. A driver
`-###` test is not proof of runnable Raster binaries.

Linking default Raster startup/runtime inputs requires an explicit `--sysroot`.
With no sysroot, compile-only
and explicit freestanding `-nostdlib` links remain available, but Clang adds
no host `/include`, `/usr/include`, `/lib` or `/usr/lib` SDK paths. MCXE searches
only `<sysroot>/include` and `<sysroot>/lib`; mlibc also permits its optional
`usr/include` and `usr/lib` layout, after the canonical SDK directories.
Startup objects and native linker scripts are resolved within that SDK even
if matching filenames exist in the compiler host's resource directory.

libc++ headers, when provided, are discovered only under the selected SDK's
`include/c++/<version>` (or the mlibc-only `usr/include/c++/<version>` fallback),
including matching target-specific configuration directories. The compiler
host's adjacent libc++ tree is not an SDK fallback. This lookup policy does
not mean that a Raster libc++ runtime has been built or qualified. compiler-rt
builtins retain their target-specific Clang resource layout, normally
`lib/clang/<version>/lib/<exact-raster-triple>/libclang_rt.builtins.a`;
placing an archive only in the SDK's `lib/` does not satisfy that lookup.

`-nostartfiles` suppresses both the default native app CRT and its linker
script while retaining default runtime libraries. Use `-nostdlib` for the
explicit server profile. Native `-pie` and `-static-pie` links are rejected
until their loader and packaging contracts are supported.

Using `x86_64-unknown-raster` without an explicit environment, or
requesting `-raster-gnu`, is a driver error rather than an implicit
runtime selection. Other CPU architectures are not yet validated by
this first implementation (the triple parser can still recognize them).

## Acceptance and next steps

1. Build this **feature branch** in a separate worktree/build under
   `/mnt/build/llvm/`; run LLVM `TripleTest` and Clang
   `clang/test/Driver/raster.c` using the **newly built** binaries.
   Record hashes and the actual tests. Do not point Raster at an
   untested shared `metachicken` compiler.
2. Provide Raster SDK outputs in `<sysroot>/lib`: the separate
   native app/server CRT objects, linker scripts, native runtime and ROM
   libraries, plus compile-only headers. Verify that this does not
   overwrite the POSIX mlibc sysroot unexpectedly.
3. Cross-compile C23 source for both target triples, inspect ELF ABI,
   dynamic-loader paths, relocations and dependencies; run native output
   through `mcxe_pack --verify`. Validate both outputs **inside Raster**
   under its one-CPU Foghorn guest profiles, not just on Linux.
4. Import an actual Clang/LLD binary that **executes inside Raster**,
   compile/link/execute C23 code there, preserve actual compiler output
   across reboot, and only then claim guest-native compilation.
5. Extend this target matrix to AArch64 once its Raster ABIs and
   runtime/loader are supported.

The canonical project issue is
[ChickenParts/llvm #302](https://github.com/ChickenParts/llvm/issues/302),
coordinated with
[Raster #13](https://github.com/ChickenParts/Raster/issues/13),
[Raster #28](https://github.com/ChickenParts/Raster/issues/28),
and the raster-mlibc ABI and RPC work.

In this fork, changes are developed on feature branches first, without
a pull request unless explicitly requested. Rebase tested work rather
than merging it into `metachicken` without the owner's permission.

