# Build only compiler-rt's integer/floating-point builtins for Raster userlands.
# The top-level llvm/runtimes integration creates builtins-<triple> targets
# from LLVM_BUILTIN_TARGETS without enabling the rest of compiler-rt.
#
#   cmake -G Ninja -C clang/cmake/caches/RasterBuiltins.cmake \
#     -S llvm -B <build> -DLLVM_ENABLE_PROJECTS='clang;lld' \
#     -DLLVM_TARGETS_TO_BUILD=X86
#   ninja -C <build> clang lld builtins-x86_64-unknown-raster-mcxe \
#     builtins-x86_64-unknown-raster-mlibc
#
# The target archives install/output in Clang's per-target resource layout:
#   lib/clang/<version>/lib/<exact-triple>/libclang_rt.builtins.a

set(RASTER_BUILTIN_TARGETS
  x86_64-unknown-raster-mcxe
  x86_64-unknown-raster-mlibc)
set(_raster_builtin_targets ${LLVM_BUILTIN_TARGETS} ${RASTER_BUILTIN_TARGETS})
list(REMOVE_DUPLICATES _raster_builtin_targets)
set(LLVM_BUILTIN_TARGETS "${_raster_builtin_targets}" CACHE STRING
    "Existing builtin targets plus Raster userland targets" FORCE)
unset(_raster_builtin_targets)

# Each target is cross-compiled as a freestanding Generic system. CMake probes
# may compile static archives but cannot link host executables or probe a host
# libc. PIC is retained for safe use from shared and packaged Raster code.
foreach(t IN LISTS RASTER_BUILTIN_TARGETS)
  set(BUILTINS_${t}_CMAKE_SYSTEM_NAME Generic CACHE STRING "")
  set(BUILTINS_${t}_CMAKE_SYSTEM_PROCESSOR x86_64 CACHE STRING "")
  set(BUILTINS_${t}_CMAKE_SYSROOT "" CACHE STRING "")
  set(BUILTINS_${t}_CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY CACHE STRING "")
  set(BUILTINS_${t}_CMAKE_C_FLAGS
      "-mno-red-zone -ffreestanding -fno-stack-protector -fno-sanitize=all -fno-lto -fno-unwind-tables -fno-asynchronous-unwind-tables"
      CACHE STRING "")
  set(BUILTINS_${t}_CMAKE_ASM_FLAGS "-mno-red-zone" CACHE STRING "")
  set(BUILTINS_${t}_COMPILER_RT_BAREMETAL_BUILD ON CACHE BOOL "")
  set(BUILTINS_${t}_COMPILER_RT_BUILTINS_ENABLE_PIC ON CACHE BOOL "")
  set(BUILTINS_${t}_COMPILER_RT_INCLUDE_TESTS OFF CACHE BOOL "")
endforeach()
