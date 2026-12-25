# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

cmake_minimum_required(VERSION 3.20)
project(LLVMWin95SDK LANGUAGES NONE)

set(WIN95_CLANG "" CACHE FILEPATH "Clang used to build the i386 startup object")
set(WIN95_DLLTOOL "" CACHE FILEPATH "llvm-dlltool used to build import libraries")
set(WIN95_LLD_LINK "" CACHE FILEPATH "lld-link used by the SDK smoke target")
set(WIN95_READOBJ "" CACHE FILEPATH "llvm-readobj used by the SDK smoke target")
set(WIN95_SDK_BUILTINS "" CACHE FILEPATH
  "Source-built i386 Windows compiler-rt builtins archive to install")
set(WIN95_SDK_CXX_BUILD "" CACHE PATH "Source-built Win95 C++ runtimes build directory")
set(WIN95_SDK_LIBC "" CACHE FILEPATH "Source-built Win95 LLVM libc overlay archive")
set(WIN95_SDK_FREESTANDING_LIBC "" CACHE FILEPATH
  "Source-built freestanding Win95 LLVM libc memory archive")
set(WIN95_AR "" CACHE FILEPATH "LLVM archive tool for the optional C++ runtime")
set(WIN95_HOSTED_BUILD "" CACHE PATH "Configured native Windows LLVM tools build")
set(WIN95_HOSTED_PACKAGE "" CACHE PATH "Destination for the native Windows LLVM package")
set(WIN95_HOSTED_STRIP "" CACHE FILEPATH "Host LLVM strip used to package PE32 tools")
set(WIN95_HOSTED_SOURCE_REVISION "" CACHE STRING
  "Source revision of verified incremental hosted relinks, if different from the embedded version")

foreach(_tool IN ITEMS WIN95_CLANG WIN95_DLLTOOL WIN95_LLD_LINK WIN95_READOBJ)
  if("${${_tool}}" STREQUAL "")
    message(FATAL_ERROR "Set ${_tool} to the LLVM tool used for this SDK build")
  endif()
  if(NOT EXISTS "${${_tool}}")
    message(FATAL_ERROR "${_tool} does not exist: ${${_tool}}")
  endif()
endforeach()

if(NOT WIN95_SDK_BUILTINS OR NOT EXISTS "${WIN95_SDK_BUILTINS}")
  message(FATAL_ERROR
    "Set WIN95_SDK_BUILTINS to a built i386 Windows compiler-rt archive")
endif()
get_filename_component(_builtins_name "${WIN95_SDK_BUILTINS}" NAME)
if(NOT _builtins_name STREQUAL "libclang_rt.builtins-i386.a")
  message(FATAL_ERROR
    "WIN95_SDK_BUILTINS must be named libclang_rt.builtins-i386.a")
endif()
execute_process(
  COMMAND "${WIN95_READOBJ}" --file-headers "${WIN95_SDK_BUILTINS}"
  RESULT_VARIABLE _builtins_readobj_result
  OUTPUT_VARIABLE _builtins_readobj_output
  ERROR_VARIABLE _builtins_readobj_error)
if(NOT _builtins_readobj_result EQUAL 0 OR
   NOT _builtins_readobj_output MATCHES "Format: COFF-i386")
  message(FATAL_ERROR
    "WIN95_SDK_BUILTINS is not a readable i386 COFF archive: ${_builtins_readobj_error}")
endif()
string(REGEX MATCHALL "Format: [A-Za-z0-9_-]+" _builtins_formats
       "${_builtins_readobj_output}")
list(REMOVE_DUPLICATES _builtins_formats)
if(NOT _builtins_formats STREQUAL "Format: COFF-i386")
  message(FATAL_ERROR "WIN95_SDK_BUILTINS contains a non-i386 object")
endif()

execute_process(
  COMMAND "${WIN95_CLANG}" --print-resource-dir
  RESULT_VARIABLE _clang_resource_result
  OUTPUT_VARIABLE WIN95_CLANG_RESOURCE_DIR
  OUTPUT_STRIP_TRAILING_WHITESPACE)
if(NOT _clang_resource_result EQUAL 0 OR
   NOT EXISTS "${WIN95_CLANG_RESOURCE_DIR}/include/stddef.h")
  message(FATAL_ERROR "Clang did not report a usable resource header directory")
endif()

set(_sdk_build_dir "${CMAKE_CURRENT_BINARY_DIR}/i386-pc-windows-gnu")
file(MAKE_DIRECTORY "${_sdk_build_dir}/lib")

set(_crt_object "${_sdk_build_dir}/lib/crt2.o")
set(_crt_gui_object "${_sdk_build_dir}/lib/crt2-gui.o")
set(_dll_crt_object "${_sdk_build_dir}/lib/dllcrt2.o")
set(_crt_headers
  include/errno.h
  include/stddef.h
  include/stdint.h
  include/stdio.h
  include/stdlib.h
  include/windows.h
  include/windef.h
  include/winbase.h
  include/winuser.h)
foreach(_crt_target IN ITEMS
    "${_crt_object}"
    "${_crt_gui_object}"
    "${_dll_crt_object}")
  if(_crt_target STREQUAL "${_crt_gui_object}")
    set(_crt_variant WIN95_CRT_GUI)
  elseif(_crt_target STREQUAL "${_dll_crt_object}")
    set(_crt_variant WIN95_CRT_DLL)
  else()
    set(_crt_variant WIN95_CRT_CONSOLE)
  endif()
  add_custom_command(
    OUTPUT "${_crt_target}"
    COMMAND "${WIN95_CLANG}"
            --target=i386-w64-windows-gnu
            -march=i386 -mno-sse -mno-sse2
            -std=c23 -ffreestanding -fno-stack-protector -fno-builtin
            -nostdinc
            -isystem "${WIN95_CLANG_RESOURCE_DIR}/include"
            -I "${CMAKE_CURRENT_SOURCE_DIR}/include"
            "-D${_crt_variant}=1"
            -c "${CMAKE_CURRENT_SOURCE_DIR}/src/crt_startup.c"
            -o "${_crt_target}"
    DEPENDS src/crt_startup.c ${_crt_headers}
    COMMENT "Building the i386 Windows 95 ${_crt_variant} startup object"
    VERBATIM)
endforeach()

set(_kernel32_import "${_sdk_build_dir}/lib/libkernel32.a")
add_custom_command(
  OUTPUT "${_kernel32_import}"
  COMMAND "${WIN95_DLLTOOL}" -m i386 -k -D KERNEL32.dll
          -d "${CMAKE_CURRENT_SOURCE_DIR}/exports/kernel32.def"
          -l "${_kernel32_import}"
  DEPENDS exports/kernel32.def
  COMMENT "Building the KERNEL32 import library from the Win95 export name"
  VERBATIM)

set(_user32_import "${_sdk_build_dir}/lib/libuser32.a")
add_custom_command(
  OUTPUT "${_user32_import}"
  COMMAND "${WIN95_DLLTOOL}" -m i386 -k -D USER32.dll
          -d "${CMAKE_CURRENT_SOURCE_DIR}/exports/user32.def"
          -l "${_user32_import}"
  DEPENDS exports/user32.def
  COMMENT "Building the USER32 import library from the Win95 export names"
  VERBATIM)

set(_advapi32_import "${_sdk_build_dir}/lib/libadvapi32.a")
add_custom_command(
  OUTPUT "${_advapi32_import}"
  COMMAND "${WIN95_DLLTOOL}" -m i386 -k -D ADVAPI32.dll
          -d "${CMAKE_CURRENT_SOURCE_DIR}/exports/advapi32.def"
          -l "${_advapi32_import}"
  DEPENDS exports/advapi32.def
  VERBATIM)

set(_msvcrt_import "${_sdk_build_dir}/lib/libmsvcrt40.a")
add_custom_command(
  OUTPUT "${_msvcrt_import}"
  COMMAND "${WIN95_DLLTOOL}" -m i386 -D MSVCRT40.dll
          -d "${CMAKE_CURRENT_SOURCE_DIR}/exports/msvcrt40.def"
          -l "${_msvcrt_import}"
  DEPENDS exports/msvcrt40.def
  COMMENT "Building the MSVCRT40 import library from the Win95 export list"
  VERBATIM)

set(_desktop_imports)
foreach(_dll IN ITEMS gdi32 comdlg32 shell32 ole32 comctl32 winmm)
  set(_import "${_sdk_build_dir}/lib/lib${_dll}.a")
  add_custom_command(
    OUTPUT "${_import}"
    COMMAND "${WIN95_DLLTOOL}" -m i386 -k -D "${_dll}.dll"
            -d "${CMAKE_CURRENT_SOURCE_DIR}/exports/${_dll}.def"
            -l "${_import}"
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/exports/${_dll}.def"
    COMMENT "Building the ${_dll} Win95 import library"
    VERBATIM)
  list(APPEND _desktop_imports "${_import}")
endforeach()

add_custom_target(win95-sdk ALL
  DEPENDS "${_crt_object}" "${_crt_gui_object}" "${_dll_crt_object}"
          "${_kernel32_import}" "${_msvcrt_import}" "${_user32_import}" "${_advapi32_import}"
          ${_desktop_imports})

if(WIN95_SDK_FREESTANDING_LIBC)
  execute_process(COMMAND "${WIN95_READOBJ}" --file-headers
    "${WIN95_SDK_FREESTANDING_LIBC}"
    RESULT_VARIABLE _status OUTPUT_VARIABLE _headers)
  string(REGEX MATCHALL "Format: [A-Za-z0-9_-]+" _formats "${_headers}")
  list(REMOVE_DUPLICATES _formats)
  if(NOT _status EQUAL 0 OR NOT _formats STREQUAL "Format: COFF-i386")
    message(FATAL_ERROR "Invalid Win95 freestanding libc archive: ${WIN95_SDK_FREESTANDING_LIBC}")
  endif()
  install(FILES "${WIN95_SDK_FREESTANDING_LIBC}"
    DESTINATION i386-pc-windows-gnu/lib RENAME libwin95freestanding.a)
endif()

set(_smoke_source "${CMAKE_CURRENT_SOURCE_DIR}/tests/sdk-smoke.c")
set(_smoke_object "${_sdk_build_dir}/sdk-smoke.obj")
set(_smoke_image "${_sdk_build_dir}/sdk-smoke.exe")
add_custom_command(
  OUTPUT "${_smoke_object}"
  COMMAND "${WIN95_CLANG}"
          --target=i386-w64-windows-gnu
          -march=i386 -mno-sse -mno-sse2
          -std=c23 -ffreestanding -fno-stack-protector -fno-builtin
          -nostdinc
          -isystem "${WIN95_CLANG_RESOURCE_DIR}/include"
          -I "${CMAKE_CURRENT_SOURCE_DIR}/include"
          -c "${_smoke_source}" -o "${_smoke_object}"
  DEPENDS "${_smoke_source}" include/stddef.h include/stdint.h
          include/stdio.h include/stdlib.h
  COMMENT "Compiling the C23 startup and stdio smoke program"
  VERBATIM)
add_custom_command(
  OUTPUT "${_smoke_image}"
  COMMAND "${WIN95_LLD_LINK}" /lldmingw /machine:x86 /subsystem:console,4.0
          /entry:mainCRTStartup /nodefaultlib /safeseh:no
          "/out:${_smoke_image}" "${_crt_object}" "${_smoke_object}"
          "${_msvcrt_import}" "${_kernel32_import}"
          "${WIN95_SDK_BUILTINS}"
  COMMAND "${CMAKE_COMMAND}"
          "-DWIN95_READOBJ=${WIN95_READOBJ}"
          "-DWIN95_IMAGE=${_smoke_image}"
          -P "${CMAKE_CURRENT_SOURCE_DIR}/tests/verify-image.cmake"
  DEPENDS "${_crt_object}" "${_smoke_object}"
          "${_msvcrt_import}" "${_kernel32_import}"
          "${WIN95_SDK_BUILTINS}"
  COMMENT "Linking the C23 startup and stdio smoke program"
  VERBATIM)
add_custom_target(check-win95-sdk DEPENDS "${_smoke_image}")
add_custom_target(check-win95-sdk-install
  COMMAND "${CMAKE_COMMAND}"
          "-DWIN95_SDK_PREFIX=${CMAKE_INSTALL_PREFIX}"
          -P "${CMAKE_CURRENT_SOURCE_DIR}/tests/verify-install.cmake"
  DEPENDS win95-sdk
  COMMENT "Checking the installed SDK package layout"
  VERBATIM)

add_custom_target(check-win95-sdk-desktop
  COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu
          "--config=${CMAKE_INSTALL_PREFIX}/bin/win95-i386.cfg"
          -std=c23 -O2 -Werror
          "${CMAKE_CURRENT_SOURCE_DIR}/tests/desktop-abi.c"
          -lgdi32 -lcomdlg32 -lshell32 -lole32 -lcomctl32 -lwinmm -luser32
          -o "${_sdk_build_dir}/desktop-abi.exe"
  DEPENDS check-win95-sdk-install
  BYPRODUCTS "${_sdk_build_dir}/desktop-abi.exe"
  VERBATIM)

set(_driver_image "${_sdk_build_dir}/sdk-driver.exe")
add_custom_target(check-win95-sdk-driver
  COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu
          "--config=${CMAKE_INSTALL_PREFIX}/bin/win95-i386.cfg"
          -std=c23 -O2 -Werror
          "${CMAKE_CURRENT_SOURCE_DIR}/tests/hello.c" -o "${_driver_image}"
  COMMAND "${CMAKE_COMMAND}"
          "-DWIN95_READOBJ=${WIN95_READOBJ}"
          "-DWIN95_IMAGE=${_driver_image}"
          -P "${CMAKE_CURRENT_SOURCE_DIR}/tests/verify-image.cmake"
  DEPENDS check-win95-sdk-install
  BYPRODUCTS "${_driver_image}"
  COMMENT "Compiling and linking a C23 program through the installed SDK driver"
  VERBATIM)

set(_atomic_image "${_sdk_build_dir}/ATOMICS.EXE")
add_custom_target(check-win95-sdk-atomics
  COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu
          "--config=${CMAKE_INSTALL_PREFIX}/bin/win95-i386.cfg"
          -std=c23 -O2 -Werror -Wno-atomic-alignment
          "${CMAKE_CURRENT_SOURCE_DIR}/tests/atomics.c" -o "${_atomic_image}"
  DEPENDS check-win95-sdk-install
  BYPRODUCTS "${_atomic_image}"
  COMMENT "Building the installed-driver Win95 80386 atomic contention test"
  VERBATIM)

set(_cxx_crt_image "${_sdk_build_dir}/CXXCRT.EXE")
set(_cxx_crt_object "${_sdk_build_dir}/cxx-crt.obj")
add_custom_target(check-win95-sdk-cxx-crt
  COMMAND "${WIN95_CLANG}" --driver-mode=g++ --target=i386-pc-windows-gnu
          "--config=${CMAKE_INSTALL_PREFIX}/bin/win95-i386.cfg"
          -std=c++23 -O2 -Werror -fno-exceptions -fno-rtti -c
          "${CMAKE_CURRENT_SOURCE_DIR}/tests/cxx-crt.cpp" -o "${_cxx_crt_object}"
  COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu
          "--config=${CMAKE_INSTALL_PREFIX}/bin/win95-i386.cfg"
          "${_cxx_crt_object}" -o "${_cxx_crt_image}"
  DEPENDS check-win95-sdk-install
  BYPRODUCTS "${_cxx_crt_image}" "${_cxx_crt_object}"
  COMMENT "Building the C++ startup and aligned allocation ABI test"
  VERBATIM)

set(_gui_dll "${_sdk_build_dir}/SDKTEST.DLL")
set(_gui_dll_import "${_sdk_build_dir}/libsdktest.a")
set(_gui_fail_dll "${_sdk_build_dir}/SDKFAIL.DLL")
set(_gui_default_dll "${_sdk_build_dir}/SDKDEF.DLL")
set(_gui_image "${_sdk_build_dir}/SDKGUI.EXE")
set(_gui_launcher "${_sdk_build_dir}/SDKRUN.EXE")
set(_driver_config "--config=${CMAKE_INSTALL_PREFIX}/bin/win95-i386.cfg")
set(_installed_sdk_dir "${CMAKE_INSTALL_PREFIX}/i386-pc-windows-gnu")
set(_driver_sdk_inputs
  "${CMAKE_INSTALL_PREFIX}/bin/win95-i386.cfg"
  "${_installed_sdk_dir}/include/errno.h"
  "${_installed_sdk_dir}/include/stddef.h"
  "${_installed_sdk_dir}/include/stdint.h"
  "${_installed_sdk_dir}/include/stdio.h"
  "${_installed_sdk_dir}/include/stdlib.h"
  "${_installed_sdk_dir}/include/string.h"
  "${_installed_sdk_dir}/include/windows.h"
  "${_installed_sdk_dir}/include/windef.h"
  "${_installed_sdk_dir}/include/winbase.h"
  "${_installed_sdk_dir}/include/winuser.h"
  "${_installed_sdk_dir}/lib/crt2.o"
  "${_installed_sdk_dir}/lib/crt2-gui.o"
  "${_installed_sdk_dir}/lib/dllcrt2.o"
  "${_installed_sdk_dir}/lib/libclang_rt.builtins-i386.a"
  "${_installed_sdk_dir}/lib/libkernel32.a"
  "${_installed_sdk_dir}/lib/libmsvcrt40.a"
  "${_installed_sdk_dir}/lib/libuser32.a"
  "${WIN95_READOBJ}")

add_custom_command(
  OUTPUT "${_gui_dll}" "${_gui_dll_import}"
  COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu "${_driver_config}"
          -std=c23 -O2 -Werror -shared
          "-Wl,--out-implib,${_gui_dll_import}"
          "${CMAKE_CURRENT_SOURCE_DIR}/tests/dll.c" -o "${_gui_dll}"
  COMMAND "${CMAKE_COMMAND}"
          "-DWIN95_READOBJ=${WIN95_READOBJ}"
          "-DWIN95_IMAGE=${_gui_dll}"
          "-DWIN95_IMPORT_LIBRARY=${_gui_dll_import}"
          -DWIN95_IMAGE_KIND=dll
          -P "${CMAKE_CURRENT_SOURCE_DIR}/tests/verify-gui-image.cmake"
  DEPENDS tests/dll.c tests/verify-gui-image.cmake "${WIN95_CLANG}"
          ${_driver_sdk_inputs}
  COMMENT "Building the installed-driver DLL startup and lifecycle smoke"
  VERBATIM)

add_custom_command(
  OUTPUT "${_gui_fail_dll}"
  COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu "${_driver_config}"
          -std=c23 -O2 -Werror -mdll
          "${CMAKE_CURRENT_SOURCE_DIR}/tests/dll-fail.c" -o "${_gui_fail_dll}"
  COMMAND "${CMAKE_COMMAND}"
          "-DWIN95_READOBJ=${WIN95_READOBJ}"
          "-DWIN95_IMAGE=${_gui_fail_dll}"
          -DWIN95_IMAGE_KIND=dll-fail
          -P "${CMAKE_CURRENT_SOURCE_DIR}/tests/verify-gui-image.cmake"
  DEPENDS tests/dll-fail.c tests/verify-gui-image.cmake "${WIN95_CLANG}"
          ${_driver_sdk_inputs}
  COMMENT "Building the installed-driver failed-attach rollback smoke"
  VERBATIM)

add_custom_command(
  OUTPUT "${_gui_default_dll}"
  COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu "${_driver_config}"
          -std=c23 -O2 -Werror -shared
          "${CMAKE_CURRENT_SOURCE_DIR}/tests/dll-default.c" -o "${_gui_default_dll}"
  COMMAND "${CMAKE_COMMAND}"
          "-DWIN95_READOBJ=${WIN95_READOBJ}"
          "-DWIN95_IMAGE=${_gui_default_dll}"
          -DWIN95_IMAGE_KIND=dll-default
          -P "${CMAKE_CURRENT_SOURCE_DIR}/tests/verify-gui-image.cmake"
  DEPENDS tests/dll-default.c tests/verify-gui-image.cmake "${WIN95_CLANG}"
          ${_driver_sdk_inputs}
  COMMENT "Building the installed-driver DLL without a user DllMain"
  VERBATIM)

add_custom_command(
  OUTPUT "${_gui_image}"
  COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu "${_driver_config}"
          -std=c23 -O2 -Werror -mwindows
          "${CMAKE_CURRENT_SOURCE_DIR}/tests/gui.c" -o "${_gui_image}"
  COMMAND "${CMAKE_COMMAND}"
          "-DWIN95_READOBJ=${WIN95_READOBJ}"
          "-DWIN95_IMAGE=${_gui_image}"
          -DWIN95_IMAGE_KIND=gui
          -P "${CMAKE_CURRENT_SOURCE_DIR}/tests/verify-gui-image.cmake"
  DEPENDS tests/gui.c tests/verify-gui-image.cmake "${WIN95_CLANG}"
          ${_driver_sdk_inputs}
  COMMENT "Building the installed-driver GUI startup smoke"
  VERBATIM)

add_custom_command(
  OUTPUT "${_gui_launcher}"
  COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu "${_driver_config}"
          -std=c23 -O2 -Werror
          "${CMAKE_CURRENT_SOURCE_DIR}/tests/launcher.c" -o "${_gui_launcher}"
  COMMAND "${CMAKE_COMMAND}"
          "-DWIN95_READOBJ=${WIN95_READOBJ}"
          "-DWIN95_IMAGE=${_gui_launcher}"
          -DWIN95_IMAGE_KIND=console
          -P "${CMAKE_CURRENT_SOURCE_DIR}/tests/verify-gui-image.cmake"
  DEPENDS tests/launcher.c tests/verify-gui-image.cmake "${WIN95_CLANG}"
          ${_driver_sdk_inputs}
  COMMENT "Building the installed-driver GUI/DLL launcher smoke"
  VERBATIM)

add_custom_target(check-win95-sdk-gui
  DEPENDS "${_gui_dll}" "${_gui_dll_import}" "${_gui_fail_dll}"
          "${_gui_default_dll}" "${_gui_image}" "${_gui_launcher}")
add_dependencies(check-win95-sdk-gui check-win95-sdk-install)

if(WIN95_SDK_CXX_BUILD OR WIN95_SDK_LIBC)
  set(_cxx_runtime_archives
    "${WIN95_SDK_CXX_BUILD}/lib/libc++.a"
    "${WIN95_SDK_CXX_BUILD}/lib/libc++abi.a"
    "${WIN95_SDK_CXX_BUILD}/lib/libunwind.a"
    "${WIN95_SDK_LIBC}")
  foreach(_archive IN LISTS _cxx_runtime_archives)
    if(NOT EXISTS "${_archive}")
      message(FATAL_ERROR "Missing source-built Win95 runtime archive: ${_archive}")
    endif()
    execute_process(COMMAND "${WIN95_READOBJ}" --file-headers "${_archive}"
      RESULT_VARIABLE _status OUTPUT_VARIABLE _headers)
    string(REGEX MATCHALL "Format: [A-Za-z0-9_-]+" _formats "${_headers}")
    list(REMOVE_DUPLICATES _formats)
    if(NOT _status EQUAL 0 OR NOT _formats STREQUAL "Format: COFF-i386")
      message(FATAL_ERROR "Invalid Win95 runtime archive: ${_archive}")
    endif()
  endforeach()
  if(NOT EXISTS "${WIN95_AR}" OR
     NOT EXISTS "${WIN95_SDK_CXX_BUILD}/include/c++/v1/__config_site")
    message(FATAL_ERROR "Win95 C++ runtime requires LLVM ar and configured libc++ headers")
  endif()
  set(_extra_sources
    "${CMAKE_CURRENT_SOURCE_DIR}/src/crt_multibyte.c"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/crt_thread.c"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/crt_locale.c"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/crt_stream.c"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/win32_compat.c"
    "${CMAKE_CURRENT_SOURCE_DIR}/../../../compiler-rt/lib/builtins/emutls.c")
  set(_extra_objects)
  foreach(_source IN LISTS _extra_sources)
    get_filename_component(_name "${_source}" NAME_WE)
    set(_object "${_sdk_build_dir}/lib/${_name}.obj")
    add_custom_command(OUTPUT "${_object}"
      COMMAND "${WIN95_CLANG}" --target=i386-w64-windows-gnu -march=i386
        -mno-sse -mno-sse2 -std=c23 -O2 -ffreestanding -fno-builtin
        -fno-stack-protector -Wno-atomic-alignment -nostdinc
        -isystem "${WIN95_CLANG_RESOURCE_DIR}/include"
        -I "${CMAKE_CURRENT_SOURCE_DIR}/include"
        -DCOMPILER_RT_EMUTLS_WIN95=1 -MMD -MF "${_object}.d"
        -c "${_source}" -o "${_object}"
      DEPENDS "${_source}" ${_crt_headers} include/wchar.h include/malloc.h
      DEPFILE "${_object}.d"
      VERBATIM)
    list(APPEND _extra_objects "${_object}")
  endforeach()
  set(_extra_archive "${_sdk_build_dir}/lib/libwin95crt.a")
  add_custom_command(OUTPUT "${_extra_archive}"
    COMMAND "${WIN95_AR}" rcs "${_extra_archive}" ${_extra_objects}
    DEPENDS ${_extra_objects}
    VERBATIM)
  add_custom_target(win95-sdk-cxx ALL DEPENDS "${_extra_archive}")
  add_dependencies(win95-sdk win95-sdk-cxx)
  install(FILES ${_cxx_runtime_archives} "${_extra_archive}"
    DESTINATION i386-pc-windows-gnu/lib)
  install(DIRECTORY "${WIN95_SDK_CXX_BUILD}/include/c++/v1/"
    DESTINATION i386-pc-windows-gnu/include/c++/v1)
  install(DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/../../../libunwind/include/"
    DESTINATION i386-pc-windows-gnu/include
    FILES_MATCHING PATTERN "*.h")
  file(WRITE "${_sdk_build_dir}/win95-sdk-cxx.version" "1\n")
  install(FILES "${_sdk_build_dir}/win95-sdk-cxx.version"
    DESTINATION i386-pc-windows-gnu)
  add_custom_target(check-win95-sdk-cxx
    COMMAND "${WIN95_CLANG}" --driver-mode=g++ --target=i386-pc-windows-gnu
      "${_driver_config}" -std=c++23 -O2 -Werror -Wno-atomic-alignment
      "${CMAKE_CURRENT_SOURCE_DIR}/tests/cxx-runtime.cpp"
      -o "${_sdk_build_dir}/CXXRUN.EXE"
    COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu
      "${_driver_config}" -std=c23 -fsjlj-exceptions -O2 -Werror -Wno-atomic-alignment
      "${CMAKE_CURRENT_SOURCE_DIR}/tests/sjlj.c" -o "${_sdk_build_dir}/SJLJ.EXE"
    COMMAND "${WIN95_CLANG}" --driver-mode=g++ --target=i386-pc-windows-gnu
      "${_driver_config}" -std=c++23 -O2 -Werror -Wno-atomic-alignment -shared
      "${CMAKE_CURRENT_SOURCE_DIR}/tests/cxx-dll.cpp" -o "${_sdk_build_dir}/CXXDLL.DLL"
    COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu
      "${_driver_config}" -std=c23 -O2 -Werror
      "${CMAKE_CURRENT_SOURCE_DIR}/tests/cxx-dll-loader.c" -o "${_sdk_build_dir}/CXXLOAD.EXE"
    DEPENDS check-win95-sdk-install
    BYPRODUCTS "${_sdk_build_dir}/CXXRUN.EXE" "${_sdk_build_dir}/SJLJ.EXE"
      "${_sdk_build_dir}/CXXDLL.DLL" "${_sdk_build_dir}/CXXLOAD.EXE"
    VERBATIM)
  add_custom_target(check-win95-sdk-compat
    COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu
      "${_driver_config}" -std=c23 -O2 -Werror
      "${CMAKE_CURRENT_SOURCE_DIR}/tests/compat.c" -ladvapi32
      -o "${_sdk_build_dir}/COMPAT.EXE"
    DEPENDS check-win95-sdk-install
    BYPRODUCTS "${_sdk_build_dir}/COMPAT.EXE"
    VERBATIM)
  add_custom_target(check-win95-sdk-native-cmake
    COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu
      "${_driver_config}" -std=c23 -O2 -Werror
      "${CMAKE_CURRENT_SOURCE_DIR}/tests/native-cmake.c"
      -o "${_sdk_build_dir}/CMAKEPROBE.EXE"
    DEPENDS check-win95-sdk-install
    BYPRODUCTS "${_sdk_build_dir}/CMAKEPROBE.EXE"
    VERBATIM)
  add_custom_target(check-win95-sdk-host-functions
    COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu
      "${_driver_config}" -std=c23 -O2 -Werror
      "${CMAKE_CURRENT_SOURCE_DIR}/tests/host-functions.c"
      -o "${_sdk_build_dir}/HOSTFUNC.EXE"
    DEPENDS check-win95-sdk-install
    BYPRODUCTS "${_sdk_build_dir}/HOSTFUNC.EXE"
    VERBATIM)
  add_custom_target(check-win95-sdk-native-tools
    COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu
      "${_driver_config}" -std=c23 -O2 -Werror
      "${CMAKE_CURRENT_SOURCE_DIR}/tests/native-tools.c"
      -o "${_sdk_build_dir}/TOOLPROBE.EXE"
    DEPENDS check-win95-sdk-install
    BYPRODUCTS "${_sdk_build_dir}/TOOLPROBE.EXE"
    VERBATIM)
  add_custom_target(check-win95-sdk-native-compiler
    COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu
      "${_driver_config}" -std=c23 -O2 -Werror
      "${CMAKE_CURRENT_SOURCE_DIR}/tests/native-compiler.c"
      -o "${_sdk_build_dir}/COMPPROBE.EXE"
    DEPENDS check-win95-sdk-install
    BYPRODUCTS "${_sdk_build_dir}/COMPPROBE.EXE"
    VERBATIM)
  set(_vxd_input "${_sdk_build_dir}/native-vxd-input")
  get_filename_component(_lld_dir "${WIN95_LLD_LINK}" DIRECTORY)
  get_filename_component(_lld_ext "${WIN95_LLD_LINK}" EXT)
  set(_elf_link "${_lld_dir}/ld.lld${_lld_ext}")
  set(_vxd_elf_flags -fintegrated-cc1 -ffreestanding -nostdinc
    -fno-stack-protector -fno-unwind-tables -fno-asynchronous-unwind-tables
    -Oz -x c -c)
  add_custom_target(check-win95-sdk-native-vxd
    COMMAND "${CMAKE_COMMAND}" -E make_directory "${_vxd_input}"
    COMMAND "${CMAKE_COMMAND}" -E copy_if_different
      "${CMAKE_CURRENT_SOURCE_DIR}/tests/native-elf.c" "${_vxd_input}/ELF.C"
    COMMAND "${CMAKE_COMMAND}" -E copy_if_different
      "${CMAKE_CURRENT_SOURCE_DIR}/tests/native-vxd-driver.c" "${_vxd_input}/DRIVER.C"
    COMMAND "${CMAKE_COMMAND}" -E copy_if_different
      "${CMAKE_CURRENT_SOURCE_DIR}/tests/native-vxd-control.s" "${_vxd_input}/CONTROL.S"
    COMMAND "${CMAKE_COMMAND}" -E copy_if_different
      "${CMAKE_CURRENT_SOURCE_DIR}/tests/native-vxd.def" "${_vxd_input}/DRIVER.DEF"
    COMMAND "${WIN95_CLANG}" --target=i386-none-elf -march=i386 ${_vxd_elf_flags}
      "${_vxd_input}/ELF.C" -o "${_sdk_build_dir}/ELF32.O"
    COMMAND "${_elf_link}" -m elf_i386 -e probe -Ttext=0x100 --image-base=0
      --oformat=binary -o "${_vxd_input}/ELF32.REF" "${_sdk_build_dir}/ELF32.O"
    COMMAND "${WIN95_CLANG}" --target=ia16-none-elf -march=8086 ${_vxd_elf_flags}
      "${_vxd_input}/ELF.C" -o "${_sdk_build_dir}/ELF16.O"
    COMMAND "${_elf_link}" -m elf_ia16 -e probe -Ttext=0x100 --image-base=0
      --oformat=binary -o "${_vxd_input}/ELF16.REF" "${_sdk_build_dir}/ELF16.O"
    COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu -march=i386
      -fintegrated-cc1 -ffreestanding -nostdinc -fno-builtin -fno-stack-protector
      -fno-addrsig -Oz -x c -c "${_vxd_input}/DRIVER.C"
      -o "${_sdk_build_dir}/DRIVER.OBJ"
    COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu -march=i386
      -fintegrated-cc1 -x assembler -c "${_vxd_input}/CONTROL.S"
      -o "${_sdk_build_dir}/CONTROL.OBJ"
    COMMAND "${WIN95_LLD_LINK}" /machine:x86 /vxd /nodefaultlib
      "/def:${_vxd_input}/DRIVER.DEF" "/out:${_vxd_input}/DRIVER.REF"
      "${_sdk_build_dir}/DRIVER.OBJ" "${_sdk_build_dir}/CONTROL.OBJ"
    COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu
      "${_driver_config}" -std=c23 -O2 -Werror
      "${CMAKE_CURRENT_SOURCE_DIR}/tests/native-vxd.c"
      -o "${_sdk_build_dir}/VXDPROBE.EXE"
    COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu
      "${_driver_config}" -std=c23 -O2 -Werror -DWIN95_NATIVE_FIXED_LE
      "${CMAKE_CURRENT_SOURCE_DIR}/tests/native-vxd.c"
      -o "${_sdk_build_dir}/LEPROBE.EXE"
    DEPENDS check-win95-sdk-install
    BYPRODUCTS "${_sdk_build_dir}/VXDPROBE.EXE"
      "${_sdk_build_dir}/LEPROBE.EXE"
      "${_sdk_build_dir}/ELF32.O" "${_sdk_build_dir}/ELF16.O"
      "${_sdk_build_dir}/DRIVER.OBJ" "${_sdk_build_dir}/CONTROL.OBJ"
      "${_vxd_input}/ELF.C" "${_vxd_input}/DRIVER.C"
      "${_vxd_input}/CONTROL.S" "${_vxd_input}/DRIVER.DEF"
      "${_vxd_input}/ELF32.REF" "${_vxd_input}/ELF16.REF"
      "${_vxd_input}/DRIVER.REF"
    VERBATIM)
  add_custom_target(check-win95-sdk-native-ninja
    COMMAND "${WIN95_CLANG}" --target=i386-pc-windows-gnu
      "${_driver_config}" -std=c23 -O2 -Werror
      "${CMAKE_CURRENT_SOURCE_DIR}/tests/native-ninja.c"
      -o "${_sdk_build_dir}/NINJAPROBE.EXE"
    DEPENDS check-win95-sdk-install
    BYPRODUCTS "${_sdk_build_dir}/NINJAPROBE.EXE"
    VERBATIM)
endif()

install(FILES "${_crt_object}" "${_crt_gui_object}" "${_dll_crt_object}"
  "${_kernel32_import}" "${_user32_import}" "${_msvcrt_import}" "${_advapi32_import}"
  ${_desktop_imports}
  "${WIN95_SDK_BUILTINS}"
  DESTINATION i386-pc-windows-gnu/lib)
install(DIRECTORY include/
  DESTINATION i386-pc-windows-gnu/include)
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../../../clang/config/win95-i386.cfg"
  DESTINATION bin)
install(FILES win95-sdk.version DESTINATION i386-pc-windows-gnu)

install(FILES cmake/Win95Consumer.cmake cmake/Win95HostedTools.cmake
  DESTINATION share/win95-sdk)

if(WIN95_HOSTED_BUILD)
  if(NOT WIN95_HOSTED_PACKAGE OR NOT EXISTS "${WIN95_HOSTED_STRIP}" OR
     NOT WIN95_SDK_CXX_BUILD OR NOT WIN95_SDK_LIBC)
    message(FATAL_ERROR "Hosted packaging needs its destination, host llvm-strip and full SDK runtimes")
  endif()
  add_custom_target(package-win95-hosted
    COMMAND "${CMAKE_COMMAND}"
      "-DHOSTED_BUILD=${WIN95_HOSTED_BUILD}"
      "-DSDK_BUILD=${CMAKE_CURRENT_BINARY_DIR}"
      "-DPACKAGE=${WIN95_HOSTED_PACKAGE}"
      "-DSTRIP=${WIN95_HOSTED_STRIP}"
      "-DREADOBJ=${WIN95_READOBJ}"
      "-DSOURCE_REVISION=${WIN95_HOSTED_SOURCE_REVISION}"
      -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/PackageWin95Hosted.cmake"
    DEPENDS win95-sdk
    VERBATIM)
endif()
