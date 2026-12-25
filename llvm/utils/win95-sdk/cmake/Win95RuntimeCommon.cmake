# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# Set WIN95_SDK_ROOT to the target-qualified SDK directory before loading this
# cache. Set the compiler and LLVM archive tools in the configure command.
if(NOT IS_DIRECTORY "${WIN95_SDK_ROOT}/include")
  message(FATAL_ERROR "WIN95_SDK_ROOT must point to the staged i386 Win95 SDK")
endif()
set(CMAKE_SYSTEM_NAME Windows CACHE STRING "")
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY CACHE STRING "")
set(CMAKE_BUILD_TYPE Release CACHE STRING "")
set(CMAKE_SYSROOT "${WIN95_SDK_ROOT}" CACHE PATH "")
set(CMAKE_C_COMPILER_TARGET i386-w64-windows-gnu CACHE STRING "")
set(CMAKE_CXX_COMPILER_TARGET i386-w64-windows-gnu CACHE STRING "")
set(CMAKE_ASM_COMPILER_TARGET i386-w64-windows-gnu CACHE STRING "")
set(CMAKE_C_FLAGS "-march=i386 -mno-sse -mno-sse2 -fno-stack-protector -fsjlj-exceptions -femulated-tls" CACHE STRING "")
set(CMAKE_CXX_FLAGS "-march=i386 -mno-sse -mno-sse2 -fno-stack-protector -fsjlj-exceptions -femulated-tls" CACHE STRING "")
set(CMAKE_ASM_FLAGS "-march=i386 -mno-sse -mno-sse2" CACHE STRING "")
set(LLVM_INCLUDE_TESTS OFF CACHE BOOL "")
