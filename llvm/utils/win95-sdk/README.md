# Windows 95 i386 GNU ABI SDK slice

This directory builds a small, source-owned SDK for Clang's
`i386-w64-windows-gnu` target. It is an initial C runtime slice for ordinary
console programs. It does not consume GCC or MinGW headers, startup files, or
import libraries.

The installed layout is:

```text
<prefix>/i386-pc-windows-gnu/include/{stddef.h,stdint.h,stdio.h,stdlib.h}
<prefix>/i386-pc-windows-gnu/lib/{crt2.o,libclang_rt.builtins-i386.a,
  libkernel32.a,libmsvcrt40.a}
<prefix>/i386-pc-windows-gnu/win95-sdk.version
<prefix>/bin/win95-i386.cfg
```

`crt2.o` is compiled from `src/crt_startup.c`. It provides
`mainCRTStartup`, the C `exit`/`atexit` glue and Clang's `__main` hook. It
obtains `argc`, `argv` and the environment through the installed Windows 95
MSVCRT40's `__getmainargs`, validates the output arguments instead of treating
the legacy function's return register as status, runs the main return path
through `exit`, flushes stdio, then calls the installed KERNEL32 `ExitProcess`
export. The two import
libraries are generated from the narrow `.def` files in `exports/` with
`llvm-dlltool`. The compiler-rt archive is copied from the separate
source-built i386 Windows builtins build specified by `WIN95_SDK_BUILTINS`.

The header and import list intentionally expose only the first milestone's
surface. `stdio.h` describes the legacy 32-byte `FILE` layout and declares the
stdio functions used by startup and the smoke test. The startup checks that
layout at compile time. The current slice does not claim a complete ISO C
library or a complete Win32 SDK.

The export names are based on the maintained Chicago source definitions at
`api/kernel32/kernel32.def` and `api/msvcrt40/msvcrt40.def`. The default CRT is
`MSVCRT40.DLL`, which is present on the target Windows 95 installations.
Chicago's decorated `ExitProcess@4` export is passed to `llvm-dlltool -k`, so
the import archive uses the undecorated DLL export name expected by stock
Windows 95 while retaining the i386 stdcall link spelling. No
Chicago-specific ordinal is embedded in the import. The selected MSVCRT40
exports are named imports: `printf`, `fflush`, `_iob`, `__getmainargs`,
`malloc`, and `free`. The imported
functions are provided by the Windows 95/Chicago runtime DLLs and are not
reimplemented by this SDK.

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
```

`LLVM_BIN` points to the source-built LLVM tools, `BUILD_ROOT` is a
directory for reproducible build outputs, and `PREFIX` is the SDK installation
prefix. The last check compiles the C23 `tests/hello.c` program using normal
driver startup and runtime discovery, checks the resulting PE imports, and
produces `sdk-driver.exe` for guest acceptance. It exercises 64-bit division,
an 8 KB stack probe, standard output and normal process termination.

`check-win95-sdk` compiles and links the maintained C23 smoke source and
checks the PE machine and import names. Running the resulting image in a
Chicago or Windows 95 guest is a separate acceptance step.

## Use the installed SDK

```sh
"$LLVM_BIN/clang" --target=i386-pc-windows-gnu \
  --config="$PREFIX/bin/win95-i386.cfg" -std=c23 hello.c -o hello.exe
```

The profile locates its sysroot relative to the configuration file. If the SDK
is installed alongside Clang itself, `--config=win95-i386.cfg` also works.
The profile currently covers console C programs. DLL, GUI, complete C23
library and C++ runtime support have separate workstream acceptance criteria.
