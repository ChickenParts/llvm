# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

if(NOT NEXT_ENABLE_APPROVED_STRCHR_CHAR_REPAIR)
  return()
endif()
if(NOT DEFINED NEXT_SOURCE_ROOT OR NOT IS_DIRECTORY "${NEXT_SOURCE_ROOT}")
  message(FATAL_ERROR
    "NEXT_ENABLE_APPROVED_STRCHR_CHAR_REPAIR requires NEXT_SOURCE_ROOT")
endif()
if(NOT DEFINED NEXT_RUBY OR NOT EXISTS "${NEXT_RUBY}" OR
   IS_DIRECTORY "${NEXT_RUBY}")
  message(FATAL_ERROR
    "NEXT_ENABLE_APPROVED_STRCHR_CHAR_REPAIR requires NEXT_RUBY")
endif()

set(NEXT_STRCHR_CHAR_REPAIR_PROFILE
  "${CMAKE_CURRENT_LIST_DIR}/strchr-char-repair-profile.json")
set(NEXT_STRCHR_CHAR_REPAIR_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-strchr-char-repair.rb")
set(NEXT_STRCHR_CHAR_REPAIR_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-strchr-char-repair.rb")
set(NEXT_STRCHR_CHAR_REPAIR_PATCH_DIR
  "${CMAKE_CURRENT_LIST_DIR}/approved-strchr-char-repair")
set(NEXT_STRCHR_CHAR_REPAIR_PATCH
  "${NEXT_STRCHR_CHAR_REPAIR_PATCH_DIR}/strchr-char-argument.patch")
set(NEXT_STRCHR_CHAR_REPAIR_SOURCE_INPUT
  "${NEXT_SOURCE_ROOT_REAL}/libc-34.1/libc/next/ansi/strchr.s")
set(NEXT_STRCHR_CHAR_REPAIR_OUTPUT_DIR
  "${next_defaults_strings_build_dir}/approved-strchr-char-repair")
set(NEXT_APPROVED_STRCHR_CHAR_REPAIR_SOURCE
  "${NEXT_STRCHR_CHAR_REPAIR_OUTPUT_DIR}/strchr.s")
set(next_defaults_strings_strchr_repair_check_args
  --approved-strchr-char-repair-profile "${NEXT_STRCHR_CHAR_REPAIR_PROFILE}"
  --approved-strchr-char-repair-output-dir
    "${NEXT_STRCHR_CHAR_REPAIR_OUTPUT_DIR}")
set(next_defaults_strings_strchr_repair_output_args
  --directory "${NEXT_STRCHR_CHAR_REPAIR_OUTPUT_DIR}"
  --path "${NEXT_APPROVED_STRCHR_CHAR_REPAIR_SOURCE}")

foreach(input "${NEXT_STRCHR_CHAR_REPAIR_PROFILE}"
    "${NEXT_STRCHR_CHAR_REPAIR_CHECKER}"
    "${NEXT_STRCHR_CHAR_REPAIR_TEST}" "${NEXT_STRCHR_CHAR_REPAIR_PATCH}"
    "${NEXT_STRCHR_CHAR_REPAIR_SOURCE_INPUT}")
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing approved strchr repair input: ${input}")
  endif()
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_LIST_FILE}"
  "${NEXT_STRCHR_CHAR_REPAIR_PROFILE}"
  "${NEXT_STRCHR_CHAR_REPAIR_CHECKER}"
  "${NEXT_STRCHR_CHAR_REPAIR_TEST}"
  "${NEXT_STRCHR_CHAR_REPAIR_PATCH}"
  "${NEXT_STRCHR_CHAR_REPAIR_SOURCE_INPUT}")

set(next_strchr_char_repair_args
  --source-root "${NEXT_SOURCE_ROOT_REAL}"
  --profile "${NEXT_STRCHR_CHAR_REPAIR_PROFILE}"
  --patch-dir "${NEXT_STRCHR_CHAR_REPAIR_PATCH_DIR}"
  --output-dir "${NEXT_STRCHR_CHAR_REPAIR_OUTPUT_DIR}")
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_STRCHR_CHAR_REPAIR_CHECKER}"
    ${next_strchr_char_repair_args} --stage
  RESULT_VARIABLE next_strchr_char_repair_stage_status
  OUTPUT_VARIABLE next_strchr_char_repair_stage_output
  ERROR_VARIABLE next_strchr_char_repair_stage_error)
if(NOT next_strchr_char_repair_stage_status EQUAL 0)
  message(FATAL_ERROR
    "Approved strchr repair staging failed:\n${next_strchr_char_repair_stage_output}${next_strchr_char_repair_stage_error}")
endif()

set(next_defaults_strings_strchr_repair_validator
  "${CMAKE_CURRENT_LIST_DIR}/validate-provider-outputs.rb")
execute_process(
  COMMAND "${NEXT_RUBY}" "${next_defaults_strings_strchr_repair_validator}"
    --root "${CMAKE_BINARY_DIR}" ${next_defaults_strings_strchr_repair_output_args}
  RESULT_VARIABLE next_strchr_char_repair_output_status
  OUTPUT_VARIABLE next_strchr_char_repair_output_output
  ERROR_VARIABLE next_strchr_char_repair_output_error)
if(NOT next_strchr_char_repair_output_status EQUAL 0)
  message(FATAL_ERROR
    "Approved strchr repair output validation failed:\n${next_strchr_char_repair_output_output}${next_strchr_char_repair_output_error}")
endif()

add_custom_target(nextstep-approved-strchr-char-repair-identity
  COMMAND "${NEXT_RUBY}" "${next_defaults_strings_strchr_repair_validator}"
    --root "${CMAKE_BINARY_DIR}" ${next_defaults_strings_strchr_repair_output_args}
  COMMAND "${NEXT_RUBY}" "${NEXT_STRCHR_CHAR_REPAIR_CHECKER}"
    ${next_strchr_char_repair_args} --verify
  DEPENDS "${NEXT_STRCHR_CHAR_REPAIR_CHECKER}"
    "${NEXT_STRCHR_CHAR_REPAIR_PROFILE}"
    "${NEXT_STRCHR_CHAR_REPAIR_PATCH}"
    "${NEXT_STRCHR_CHAR_REPAIR_SOURCE_INPUT}"
    "${NEXT_APPROVED_STRCHR_CHAR_REPAIR_SOURCE}"
    "${next_defaults_strings_strchr_repair_validator}"
  VERBATIM)
add_custom_target(nextstep-test-approved-strchr-char-repair
  COMMAND "${NEXT_RUBY}" "${NEXT_STRCHR_CHAR_REPAIR_TEST}"
    --source-root "${NEXT_SOURCE_ROOT_REAL}"
    --test-root "${next_defaults_strings_build_dir}"
  DEPENDS "${NEXT_STRCHR_CHAR_REPAIR_CHECKER}"
    "${NEXT_STRCHR_CHAR_REPAIR_TEST}"
    "${NEXT_STRCHR_CHAR_REPAIR_PROFILE}"
    "${NEXT_STRCHR_CHAR_REPAIR_PATCH}"
  VERBATIM)

message(STATUS
  "Using the single hash-verified approved strchr source repair; archived source remains unchanged")
