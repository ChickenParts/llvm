# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

# Full original libc/next/sys assembly acceptance. Include this file from
# LibcTargets.cmake after NEXT_LIBC_ROOT has been set, replacing the earlier
# compile-only subset target.
set(NEXT_LIBC_NEXT_SYS_ASM_SOURCE_DIR "${NEXT_LIBC_ROOT}/libc/next/sys")
set(NEXT_LIBC_NEXT_SYS_ASM_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-next-sys-asm.rb")
set(NEXT_LIBC_NEXT_SYS_ASM_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libc-next-sys-sfiles.txt")
set(NEXT_LIBC_NEXT_SYS_ASM_SOURCE_HASHES
  "${CMAKE_CURRENT_LIST_DIR}/libc-next-sys-source-sha256.txt")
set(NEXT_LIBC_NEXT_SYS_ASM_OUTPUT_DIR
  "${CMAKE_BINARY_DIR}/libc-34.1-next-sys-asm-check")
set(NEXT_LIBC_NEXT_SYS_ASM_RECEIPT
  "${NEXT_LIBC_NEXT_SYS_ASM_OUTPUT_DIR}/receipt.json")
set(NEXT_LIBC_NEXT_SYS_ASM_MC "${NEXT_TOOLCHAIN}/bin/llvm-mc")
set(NEXT_LIBC_NEXT_SYS_ASM_OBJDUMP "${NEXT_TOOLCHAIN}/bin/llvm-objdump")
set(NEXT_LIBC_NEXT_SYS_ASM_AR "${NEXT_TOOLCHAIN}/bin/llvm-ar")
set(NEXT_LIBC_NEXT_SYS_ASM_ARCHIVE_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-next-sys-asm-link.rb")
set(NEXT_LIBC_NEXT_SYS_ASM_GUEST_SOURCE
  "${CMAKE_CURRENT_LIST_DIR}/libc-next-sys-asm-smoke.c")
set(NEXT_LIBC_NEXT_SYS_ASM_STD_ARCHIVE
  "${NEXT_LIBC_NEXT_SYS_ASM_OUTPUT_DIR}/profiles/STD/libc-next-sys-asm.a")

foreach(tool NEXT_CLANG NEXT_LIBC_NEXT_SYS_ASM_MC NEXT_LIBC_NEXT_SYS_ASM_OBJDUMP
             NEXT_LIBC_NEXT_SYS_ASM_AR)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR "Missing libc/next/sys assembly tool ${tool}: ${${tool}}")
  endif()
endforeach()

file(STRINGS "${NEXT_LIBC_NEXT_SYS_ASM_MANIFEST}"
  NEXT_LIBC_NEXT_SYS_ASM_INVENTORY)
list(LENGTH NEXT_LIBC_NEXT_SYS_ASM_INVENTORY
  NEXT_LIBC_NEXT_SYS_ASM_INVENTORY_COUNT)
if(NOT NEXT_LIBC_NEXT_SYS_ASM_INVENTORY_COUNT EQUAL 127)
  message(FATAL_ERROR
    "The libc/next/sys SFILES inventory must contain all 127 original units")
endif()

set(NEXT_LIBC_NEXT_SYS_ASM_INPUTS
  "${NEXT_LIBC_NEXT_SYS_ASM_SOURCE_DIR}/Makefile"
  "${NEXT_LIBC_NEXT_SYS_ASM_SOURCE_DIR}/SYS.h"
  "${NEXT_LIBC_NEXT_SYS_ASM_SOURCE_DIR}/syscall.h"
  "${NEXT_LIBC_NEXT_SYS_ASM_SOURCE_DIR}/cframe.h"
  "${NEXT_SYSROOT}/usr/include/mach/m68k/syscall_sw.h"
  "${NEXT_LIBC_NEXT_SYS_ASM_HELPER}"
  "${NEXT_LIBC_NEXT_SYS_ASM_MANIFEST}"
  "${NEXT_LIBC_NEXT_SYS_ASM_SOURCE_HASHES}")
set(NEXT_LIBC_NEXT_SYS_ASM_BYPRODUCTS
  "${NEXT_LIBC_NEXT_SYS_ASM_OUTPUT_DIR}/compat/include/next/syscall_sw.h"
  "${NEXT_LIBC_NEXT_SYS_ASM_OUTPUT_DIR}/libc-34.1/usr.include"
  "${NEXT_LIBC_NEXT_SYS_ASM_OUTPUT_DIR}/profiles/STD/libc-next-sys-asm.a"
  "${NEXT_LIBC_NEXT_SYS_ASM_OUTPUT_DIR}/profiles/PROF/libc-next-sys-asm.a")
foreach(source IN LISTS NEXT_LIBC_NEXT_SYS_ASM_INVENTORY)
  if(NOT source MATCHES "^[A-Za-z0-9_]+\\.s$")
    message(FATAL_ERROR "Invalid libc/next/sys SFILES entry: ${source}")
  endif()
  set(source_path "${NEXT_LIBC_NEXT_SYS_ASM_SOURCE_DIR}/${source}")
  if(NOT EXISTS "${source_path}")
    message(FATAL_ERROR "Missing original libc/next/sys assembly source: ${source_path}")
  endif()
  list(APPEND NEXT_LIBC_NEXT_SYS_ASM_INPUTS "${source_path}")
  get_filename_component(stem "${source}" NAME_WE)
  foreach(profile STD PROF)
    set(profile_dir "${NEXT_LIBC_NEXT_SYS_ASM_OUTPUT_DIR}/profiles/${profile}")
    foreach(suffix pp.s d translated.s o disassembly.txt headers.txt symbols.txt)
      list(APPEND NEXT_LIBC_NEXT_SYS_ASM_BYPRODUCTS
        "${profile_dir}/${stem}.${suffix}")
    endforeach()
    if(source STREQUAL "sigtramp.s")
      list(APPEND NEXT_LIBC_NEXT_SYS_ASM_BYPRODUCTS
        "${profile_dir}/${stem}.contents.txt")
    endif()
  endforeach()
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_LIBC_NEXT_SYS_ASM_INPUTS})

add_custom_command(OUTPUT "${NEXT_LIBC_NEXT_SYS_ASM_RECEIPT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_NEXT_SYS_ASM_HELPER}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --sysroot "${NEXT_SYSROOT}"
    --clang "${NEXT_CLANG}"
    --llvm-mc "${NEXT_LIBC_NEXT_SYS_ASM_MC}"
    --llvm-objdump "${NEXT_LIBC_NEXT_SYS_ASM_OBJDUMP}"
    --llvm-ar "${NEXT_LIBC_NEXT_SYS_ASM_AR}"
    --manifest "${NEXT_LIBC_NEXT_SYS_ASM_MANIFEST}"
    --output-dir "${NEXT_LIBC_NEXT_SYS_ASM_OUTPUT_DIR}"
  DEPENDS ${NEXT_LIBC_NEXT_SYS_ASM_INPUTS}
    "${NEXT_CLANG}" "${NEXT_LIBC_NEXT_SYS_ASM_MC}"
    "${NEXT_LIBC_NEXT_SYS_ASM_OBJDUMP}" "${NEXT_LIBC_NEXT_SYS_ASM_AR}"
  BYPRODUCTS ${NEXT_LIBC_NEXT_SYS_ASM_BYPRODUCTS}
  COMMENT "Building and validating all 127 original libc/next/sys STD and PROF assembly units"
  VERBATIM)
add_custom_target(nextstep-original-libc-next-sys-asm-check
  DEPENDS "${NEXT_LIBC_NEXT_SYS_ASM_RECEIPT}")

add_custom_target(nextstep-original-libc-next-sys-asm-archives
  DEPENDS nextstep-original-libc-next-sys-asm-check)

# This small guest fixture calls the archived syscall entry points indirectly
# so the link map can prove the original STD wrappers supplied them ahead of
# the SDK imports. Profiling archive acceptance remains separate from guest
# runtime acceptance.
if(NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL)
  add_executable(next_libc_next_sys_asm_smoke EXCLUDE_FROM_ALL
    "${NEXT_LIBC_NEXT_SYS_ASM_GUEST_SOURCE}")
  add_dependencies(next_libc_next_sys_asm_smoke
    nextstep-original-libc-next-sys-asm-check)
  # The original fcntl.h ends its include guard with trailing tokens.
  target_compile_options(next_libc_next_sys_asm_smoke PRIVATE
    -Wno-extra-tokens)
  target_include_directories(next_libc_next_sys_asm_smoke PRIVATE
    "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}")
  set(NEXT_LIBC_NEXT_SYS_ASM_GUEST_MAP
    "${CMAKE_BINARY_DIR}/next_libc_next_sys_asm_smoke.map")
  target_link_options(next_libc_next_sys_asm_smoke PRIVATE -nodefaultlibs
    "-Wl,-map,${NEXT_LIBC_NEXT_SYS_ASM_GUEST_MAP}")
  target_link_libraries(next_libc_next_sys_asm_smoke PRIVATE
    next_original_policy
    "${NEXT_LIBC_NEXT_SYS_ASM_STD_ARCHIVE}"
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}"
    "${NEXT_BUILTINS_ARCHIVE}")
  set_property(TARGET next_libc_next_sys_asm_smoke APPEND PROPERTY LINK_DEPENDS
    "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
    "${NEXT_LIBC_NEXT_SYS_ASM_ARCHIVE_CHECKER}"
    "${NEXT_LIBC_NEXT_SYS_ASM_MANIFEST}"
    "${NEXT_LIBC_NEXT_SYS_ASM_STD_ARCHIVE}"
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}"
    "${NEXT_BUILTINS_ARCHIVE}")
  add_custom_command(TARGET next_libc_next_sys_asm_smoke POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      --allow-fvmlib "$<TARGET_FILE:next_libc_next_sys_asm_smoke>"
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_NEXT_SYS_ASM_ARCHIVE_CHECKER}"
      --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
      --ar "${NEXT_LIBC_NEXT_SYS_ASM_AR}"
      --binary "$<TARGET_FILE:next_libc_next_sys_asm_smoke>"
      --map "${NEXT_LIBC_NEXT_SYS_ASM_GUEST_MAP}"
      --archive "${NEXT_LIBC_NEXT_SYS_ASM_STD_ARCHIVE}"
      --manifest "${NEXT_LIBC_NEXT_SYS_ASM_MANIFEST}"
    VERBATIM)
  add_custom_target(nextstep-original-libc-next-sys-asm-guest
    DEPENDS next_libc_next_sys_asm_smoke)
else()
  message(STATUS
    "The libc/next/sys guest target needs -DNEXT_LIBC_ANSI_SYSTEM_ARCHIVE=/path/to/sdk/usr/lib/libsys_s.a")
  add_custom_target(nextstep-original-libc-next-sys-asm-guest
    COMMAND "${NEXT_RUBY}" -e
      "abort('Configure with -DNEXT_LIBC_ANSI_SYSTEM_ARCHIVE=/path/to/sdk/usr/lib/libsys_s.a')"
    VERBATIM)
endif()
