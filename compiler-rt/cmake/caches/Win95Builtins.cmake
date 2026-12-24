# Standalone Windows i386 compiler-rt builtins for the Chicago bootstrap.
#
# Configure with the source-built Clang and LLVM archive tools, for example:
#
#   cmake -G Ninja -C compiler-rt/cmake/caches/Win95Builtins.cmake \
#     -DCMAKE_C_COMPILER=/path/to/clang \
#     -DCMAKE_CXX_COMPILER=/path/to/clang++ \
#     -DCMAKE_ASM_COMPILER=/path/to/clang \
#     -DCMAKE_AR=/path/to/llvm-ar \
#     -DCMAKE_RANLIB=/path/to/llvm-ranlib \
#     -DCMAKE_INSTALL_PREFIX=<stage> \
#     -DCOMPILER_RT_INSTALL_LIBRARY_DIR=<stage>/i386-pc-windows-gnu/lib \
#     -S compiler-rt/lib/builtins -B <build>
#   ninja -C <build> clang_rt.builtins-i386
#   ninja -C <build> install-clang_rt.builtins-i386
#
# The install directory is deliberately the target-qualified GNU-style path
# used by the Win95 runtime package. The archive contains Windows COFF objects,
# including the established i386 stack-probe entry points. It is built from
# compiler-rt sources and does not depend on GCC or a MinGW installation.

set(CMAKE_BUILD_TYPE Release CACHE STRING "")
set(CMAKE_SYSTEM_NAME Windows CACHE STRING "")
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY CACHE STRING "")
set(CMAKE_C_COMPILER_TARGET i386-w64-windows-gnu CACHE STRING "")
set(CMAKE_CXX_COMPILER_TARGET i386-w64-windows-gnu CACHE STRING "")
set(CMAKE_ASM_COMPILER_TARGET i386-w64-windows-gnu CACHE STRING "")
set(CMAKE_C_FLAGS
    "-march=i386 -mno-sse -mno-sse2 -ffreestanding -fno-stack-protector -fno-pic -fno-pie"
    CACHE STRING "")
set(CMAKE_ASM_FLAGS "-march=i386 -mno-sse -mno-sse2" CACHE STRING "")

set(COMPILER_RT_BUILD_BUILTINS ON CACHE BOOL "")
set(COMPILER_RT_BUILD_SANITIZERS OFF CACHE BOOL "")
set(COMPILER_RT_BUILD_XRAY OFF CACHE BOOL "")
set(COMPILER_RT_BUILD_LIBFUZZER OFF CACHE BOOL "")
set(COMPILER_RT_BUILD_PROFILE OFF CACHE BOOL "")
set(COMPILER_RT_BUILD_MEMPROF OFF CACHE BOOL "")
set(COMPILER_RT_BUILD_ORC OFF CACHE BOOL "")
set(COMPILER_RT_BUILD_CRT OFF CACHE BOOL "")
set(COMPILER_RT_INCLUDE_TESTS OFF CACHE BOOL "")
set(COMPILER_RT_DEFAULT_TARGET_ONLY ON CACHE BOOL "")
set(COMPILER_RT_DEFAULT_TARGET_ARCH i386 CACHE STRING "")
set(COMPILER_RT_BAREMETAL_BUILD ON CACHE BOOL "")
set(COMPILER_RT_OS_DIR win95 CACHE STRING "")
set(COMPILER_RT_I386_BASELINE ON CACHE BOOL "")
set(COMPILER_RT_EXCLUDE_ATOMIC_BUILTIN OFF CACHE BOOL "")
set(COMPILER_RT_LIBATOMIC_USE_CHICAGO_WIN32 ON CACHE BOOL "")
set(COMPILER_RT_BUILTINS_ENABLE_PIC OFF CACHE BOOL "")
set(COMPILER_RT_BUILTINS_HIDE_SYMBOLS OFF CACHE BOOL "")
set(LLVM_ENABLE_PER_TARGET_RUNTIME_DIR OFF CACHE BOOL "")
