# Standalone M68k NeXTSTEP compiler-rt builtins configuration (LLVM issue #80).
#
# Builds the generic compiler-rt builtin archive from current source for
# m68k-next-nextstep, using the established compiler-rt machinery (no custom
# source list, no copied archive, no SDK required):
#
#   cmake -G Ninja -C compiler-rt/cmake/caches/NeXTSTEPBuiltins.cmake \
#     -S compiler-rt/lib/builtins -B <build>
#   ninja -C <build> builtins
#   DESTDIR=<stage> ninja -C <build> install-builtins
#
# Archive build policy: 68020-class baseline common to the 68030/68040 NeXT
# hardware (-mcpu=M68020), GNU 16-bit scalar alignment
# (-mno-align-int, the M68k default), and software floating-point helper calls
# (-msoft-float). Freestanding, no PIC, no unwind tables.
#
# Output: lib/m68k-next-nextstep/libclang_rt.builtins.a under the standalone
# install prefix (or COMPILER_RT_INSTALL_PATH when set). This is the same
# per-target layout used under Clang's resource directory in a top-level build.
# DESTDIR staging works with either install prefix.
# The hosted SDK and archival sources are immutable and unnecessary here.
# CMAKE_BUILD_TYPE defaults to Release and remains overridable.
set(CMAKE_BUILD_TYPE Release CACHE STRING "")
set(CMAKE_SYSTEM_NAME Generic CACHE STRING "")
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY CACHE STRING "")
set(CMAKE_C_COMPILER_TARGET m68k-next-nextstep CACHE STRING "")
set(CMAKE_ASM_COMPILER_TARGET m68k-next-nextstep CACHE STRING "")
set(CMAKE_C_FLAGS
    "-mcpu=M68020 -msoft-float -mno-align-int -ffreestanding -fno-stack-protector -fno-pic -fno-pie -fno-unwind-tables -fno-asynchronous-unwind-tables"
    CACHE STRING "")
set(CMAKE_ASM_FLAGS "-mcpu=M68020" CACHE STRING "")

set(COMPILER_RT_BUILD_BUILTINS ON CACHE BOOL "")
set(COMPILER_RT_BUILD_SANITIZERS OFF CACHE BOOL "")
set(COMPILER_RT_BUILD_XRAY OFF CACHE BOOL "")
set(COMPILER_RT_BUILD_LIBFUZZER OFF CACHE BOOL "")
set(COMPILER_RT_BUILD_PROFILE OFF CACHE BOOL "")
set(COMPILER_RT_BUILD_MEMPROF OFF CACHE BOOL "")
set(COMPILER_RT_BUILD_ORC OFF CACHE BOOL "")
set(COMPILER_RT_INCLUDE_TESTS OFF CACHE BOOL "")
set(COMPILER_RT_DEFAULT_TARGET_ONLY ON CACHE BOOL "")
set(COMPILER_RT_DEFAULT_TARGET_ARCH m68k CACHE STRING "")
set(COMPILER_RT_BAREMETAL_BUILD ON CACHE BOOL "")
set(COMPILER_RT_BUILTINS_ENABLE_PIC OFF CACHE BOOL "")
set(LLVM_ENABLE_PER_TARGET_RUNTIME_DIR ON CACHE BOOL "")
