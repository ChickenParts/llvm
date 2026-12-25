# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

if(NOT DEFINED WIN95_SDK_PREFIX)
  message(FATAL_ERROR "WIN95_SDK_PREFIX is required")
endif()

set(_target "${WIN95_SDK_PREFIX}/i386-pc-windows-gnu")
foreach(_path IN ITEMS
    "${_target}/win95-sdk.version"
    "${_target}/include/stddef.h"
    "${_target}/include/stdint.h"
    "${_target}/include/stdio.h"
    "${_target}/include/stdlib.h"
    "${_target}/include/string.h"
    "${_target}/include/windows.h"
    "${_target}/include/windef.h"
    "${_target}/include/winbase.h"
    "${_target}/include/winuser.h"
    "${_target}/include/winreg.h"
    "${_target}/include/wingdi.h"
    "${_target}/include/commdlg.h"
    "${_target}/include/shellapi.h"
    "${_target}/include/ole2.h"
    "${_target}/include/objbase.h"
    "${_target}/include/commctrl.h"
    "${_target}/include/mmsystem.h"
    "${_target}/include/LICENSE-Chicago.txt"
    "${_target}/lib/crt2.o"
    "${_target}/lib/crt2-gui.o"
    "${_target}/lib/dllcrt2.o"
    "${_target}/lib/libclang_rt.builtins-i386.a"
    "${_target}/lib/libkernel32.a"
    "${_target}/lib/libmsvcrt40.a"
    "${_target}/lib/libuser32.a"
    "${_target}/lib/libadvapi32.a"
    "${_target}/lib/libgdi32.a"
    "${_target}/lib/libcomdlg32.a"
    "${_target}/lib/libshell32.a"
    "${_target}/lib/libole32.a"
    "${_target}/lib/libcomctl32.a"
    "${_target}/lib/libwinmm.a"
    "${WIN95_SDK_PREFIX}/share/win95-sdk/Win95Consumer.cmake"
    "${WIN95_SDK_PREFIX}/bin/win95-i386.cfg")
  if(NOT EXISTS "${_path}")
    message(FATAL_ERROR "Installed SDK file is missing: ${_path}")
  endif()
endforeach()

file(READ "${_target}/win95-sdk.version" _version)
if(NOT _version STREQUAL "1\n")
  message(FATAL_ERROR "Unexpected Windows 95 SDK marker contents")
endif()
