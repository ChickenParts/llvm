# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

set(CMAKE_SYSTEM_NAME Generic)
set(CMAKE_SYSTEM_PROCESSOR i386)
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)

set(LLVM_TOOLS_DIR "" CACHE PATH "Directory containing native LLVM tools")
if(NOT LLVM_TOOLS_DIR)
  message(FATAL_ERROR "Set LLVM_TOOLS_DIR to the native toolchain's bin directory")
endif()
list(APPEND CMAKE_TRY_COMPILE_PLATFORM_VARIABLES LLVM_TOOLS_DIR)

set(CMAKE_C_COMPILER "${LLVM_TOOLS_DIR}/clang")
set(CMAKE_CXX_COMPILER "${LLVM_TOOLS_DIR}/clang++")
set(CMAKE_ASM_COMPILER "${LLVM_TOOLS_DIR}/clang")
foreach(language C CXX ASM)
  set(CMAKE_${language}_COMPILER_TARGET i386-unknown-none-elf)
endforeach()
set(CMAKE_AR "${LLVM_TOOLS_DIR}/llvm-ar")
set(CMAKE_RANLIB "${LLVM_TOOLS_DIR}/llvm-ranlib")
