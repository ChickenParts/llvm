# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# This cross toolchain preserves the original MC68020/Mach/68881 profile.
set(CMAKE_SYSTEM_NAME Generic)
set(CMAKE_SYSTEM_PROCESSOR m68k)
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)

set(NEXT_TOOLCHAIN "/mnt/build/llvm/metachicken-llvm" CACHE PATH
  "Canonical LLVM toolchain")
set(NEXT_SYSROOT "/mnt/build/llvm/nextstep-bringup/sdk-nextstep31" CACHE PATH
  "Original NeXTSTEP 3.1 SDK")
set(NEXT_CLANG "${NEXT_TOOLCHAIN}/bin/clang" CACHE FILEPATH
  "Clang compiler from the canonical toolchain")
set(NEXT_LINKER "${NEXT_TOOLCHAIN}/bin/ld64.lld" CACHE FILEPATH
  "Mach-O linker from the canonical toolchain")

if(NOT IS_DIRECTORY "${NEXT_SYSROOT}")
  message(FATAL_ERROR "NEXT_SYSROOT must name the original NeXTSTEP 3.1 SDK")
endif()
foreach(tool NEXT_CLANG NEXT_LINKER)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR "${tool} must name a toolchain executable: ${${tool}}")
  endif()
endforeach()

set(CMAKE_C_COMPILER "${NEXT_CLANG}")
set(CMAKE_ASM_COMPILER "${NEXT_CLANG}")
set(CMAKE_C_COMPILER_TARGET m68k-next-nextstep)
set(CMAKE_ASM_COMPILER_TARGET m68k-next-nextstep)
set(CMAKE_SYSROOT "${NEXT_SYSROOT}")
set(CMAKE_LINKER "${NEXT_LINKER}")
set(CMAKE_AR "${NEXT_TOOLCHAIN}/bin/llvm-ar")
set(CMAKE_RANLIB "${NEXT_TOOLCHAIN}/bin/llvm-ranlib")
set(CMAKE_TRY_COMPILE_PLATFORM_VARIABLES
  NEXT_TOOLCHAIN NEXT_CLANG NEXT_LINKER NEXT_SYSROOT)
set(CMAKE_FIND_ROOT_PATH "${NEXT_SYSROOT}")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
