# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage only the two explicitly approved original libc source repairs.
include_guard(GLOBAL)

option(NEXT_ENABLE_APPROVED_LIBC_SOURCE_REPAIRS
  "Use the two hash-verified derived libc sources in the ANSI groups" OFF)
if(NOT NEXT_ENABLE_APPROVED_LIBC_SOURCE_REPAIRS)
  return()
endif()

foreach(required_option IN ITEMS NEXT_ENABLE_ORIGINAL_LIBC_ANSI_GROUP
    NEXT_ENABLE_ORIGINAL_LIBC_ANSI_PROVIDERS)
  if(NOT ${required_option})
    message(FATAL_ERROR
      "NEXT_ENABLE_APPROVED_LIBC_SOURCE_REPAIRS requires ${required_option}=ON")
  endif()
endforeach()
if(NOT NEXT_SOURCE_ROOT OR NOT IS_DIRECTORY "${NEXT_SOURCE_ROOT}")
  message(FATAL_ERROR
    "NEXT_ENABLE_APPROVED_LIBC_SOURCE_REPAIRS requires the original NEXT_SOURCE_ROOT")
endif()
if(NOT NEXT_RUBY OR NOT EXISTS "${NEXT_RUBY}" OR IS_DIRECTORY "${NEXT_RUBY}")
  message(FATAL_ERROR
    "NEXT_ENABLE_APPROVED_LIBC_SOURCE_REPAIRS requires NEXT_RUBY")
endif()

set(NEXT_LIBC_SOURCE_REPAIR_PROFILE
  "${CMAKE_CURRENT_LIST_DIR}/libc-source-repair-profile.json")
set(NEXT_LIBC_SOURCE_REPAIR_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-source-repairs.rb")
set(NEXT_LIBC_SOURCE_REPAIR_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-source-repairs.rb")
set(NEXT_LIBC_SOURCE_REPAIR_PATCH_DIR
  "${CMAKE_CURRENT_LIST_DIR}/approved-libc-source-repairs")
set(NEXT_LIBC_SOURCE_REPAIR_PATCHES
  "${NEXT_LIBC_SOURCE_REPAIR_PATCH_DIR}/atexit-return.patch"
  "${NEXT_LIBC_SOURCE_REPAIR_PATCH_DIR}/strcmp-unsigned.patch")
foreach(input IN ITEMS "${NEXT_LIBC_SOURCE_REPAIR_PROFILE}"
    "${NEXT_LIBC_SOURCE_REPAIR_CHECKER}" "${NEXT_LIBC_SOURCE_REPAIR_TEST}"
    ${NEXT_LIBC_SOURCE_REPAIR_PATCHES})
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing approved libc source repair input: ${input}")
  endif()
endforeach()

file(REAL_PATH "${NEXT_SOURCE_ROOT}" next_libc_repair_source_root)
set(NEXT_LIBC_SOURCE_REPAIR_OUTPUT_DIR
  "${CMAKE_BINARY_DIR}/libc-source-repairs")
set(next_libc_repair_original_sources
  "${next_libc_repair_source_root}/libc-34.1/libc/ansi/atexit.c"
  "${next_libc_repair_source_root}/libc-34.1/libc/next/gen/strcmp.s")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_LIST_FILE}"
  "${NEXT_LIBC_SOURCE_REPAIR_PROFILE}"
  "${NEXT_LIBC_SOURCE_REPAIR_CHECKER}"
  "${NEXT_LIBC_SOURCE_REPAIR_TEST}"
  ${NEXT_LIBC_SOURCE_REPAIR_PATCHES}
  ${next_libc_repair_original_sources})

set(next_libc_repair_args
  --source-root "${next_libc_repair_source_root}"
  --profile "${NEXT_LIBC_SOURCE_REPAIR_PROFILE}"
  --patch-dir "${NEXT_LIBC_SOURCE_REPAIR_PATCH_DIR}"
  --output-dir "${NEXT_LIBC_SOURCE_REPAIR_OUTPUT_DIR}")
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_SOURCE_REPAIR_CHECKER}"
    ${next_libc_repair_args} --stage
  RESULT_VARIABLE next_libc_repair_stage_status
  OUTPUT_VARIABLE next_libc_repair_stage_output
  ERROR_VARIABLE next_libc_repair_stage_error)
if(NOT next_libc_repair_stage_status EQUAL 0)
  message(FATAL_ERROR
    "Approved libc source repair staging failed:\n${next_libc_repair_stage_output}${next_libc_repair_stage_error}")
endif()

set(NEXT_APPROVED_LIBC_REPAIR_ATEXIT_SOURCE
  "${NEXT_LIBC_SOURCE_REPAIR_OUTPUT_DIR}/atexit.c")
set(NEXT_APPROVED_LIBC_REPAIR_STRCMP_SOURCE
  "${NEXT_LIBC_SOURCE_REPAIR_OUTPUT_DIR}/strcmp.s")
add_custom_target(nextstep-approved-libc-source-repairs-identity
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_SOURCE_REPAIR_CHECKER}"
    ${next_libc_repair_args} --verify
  DEPENDS "${NEXT_LIBC_SOURCE_REPAIR_CHECKER}"
    "${NEXT_LIBC_SOURCE_REPAIR_PROFILE}"
    ${NEXT_LIBC_SOURCE_REPAIR_PATCHES}
    ${next_libc_repair_original_sources}
    "${NEXT_APPROVED_LIBC_REPAIR_ATEXIT_SOURCE}"
    "${NEXT_APPROVED_LIBC_REPAIR_STRCMP_SOURCE}"
  VERBATIM)
add_custom_target(nextstep-test-approved-libc-source-repairs
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_SOURCE_REPAIR_TEST}"
    --source-root "${next_libc_repair_source_root}"
  DEPENDS "${NEXT_LIBC_SOURCE_REPAIR_CHECKER}"
    "${NEXT_LIBC_SOURCE_REPAIR_TEST}"
    "${NEXT_LIBC_SOURCE_REPAIR_PROFILE}"
    ${NEXT_LIBC_SOURCE_REPAIR_PATCHES}
  VERBATIM)

message(STATUS
  "Using the two hash-verified approved libc source repairs; archived source files remain unchanged")
