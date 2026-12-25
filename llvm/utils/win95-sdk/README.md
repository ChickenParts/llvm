# Windows 95 i386 GNU ABI SDK slice

This directory builds a small, source-owned SDK for Clang's
`i386-w64-windows-gnu` target. Its C runtime provides console, GUI, and DLL
startup for the documented first slice. It does not consume GCC or MinGW
headers, startup files, or import libraries.

The installed layout is:

```text
<prefix>/i386-pc-windows-gnu/include/{stddef.h,stdint.h,stdio.h,stdlib.h,
  string.h,windows.h,windef.h,winbase.h,winuser.h}
<prefix>/i386-pc-windows-gnu/lib/{crt2.o,crt2-gui.o,dllcrt2.o,
  libclang_rt.builtins-i386.a,libkernel32.a,libmsvcrt40.a,libuser32.a}
<prefix>/i386-pc-windows-gnu/win95-sdk.version
<prefix>/bin/win95-i386.cfg
```

The startup objects are compiled from `src/crt_startup.c` with distinct
startup selections. `crt2.o` provides `mainCRTStartup`, the C `exit`/`atexit`
glue, and Clang's `__main` hook. It obtains `argc`, `argv`, and the environment
through the installed Windows 95 MSVCRT40 `__getmainargs`, validates the output
arguments instead of treating the legacy function's return register as
status, runs the main return path through `exit`, flushes stdio, and calls
KERNEL32 `ExitProcess`.

`crt2-gui.o` provides `WinMainCRTStartup`. It gets the application instance
with `GetModuleHandleA(NULL)`, reads the command line through `GetCommandLineA`,
and gets the default show state with `GetStartupInfoA`. Startup removes the
executable token, including a quoted path containing spaces, skips separator
whitespace, and passes the remaining ANSI command tail unchanged to
`WinMain(instance, NULL, tail, show)`. Returning from `WinMain` follows the
normal `exit` path.

`dllcrt2.o` provides the i386 stdcall `_DllMainCRTStartup@12` entry. It runs
constructors before `DllMain(DLL_PROCESS_ATTACH)`, forwards thread attach and
detach notifications, and calls user process detach before running this
module's `atexit` handlers and destructors. If process attach fails, startup
sends the matching process-detach rollback notification and runs CRT cleanup
once; the later loader detach notification is ignored. DLL teardown does not
call `ExitProcess`. A DLL may provide `BOOL WINAPI DllMain(HINSTANCE, DWORD,
LPVOID)` for custom notifications, or omit it and use the CRT's default
successful callback. Its CRT initialization and cleanup run in either case.

The KERNEL32, MSVCRT40, and USER32 import libraries are generated from the
maintained `.def` files in `exports/` with `llvm-dlltool`. The compiler-rt
archive is copied from the separate source-built i386 Windows builtins build
specified by `WIN95_SDK_BUILTINS`.

The headers and import lists expose the maintained Win95 ABI surface.
`stdio.h` describes the legacy 32-byte `FILE` layout and declares the
stdio functions used by startup and the smoke test. Startup checks that layout
at compile time. `windows.h` includes the maintained base and user interface
declarations used by the GUI/DLL probe. The SDK does not claim a complete ISO C
library or a complete Win32 SDK. The desktop headers cover the maintained GDI,
common dialog, shell, COM/OLE, common controls and multimedia declarations.
Their foundations are the Chicago project's hand-authored Win32 ABI declarations;
the corresponding copyright and license are shipped as `include/LICENSE-Chicago.txt`.
The import libraries cover named exports present in retail Windows 95 and use
the i386 calling convention determined from the SDK declarations. Later
COMCTL32 and shell APIs present in Chicago's headers need their corresponding
later system DLLs. `check-win95-sdk-desktop` verifies ABI structure sizes and
links against the six desktop import libraries.

The export names are based on the maintained Chicago source definitions at
`api/kernel32/kernel32.def` and `api/msvcrt40/msvcrt40.def`. The default CRT is
`MSVCRT40.DLL`, present on the target Windows 95 installations. Chicago's
decorated `ExitProcess@4` export is passed to `llvm-dlltool -k`, so the import
archive uses the undecorated DLL export name expected by stock Windows 95 while
retaining the i386 stdcall link spelling. No Chicago-specific ordinal is
embedded in the import. Selected MSVCRT40 imports include `printf`, `fflush`,
`_iob`, `__getmainargs`, allocation, and memory functions. USER32 supplies the
ANSI window and message functions used by the GUI acceptance program. Imported
functions come from the Windows 95/Chicago runtime DLLs; this SDK does not
reimplement them.

## Build and install

Use LLVM's Clang, `llvm-dlltool`, `lld-link`, and `llvm-readobj`. Configure
outside the source tree. Build the Windows COFF version of compiler-rt from
source before configuring the SDK:

```sh
cmake -G Ninja -C compiler-rt/cmake/caches/Win95Builtins.cmake \
  -S compiler-rt/lib/builtins -B "$BUILD_ROOT/win95-builtins" \
  -DCMAKE_C_COMPILER="$LLVM_BIN/clang" \
  -DCMAKE_CXX_COMPILER="$LLVM_BIN/clang++" \
  -DCMAKE_ASM_COMPILER="$LLVM_BIN/clang" \
  -DCMAKE_AR="$LLVM_BIN/llvm-ar" \
  -DCMAKE_RANLIB="$LLVM_BIN/llvm-ranlib" \
  -DCMAKE_INSTALL_PREFIX="$PREFIX" \
  -DCOMPILER_RT_INSTALL_LIBRARY_DIR="$PREFIX/i386-pc-windows-gnu/lib"
ninja -C "$BUILD_ROOT/win95-builtins" clang_rt.builtins-i386
ninja -C "$BUILD_ROOT/win95-builtins" install-clang_rt.builtins-i386

cmake -G Ninja -S llvm/utils/win95-sdk -B "$BUILD_ROOT/win95-sdk" \
  -DCMAKE_INSTALL_PREFIX="$PREFIX" \
  -DWIN95_CLANG="$LLVM_BIN/clang" \
  -DWIN95_DLLTOOL="$LLVM_BIN/llvm-dlltool" \
  -DWIN95_LLD_LINK="$LLVM_BIN/lld-link" \
  -DWIN95_READOBJ="$LLVM_BIN/llvm-readobj" \
  -DWIN95_SDK_BUILTINS="$BUILD_ROOT/win95-builtins/lib/win95/libclang_rt.builtins-i386.a"
ninja -C "$BUILD_ROOT/win95-sdk" check-win95-sdk
ninja -C "$BUILD_ROOT/win95-sdk" install
ninja -C "$BUILD_ROOT/win95-sdk" check-win95-sdk-driver
ninja -C "$BUILD_ROOT/win95-sdk" check-win95-sdk-gui
ninja -C "$BUILD_ROOT/win95-sdk" check-win95-sdk-atomics
ninja -C "$BUILD_ROOT/win95-sdk" check-win95-sdk-cxx-crt
```

`LLVM_BIN` points to the source-built LLVM tools, `BUILD_ROOT` is a directory
for reproducible build outputs, and `PREFIX` is the SDK installation prefix.
The normal-driver checks require the SDK to be installed first. The console
check compiles the C23 `tests/hello.c` program, checks its PE imports, and
produces an executable for guest acceptance. It exercises 64-bit division, an
8 KB stack probe, standard output, and normal process termination.

`check-win95-sdk-gui` uses the installed Clang driver and configuration to
build a normal DLL, a DLL whose process attach deliberately fails, a DLL
without a user-defined `DllMain`, a GUI executable, and a console launcher.
It checks PE DLL characteristics, GUI
versus console subsystem, Windows 4.0 OS version, imports, the normal DLL
export, and its generated import library. In a guest, the launcher checks the
quoted command tail and `STARTUPINFOA` show state in `WinMain`, loads and
unloads the normal DLL, verifies failed-attach rollback notifications, checks
constructors and cleanup across repeated loads of the default-entry DLL, and
runs the GUI message loop. Guest execution is a separate acceptance step.

The i386 Windows GNU target uses compiler-rt for atomics that require the
80486's XADD or CMPXCHG instructions. The Win95 builtins cache builds a
kernel-mutex implementation using the original Win95 InterlockedExchange
export for initial publication. Atomic operations are reported as non-lock-free.
This static runtime supports process-private objects accessed by callers in a
single linked image. Sharing an atomic object across independently linked DLLs
requires a common runtime instance. The unnamed mutex cannot serialize with
independent processes or machine-level LOCK instructions accessing the same
storage. System DLLs implementing the mutex or interlocked APIs themselves
require an OS-owned atomic provider; linking this archive into their own
implementation would create a circular dependency. `check-win95-sdk-atomics` builds an
executable that checks concurrent 8-, 16-, 32- and 64-bit operations,
aggregate compare/exchange and release/acquire publication.

The CRT startup objects provide paired `_aligned_malloc` and `_aligned_free`
using the MSVCRT40 heap with overflow checking. The C++ CRT smoke target
compiles a C++ translation unit and separately links it through the C driver.
It tests global construction/destruction, alignment through 4096 bytes,
invalid alignment and size overflow. It is a prerequisite for the source-built
libc++/libc++abi package and does not require those libraries.

## Use the installed SDK

```sh
"$LLVM_BIN/clang" --target=i386-pc-windows-gnu \
  --config="$PREFIX/bin/win95-i386.cfg" -std=c23 hello.c -o hello.exe
```

The profile locates its sysroot relative to the configuration file. If the SDK
is installed alongside Clang, `--config=win95-i386.cfg` also works. `-mwindows`
selects GUI startup and `-shared` selects DLL startup. The maintained probes
cover this small ABI slice; complete C23 library and C++ runtime support have
separate workstream acceptance criteria.

## Source-built C++ runtime

After installing the base SDK above, configure the C99 overlay and C++
archives using the same Clang and LLVM archive tools. Both builds use the
installed SDK headers and target i386 COFF, with no external GNU runtime.

```sh
for runtime in Win95LibcOverlay Win95CxxRuntime; do
  cmake -G Ninja -S runtimes -B "$BUILD_ROOT/$runtime" \
    -DWIN95_SDK_ROOT="$PREFIX/i386-pc-windows-gnu" \
    -C "llvm/utils/win95-sdk/cmake/$runtime.cmake" \
    -DCMAKE_C_COMPILER="$LLVM_BIN/clang" \
    -DCMAKE_CXX_COMPILER="$LLVM_BIN/clang++" \
    -DCMAKE_ASM_COMPILER="$LLVM_BIN/clang" \
    -DCMAKE_AR="$LLVM_BIN/llvm-ar" \
    -DCMAKE_RANLIB="$LLVM_BIN/llvm-ranlib"
done
ninja -C "$BUILD_ROOT/Win95LibcOverlay" libc/lib/libllvmlibc.a
ninja -C "$BUILD_ROOT/Win95CxxRuntime" cxx_static cxxabi_static unwind_static
cmake -S llvm/utils/win95-sdk -B "$BUILD_ROOT/win95-sdk" \
  -DWIN95_AR="$LLVM_BIN/llvm-ar" \
  -DWIN95_SDK_CXX_BUILD="$BUILD_ROOT/Win95CxxRuntime" \
  -DWIN95_SDK_LIBC="$BUILD_ROOT/Win95LibcOverlay/libc/lib/libllvmlibc.a"
ninja -C "$BUILD_ROOT/win95-sdk" install
ninja -C "$BUILD_ROOT/win95-sdk" check-win95-sdk-cxx
"$LLVM_BIN/clang++" --target=i386-pc-windows-gnu \
  --config="$PREFIX/bin/win95-i386.cfg" -std=c++23 app.cpp -o app.exe
```

The installed C++ marker enables libc++, libc++abi, SJLJ unwind and emulated
TLS by default. The static libraries support C-locale streams, exceptions,
RTTI, containers, threads, mutexes, condition variables, futures, and TLS
cleanup. Module teardown requires all module-owned worker threads to have
stopped before unloading. Each PE image owns its static runtime; use C ABI
boundaries between independently linked DLLs. Filesystem, random_device,
additional named locales and a shared cross-DLL C++ ABI are outside this
initial profile. The check target builds executable, concurrent SJLJ, and
80-cycle DLL unload probes; execute them on the target for behavioral tests.

## Freestanding system DLLs

The operating system's own runtime DLLs may need compiler-generated memory
operations before an application CRT is available. Build the separate
freestanding LLVM libc profile for these consumers. It provides `memcpy`,
`memmove`, `memset`, and `memcmp` without imports or an application startup
object. The hosted SDK's ordinary driver selection is unaffected.

```sh
cmake -G Ninja -S runtimes -B "$BUILD_ROOT/Win95LibcFreestanding" \
  -DWIN95_SDK_ROOT="$PREFIX/i386-pc-windows-gnu" \
  -C llvm/utils/win95-sdk/cmake/Win95LibcFreestanding.cmake \
  -DCMAKE_C_COMPILER="$LLVM_BIN/clang" \
  -DCMAKE_CXX_COMPILER="$LLVM_BIN/clang++" \
  -DCMAKE_ASM_COMPILER="$LLVM_BIN/clang" \
  -DCMAKE_AR="$LLVM_BIN/llvm-ar" \
  -DCMAKE_RANLIB="$LLVM_BIN/llvm-ranlib"
ninja -C "$BUILD_ROOT/Win95LibcFreestanding" libc/lib/libllvmlibc.a
cmake -S llvm/utils/win95-sdk -B "$BUILD_ROOT/win95-sdk" \
  -DWIN95_SDK_FREESTANDING_LIBC="$BUILD_ROOT/Win95LibcFreestanding/libc/lib/libllvmlibc.a"
ninja -C "$BUILD_ROOT/win95-sdk" install
```

Freestanding DLL links can explicitly use `libwin95freestanding.a` from the
installed SDK library directory, alongside compiler-rt builtins as needed.

## Qualify a native build tool

The Win95 Ninja port uses the legacy ANSI filesystem and pipe APIs. The
following configures the existing Ninja source checkout using its
`NINJA_WIN95` option and this SDK. Select a revision containing the NUL-device
sharing fix (ChickenParts/ninja `a8e6d14` or later).

```sh
cmake -G Ninja -S "$NINJA_SOURCE" -B "$BUILD_ROOT/native-ninja" \
  -DCMAKE_SYSTEM_NAME=Windows -DCMAKE_SYSTEM_VERSION=4.0 \
  -DCMAKE_CXX_COMPILER="$LLVM_BIN/clang++" \
  -DCMAKE_CXX_COMPILER_TARGET=i386-pc-windows-gnu \
  -DCMAKE_CXX_FLAGS="--config=$PREFIX/bin/win95-i386.cfg" \
  -DCMAKE_CXX_STANDARD_LIBRARIES:STRING= \
  -DCMAKE_BUILD_TYPE=MinSizeRel -DBUILD_TESTING=OFF -DNINJA_WIN95=ON
ninja -C "$BUILD_ROOT/native-ninja" ninja
ninja -C "$BUILD_ROOT/win95-sdk" check-win95-sdk-native-ninja
```

Copy `ninja.exe` and `NINJAPROBE.EXE` into an empty test directory as
`NINJA.EXE` and `SDKHELLO.EXE`. Run `SDKHELLO.EXE`. It checks the actual CRT
errno and `_stat` ABI, aligned allocation/free, two child build actions,
no-op rebuild, and a rebuild of only the changed input. The success marker
is `WIN95_NATIVE_NINJA_OK 37`, with process exit code 37. The test creates
and deletes temporary files in its own directory; use a disposable directory.

## Hosted compiler and binary tools

Use an existing LLVM compiler, the installed standalone SDK, and matching
native TableGen tools to configure the i386 Windows host build:

```sh
cmake -G Ninja -S llvm -B "$BUILD_ROOT/Win95HostedTools" \
  -C llvm/utils/win95-sdk/cmake/Win95HostedTools.cmake \
  -DCMAKE_TOOLCHAIN_FILE="$PREFIX/share/win95-sdk/Win95Consumer.cmake" \
  -DLLVM_NATIVE_TOOL_DIR="$LLVM_BIN" \
  -DLLVM_FORCE_VC_REPOSITORY=https://github.com/ChickenParts/llvm \
  -DCROSS_TOOLCHAIN_FLAGS_NATIVE="-DCMAKE_C_COMPILER=$LLVM_BIN/clang;-DCMAKE_CXX_COMPILER=$LLVM_BIN/clang++" \
  -DCMAKE_AR="$LLVM_BIN/llvm-ar" \
  -DCMAKE_RANLIB="$LLVM_BIN/llvm-ranlib" \
  -DCMAKE_LINKER="$LLVM_BIN/ld.lld"
ninja -C "$BUILD_ROOT/Win95HostedTools" clang lld llvm-ar llvm-rc llvm-objcopy
ninja -C "$BUILD_ROOT/Win95HostedTools" clang-resource-headers
cmake -S llvm/utils/win95-sdk -B "$BUILD_ROOT/win95-sdk" \
  -DWIN95_HOSTED_BUILD="$BUILD_ROOT/Win95HostedTools" \
  -DWIN95_HOSTED_PACKAGE="$BUILD_ROOT/win95-hosted-package" \
  -DWIN95_HOSTED_STRIP="$LLVM_BIN/llvm-strip"
ninja -C "$BUILD_ROOT/win95-sdk" package-win95-hosted
```

The package contains the SDK, stripped native PE32 tools with their driver
aliases, matching Clang resource headers, license notices, a source revision
and import inventory, and a SHA-256 manifest. The unstripped compiler and
linker remain in the native tools build directory.
For a verified incremental relink whose version objects retain their previous
embedded revision, set `WIN95_HOSTED_SOURCE_REVISION` to the full Git revision
of the relinked source. Both revisions are then recorded in `BUILD-INFO.txt`.

The initial host profile uses the X86 backend, including IA16, the ordinary
Clang frontend, and the native COFF, ELF, Mach-O and WebAssembly linker drivers.
The compiler executes jobs sequentially. Optional ClangIR, host-side UNIX
domain sockets, modern MSVC installation discovery, and DbgHelp stack tracing
are outside the Windows 95 bootstrap profile. Clang's target runtime and the
host C++ runtime are independently selected through the SDK configuration.

The `check-win95-sdk-host-functions` target builds a probe for the i386 CRT
nonlocal-jump ABI, file search, memory protection, math and process launch.
The `check-win95-sdk-native-tools` probe exercises archive creation,
replacement and extraction, ELF binary conversion and resource compilation
using the native tools and matching reference output files. The
`check-win95-sdk-native-compiler` target builds a separate probe that invokes
the installed Clang driver for C23 and C++23, links with LLD, and checks
the exit status of both generated executables. Stage the installed SDK and
host tools together in `CMROOT` beside the probe.

`check-win95-sdk-native-vxd` builds `VXDPROBE.EXE` and a `native-vxd-input`
directory containing source fixtures and reference images. Stage the contents
of that directory in `CMROOT` and the native `clang.exe`, `ld.lld.exe`, and
`lld-link.exe` in `CMROOT/bin` on a disposable Chicago guest. Execute the
launcher from the root of drive C. It compiles i386 ELF and IA16/8086 objects,
links their flat binary images, and compares the output against the host
references. It then compiles and links a Win95 LE VxD, compares the image,
dynamically loads an identical copy from the guest's system directory, and
verifies a `DeviceIoControl` response that depends on the driver's
initialization. The success marker is `WIN95_NATIVE_VXD_OK 37`.

The same target builds `LEPROBE.EXE` for a fixed-address ELF-to-LE kernel
link. Provide the consumer's linker script as `CMROOT/KERNEL.LD`, its ordered
object list as `CMROOT/OBJECTS.RSP` with paths relative to drive C's root,
the host-linked LE and ELF images as `CMROOT/KERNEL.REF` and
`CMROOT/ELF.REF`, and native `ld.lld.exe` in `CMROOT/bin`. Run the launcher
from the root of drive C. It checks the complete native link outputs against
those references and reports `WIN95_NATIVE_FIXED_LE_OK 37`.

## CMake cross-compilation toolchain

The installed `share/win95-sdk/Win95Consumer.cmake` selects the Win95 Clang
profile for CMake consumers and propagates the SDK selection to `try_compile`.
The SDK owns the default runtime and import libraries. Additional system
imports can be requested via `WIN95_SDK_SYSTEM_LIBRARIES` (for example
`-ladvapi32` for registry clients).

The compatibility archive includes ANSI-backed wide file/process APIs,
caller-owned calendar conversion, and synchronous InitOnce and exclusive
file-lock operations. The wide paths reject lossy code-page conversion.
The baseline does not implement the NT extended-path namespace, shared or
asynchronous file locks, arbitrary Unicode environment blocks, or a secure
entropy provider. `rand_s` reports `ENOSYS` and does not synthesize random data.
The socket and newer Win32 record declarations provide ABI types for offline
consumers; they do not require or install Winsock 2 or post-Win95 system DLLs.

`check-win95-sdk-compat` builds the registry, process, wide-path and once
runtime probe. Stage `COMPAT.EXE` in a disposable directory as
`SDKHELLO.EXE` and execute it; the success marker is `WIN95_COMPAT_OK 37`.

`check-win95-sdk-native-cmake` builds a separate CMake execution probe.
Stage `CMAKEPROBE.EXE` as `SDKHELLO.EXE` beside a `CMROOT` directory containing
`bin/CMAKE.EXE`, `bin/NINJA.EXE` and the CMake installation's matching
`share/cmake-<version>` tree. Run the probe in a disposable directory. It
checks version reporting, configuration of a language-free Ninja project,
the initial build, a no-op rebuild and an incremental rebuild after changing
an input. Success is `WIN95_NATIVE_CMAKE_OK 37` and process exit code 37.
