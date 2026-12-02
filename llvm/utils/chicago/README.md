# Chicago i386 bootstrap runtime

Build the console startup and MSVCRT bindings with Clang targeting
`i386-w64-windows-gnu`. Use an import-only SDK generated from the Chicago
guest's KERNEL32 and MSVCRT exports. The runtime requires the legacy
32-byte MSVCRT `FILE` layout with the file descriptor at offset 16.

```sh
cmake -G Ninja -S llvm/utils/chicago -B "$startup_build" \
  -DCMAKE_TOOLCHAIN_FILE="$cross_toolchain" \
  -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY -DCMAKE_BUILD_TYPE=MinSizeRel
ninja -C "$startup_build" chicago-msvcrt
```

The cross toolchain also builds static, threadless libc++ and libc++abi with
exceptions disabled and compiler-rt builtins. Compile for an i386 instruction
baseline without SSE or SSE2. Build the selected LLVM libc functions through
the runtimes project in overlay mode.

```sh
cmake -G Ninja -S runtimes -B "$overlay_build" \
  -DCMAKE_TOOLCHAIN_FILE="$cross_toolchain" \
  -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY -DCMAKE_BUILD_TYPE=MinSizeRel \
  -DLLVM_ENABLE_RUNTIMES=libc -DLLVM_INCLUDE_TESTS=OFF \
  -DLLVM_LIBC_FULL_BUILD=OFF -DLIBC_TARGET_TRIPLE=i386-w64-windows-gnu \
  -DLIBC_CONFIG_PATH="$PWD/llvm/utils/chicago/libc-config" \
  -DLIBC_CONF_ENABLE_STRONG_STACK_PROTECTOR=OFF \
  -DLIBC_CONF_PRINTF_DISABLE_WIDE=ON -DLIBC_CONF_PRINTF_DISABLE_STRERROR=ON
ninja -C "$overlay_build" libc
```

Link the packaged LLVM libc formatter directly under MinGW's `__ms_vsnprintf`
entry point. The MinGW header emits inline `vsnprintf` wrappers that forward
to this entry point, so a linker alias in the reverse direction can resolve
back to the wrapper. Prepare the i386 COFF object with the host LLVM tools:

```sh
llvm-ar p "$overlay_build/libc/lib/libllvmlibc.a" vsnprintf.cpp.obj > vsnprintf.obj
llvm-objcopy --redefine-sym _vsnprintf=___ms_vsnprintf vsnprintf.obj ms-vsnprintf.obj
```

Pass `ms-vsnprintf.obj` as a direct linker input alongside the overlay archive.

Compile `smoke.cpp` against the cross-built libc++ headers with
`-march=i386 -mno-sse -mno-sse2 -std=c++20 -fno-exceptions -fno-rtti
-D__USE_MINGW_ANSI_STDIO=0`. Link the resulting object along with the
source-built archives and SDK imports.

```sh
lld-link /lldmingw /machine:x86 /subsystem:console,4.0 /osversion:4.0 \
  /entry:mainCRTStartup /nodefaultlib /opt:ref /safeseh:no \
  @llvm/utils/chicago/legacy-symbols.rsp \
  /out:SMOKE.EXE SMOKE.OBJ "$cxx_build/lib/libc++.a" \
  "$cxx_build/lib/libc++abi.a" "$overlay_build/libc/lib/libllvmlibc.a" \
  "$startup_build/libchicago-msvcrt.a" "$compiler_rt_builtins" \
  "$sdk/lib/libmsvcrt.a" "$sdk/lib/libkernel32.a"
```

Inspect the linked image's instructions and imports before guest testing.
Current compiler-rt optimized i386 conversion assembly contains SSE2, so
select the generic conversions when packaging a full i386 runtime. The smoke
image only pulls the builtins it references.

Both `SMOKE.EXE` and `SMOKE.EXE exit` should print
`CHICAGO_RUNTIME_MAIN` followed by `CHICAGO_RUNTIME_CLEANUP` and exit with
code 37. An executable instruction audit must include the DLLs loaded in the
guest.

To select the COFF-only dispatcher in the LLD build, configure with
`-DLLD_COFF_ONLY=ON -DLLD_COFF_ENABLE_LTO=OFF`. This profile links native
COFF objects as PE or VxD and diagnoses requests requiring LTO. The LLVM
support build uses `-DLLVM_ENABLE_LEGACY_WIN32=ON` for ANSI file
operations and the legacy Windows API subset. It rejects paths that cannot be
represented in the active code page and excludes job limits, known-folder
queries, and Windows Error Reporting dumps. Output publication uses
`MoveFileA` with a new destination and preserves existing output on failure.

For the threadless linker, enable `-DLLD_CHICAGO_THREADLESS_ATOMICS=ON` with
`-DLLVM_ENABLE_THREADS=OFF`. The private 64-bit entry points assume a
single-threaded process. Build libc++ with `-D_LIBCPP_CHICAGO_BOOTSTRAP`
and the bootstrap archive. The runtime is limited to the C locale.

Build compiler-rt with `-DCOMPILER_RT_I386_BASELINE=ON` to select the
generic floating conversions for the 80386.

The stack-probe aliases in `legacy-symbols.rsp` bind to the existing
compiler-rt i386 implementations. The `chkstk_ms` variant only probes.
`chkstk` and `alloca` probe and adjust the stack.

The stdio seek adapters preserve MSVCRT buffering and reject offsets outside
the signed 32-bit range before calling the guest's `fseek`.

The hosted Clang bootstrap uses the same legacy Win32 profile, source-built
runtime, and guest import libraries as the linker. Build only the X86 backend
and use `-march=i386 -mno-sse -mno-sse2` for both host C and C++ objects. Add
the LLVM libc entry points `exp2`, `lround`, and `strnlen` to the hosted
compiler link. The bootstrap also uses the private 64-bit atomic object from
`lld/COFF/ChicagoThreadlessAtomics.cpp` for in-process counters and statistics
in the threadless compiler executable.

The profile uses the existing driver defaults or an explicit MSVC version when
the host does not provide executable version resources. The compiler leaves
eligible `erf` calls intact instead of folding them through a missing host
libm entry point.

The first in-guest gate is a freestanding C23 COFF compile and a native link
using the separately bootstrapped `lld-link.exe`. The fixture defines
`entry`, exercises C23 syntax, and exits with 37 through the pinned guest
KERNEL32. Use fresh output paths.

```bat
CLANG.EXE --target=i386-w64-windows-gnu -march=i386 -mno-sse -mno-sse2 -x c -std=c23 -Oz -Werror -ffreestanding -fintegrated-cc1 -nostdinc -fno-stack-protector -c HELLO.C -o HELLO.OBJ
LLD-LINK.EXE /machine:x86 /subsystem:console,4.0 /osversion:4.0 /entry:entry /nodefaultlib /safeseh:no /out:HELLO.EXE HELLO.OBJ KERNEL32.LIB
HELLO.EXE
```

Ship the generated Clang resource headers under `lib/clang/24/include`
relative to the directory above `bin/clang.exe`. The gate above uses
`-nostdinc` and covers the compiler driver, frontend, assembler and linker.
Hosted SDK headers and automatic driver linking need separate qualification.

The threaded exception bootstrap uses the runtime's Win32 TLS keys in place
of compiler-generated PE TLS. Compile libunwind's SJLJ object with
`_LIBUNWIND_CHICAGO_TLS` and libc++abi's exception storage object with
`_LIBCXXABI_CHICAGO_TLS`, then link those objects against the Chicago
runtime archive. The native thread wrapper must call
`__llvm_chicago_eh_thread_cleanup` after the final C++ frame returns.
This provides per-thread exception state. It does not enable the libc++
threading API or make a threadless build of the other runtime components
thread-safe.

`thread-tls-smoke.c` uses only the pinned KERNEL32 imports. It checks a
common TLS index with independent values on the main thread and two live
workers. `thread-sjlj-smoke.cpp` expects exit 24 against the threadless
exception runtime. With the two TLS-aware exception objects and
`CHICAGO_THREAD_EH_CLEANUP`, it expects exit 37 after two concurrent typed
throws, cross-frame destruction and explicit exception-state cleanup.

For explicit `-march=i386`, Clang and the X86 backend lower atomics to the
compiler-rt ABI. Build the single-target i386 Windows builtins archive with
`COMPILER_RT_I386_BASELINE=ON`,
`COMPILER_RT_EXCLUDE_ATOMIC_BUILTIN=OFF`, and
`COMPILER_RT_LIBATOMIC_USE_CHICAGO_WIN32=ON`. The atomic routines use one
process-local KERNEL32 mutex and report their operations as non-lock-free.
Use the same archive throughout the executable so every caller shares the
same lock. It is for process-private storage.

`thread-atomic-smoke.c` checks the compiler-generated runtime calls under
contention, covers 1-, 2-, 4-, 8-byte and aggregate operations, and exercises
release/acquire publication through ordinary payload memory.

`thread-future-smoke.cpp` exercises the threaded libc++, libc++abi and SJLJ
libunwind together. Build with `-march=i386 -mno-sse -mno-sse2
-fsjlj-exceptions` against the thread-enabled libc++ configuration. Use
`thread_win95.cpp` for libc++'s Win32 threading implementation, the
TLS-aware exception objects described above, and the compiler-rt atomic
archive. The program returns 37 after two threads synchronize, update a
shared atomic, and send a value and a typed exception through futures. The
guest kernel must recheck mutex availability when a waiter wakes before
assigning ownership.
