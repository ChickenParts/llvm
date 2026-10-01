# M68k NeXTSTEP compiler-rt builtins for a top-level LLVM/Clang build
# (LLVM issue #80). This profile composes with the existing IA-16/Rooster
# builtin target settings: it appends m68k-next-nextstep to LLVM_BUILTIN_TARGETS
# without erasing entries set by IA16Builtins.cmake / RoosterBuiltins.cmake, and
# only adds per-target variables for its own triple.
#
#   cmake -G Ninja -C clang/cmake/caches/RoosterBuiltins.cmake \
#     -C clang/cmake/caches/NeXTSTEPBuiltins.cmake -S llvm -B <build>
#   ninja -C <build> builtins-m68k-next-nextstep
#   DESTDIR=<stage> ninja -C <build> install-builtins-m68k-next-nextstep
#
# Archive policy: see compiler-rt/cmake/caches/NeXTSTEPBuiltins.cmake (68020
# baseline, GNU scalar alignment, soft-float helpers; freestanding, no PIC).
# Installs into the per-target resource directory
#   lib/clang/<version>/lib/m68k-next-nextstep/libclang_rt.builtins.a
# used by normal per-target compiler-rt lookup. The directory moves with the
# install prefix. No hosted SDK or archival source is needed or consulted.
if(NOT DEFINED LLVM_BUILTIN_TARGETS OR "${LLVM_BUILTIN_TARGETS}" STREQUAL "")
  set(LLVM_BUILTIN_TARGETS "m68k-next-nextstep" CACHE STRING
      "M68k NeXTSTEP compiler-rt builtins archive")
else()
  list(FIND LLVM_BUILTIN_TARGETS "m68k-next-nextstep" _nextstep_builtins_index)
  if(_nextstep_builtins_index EQUAL -1)
    list(APPEND LLVM_BUILTIN_TARGETS "m68k-next-nextstep")
    set(LLVM_BUILTIN_TARGETS "${LLVM_BUILTIN_TARGETS}" CACHE STRING
        "M68k NeXTSTEP compiler-rt builtins archive (appended)" FORCE)
  endif()
  unset(_nextstep_builtins_index)
endif()

# Keep the M68k backend available without disturbing LLVM_TARGETS_TO_BUILD.
if(NOT DEFINED LLVM_EXPERIMENTAL_TARGETS_TO_BUILD OR
    "${LLVM_EXPERIMENTAL_TARGETS_TO_BUILD}" STREQUAL "")
  set(LLVM_EXPERIMENTAL_TARGETS_TO_BUILD "M68k" CACHE STRING
      "M68k backend for the NeXTSTEP builtins target")
else()
  list(FIND LLVM_EXPERIMENTAL_TARGETS_TO_BUILD "M68k"
       _nextstep_m68k_target_index)
  if(_nextstep_m68k_target_index EQUAL -1)
    list(APPEND LLVM_EXPERIMENTAL_TARGETS_TO_BUILD "M68k")
    set(LLVM_EXPERIMENTAL_TARGETS_TO_BUILD
        "${LLVM_EXPERIMENTAL_TARGETS_TO_BUILD}" CACHE STRING
        "M68k backend for the NeXTSTEP builtins target (appended)" FORCE)
  endif()
  unset(_nextstep_m68k_target_index)
endif()

set(BUILTINS_m68k-next-nextstep_CMAKE_SYSTEM_NAME Generic CACHE STRING "")
set(BUILTINS_m68k-next-nextstep_CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY
    CACHE STRING "")
set(BUILTINS_m68k-next-nextstep_CMAKE_C_FLAGS
    "-mcpu=M68020 -msoft-float -mno-align-int -ffreestanding -fno-stack-protector -fno-pic -fno-pie -fno-unwind-tables -fno-asynchronous-unwind-tables"
    CACHE STRING "")
set(BUILTINS_m68k-next-nextstep_CMAKE_ASM_FLAGS "-mcpu=M68020" CACHE STRING "")
set(BUILTINS_m68k-next-nextstep_COMPILER_RT_BAREMETAL_BUILD ON CACHE BOOL "")
set(BUILTINS_m68k-next-nextstep_COMPILER_RT_BUILTINS_ENABLE_PIC OFF
    CACHE BOOL "")
set(BUILTINS_m68k-next-nextstep_COMPILER_RT_INCLUDE_TESTS OFF CACHE BOOL "")
