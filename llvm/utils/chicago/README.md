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

Compile `smoke.cpp` against the cross-built libc++ headers with
`-march=i386 -mno-sse -mno-sse2 -std=c++20 -fno-exceptions -fno-rtti
-D__USE_MINGW_ANSI_STDIO=0`. Link the resulting object along with the
source-built archives and SDK imports.

```sh
lld-link /lldmingw /machine:x86 /subsystem:console,4.0 /osversion:4.0 \
  /entry:mainCRTStartup /nodefaultlib /opt:ref /safeseh:no \
  /alternatename:___strtod=_strtod /alternatename:___ms_vsnprintf=_vsnprintf \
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
`-DLLD_COFF_ONLY=ON`. It retains the COFF PE and VxD output paths. The LLVM
Win32 support library still needs a compatible import set to run on Chicago.
