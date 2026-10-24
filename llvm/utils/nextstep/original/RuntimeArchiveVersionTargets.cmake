# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Import the original libc_vers.c receipt and keep Git metadata in separate
# strings so the historical SGS_VERS initializer remains byte-identical.
option(NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_VERSION
  "Import and compile the receipt-backed original libc version member" OFF)
set(NEXT_LIBC_RUNTIME_VERSION_RECEIPT_DIR "" CACHE PATH
  "Directory containing receipt-backed original vers_string outputs")
set(NEXT_LIBC_RUNTIME_OVERLAY_GIT_HASH "" CACHE STRING
  "Explicit 40-hex overlay revision to record in original libc version metadata")
set(NEXT_LIBC_RUNTIME_VERSION_OUTPUT_DIR
  "${CMAKE_BINARY_DIR}/libc-runtime-version" CACHE PATH
  "Build-tree directory for the imported libc version source, object, and receipt")
set(NEXT_LIBC_RUNTIME_VERSION_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-runtime-version.rb")
set(NEXT_LIBC_RUNTIME_VERSION_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-runtime-version.rb")
set(NEXT_LIBC_RUNTIME_VERSION_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm" CACHE FILEPATH
  "llvm-nm used by the original libc version receipt unit test")
set(NEXT_LIBC_RUNTIME_VERSION_SCRIPT_SHA256
  "60dc0be4d5983fc3aa80bc5619e7b55ae4acd9656a58ab43f2a18e5b02380106")

foreach(input NEXT_LIBC_RUNTIME_VERSION_HELPER NEXT_LIBC_RUNTIME_VERSION_TEST
    NEXT_LIBC_RUNTIME_VERSION_NM)
  if(NOT EXISTS "${${input}}" OR IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR
      "Missing original libc runtime version import input ${input}: ${${input}}")
  endif()
endforeach()
if(NOT TARGET next_original_policy)
  message(FATAL_ERROR
    "RuntimeArchiveVersionTargets.cmake requires next_original_policy")
endif()

add_custom_target(nextstep-test-original-libc-runtime-version
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_RUNTIME_VERSION_TEST}"
    --clang "${NEXT_CLANG}" --nm "${NEXT_LIBC_RUNTIME_VERSION_NM}"
  DEPENDS "${NEXT_LIBC_RUNTIME_VERSION_TEST}"
    "${NEXT_LIBC_RUNTIME_VERSION_HELPER}"
  VERBATIM)

if(NOT NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_VERSION)
  return()
endif()

if(NOT NEXT_LIBC_RUNTIME_VERSION_RECEIPT_DIR)
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_VERSION requires explicit NEXT_LIBC_RUNTIME_VERSION_RECEIPT_DIR")
endif()
foreach(input NEXT_SOURCE_ROOT NEXT_CLANG NEXT_LIBC_RUNTIME_VERSION_RECEIPT_DIR)
  if(NOT EXISTS "${${input}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_VERSION requires existing input ${input}: ${${input}}")
  endif()
endforeach()
if(IS_DIRECTORY "${NEXT_CLANG}")
  message(FATAL_ERROR "NEXT_CLANG must name an existing clang executable")
endif()
if(NOT IS_DIRECTORY "${NEXT_SOURCE_ROOT}" OR
   NOT IS_DIRECTORY "${NEXT_LIBC_RUNTIME_VERSION_RECEIPT_DIR}")
  message(FATAL_ERROR
    "NEXT_SOURCE_ROOT and NEXT_LIBC_RUNTIME_VERSION_RECEIPT_DIR must name directories")
endif()
file(REAL_PATH "${NEXT_SOURCE_ROOT}" NEXT_SOURCE_ROOT_REAL)
file(REAL_PATH "${NEXT_CLANG}" NEXT_CLANG_REAL)
file(REAL_PATH "${NEXT_LIBC_RUNTIME_VERSION_RECEIPT_DIR}"
  NEXT_LIBC_RUNTIME_VERSION_RECEIPT_DIR_REAL)
set(NEXT_LIBC_RUNTIME_VERSION_SCRIPT
  "${NEXT_SOURCE_ROOT_REAL}/sgcmds-18/usr.bin/vers_string/vers_string.csh")
set(next_runtime_version_receipt_inputs
  "${NEXT_LIBC_RUNTIME_VERSION_RECEIPT_DIR_REAL}/vers_string.csh"
  "${NEXT_LIBC_RUNTIME_VERSION_RECEIPT_DIR_REAL}/libc_vers.raw.c"
  "${NEXT_LIBC_RUNTIME_VERSION_RECEIPT_DIR_REAL}/version-results.txt"
  "${NEXT_LIBC_RUNTIME_VERSION_RECEIPT_DIR_REAL}/version.stderr")
foreach(input "${NEXT_LIBC_RUNTIME_VERSION_SCRIPT}"
    ${next_runtime_version_receipt_inputs})
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing original libc runtime version receipt input: ${input}")
  endif()
endforeach()
file(SHA256 "${NEXT_LIBC_RUNTIME_VERSION_SCRIPT}"
  next_runtime_version_actual_script_sha256)
if(NOT next_runtime_version_actual_script_sha256 STREQUAL
    NEXT_LIBC_RUNTIME_VERSION_SCRIPT_SHA256)
  message(FATAL_ERROR
    "Original vers_string.csh does not match the pinned source SHA-256")
endif()

if(NEXT_LIBC_RUNTIME_OVERLAY_GIT_HASH)
  string(LENGTH "${NEXT_LIBC_RUNTIME_OVERLAY_GIT_HASH}"
    next_runtime_overlay_hash_length)
  if(NOT next_runtime_overlay_hash_length EQUAL 40 OR
     NOT NEXT_LIBC_RUNTIME_OVERLAY_GIT_HASH MATCHES "^[0-9A-Fa-f]+$")
    message(FATAL_ERROR
      "NEXT_LIBC_RUNTIME_OVERLAY_GIT_HASH must be exactly 40 hexadecimal digits")
  endif()
  string(TOLOWER "${NEXT_LIBC_RUNTIME_OVERLAY_GIT_HASH}"
    NEXT_LIBC_RUNTIME_OVERLAY_GIT_HASH_RESOLVED)
else()
  execute_process(
    COMMAND git -C "${CMAKE_CURRENT_SOURCE_DIR}" rev-parse HEAD
    OUTPUT_VARIABLE NEXT_LIBC_RUNTIME_OVERLAY_GIT_HASH_RESOLVED
    OUTPUT_STRIP_TRAILING_WHITESPACE
    RESULT_VARIABLE next_runtime_version_git_status)
  string(LENGTH "${NEXT_LIBC_RUNTIME_OVERLAY_GIT_HASH_RESOLVED}"
    next_runtime_overlay_hash_length)
  if(NOT next_runtime_version_git_status EQUAL 0 OR
     NOT next_runtime_overlay_hash_length EQUAL 40 OR
     NOT NEXT_LIBC_RUNTIME_OVERLAY_GIT_HASH_RESOLVED MATCHES "^[0-9a-f]+$")
    message(FATAL_ERROR
      "Could not determine the current overlay Git revision; set NEXT_LIBC_RUNTIME_OVERLAY_GIT_HASH explicitly")
  endif()
endif()

set(next_runtime_version_common_args
  --source-root "${NEXT_SOURCE_ROOT_REAL}"
  --receipt-dir "${NEXT_LIBC_RUNTIME_VERSION_RECEIPT_DIR_REAL}"
  --clang "${NEXT_CLANG_REAL}"
  --script-sha256 "${NEXT_LIBC_RUNTIME_VERSION_SCRIPT_SHA256}"
  --overlay-git-hash "${NEXT_LIBC_RUNTIME_OVERLAY_GIT_HASH_RESOLVED}")
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_RUNTIME_VERSION_HELPER}"
    --mode verify-only ${next_runtime_version_common_args}
  COMMAND_ERROR_IS_FATAL ANY)

file(REAL_PATH "${CMAKE_BINARY_DIR}" next_runtime_version_build_root)
cmake_path(ABSOLUTE_PATH NEXT_LIBC_RUNTIME_VERSION_OUTPUT_DIR
  BASE_DIRECTORY "${CMAKE_BINARY_DIR}" NORMALIZE
  OUTPUT_VARIABLE NEXT_LIBC_RUNTIME_VERSION_OUTPUT_DIR)
set(NEXT_LIBC_RUNTIME_VERSION_OUTPUT_DIR
  "${NEXT_LIBC_RUNTIME_VERSION_OUTPUT_DIR}" CACHE PATH
  "Build-tree directory for the imported libc version source, object, and receipt" FORCE)
set(NEXT_LIBC_RUNTIME_VERSION_SOURCE
  "${NEXT_LIBC_RUNTIME_VERSION_OUTPUT_DIR}/libc_vers.c" CACHE INTERNAL
  "Generated libc_vers.c preserving the original version string" FORCE)
set(NEXT_LIBC_RUNTIME_VERSION_PREPARED_RECEIPT
  "${NEXT_LIBC_RUNTIME_VERSION_OUTPUT_DIR}/prepared-receipt.json" CACHE INTERNAL
  "Preparation receipt for the original libc version member" FORCE)
set(NEXT_LIBC_RUNTIME_VERSION_RECEIPT
  "${NEXT_LIBC_RUNTIME_VERSION_OUTPUT_DIR}/receipt.json" CACHE INTERNAL
  "Final source and object identity receipt for the original libc version member" FORCE)
cmake_path(IS_PREFIX next_runtime_version_build_root
  "${NEXT_LIBC_RUNTIME_VERSION_OUTPUT_DIR}" NORMALIZE
  next_runtime_version_output_in_build)
if(NOT next_runtime_version_output_in_build OR
   NEXT_LIBC_RUNTIME_VERSION_OUTPUT_DIR STREQUAL next_runtime_version_build_root)
  message(FATAL_ERROR
    "NEXT_LIBC_RUNTIME_VERSION_OUTPUT_DIR must be a dedicated directory inside CMAKE_BINARY_DIR")
endif()
foreach(input "${NEXT_SOURCE_ROOT_REAL}"
    "${NEXT_LIBC_RUNTIME_VERSION_RECEIPT_DIR_REAL}" "${NEXT_CLANG_REAL}"
    "${NEXT_LIBC_RUNTIME_VERSION_SCRIPT}" ${next_runtime_version_receipt_inputs})
  file(REAL_PATH "${input}" next_runtime_version_input_real)
  cmake_path(IS_PREFIX next_runtime_version_build_root
    "${next_runtime_version_input_real}" NORMALIZE version_input_contains_build)
  cmake_path(IS_PREFIX NEXT_LIBC_RUNTIME_VERSION_OUTPUT_DIR
    "${next_runtime_version_input_real}" NORMALIZE version_output_contains_input)
  set(next_runtime_version_input_root "${next_runtime_version_input_real}")
  cmake_path(IS_PREFIX next_runtime_version_input_root
    "${NEXT_LIBC_RUNTIME_VERSION_OUTPUT_DIR}" NORMALIZE version_input_contains_output)
  if(version_input_contains_build OR version_output_contains_input OR
     version_input_contains_output)
    message(FATAL_ERROR
      "libc version output directory overlaps read-only input ${input}")
  endif()
endforeach()

set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_LIBC_RUNTIME_VERSION_HELPER}"
  "${NEXT_LIBC_RUNTIME_VERSION_TEST}"
  "${NEXT_LIBC_RUNTIME_VERSION_SCRIPT}"
  ${next_runtime_version_receipt_inputs} "${NEXT_CLANG_REAL}")

add_custom_target(nextstep-original-libc-runtime-version-input-identity
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_RUNTIME_VERSION_HELPER}"
    --mode verify-only ${next_runtime_version_common_args}
  DEPENDS "${NEXT_LIBC_RUNTIME_VERSION_HELPER}"
    "${NEXT_LIBC_RUNTIME_VERSION_SCRIPT}"
    ${next_runtime_version_receipt_inputs} "${NEXT_CLANG_REAL}"
  VERBATIM)

add_custom_command(OUTPUT "${NEXT_LIBC_RUNTIME_VERSION_SOURCE}"
    "${NEXT_LIBC_RUNTIME_VERSION_PREPARED_RECEIPT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_RUNTIME_VERSION_HELPER}"
    --mode prepare ${next_runtime_version_common_args}
    --build-root "${CMAKE_BINARY_DIR}"
    --output-dir "${NEXT_LIBC_RUNTIME_VERSION_OUTPUT_DIR}"
  DEPENDS nextstep-original-libc-runtime-version-input-identity
    "${NEXT_LIBC_RUNTIME_VERSION_HELPER}"
    "${NEXT_LIBC_RUNTIME_VERSION_SCRIPT}"
    ${next_runtime_version_receipt_inputs} "${NEXT_CLANG_REAL}"
  COMMENT "Importing the receipt-backed original libc version source"
  VERBATIM)
set_source_files_properties("${NEXT_LIBC_RUNTIME_VERSION_SOURCE}"
  PROPERTIES GENERATED TRUE)
add_custom_target(nextstep-original-libc-runtime-version-source
  DEPENDS "${NEXT_LIBC_RUNTIME_VERSION_SOURCE}"
    "${NEXT_LIBC_RUNTIME_VERSION_PREPARED_RECEIPT}")

add_library(next_original_libc_runtime_version OBJECT EXCLUDE_FROM_ALL
  "${NEXT_LIBC_RUNTIME_VERSION_SOURCE}")
target_compile_options(next_original_libc_runtime_version PRIVATE
  -fkeep-static-consts)
target_link_libraries(next_original_libc_runtime_version PRIVATE
  next_original_policy)
add_dependencies(next_original_libc_runtime_version
  nextstep-original-libc-runtime-version-input-identity
  nextstep-original-libc-runtime-version-source)
set(NEXT_LIBC_RUNTIME_VERSION_OBJECTS
  "$<TARGET_OBJECTS:next_original_libc_runtime_version>")

add_custom_command(OUTPUT "${NEXT_LIBC_RUNTIME_VERSION_RECEIPT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_RUNTIME_VERSION_HELPER}"
    --mode finalize
    --build-root "${CMAKE_BINARY_DIR}"
    --output-dir "${NEXT_LIBC_RUNTIME_VERSION_OUTPUT_DIR}"
    --object "$<TARGET_OBJECTS:next_original_libc_runtime_version>"
  DEPENDS next_original_libc_runtime_version
    "${NEXT_LIBC_RUNTIME_VERSION_SOURCE}"
    "${NEXT_LIBC_RUNTIME_VERSION_PREPARED_RECEIPT}"
    "${NEXT_LIBC_RUNTIME_VERSION_HELPER}"
  COMMENT "Recording the compiled original libc version object identity"
  COMMAND_EXPAND_LISTS VERBATIM)
add_custom_target(nextstep-original-libc-runtime-version
  DEPENDS "${NEXT_LIBC_RUNTIME_VERSION_RECEIPT}")
add_dependencies(nextstep-original-libc-runtime-version
  nextstep-original-libc-runtime-version-input-identity)

message(STATUS
  "Configuring receipt-backed original libc version import with separate LLVM_GIT and OVERLAY_GIT metadata")
