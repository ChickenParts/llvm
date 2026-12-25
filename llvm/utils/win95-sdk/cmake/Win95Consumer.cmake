# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

# Installed in <prefix>/share/win95-sdk. A separately installed compiler may be
# selected with WIN95_LLVM_BIN. Additional OS import archives are opt-in.
get_filename_component(_win95_prefix "${CMAKE_CURRENT_LIST_DIR}/../.." ABSOLUTE)
set(WIN95_LLVM_BIN "${_win95_prefix}/bin" CACHE PATH "LLVM compiler tools")
set(WIN95_SDK_CONFIG "${_win95_prefix}/bin/win95-i386.cfg" CACHE FILEPATH
    "Win95 SDK driver configuration")
set(WIN95_SDK_SYSTEM_LIBRARIES "" CACHE STRING "Additional Win95 import libraries")
list(APPEND CMAKE_TRY_COMPILE_PLATFORM_VARIABLES
  WIN95_LLVM_BIN WIN95_SDK_CONFIG WIN95_SDK_SYSTEM_LIBRARIES)
set(CMAKE_SYSTEM_NAME Windows)
set(CMAKE_SYSTEM_VERSION 4.0)
set(_win95_host_exe_suffix "")
if(CMAKE_HOST_WIN32)
  set(_win95_host_exe_suffix ".exe")
endif()
set(CMAKE_C_COMPILER "${WIN95_LLVM_BIN}/clang${_win95_host_exe_suffix}")
set(CMAKE_CXX_COMPILER "${WIN95_LLVM_BIN}/clang++${_win95_host_exe_suffix}")
set(CMAKE_RC_COMPILER "${WIN95_LLVM_BIN}/llvm-windres${_win95_host_exe_suffix}")
set(CMAKE_RC_FLAGS_INIT "--target=pe-i386")
set(CMAKE_C_COMPILER_TARGET i386-pc-windows-gnu)
set(CMAKE_CXX_COMPILER_TARGET i386-pc-windows-gnu)
set(CMAKE_C_FLAGS_INIT "--config=\"${WIN95_SDK_CONFIG}\" -fms-extensions")
set(CMAKE_CXX_FLAGS_INIT "--config=\"${WIN95_SDK_CONFIG}\" -fms-extensions")
# Do not inherit the generic GNU Windows platform's modern system DLL list.
set(CMAKE_C_STANDARD_LIBRARIES "${WIN95_SDK_SYSTEM_LIBRARIES}" CACHE STRING "Win95 SDK libraries")
set(CMAKE_CXX_STANDARD_LIBRARIES "${WIN95_SDK_SYSTEM_LIBRARIES}" CACHE STRING "Win95 SDK libraries")
