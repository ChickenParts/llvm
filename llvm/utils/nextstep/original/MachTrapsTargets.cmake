# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Output-only maintained build of the archived libc-34.1 mach trap wrappers.

set(NEXT_MACH_TRAPS_SOURCE_DIR "${NEXT_LIBC_ROOT}/libc/mach")
set(NEXT_MACH_TRAPS_OUTPUT_DIR "${CMAKE_BINARY_DIR}/libc-34.1-mach-traps-objects")
set(NEXT_MACH_TRAPS_HELPER "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-mach-traps.rb")
set(NEXT_MACH_TRAPS_TEST "${CMAKE_CURRENT_LIST_DIR}/test-libc-mach-traps-adapter.rb")
set(NEXT_MACH_TRAPS_MANIFEST "${CMAKE_CURRENT_LIST_DIR}/libc-mach-traps-manifest.txt")
set(NEXT_MACH_TRAPS_CLANG "${NEXT_CLANG}")
set(NEXT_MACH_TRAPS_MC "${NEXT_TOOLCHAIN}/bin/llvm-mc")
set(NEXT_MACH_TRAPS_OBJDUMP "${NEXT_TOOLCHAIN}/bin/llvm-objdump")
set(NEXT_MACH_TRAPS_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm")
set(NEXT_MACH_TRAPS_AR "${NEXT_TOOLCHAIN}/bin/llvm-ar")
set(NEXT_MACH_TRAPS_ARCHIVE
  "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}/libnext-original-libc-mach-traps.a")
set(NEXT_MACH_TRAPS_OBJECT "${NEXT_MACH_TRAPS_OUTPUT_DIR}/mach_traps.o")
set(NEXT_MACH_TRAPS_PREPROCESSED
  "${NEXT_MACH_TRAPS_OUTPUT_DIR}/mach_traps.preprocessed.s")
set(NEXT_MACH_TRAPS_TRANSLATED
  "${NEXT_MACH_TRAPS_OUTPUT_DIR}/mach_traps.translated.s")
set(NEXT_MACH_TRAPS_DEPFILE "${NEXT_MACH_TRAPS_OUTPUT_DIR}/mach_traps.d")
set(NEXT_MACH_TRAPS_INPUTS_JSON "${NEXT_MACH_TRAPS_OUTPUT_DIR}/inputs.json")
set(NEXT_MACH_TRAPS_BUILD_RECEIPT "${NEXT_MACH_TRAPS_OUTPUT_DIR}/build-receipt.json")
set(NEXT_MACH_TRAPS_PROF_OUTPUT_DIR
  "${CMAKE_BINARY_DIR}/libc-34.1-mach-traps-prof-objects")
set(NEXT_MACH_TRAPS_PROF_ARCHIVE
  "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}/libnext-original-libc-prof-mach-traps.a")
set(NEXT_MACH_TRAPS_PROF_OBJECT "${NEXT_MACH_TRAPS_PROF_OUTPUT_DIR}/mach_traps.o")
set(NEXT_MACH_TRAPS_PROF_PREPROCESSED
  "${NEXT_MACH_TRAPS_PROF_OUTPUT_DIR}/mach_traps.preprocessed.s")
set(NEXT_MACH_TRAPS_PROF_TRANSLATED
  "${NEXT_MACH_TRAPS_PROF_OUTPUT_DIR}/mach_traps.translated.s")
set(NEXT_MACH_TRAPS_PROF_DEPFILE "${NEXT_MACH_TRAPS_PROF_OUTPUT_DIR}/mach_traps.d")
set(NEXT_MACH_TRAPS_PROF_INPUTS_JSON "${NEXT_MACH_TRAPS_PROF_OUTPUT_DIR}/inputs.json")
set(NEXT_MACH_TRAPS_PROF_BUILD_RECEIPT
  "${NEXT_MACH_TRAPS_PROF_OUTPUT_DIR}/build-receipt.json")

get_filename_component(NEXT_MACH_TRAPS_CLANG_BINARY "${NEXT_MACH_TRAPS_CLANG}" REALPATH)
get_filename_component(NEXT_MACH_TRAPS_MC_BINARY "${NEXT_MACH_TRAPS_MC}" REALPATH)
get_filename_component(NEXT_MACH_TRAPS_OBJDUMP_BINARY "${NEXT_MACH_TRAPS_OBJDUMP}" REALPATH)
get_filename_component(NEXT_MACH_TRAPS_NM_BINARY "${NEXT_MACH_TRAPS_NM}" REALPATH)
get_filename_component(NEXT_MACH_TRAPS_AR_BINARY "${NEXT_MACH_TRAPS_AR}" REALPATH)

foreach(input NEXT_MACH_TRAPS_SOURCE_DIR NEXT_LIBC_PUBLIC_INCLUDE_DIR
    NEXT_LIBC_MACH_INCLUDE_DIR NEXT_SYSROOT)
  if(NOT IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "Missing original mach_traps input directory ${input}: ${${input}}")
  endif()
endforeach()
foreach(input NEXT_MACH_TRAPS_HELPER NEXT_MACH_TRAPS_TEST NEXT_MACH_TRAPS_MANIFEST
    NEXT_MACH_TRAPS_CLANG_BINARY NEXT_MACH_TRAPS_MC_BINARY
    NEXT_MACH_TRAPS_OBJDUMP_BINARY NEXT_MACH_TRAPS_NM_BINARY NEXT_MACH_TRAPS_AR_BINARY)
  if(NOT EXISTS "${${input}}" OR IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "Missing original mach_traps input ${input}: ${${input}}")
  endif()
endforeach()

execute_process(
  COMMAND git -C "${CMAKE_SOURCE_DIR}" rev-parse HEAD
  OUTPUT_VARIABLE NEXT_MACH_TRAPS_OVERLAY_GIT_HASH
  OUTPUT_STRIP_TRAILING_WHITESPACE
  RESULT_VARIABLE NEXT_MACH_TRAPS_GIT_RESULT)
string(LENGTH "${NEXT_MACH_TRAPS_OVERLAY_GIT_HASH}" NEXT_MACH_TRAPS_GIT_HASH_LENGTH)
if(NOT NEXT_MACH_TRAPS_GIT_RESULT EQUAL 0 OR
   NOT NEXT_MACH_TRAPS_GIT_HASH_LENGTH EQUAL 40 OR
   NOT NEXT_MACH_TRAPS_OVERLAY_GIT_HASH MATCHES "^[0-9a-f]+$")
  message(FATAL_ERROR "Could not identify the maintained mach_traps overlay revision")
endif()

set(NEXT_MACH_TRAPS_CONFIGURE_INPUTS
  "${NEXT_MACH_TRAPS_SOURCE_DIR}/Makefile"
  "${NEXT_MACH_TRAPS_SOURCE_DIR}/mach_traps.s"
  "${NEXT_LIBC_MACH_INCLUDE_DIR}/kern/syscall_sw.h"
  "${NEXT_LIBC_MACH_INCLUDE_DIR}/machine/syscall_sw.h"
  "${NEXT_MACH_TRAPS_MANIFEST}"
  "${NEXT_MACH_TRAPS_HELPER}"
  "${NEXT_MACH_TRAPS_TEST}"
  "${NEXT_MACH_TRAPS_CLANG_BINARY}"
  "${NEXT_MACH_TRAPS_MC_BINARY}"
  "${NEXT_MACH_TRAPS_OBJDUMP_BINARY}"
  "${NEXT_MACH_TRAPS_NM_BINARY}"
  "${NEXT_MACH_TRAPS_AR_BINARY}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_MACH_TRAPS_CONFIGURE_INPUTS})

execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_MACH_TRAPS_HELPER}"
    --action stage
    --source-root "${NEXT_SOURCE_ROOT}"
    --mach-root "${NEXT_LIBC_MACH_INCLUDE_DIR}"
    --sysroot "${NEXT_SYSROOT}"
    --manifest "${NEXT_MACH_TRAPS_MANIFEST}"
    --output-dir "${NEXT_MACH_TRAPS_OUTPUT_DIR}"
    --archive-path "${NEXT_MACH_TRAPS_ARCHIVE}"
    --clang "${NEXT_MACH_TRAPS_CLANG_BINARY}"
    --llvm-mc "${NEXT_MACH_TRAPS_MC_BINARY}"
    --llvm-objdump "${NEXT_MACH_TRAPS_OBJDUMP_BINARY}"
    --llvm-nm "${NEXT_MACH_TRAPS_NM_BINARY}"
    --llvm-ar "${NEXT_MACH_TRAPS_AR_BINARY}"
    --optimization-level "${NEXT_OPTIMIZATION_LEVEL}"
    --overlay-git-hash "${NEXT_MACH_TRAPS_OVERLAY_GIT_HASH}"
  RESULT_VARIABLE NEXT_MACH_TRAPS_STAGE_RESULT)
if(NOT NEXT_MACH_TRAPS_STAGE_RESULT EQUAL 0)
  message(FATAL_ERROR "Could not stage the pinned original libc mach_traps inputs")
endif()

execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_MACH_TRAPS_HELPER}"
    --action stage
    --source-root "${NEXT_SOURCE_ROOT}"
    --mach-root "${NEXT_LIBC_MACH_INCLUDE_DIR}"
    --sysroot "${NEXT_SYSROOT}"
    --manifest "${NEXT_MACH_TRAPS_MANIFEST}"
    --output-dir "${NEXT_MACH_TRAPS_PROF_OUTPUT_DIR}"
    --archive-path "${NEXT_MACH_TRAPS_PROF_ARCHIVE}"
    --clang "${NEXT_MACH_TRAPS_CLANG_BINARY}"
    --llvm-mc "${NEXT_MACH_TRAPS_MC_BINARY}"
    --llvm-objdump "${NEXT_MACH_TRAPS_OBJDUMP_BINARY}"
    --llvm-nm "${NEXT_MACH_TRAPS_NM_BINARY}"
    --llvm-ar "${NEXT_MACH_TRAPS_AR_BINARY}"
    --optimization-level "${NEXT_OPTIMIZATION_LEVEL}"
    --overlay-git-hash "${NEXT_MACH_TRAPS_OVERLAY_GIT_HASH}"
    --profile PROF
  RESULT_VARIABLE NEXT_MACH_TRAPS_PROF_STAGE_RESULT)
if(NOT NEXT_MACH_TRAPS_PROF_STAGE_RESULT EQUAL 0)
  message(FATAL_ERROR "Could not stage the pinned original PROF libc mach_traps inputs")
endif()

add_custom_target(nextstep-verify-original-libc-mach-traps-integrity
  COMMAND "${NEXT_RUBY}" "${NEXT_MACH_TRAPS_HELPER}"
    --action verify-integrity
    --source-root "${NEXT_SOURCE_ROOT}"
    --mach-root "${NEXT_LIBC_MACH_INCLUDE_DIR}"
    --manifest "${NEXT_MACH_TRAPS_MANIFEST}"
    --inputs-json "${NEXT_MACH_TRAPS_INPUTS_JSON}"
  DEPENDS "${NEXT_MACH_TRAPS_INPUTS_JSON}" ${NEXT_MACH_TRAPS_CONFIGURE_INPUTS}
  COMMENT "Verifying original libc mach_traps compiler and source provenance"
  VERBATIM)

add_custom_target(nextstep-verify-original-libc-prof-mach-traps-integrity
  COMMAND "${NEXT_RUBY}" "${NEXT_MACH_TRAPS_HELPER}"
    --action verify-integrity
    --source-root "${NEXT_SOURCE_ROOT}"
    --mach-root "${NEXT_LIBC_MACH_INCLUDE_DIR}"
    --manifest "${NEXT_MACH_TRAPS_MANIFEST}"
    --inputs-json "${NEXT_MACH_TRAPS_PROF_INPUTS_JSON}"
  DEPENDS "${NEXT_MACH_TRAPS_PROF_INPUTS_JSON}" ${NEXT_MACH_TRAPS_CONFIGURE_INPUTS}
  COMMENT "Verifying original PROF mach_traps compiler and source provenance"
  VERBATIM)

add_custom_command(
  OUTPUT "${NEXT_MACH_TRAPS_ARCHIVE}" "${NEXT_MACH_TRAPS_BUILD_RECEIPT}"
  BYPRODUCTS "${NEXT_MACH_TRAPS_OBJECT}" "${NEXT_MACH_TRAPS_PREPROCESSED}"
    "${NEXT_MACH_TRAPS_TRANSLATED}" "${NEXT_MACH_TRAPS_DEPFILE}"
  COMMAND "${NEXT_RUBY}" "${NEXT_MACH_TRAPS_HELPER}"
    --action build
    --source-root "${NEXT_SOURCE_ROOT}"
    --mach-root "${NEXT_LIBC_MACH_INCLUDE_DIR}"
    --manifest "${NEXT_MACH_TRAPS_MANIFEST}"
    --inputs-json "${NEXT_MACH_TRAPS_INPUTS_JSON}"
  DEPENDS "${NEXT_MACH_TRAPS_INPUTS_JSON}" ${NEXT_MACH_TRAPS_CONFIGURE_INPUTS}
  DEPFILE "${NEXT_MACH_TRAPS_DEPFILE}"
  COMMENT "Building the archived one-member libc mach_traps STD archive"
  VERBATIM)

add_custom_target(next_original_libc_mach_traps
  DEPENDS "${NEXT_MACH_TRAPS_ARCHIVE}" "${NEXT_MACH_TRAPS_BUILD_RECEIPT}")
add_dependencies(next_original_libc_mach_traps
  nextstep-verify-original-libc-mach-traps-integrity)

add_custom_command(
  OUTPUT "${NEXT_MACH_TRAPS_PROF_ARCHIVE}" "${NEXT_MACH_TRAPS_PROF_BUILD_RECEIPT}"
  BYPRODUCTS "${NEXT_MACH_TRAPS_PROF_OBJECT}"
    "${NEXT_MACH_TRAPS_PROF_PREPROCESSED}"
    "${NEXT_MACH_TRAPS_PROF_TRANSLATED}"
    "${NEXT_MACH_TRAPS_PROF_DEPFILE}"
  COMMAND "${NEXT_RUBY}" "${NEXT_MACH_TRAPS_HELPER}"
    --action build
    --source-root "${NEXT_SOURCE_ROOT}"
    --mach-root "${NEXT_LIBC_MACH_INCLUDE_DIR}"
    --manifest "${NEXT_MACH_TRAPS_MANIFEST}"
    --inputs-json "${NEXT_MACH_TRAPS_PROF_INPUTS_JSON}"
  DEPENDS "${NEXT_MACH_TRAPS_PROF_INPUTS_JSON}" ${NEXT_MACH_TRAPS_CONFIGURE_INPUTS}
  DEPFILE "${NEXT_MACH_TRAPS_PROF_DEPFILE}"
  COMMENT "Building the archived one-member libc mach_traps PROF archive"
  VERBATIM)

add_custom_target(next_original_libc_prof_mach_traps
  DEPENDS "${NEXT_MACH_TRAPS_PROF_ARCHIVE}"
    "${NEXT_MACH_TRAPS_PROF_BUILD_RECEIPT}")
add_dependencies(next_original_libc_prof_mach_traps
  nextstep-verify-original-libc-prof-mach-traps-integrity)

find_program(NEXT_MACH_TRAPS_GNU_AS NAMES m68k-suse-linux-as)
find_program(NEXT_MACH_TRAPS_GNU_OBJDUMP NAMES m68k-suse-linux-objdump)
set(NEXT_MACH_TRAPS_TEST_GNU_ARGS)
if(NEXT_MACH_TRAPS_GNU_AS AND NEXT_MACH_TRAPS_GNU_OBJDUMP)
  list(APPEND NEXT_MACH_TRAPS_TEST_GNU_ARGS
    --gnu-as "${NEXT_MACH_TRAPS_GNU_AS}"
    --gnu-objdump "${NEXT_MACH_TRAPS_GNU_OBJDUMP}")
endif()
add_custom_target(nextstep-test-original-libc-mach-traps-adapter
  COMMAND "${NEXT_RUBY}" "${NEXT_MACH_TRAPS_TEST}"
    --helper "${NEXT_MACH_TRAPS_HELPER}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --manifest "${NEXT_MACH_TRAPS_MANIFEST}"
    --clang "${NEXT_MACH_TRAPS_CLANG_BINARY}"
    --llvm-mc "${NEXT_MACH_TRAPS_MC_BINARY}"
    --llvm-objdump "${NEXT_MACH_TRAPS_OBJDUMP_BINARY}"
    --llvm-nm "${NEXT_MACH_TRAPS_NM_BINARY}"
    --llvm-ar "${NEXT_MACH_TRAPS_AR_BINARY}"
    --sysroot "${NEXT_SYSROOT}"
    ${NEXT_MACH_TRAPS_TEST_GNU_ARGS}
  DEPENDS ${NEXT_MACH_TRAPS_CONFIGURE_INPUTS}
  COMMENT "Checking original libc mach_traps recipe, syscall table, and trap encoding"
  VERBATIM)
