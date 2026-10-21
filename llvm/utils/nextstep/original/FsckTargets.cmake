# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Build the unchanged cmds-42/etc/fsck CFILES listed in the original Makefile.

if(NOT DEFINED NEXT_SOURCE_ROOT)
  message(FATAL_ERROR "FsckTargets.cmake requires parent-defined NEXT_SOURCE_ROOT")
endif()
if(NOT TARGET next_original_policy)
  message(FATAL_ERROR "FsckTargets.cmake requires parent-defined next_original_policy")
endif()

set(NEXT_FSCK_SOURCE_DIR "${NEXT_SOURCE_ROOT}/cmds-42/etc/fsck")
set(NEXT_FSCK_SOURCE_MANIFEST "${CMAKE_CURRENT_LIST_DIR}/fsck-source-manifest.txt")
set(NEXT_FSCK_MAKEFILE "${NEXT_FSCK_SOURCE_DIR}/Makefile")
if(NOT EXISTS "${NEXT_FSCK_MAKEFILE}")
  message(FATAL_ERROR "Missing original fsck Makefile: ${NEXT_FSCK_MAKEFILE}")
endif()
file(STRINGS "${NEXT_FSCK_SOURCE_MANIFEST}" NEXT_FSCK_CFILES)
if(NOT NEXT_FSCK_CFILES)
  message(FATAL_ERROR "Missing original fsck source manifest: ${NEXT_FSCK_SOURCE_MANIFEST}")
endif()
file(STRINGS "${NEXT_FSCK_MAKEFILE}" next_fsck_makefile_lines)
set(NEXT_FSCK_MAKEFILE_CFILES)
foreach(line IN LISTS next_fsck_makefile_lines)
  if(line MATCHES "^CFILES[ \t]*=")
    # file(STRINGS) represents a backslash-continued Makefile line with a
    # semicolon between its physical lines.
    string(REPLACE ";" " " line_sources "${line}")
    string(REGEX REPLACE "^CFILES[ \t]*=[ \t]*" "" line_sources
      "${line_sources}")
    separate_arguments(NEXT_FSCK_MAKEFILE_CFILES UNIX_COMMAND
      "${line_sources}")
    break()
  endif()
endforeach()
if(NOT "${NEXT_FSCK_CFILES}" STREQUAL "${NEXT_FSCK_MAKEFILE_CFILES}")
  message(FATAL_ERROR
    "fsck-source-manifest.txt must exactly match the original Makefile CFILES list")
endif()
set(NEXT_FSCK_SOURCES)
foreach(source IN LISTS NEXT_FSCK_CFILES)
  if(NOT source MATCHES "^[A-Za-z0-9_]+\\.c$")
    message(FATAL_ERROR "Invalid fsck source manifest entry: ${source}")
  endif()
  if(NOT EXISTS "${NEXT_FSCK_SOURCE_DIR}/${source}")
    message(FATAL_ERROR "Missing original fsck source: ${NEXT_FSCK_SOURCE_DIR}/${source}")
  endif()
  list(APPEND NEXT_FSCK_SOURCES "${NEXT_FSCK_SOURCE_DIR}/${source}")
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_FSCK_MAKEFILE}" "${NEXT_FSCK_SOURCE_MANIFEST}"
  "${NEXT_FSCK_SOURCE_DIR}/fsck.h"
  ${NEXT_FSCK_SOURCES})

add_library(next_fsck_objects OBJECT EXCLUDE_FROM_ALL ${NEXT_FSCK_SOURCES})
target_include_directories(next_fsck_objects PRIVATE "${NEXT_FSCK_SOURCE_DIR}")
target_compile_definitions(next_fsck_objects PRIVATE
  NeXT_MOD FASTLINK __STRICT_BSD__)
target_link_libraries(next_fsck_objects PRIVATE next_original_policy)

# cmds-42/fsck was built with the matching NeXT Mach BSD headers. In
# particular, its one-argument btodb call does not match the later SDK macro.
set(NEXT_FSCK_BSD_HEADERS "" CACHE PATH
  "Read-only original BSD header root containing sys/param.h and ufs/fs.h")
if(NEXT_FSCK_BSD_HEADERS)
  if(NOT IS_DIRECTORY "${NEXT_FSCK_BSD_HEADERS}")
    message(FATAL_ERROR "NEXT_FSCK_BSD_HEADERS must name an existing directory")
  endif()
  file(REAL_PATH "${NEXT_FSCK_BSD_HEADERS}" NEXT_FSCK_BSD_HEADERS_REAL)
  foreach(header sys/param.h ufs/fs.h)
    if(NOT EXISTS "${NEXT_FSCK_BSD_HEADERS_REAL}/${header}" OR
       IS_DIRECTORY "${NEXT_FSCK_BSD_HEADERS_REAL}/${header}")
      message(FATAL_ERROR
        "NEXT_FSCK_BSD_HEADERS must contain ${header}: ${NEXT_FSCK_BSD_HEADERS_REAL}")
    endif()
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
      "${NEXT_FSCK_BSD_HEADERS_REAL}/${header}")
  endforeach()
  cmake_path(IS_PREFIX next_output "${NEXT_FSCK_BSD_HEADERS_REAL}"
    NORMALIZE fsck_output_contains_bsd_headers)
  cmake_path(IS_PREFIX NEXT_FSCK_BSD_HEADERS_REAL "${next_output}"
    NORMALIZE fsck_bsd_headers_contain_output)
  if(fsck_output_contains_bsd_headers OR fsck_bsd_headers_contain_output)
    message(FATAL_ERROR
      "Build directory must not overlap read-only NEXT_FSCK_BSD_HEADERS")
  endif()
  # This include root is scoped to the fsck objects. Keep the version source,
  # utilities, and other original consumers on their configured SDK headers.
  target_include_directories(next_fsck_objects BEFORE PRIVATE
    "${NEXT_FSCK_BSD_HEADERS_REAL}")
endif()
add_custom_target(nextstep-original-fsck-objects)
add_dependencies(nextstep-original-fsck-objects next_fsck_objects)

# The Makefile's vers.c is generated on the original NeXT host by
# vers_string -c fsck. Keep that executable input optional so object-only
# source validation never invents or substitutes version metadata.
set(NEXT_FSCK_VERSION_DIR "" CACHE PATH
  "Directory containing verified original vers.c and receipt.json")
if(NEXT_FSCK_VERSION_DIR)
  if(NOT IS_DIRECTORY "${NEXT_FSCK_VERSION_DIR}")
    message(FATAL_ERROR "NEXT_FSCK_VERSION_DIR must name a directory")
  endif()
  file(REAL_PATH "${NEXT_FSCK_VERSION_DIR}" NEXT_FSCK_VERSION_DIR_REAL)
  set(NEXT_FSCK_VERSION_SOURCE "${NEXT_FSCK_VERSION_DIR_REAL}/vers.c")
  set(NEXT_FSCK_VERSION_RECEIPT "${NEXT_FSCK_VERSION_DIR_REAL}/receipt.json")
  set(NEXT_FSCK_VERSION_GENERATOR
    "${NEXT_SOURCE_ROOT}/sgcmds-18/usr.bin/vers_string/vers_string.csh")
  foreach(input NEXT_FSCK_VERSION_SOURCE NEXT_FSCK_VERSION_RECEIPT
      NEXT_FSCK_VERSION_GENERATOR)
    if(NOT EXISTS "${${input}}" OR IS_DIRECTORY "${${input}}")
      message(FATAL_ERROR "Missing fsck version input ${${input}}")
    endif()
  endforeach()

  file(READ "${NEXT_FSCK_VERSION_RECEIPT}" next_fsck_version_receipt)
  string(JSON next_fsck_receipt_source_sha ERROR_VARIABLE next_fsck_json_error
    GET "${next_fsck_version_receipt}" vers_c_sha256)
  if(next_fsck_json_error)
    message(FATAL_ERROR "Invalid fsck version receipt: missing vers_c_sha256")
  endif()
  string(JSON next_fsck_receipt_generator_sha ERROR_VARIABLE next_fsck_json_error
    GET "${next_fsck_version_receipt}" generator_sha256)
  if(next_fsck_json_error)
    message(FATAL_ERROR "Invalid fsck version receipt: missing generator_sha256")
  endif()
  string(JSON next_fsck_receipt_command ERROR_VARIABLE next_fsck_json_error
    GET "${next_fsck_version_receipt}" generator_command)
  if(next_fsck_json_error)
    message(FATAL_ERROR "Invalid fsck version receipt: missing generator_command")
  endif()
  string(JSON next_fsck_receipt_status ERROR_VARIABLE next_fsck_json_error
    GET "${next_fsck_version_receipt}" generator_status)
  if(next_fsck_json_error)
    message(FATAL_ERROR "Invalid fsck version receipt: missing generator_status")
  endif()
  file(SHA256 "${NEXT_FSCK_VERSION_SOURCE}" next_fsck_source_sha)
  file(SHA256 "${NEXT_FSCK_VERSION_GENERATOR}" next_fsck_generator_sha)
  if(NOT next_fsck_receipt_source_sha STREQUAL next_fsck_source_sha)
    message(FATAL_ERROR "fsck vers.c does not match its receipt")
  endif()
  if(NOT next_fsck_receipt_generator_sha STREQUAL next_fsck_generator_sha)
    message(FATAL_ERROR "Original vers_string script does not match the receipt")
  endif()
  if(NOT next_fsck_receipt_command STREQUAL "vers_string -c fsck")
    message(FATAL_ERROR "fsck version receipt must record 'vers_string -c fsck'")
  endif()
  if(NOT next_fsck_receipt_status STREQUAL "0")
    message(FATAL_ERROR "Original fsck version generation did not succeed")
  endif()
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
    "${NEXT_FSCK_VERSION_SOURCE}" "${NEXT_FSCK_VERSION_RECEIPT}"
    "${NEXT_FSCK_VERSION_GENERATOR}")

  add_executable(next_fsck EXCLUDE_FROM_ALL "${NEXT_FSCK_VERSION_SOURCE}")
  target_link_libraries(next_fsck PRIVATE next_fsck_objects
    next_original_policy "${NEXT_SYSROOT}/usr/lib/libsys_s.a")
  set_target_properties(next_fsck PROPERTIES OUTPUT_NAME fsck)
  set_property(TARGET next_fsck APPEND PROPERTY LINK_DEPENDS
    "${NEXT_FSCK_VERSION_RECEIPT}" "${NEXT_FSCK_VERSION_GENERATOR}"
    "${NEXT_SYSROOT}/usr/lib/crt0.o" "${NEXT_SYSROOT}/usr/lib/libsys_s.a")
  add_custom_command(TARGET next_fsck POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      --allow-fvmlib "$<TARGET_FILE:next_fsck>"
    VERBATIM)
  add_custom_target(nextstep-original-fsck)
  add_dependencies(nextstep-original-fsck next_fsck)
endif()
