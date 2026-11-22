# DOS32 and DJGPP parity

[LLVM #45](https://github.com/ChickenParts/llvm/issues/45) requires both
cross-development and a compiler that runs on 386-class DOS with DPMI.
The release acceptance runs packaged `clang.exe` and `clang++.exe` in a DOS
guest, compiles and links C and C++ there, and executes the generated programs.
It also checks preprocessing, compile-only jobs, diagnostics, child exit
status, and repeated invocations. Measure CPU, memory, and DPMI requirements in
the actual guest. The first reference guest uses a 486.

| Tracking | Deliverable |
| --- | --- |
| [#331](https://github.com/ChickenParts/llvm/issues/331) | Explicit DJGPP target, GO32 COFF, archive and executable interoperability, and native linking |
| [#332](https://github.com/ChickenParts/llvm/issues/332) | DPMI, startup, runtime services, and C/C++ SDK |
| [#333](https://github.com/ChickenParts/llvm/issues/333) | Build, package, and execute Clang on DOS |
| [#334](https://github.com/ChickenParts/llvm/issues/334) | Reproducible packages, debugging, and end-to-end acceptance |

The DJGPP bootstrap can use the reference SDK while #331 develops the native
target and linker. This allows the compiler host port and target ABI work to
advance independently. Qualify MS-DOS with external CWSDPMI as the first
reference, then run additional DOS/DPMI environments. [ChickenDOS #42](https://github.com/ChickenParts/ChickenDOS/issues/42)
tracks the external provider and native DPMI host work on that OS.

## Reference checkpoint

The DJGPP 2.05 SDK, GCC 12.2.0 and Binutils 2.30 produced an i386 GO32 executable.
On MS-DOS 6.22 with CWSDPMI r5, the C++17 reference probe verified the 32-bit
data model, arguments, environment, working directory, temporary-file I/O,
exception handling, and a synchronous child returning status 37. The guest
sets `TMP` and `TEMP` to the writable boot drive. The first run without them
failed at `tmpfile`. The harness passes with those settings and verifies that
the original boot image is unchanged.

```sh
ruby llvm/utils/dos32/reference/run.rb \
  "$DJGPP_CXX" "$MSDOS_BOOT_IMAGE" "$CWSDPMI_EXE" "$MSDOS_GUEST_RUNNER" \
  "$DOS32_BUILD/reference"
```

Use a fresh output directory. The runner builds with Ninja, delegates
headless execution to ChickenDOS's `test/dos_tests/msdos_guest.rb`, and
records source, binary, compiler, boot image and provider hashes. The measured
MS-DOS boot image SHA-256 is
`439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0`.
The CWSDPMI r5 executable SHA-256 is
`d382764a98cd86e604a817564283df62ac852b17f39eac76e2e34cd98352e5c8`.

Baseline Clang at `167903f65bfa` emits ELF32 with
`--target=i586-pc-msdosdjgpp`, and its driver selects the IA16 MZ linker path.
The reference assembler rejects the ELF assembly directives. For #331, pin
and compare DJGPP's data layout, ABI and GO32 COFF structures before selecting
driver defaults. Verify mixed objects with the reference assembler/linker,
then qualify native object and executable production.

## GO32 object and C runtime checkpoint

Clang and llvm-mc accept the DJGPP spelling `i386-pc-msdosdjgpp`, with
`i586-pc-msdosdjgpp` also accepted. The C target selects GO32 COFF, i386
underscore names, the DJGPP scalar types and the DOS/GO32 predefined macros.
The driver defaults to the i386 CPU. The GO32 relocation field
includes its original symbol value. DISP32 also includes the negative
location within its source section. The MC regression checks the reference
assembler's bytes for both relocation forms and rejects a PE image-relative
relocation. Regular read-only data uses `.rodata`, which the DJGPP script loads
inside its text image. The earlier `.rdata` orphan was absent at runtime.

Use a reference DJGPP SDK installed under one prefix. Clang uses the SDK's C
headers and delegates the link to its GNU driver, which selects startup,
libraries, GNU ld and the GO32 executable stub.

```sh
"$CLANG" --target=i386-pc-msdosdjgpp --gcc-toolchain="$DJGPP_ROOT" \
  source.c -o program.exe
```

Use `clang++` to select the SDK's C++ linker driver. Supply DJGPP libstdc++
header directories explicitly when compiling sources that include them.
The first guest suite passed
the reference, both directions of mixed GCC/Clang C calls with relocated data,
and a Clang-built C `main` with arguments, environment, temporary-file I/O and
an `atexit` callback. Each executable uses the pinned DJGPP runtime and GNU
linker on MS-DOS 6.22 with CWSDPMI r5. A fifth guest lane verifies an exception
thrown by Clang C++ code, a destructor run during unwinding, and a typed
handler compiled by DJGPP GCC. The executable uses DJGPP's C++ and unwind
libraries. The driver lane builds and runs the C startup probe using one Clang
invocation and writes a GNU linker map. Qualify the remaining C++ runtime,
DPMI and system services under #332. Native LLD, broader COFF sections and
archives, and specialty relocations remain in #331.

```sh
ruby llvm/utils/dos32/reference/run.rb \
  --clang "$CLANG" --sdk-include "$DJGPP_INCLUDE" \
  --gcc-toolchain "$DJGPP_ROOT" \
  "$DJGPP_CXX" "$MSDOS_BOOT_IMAGE" "$CWSDPMI_EXE" "$MSDOS_GUEST_RUNNER" \
  "$DOS32_BUILD/interop"
```

## DOS-host bootstrap

Use matching native TableGen binaries and the DJGPP cross compiler. This
configuration generated a Ninja graph at test source revision `4ce04d1c916d`.

```sh
cmake -G Ninja -S llvm -B "$DOS32_BUILD/clang" \
  -C clang/cmake/caches/DJGPPHost.cmake \
  -DCMAKE_TOOLCHAIN_FILE="$PWD/llvm/utils/dos32/DJGPPToolchain.cmake" \
  -DLLVM_NATIVE_TOOL_DIR="$NATIVE_LLVM/bin"
ninja -C "$DOS32_BUILD/clang" LLVMSupport
```

Set `DJGPP_TOOL_PREFIX` if the cross tools use a different prefix. The bootstrap
uses static libraries, one backend and no plugins. The current first compile
gate fails in LLVM Support. This toolchain's single-threaded C++ library
lacks mutex types that several LLVM headers use even with
`LLVM_ENABLE_THREADS=OFF`. APFloat's libc math support also encounters missing
floating-point environment APIs and constants in the pinned SDK. Bring up and
test the single-thread support and floating-point environment first, then
qualify DOS filesystem and path handling, temporary-file configuration,
process execution, memory mapping choices, signals and terminal output. Build
the DOS executable and run the in-guest compiler workflow after those libraries
link successfully. The reference probe qualifies part of the bootstrap
environment. DOS-hosted Clang remains an open acceptance gate.

## First DOS-hosted Clang acceptance

After the DOS cross-bootstrap links the compiler, run its GO32 executable in
the pinned MS-DOS guest:

```sh
ruby llvm/utils/dos32/host/run.rb \
  "$DOS_CLANG" "$MSDOS_BOOT_IMAGE" "$CWSDPMI_EXE" "$MSDOS_GUEST_RUNNER" \
  "$DOS32_BUILD/host-smoke"
```

The harness boots an untouched copy of the boot floppy and stages the compiler
as `C:\CLANG.EXE` on a private FAT16 disk. It runs the guest headlessly with
128 MB of RAM by default and verifies the DOS target reported by
`--version`, the expansion of a macro with `-E`, and an i386 COFF object
produced with `-c`. Use `--version-only` for the first launch and a fresh
output directory for each run. The guest's serial output, compiler version
and generated files remain in that directory.

Run this smoke test before staging the DOS-side SDK and qualifying in-guest C
and C++ linking and execution.

## DOS-side reference linker checkpoint

The DOS executables from the [DJGPP mirrors](https://www.delorie.com/djgpp/getting.html)
passed a separate link-and-run check. Stage LD.EXE from the Binutils 2.30
`bnu230b.zip` and STUBIFY.EXE, CRT0.O, DJGPP.DJL, LIBC.A and LIBM.A from
DJGPP 2.05 `djdev205.zip`. Use GCC 12.2.0's LIBGCC.A and stage its libstdc++
archive as LIBCXX.A for the 8.3 filename. Set `FILES=64` in CONFIG.SYS. The
reference boot floppy's default file table caused GNU ld to fail with
`EMFILE` when opening inputs. Put CWSDPMI.EXE on the same writable drive
and set `TMP` and `TEMP` to that drive.

From the hard disk, run:

```bat
LD -o HOSTREF.EXE -T DJGPP.DJL CRT0.O STARTUP.O LIBGCC.A LIBC.A LIBGCC.A
STUBIFY HOSTREF.EXE
SET DOS32_TOKEN=BOOT
HOSTREF parent
```

STARTUP.O comes from `llvm/utils/dos32/interop/startup.c`. For the C++ lane,
replace STARTUP.O with `MAIN.O THROWER.O LIBCXX.A LIBM.A`. Build MAIN.O from
`llvm/utils/dos32/reference/host.cpp` with `-DDOS32_CXX_EXCEPTION` and
THROWER.O from `llvm/utils/dos32/interop/thrower.cpp`. Clang produced both C++
objects. The C startup and C++ unwind checks passed after linking inside
MS-DOS 6.22 with CWSDPMI r5. Compile those objects inside the guest when the
DOS-hosted Clang bootstrap is ready.
