# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

set(CMAKE_SYSTEM_NAME Generic)
set(CMAKE_SYSTEM_PROCESSOR i386)

set(DJGPP_TOOL_PREFIX "i586-pc-msdosdjgpp-" CACHE STRING
    "DJGPP cross tool prefix, optionally including an absolute directory")
list(APPEND CMAKE_TRY_COMPILE_PLATFORM_VARIABLES DJGPP_TOOL_PREFIX)

set(CMAKE_C_COMPILER "${DJGPP_TOOL_PREFIX}gcc")
set(CMAKE_CXX_COMPILER "${DJGPP_TOOL_PREFIX}g++")
set(CMAKE_AR "${DJGPP_TOOL_PREFIX}ar")
set(CMAKE_RANLIB "${DJGPP_TOOL_PREFIX}ranlib")
