# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

cmake_minimum_required(VERSION 3.20)
project(NeXTSTEPOriginalRLD LANGUAGES NONE)

set(NEXT_TOOLCHAIN "/mnt/build/llvm/metachicken-llvm" CACHE PATH
  "Canonical tested LLVM toolchain")
set(NEXT_SYSROOT "/mnt/build/llvm/nextstep-bringup/sdk-nextstep31" CACHE PATH
  "Pinned original NeXTSTEP 3.1 SDK")
set(NEXT_CLANG "${NEXT_TOOLCHAIN}/bin/clang" CACHE FILEPATH
  "Canonical Clang executable")
set(NEXT_LINKER "${NEXT_TOOLCHAIN}/bin/ld64.lld" CACHE FILEPATH
  "Canonical Mach-O linker executable")
set(NEXT_COMPILER_RT
  "${NEXT_TOOLCHAIN}/lib/clang/24/lib/m68k-next-nextstep/libclang_rt.builtins.a"
  CACHE FILEPATH "Canonical M68k compiler-rt builtins archive")

set(NEXT_SDK_PINNED_INPUTS
  "${NEXT_SYSROOT}/usr/include/mach-o/rld.h"
  "${NEXT_SYSROOT}/usr/include/mach-o/loader.h"
  "${NEXT_SYSROOT}/usr/include/streams/streams.h"
  "${NEXT_SYSROOT}/usr/lib/crt0.o"
  "${NEXT_SYSROOT}/usr/lib/libsys_s.a")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_SDK_PINNED_INPUTS})

foreach(required_file IN ITEMS
    "${NEXT_CLANG}"
    "${NEXT_LINKER}"
    "${NEXT_COMPILER_RT}"
    ${NEXT_SDK_PINNED_INPUTS})
  if(NOT EXISTS "${required_file}" OR IS_DIRECTORY "${required_file}")
    message(FATAL_ERROR "Required canonical compiler/SDK file is missing: ${required_file}")
  endif()
endforeach()

file(SHA256 "${NEXT_SYSROOT}/usr/include/mach-o/rld.h" RLD_HEADER_SHA256)
file(SHA256 "${NEXT_SYSROOT}/usr/include/mach-o/loader.h" LOADER_HEADER_SHA256)
file(SHA256 "${NEXT_SYSROOT}/usr/include/streams/streams.h" STREAMS_HEADER_SHA256)
file(SHA256 "${NEXT_SYSROOT}/usr/lib/crt0.o" RLD_CRT0_SHA256)
file(SHA256 "${NEXT_SYSROOT}/usr/lib/libsys_s.a" RLD_LIBSYS_SHA256)
if(NOT RLD_HEADER_SHA256 STREQUAL "85a9e5811deba839f0cebdbd0fbbcb490f21e5627a331dfd2812a012b46dd196")
  message(FATAL_ERROR "SDK rld.h does not match the pinned original NeXTSTEP header")
endif()
if(NOT LOADER_HEADER_SHA256 STREQUAL "d486c3cd74a99d27e78d6174e2e3b061fa4415967516b79c575a2ff62f003201")
  message(FATAL_ERROR "SDK mach-o/loader.h does not match the pinned original NeXTSTEP header")
endif()
if(NOT STREAMS_HEADER_SHA256 STREQUAL "54a769f8e0b5963c4940ca4742be7d3d7dd65b2b75ecbf616663149f6a9aa740")
  message(FATAL_ERROR "SDK streams/streams.h does not match the pinned original NeXTSTEP header")
endif()
if(NOT RLD_CRT0_SHA256 STREQUAL "a2e7cb2003269cac5a81abd7916f4b2306a5e10b61d09a690601e84735d060f4")
  message(FATAL_ERROR "SDK crt0.o does not match the pinned original NeXTSTEP startup object")
endif()
if(NOT RLD_LIBSYS_SHA256 STREQUAL "eb1633fe1680453f0051982faff0430b4abff0c76ab5b2f4b578a6e74a15d9ad")
  message(FATAL_ERROR "SDK libsys_s.a does not match the pinned original NeXTSTEP archive")
endif()

find_program(NEXT_RUBY ruby REQUIRED)
set(NEXT_LLVM_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm")
set(NEXT_LLVM_READOBJ "${NEXT_TOOLCHAIN}/bin/llvm-readobj")
foreach(required_tool IN ITEMS "${NEXT_LLVM_NM}" "${NEXT_LLVM_READOBJ}")
  if(NOT EXISTS "${required_tool}" OR IS_DIRECTORY "${required_tool}")
    message(FATAL_ERROR "Required LLVM inspection tool is missing: ${required_tool}")
  endif()
endforeach()

set(NEXT_FIXTURE_DIR "${CMAKE_BINARY_DIR}/rld-runtime")
set(NEXT_CALLER_OBJECT "${NEXT_FIXTURE_DIR}/rld-runtime.o")
set(NEXT_MODULE_OBJECT "${NEXT_FIXTURE_DIR}/rld-module.o")
set(NEXT_CALLER_EXECUTABLE "${NEXT_FIXTURE_DIR}/rld-runtime")
set(NEXT_CALLER_MAP "${NEXT_CALLER_EXECUTABLE}.map")
set(NEXT_HELPER_OBJECT "${NEXT_FIXTURE_DIR}/rld-helper.o")
set(NEXT_RELOC_MODULE_OBJECT "${NEXT_FIXTURE_DIR}/rld-module-reloc.o")
set(NEXT_RELOC_EXECUTABLE "${NEXT_FIXTURE_DIR}/rld-runtime-reloc")
set(NEXT_RELOC_MAP "${NEXT_RELOC_EXECUTABLE}.map")
set(NEXT_INSPECTION_REPORT "${NEXT_FIXTURE_DIR}/inspection.json")
set(NEXT_RELOC_INSPECTION_REPORT "${NEXT_FIXTURE_DIR}/relocation-inspection.json")
set(NEXT_RLD_INSPECTOR "${CMAKE_CURRENT_SOURCE_DIR}/check_rld_runtime.rb")
set(NEXT_RLD_SOURCE "${CMAKE_CURRENT_SOURCE_DIR}/rld-runtime.c")
set(NEXT_MODULE_SOURCE "${CMAKE_CURRENT_SOURCE_DIR}/rld-module.c")
set(NEXT_HELPER_SOURCE "${CMAKE_CURRENT_SOURCE_DIR}/rld-helper.c")
set(NEXT_RELOC_MODULE_SOURCE "${CMAKE_CURRENT_SOURCE_DIR}/rld-module-reloc.c")
set(NEXT_PROFILE_FLAGS
  --target=m68k-next-nextstep
  "--sysroot=${NEXT_SYSROOT}"
  -mcpu=M68020 -m68881 -std=gnu89 -fno-builtin
  -fno-stack-protector -fno-pic -O0)

add_custom_command(
  OUTPUT "${NEXT_CALLER_OBJECT}"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${NEXT_FIXTURE_DIR}"
  COMMAND "${NEXT_CLANG}" ${NEXT_PROFILE_FLAGS}
    -c "${NEXT_RLD_SOURCE}" -o "${NEXT_CALLER_OBJECT}"
  DEPENDS "${NEXT_RLD_SOURCE}" "${NEXT_SYSROOT}/usr/include/mach-o/rld.h"
    "${NEXT_SYSROOT}/usr/include/mach-o/loader.h"
    "${NEXT_SYSROOT}/usr/include/streams/streams.h" "${NEXT_CLANG}"
  COMMENT "Compiling original SDK RLD caller for M68k/Mach/68881"
  VERBATIM)

add_custom_command(
  OUTPUT "${NEXT_MODULE_OBJECT}"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${NEXT_FIXTURE_DIR}"
  COMMAND "${NEXT_CLANG}" ${NEXT_PROFILE_FLAGS}
    -c "${NEXT_MODULE_SOURCE}" -o "${NEXT_MODULE_OBJECT}"
  DEPENDS "${NEXT_MODULE_SOURCE}" "${NEXT_CLANG}"
  COMMENT "Compiling the plain M68k MH_OBJECT RLD module without debug metadata"
  VERBATIM)

add_custom_command(
  OUTPUT "${NEXT_HELPER_OBJECT}"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${NEXT_FIXTURE_DIR}"
  COMMAND "${NEXT_CLANG}" ${NEXT_PROFILE_FLAGS}
    -c "${NEXT_HELPER_SOURCE}" -o "${NEXT_HELPER_OBJECT}"
  DEPENDS "${NEXT_HELPER_SOURCE}" "${NEXT_CLANG}"
  COMMENT "Compiling the base-image helper used by the relocation fixture"
  VERBATIM)

add_custom_command(
  OUTPUT "${NEXT_RELOC_MODULE_OBJECT}"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${NEXT_FIXTURE_DIR}"
  COMMAND "${NEXT_CLANG}" ${NEXT_PROFILE_FLAGS}
    -c "${NEXT_RELOC_MODULE_SOURCE}" -o "${NEXT_RELOC_MODULE_OBJECT}"
  DEPENDS "${NEXT_RELOC_MODULE_SOURCE}" "${NEXT_CLANG}"
  COMMENT "Compiling the MH_OBJECT module with an external helper call"
  VERBATIM)

add_custom_command(
  OUTPUT "${NEXT_CALLER_EXECUTABLE}" "${NEXT_CALLER_MAP}"
  COMMAND "${NEXT_LINKER}" -arch m68k -static
    -o "${NEXT_CALLER_EXECUTABLE}"
    -u libsys_s -alias _exit _os_exit
    "${NEXT_SYSROOT}/usr/lib/crt0.o"
    "${NEXT_CALLER_OBJECT}"
    -seglinkedit -segprot __LINKEDIT rwx r
    -map "${NEXT_CALLER_MAP}"
    "${NEXT_COMPILER_RT}" "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
  DEPENDS "${NEXT_CALLER_OBJECT}" "${NEXT_SYSROOT}/usr/lib/crt0.o"
    "${NEXT_SYSROOT}/usr/lib/libsys_s.a" "${NEXT_COMPILER_RT}" "${NEXT_LINKER}"
  COMMENT "Linking the caller against the pinned original SDK RLD archive"
  VERBATIM)

add_custom_command(
  OUTPUT "${NEXT_RELOC_EXECUTABLE}" "${NEXT_RELOC_MAP}"
  COMMAND "${NEXT_LINKER}" -arch m68k -static
    -o "${NEXT_RELOC_EXECUTABLE}"
    -u libsys_s -alias _exit _os_exit
    "${NEXT_SYSROOT}/usr/lib/crt0.o"
    "${NEXT_CALLER_OBJECT}" "${NEXT_HELPER_OBJECT}"
    -seglinkedit -segprot __LINKEDIT rwx r
    -map "${NEXT_RELOC_MAP}"
    "${NEXT_COMPILER_RT}" "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
  DEPENDS "${NEXT_CALLER_OBJECT}" "${NEXT_HELPER_OBJECT}"
    "${NEXT_SYSROOT}/usr/lib/crt0.o" "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
    "${NEXT_COMPILER_RT}" "${NEXT_LINKER}"
  COMMENT "Linking the helper-bearing caller against the original SDK RLD archive"
  VERBATIM)

add_custom_target(nextstep-rld-runtime-artifacts
  DEPENDS "${NEXT_CALLER_EXECUTABLE}" "${NEXT_CALLER_MAP}" "${NEXT_MODULE_OBJECT}")

add_custom_target(nextstep-rld-runtime-relocation-artifacts
  DEPENDS "${NEXT_RELOC_EXECUTABLE}" "${NEXT_RELOC_MAP}"
    "${NEXT_RELOC_MODULE_OBJECT}")

add_custom_target(nextstep-rld-runtime-inspect
  COMMAND "${NEXT_RUBY}" "${NEXT_RLD_INSPECTOR}"
    --executable "${NEXT_CALLER_EXECUTABLE}"
    --module "${NEXT_MODULE_OBJECT}"
    --map "${NEXT_CALLER_MAP}"
    --sdk-archive "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
    --llvm-nm "${NEXT_LLVM_NM}"
    --report "${NEXT_INSPECTION_REPORT}"
  DEPENDS nextstep-rld-runtime-artifacts "${NEXT_RLD_INSPECTOR}"
  COMMENT "Inspecting exact RLD fixture Mach-O section flags, alignment, and SDK link provenance"
  VERBATIM)

add_custom_target(nextstep-rld-runtime-relocation-inspect
  COMMAND "${NEXT_RUBY}" "${NEXT_RLD_INSPECTOR}"
    --executable "${NEXT_RELOC_EXECUTABLE}"
    --module "${NEXT_RELOC_MODULE_OBJECT}"
    --map "${NEXT_RELOC_MAP}"
    --sdk-archive "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
    --llvm-nm "${NEXT_LLVM_NM}"
    --llvm-readobj "${NEXT_LLVM_READOBJ}"
    --report "${NEXT_RELOC_INSPECTION_REPORT}"
    --require-external-helper-relocation
  DEPENDS nextstep-rld-runtime-relocation-artifacts "${NEXT_RLD_INSPECTOR}"
  COMMENT "Checking an unresolved module call and its original RLD base-image definition"
  VERBATIM)

add_custom_target(nextstep-rld-runtime-legacy-attributes
  COMMAND "${NEXT_RUBY}" "${NEXT_RLD_INSPECTOR}"
    --executable "${NEXT_CALLER_EXECUTABLE}"
    --module "${NEXT_MODULE_OBJECT}"
    --map "${NEXT_CALLER_MAP}"
    --sdk-archive "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
    --llvm-nm "${NEXT_LLVM_NM}"
    --report "${NEXT_INSPECTION_REPORT}"
    --require-legacy-text-flags
  DEPENDS nextstep-rld-runtime-artifacts "${NEXT_RLD_INSPECTOR}"
  COMMENT "Checking that original RLD-compatible __text flags are emitted"
  VERBATIM)

add_custom_target(nextstep-rld-runtime-legacy-load-commands
  COMMAND "${NEXT_RUBY}" "${NEXT_RLD_INSPECTOR}"
    --executable "${NEXT_CALLER_EXECUTABLE}"
    --module "${NEXT_MODULE_OBJECT}"
    --map "${NEXT_CALLER_MAP}"
    --sdk-archive "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
    --llvm-nm "${NEXT_LLVM_NM}"
    --report "${NEXT_INSPECTION_REPORT}"
    --require-legacy-rld-load-commands
  DEPENDS nextstep-rld-runtime-artifacts "${NEXT_RLD_INSPECTOR}"
  COMMENT "Checking original RLD load-command compatibility"
  VERBATIM)

add_custom_target(nextstep-rld-runtime-unit-tests
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/test_macho.rb"
  DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/macho.rb"
    "${CMAKE_CURRENT_SOURCE_DIR}/test_macho.rb"
  COMMENT "Testing the bounded 32-bit big-endian Mach-O section reader"
  VERBATIM)
