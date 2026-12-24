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
add_custom_command(
  OUTPUT "${_crt_object}"
  COMMAND "${WIN95_CLANG}"
          --target=i386-w64-windows-gnu
          -march=i386 -mno-sse -mno-sse2
          -std=c23 -ffreestanding -fno-stack-protector -fno-builtin
          -nostdinc
          -isystem "${WIN95_CLANG_RESOURCE_DIR}/include"
          -I "${CMAKE_CURRENT_SOURCE_DIR}/include"
          -c "${CMAKE_CURRENT_SOURCE_DIR}/src/crt_startup.c"
          -o "${_crt_object}"
  DEPENDS
    src/crt_startup.c
    include/stddef.h
    include/stdint.h
    include/stdio.h
    include/stdlib.h
  COMMENT "Building the i386 Windows 95 C startup object"
  VERBATIM)

set(_kernel32_import "${_sdk_build_dir}/lib/libkernel32.a")
add_custom_command(
  OUTPUT "${_kernel32_import}"
  COMMAND "${WIN95_DLLTOOL}" -m i386 -k -D KERNEL32.dll
          -d "${CMAKE_CURRENT_SOURCE_DIR}/exports/kernel32.def"
          -l "${_kernel32_import}"
  DEPENDS exports/kernel32.def
  COMMENT "Building the KERNEL32 import library from the Win95 export name"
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

add_custom_target(win95-sdk ALL
  DEPENDS "${_crt_object}" "${_kernel32_import}" "${_msvcrt_import}")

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

install(FILES "${_crt_object}" "${_kernel32_import}" "${_msvcrt_import}"
  "${WIN95_SDK_BUILTINS}"
  DESTINATION i386-pc-windows-gnu/lib)
install(DIRECTORY include/
  DESTINATION i386-pc-windows-gnu/include)
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../../../clang/config/win95-i386.cfg"
  DESTINATION bin)
install(FILES win95-sdk.version DESTINATION i386-pc-windows-gnu)
