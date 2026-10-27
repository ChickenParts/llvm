# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Import one frozen accepted NeXT runtime archive profile into the build tree.
# This does not run the historical archive recipe or rebuild libc sources.
option(NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_ARCHIVE_IMPORT
  "Import the frozen accepted original libc runtime subset and matching CSU" OFF)
set(NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE "legacy" CACHE STRING
  "Checked-in original libc runtime import profile (legacy, expanded-o0, expanded-o1, current-o0, current-o1, current-ps-o0, current-ps-o1)")
set_property(CACHE NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE PROPERTY STRINGS
  legacy expanded-o0 expanded-o1 current-o0 current-o1 current-ps-o0 current-ps-o1)
if(NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE STREQUAL "legacy")
  set(NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_PROFILE
    "${CMAKE_CURRENT_LIST_DIR}/libc-runtime-archive-import-profile.json")
elseif(NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE STREQUAL "expanded-o0")
  set(NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_PROFILE
    "${CMAKE_CURRENT_LIST_DIR}/libc-runtime-archive-import-expanded-o0-profile.json")
elseif(NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE STREQUAL "expanded-o1")
  set(NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_PROFILE
    "${CMAKE_CURRENT_LIST_DIR}/libc-runtime-archive-import-expanded-o1-profile.json")
elseif(NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE STREQUAL "current-o0")
  set(NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_PROFILE
    "${CMAKE_CURRENT_LIST_DIR}/libc-runtime-archive-import-current-o0-profile.json")
elseif(NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE STREQUAL "current-o1")
  set(NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_PROFILE
    "${CMAKE_CURRENT_LIST_DIR}/libc-runtime-archive-import-current-o1-profile.json")
elseif(NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE STREQUAL "current-ps-o0" OR NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE STREQUAL "current-ps-o1")
  set(NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_PROFILE
    "${CMAKE_CURRENT_LIST_DIR}/libc-runtime-archive-import-${NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE}-profile.json")
else()
  message(FATAL_ERROR
    "Unknown NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE '${NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE}'; choose legacy, expanded-o0, expanded-o1, current-o0, current-o1, current-ps-o0, or current-ps-o1")
endif()
set(NEXT_LIBC_RUNTIME_ARCHIVE_RECEIPT "" CACHE FILEPATH
  "Acceptance JSON for the frozen original libc runtime archive profile")
set(NEXT_LIBC_RUNTIME_ARCHIVE_INPUT_DIR "" CACHE PATH
  "Directory with the receipt-backed original inputs and archive artifacts")
set(NEXT_LIBC_RUNTIME_ARCHIVE_GUEST_DIR "" CACHE PATH
  "Directory with the receipt-backed static guest runtime binaries and results")
set(NEXT_LIBC_RUNTIME_ARCHIVE_OUTPUT_DIR
  "${CMAKE_BINARY_DIR}/libc-runtime-archive-import" CACHE PATH
  "Build-tree directory for the frozen original libc runtime import")
set(NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/libc-runtime-archive-import.rb")
set(NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-runtime-archive-import.rb")
foreach(input NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_PROFILE
    NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_HELPER
    NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_TEST)
  if(NOT EXISTS "${${input}}" OR IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "Missing runtime archive import input ${input}: ${${input}}")
  endif()
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_PROFILE}"
  "${NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_HELPER}"
  "${NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_TEST}")

add_custom_target(nextstep-test-original-libc-runtime-archive-import
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_TEST}"
  DEPENDS "${NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_TEST}"
    "${NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_HELPER}"
    "${NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_PROFILE}"
  VERBATIM)

if(NOT NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_ARCHIVE_IMPORT)
  return()
endif()

foreach(input NEXT_LIBC_RUNTIME_ARCHIVE_RECEIPT
    NEXT_LIBC_RUNTIME_ARCHIVE_INPUT_DIR
    NEXT_LIBC_RUNTIME_ARCHIVE_GUEST_DIR)
  if(NOT ${input})
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_ARCHIVE_IMPORT requires explicit ${input}")
  endif()
  if(NOT EXISTS "${${input}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_ARCHIVE_IMPORT requires existing ${input}: ${${input}}")
  endif()
endforeach()
if(IS_DIRECTORY "${NEXT_LIBC_RUNTIME_ARCHIVE_RECEIPT}")
  message(FATAL_ERROR "NEXT_LIBC_RUNTIME_ARCHIVE_RECEIPT must name a JSON file")
endif()
foreach(input NEXT_LIBC_RUNTIME_ARCHIVE_INPUT_DIR NEXT_LIBC_RUNTIME_ARCHIVE_GUEST_DIR)
  if(NOT IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "${input} must name an existing directory")
  endif()
endforeach()
foreach(input NEXT_LIBC_RUNTIME_ARCHIVE_RECEIPT
    NEXT_LIBC_RUNTIME_ARCHIVE_INPUT_DIR
    NEXT_LIBC_RUNTIME_ARCHIVE_GUEST_DIR)
  file(REAL_PATH "${${input}}" ${input}_REAL)
endforeach()

file(REAL_PATH "${CMAKE_BINARY_DIR}" next_runtime_import_build_root)
set(NEXT_LIBC_RUNTIME_ARCHIVE_OUTPUT_DIR
  "${NEXT_LIBC_RUNTIME_ARCHIVE_OUTPUT_DIR}" CACHE PATH
  "Build-tree directory for the frozen original libc runtime import" FORCE)
cmake_path(ABSOLUTE_PATH NEXT_LIBC_RUNTIME_ARCHIVE_OUTPUT_DIR
  BASE_DIRECTORY "${CMAKE_BINARY_DIR}" NORMALIZE
  OUTPUT_VARIABLE NEXT_LIBC_RUNTIME_ARCHIVE_OUTPUT_DIR)
set(next_runtime_import_output_root "${NEXT_LIBC_RUNTIME_ARCHIVE_OUTPUT_DIR}")
cmake_path(IS_PREFIX next_runtime_import_build_root
  "${NEXT_LIBC_RUNTIME_ARCHIVE_OUTPUT_DIR}" NORMALIZE
  next_runtime_import_output_in_build)
if(NOT next_runtime_import_output_in_build OR
   NEXT_LIBC_RUNTIME_ARCHIVE_OUTPUT_DIR STREQUAL next_runtime_import_build_root)
  message(FATAL_ERROR
    "NEXT_LIBC_RUNTIME_ARCHIVE_OUTPUT_DIR must be a dedicated directory inside CMAKE_BINARY_DIR")
endif()
foreach(input NEXT_LIBC_RUNTIME_ARCHIVE_RECEIPT_REAL
    NEXT_LIBC_RUNTIME_ARCHIVE_INPUT_DIR_REAL
    NEXT_LIBC_RUNTIME_ARCHIVE_GUEST_DIR_REAL)
  cmake_path(IS_PREFIX next_runtime_import_build_root "${${input}}"
    NORMALIZE runtime_import_input_contains_build)
  cmake_path(IS_PREFIX ${input} "${NEXT_LIBC_RUNTIME_ARCHIVE_OUTPUT_DIR}"
    NORMALIZE runtime_import_output_contains_input)
  cmake_path(IS_PREFIX next_runtime_import_output_root "${${input}}"
    NORMALIZE runtime_import_input_contains_output)
  if(runtime_import_input_contains_build OR runtime_import_output_contains_input OR
     runtime_import_input_contains_output)
    message(FATAL_ERROR
      "Runtime archive import output directory overlaps read-only ${input}")
  endif()
endforeach()

# Check the pinned receipt and all byte identities at configure time, then again
# during import/check builds. The files are explicit Ninja dependencies below.
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_HELPER}"
    --mode verify
    --profile-name "${NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE}"
    --receipt "${NEXT_LIBC_RUNTIME_ARCHIVE_RECEIPT_REAL}"
    --input-dir "${NEXT_LIBC_RUNTIME_ARCHIVE_INPUT_DIR_REAL}"
    --guest-dir "${NEXT_LIBC_RUNTIME_ARCHIVE_GUEST_DIR_REAL}"
  COMMAND_ERROR_IS_FATAL ANY)

file(READ "${NEXT_LIBC_RUNTIME_ARCHIVE_RECEIPT_REAL}"
  next_runtime_import_receipt_contents)
file(READ "${NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_PROFILE}"
  next_runtime_import_profile_contents)
set(next_runtime_import_inputs
  "${NEXT_LIBC_RUNTIME_ARCHIVE_RECEIPT_REAL}"
  "${NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_PROFILE}"
  "${NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_HELPER}")
string(JSON next_runtime_import_input_count LENGTH
  "${next_runtime_import_receipt_contents}" input_sha256)
if(next_runtime_import_input_count LESS 1)
  message(FATAL_ERROR "Pinned runtime receipt has no original input identities")
endif()
math(EXPR next_runtime_import_last_input "${next_runtime_import_input_count} - 1")
foreach(index RANGE 0 ${next_runtime_import_last_input})
  string(JSON relative_path MEMBER "${next_runtime_import_receipt_contents}"
    input_sha256 ${index})
  if(IS_ABSOLUTE "${relative_path}" OR relative_path MATCHES "(^|/)\\.\\.(/|$)" OR
     relative_path MATCHES "\\\\")
    message(FATAL_ERROR "Unsafe runtime receipt input path: ${relative_path}")
  endif()
  list(APPEND next_runtime_import_inputs
    "${NEXT_LIBC_RUNTIME_ARCHIVE_INPUT_DIR_REAL}/${relative_path}")
endforeach()
foreach(map_name artifact_sha256 guest_artifact_sha256)
  string(JSON artifact_count LENGTH "${next_runtime_import_profile_contents}"
    ${map_name})
  math(EXPR last_artifact "${artifact_count} - 1")
  foreach(index RANGE 0 ${last_artifact})
    string(JSON relative_path MEMBER "${next_runtime_import_profile_contents}"
      ${map_name} ${index})
    if(IS_ABSOLUTE "${relative_path}" OR relative_path MATCHES "(^|/)\\.\\.(/|$)" OR
       relative_path MATCHES "\\\\")
      message(FATAL_ERROR "Unsafe runtime import profile path: ${relative_path}")
    endif()
    if(map_name STREQUAL "artifact_sha256")
      list(APPEND next_runtime_import_inputs
        "${NEXT_LIBC_RUNTIME_ARCHIVE_INPUT_DIR_REAL}/${relative_path}")
    else()
      list(APPEND next_runtime_import_inputs
        "${NEXT_LIBC_RUNTIME_ARCHIVE_GUEST_DIR_REAL}/${relative_path}")
    endif()
  endforeach()
endforeach()
list(REMOVE_DUPLICATES next_runtime_import_inputs)

set(next_runtime_import_startup "crt0.o")
if(NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE MATCHES "^current-ps-o[01]$")
  set(next_runtime_import_startup "pscrt0.o")
endif()
set(next_runtime_import_package_outputs
  "${NEXT_LIBC_RUNTIME_ARCHIVE_OUTPUT_DIR}/libnext-original-libc-runtime.a"
  "${NEXT_LIBC_RUNTIME_ARCHIVE_OUTPUT_DIR}/${next_runtime_import_startup}"
  "${NEXT_LIBC_RUNTIME_ARCHIVE_OUTPUT_DIR}/IND_LIST"
  "${NEXT_LIBC_RUNTIME_ARCHIVE_OUTPUT_DIR}/provenance.json")
add_custom_command(OUTPUT ${next_runtime_import_package_outputs}
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_HELPER}"
    --mode import
    --profile-name "${NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE}"
    --receipt "${NEXT_LIBC_RUNTIME_ARCHIVE_RECEIPT_REAL}"
    --input-dir "${NEXT_LIBC_RUNTIME_ARCHIVE_INPUT_DIR_REAL}"
    --guest-dir "${NEXT_LIBC_RUNTIME_ARCHIVE_GUEST_DIR_REAL}"
    --output-dir "${NEXT_LIBC_RUNTIME_ARCHIVE_OUTPUT_DIR}"
    --build-root "${CMAKE_BINARY_DIR}"
  DEPENDS ${next_runtime_import_inputs}
  COMMENT "Importing the frozen accepted NeXT runtime subset"
  VERBATIM)
add_custom_target(nextstep-original-libc-runtime-archive-import
  DEPENDS ${next_runtime_import_package_outputs})

add_custom_target(nextstep-check-original-libc-runtime-archive-import
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_HELPER}"
    --mode check
    --profile-name "${NEXT_LIBC_RUNTIME_ARCHIVE_PROFILE}"
    --receipt "${NEXT_LIBC_RUNTIME_ARCHIVE_RECEIPT_REAL}"
    --input-dir "${NEXT_LIBC_RUNTIME_ARCHIVE_INPUT_DIR_REAL}"
    --guest-dir "${NEXT_LIBC_RUNTIME_ARCHIVE_GUEST_DIR_REAL}"
    --output-dir "${NEXT_LIBC_RUNTIME_ARCHIVE_OUTPUT_DIR}"
    --build-root "${CMAKE_BINARY_DIR}"
  DEPENDS "${NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_HELPER}"
    "${NEXT_LIBC_RUNTIME_ARCHIVE_IMPORT_PROFILE}"
    "${NEXT_LIBC_RUNTIME_ARCHIVE_RECEIPT_REAL}"
    ${next_runtime_import_inputs}
    ${next_runtime_import_package_outputs}
  VERBATIM)
add_dependencies(nextstep-check-original-libc-runtime-archive-import
  nextstep-original-libc-runtime-archive-import)

message(STATUS
  "Configuring frozen receipt-backed original libc runtime subset import; no source rebuild, full libc coverage, final system install, or desktop acceptance is implied")
