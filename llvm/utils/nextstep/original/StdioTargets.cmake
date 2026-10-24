# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Optional original libc stdio source groups; these are not a complete libc.
option(NEXT_ENABLE_ORIGINAL_LIBC_STDIO
  "Build the original libc stdio and next/stdio archives" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_LIBC_STDIO)
  return()
endif()

if(NOT TARGET nextstep-original-libc-mach-mig-identity)
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_STDIO requires qualified original MIG inputs")
endif()
if(NOT TARGET next_original_policy)
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_STDIO requires next_original_policy")
endif()

set(NEXT_LIBC_STDIO_SOURCE_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libc-stdio-source-manifest.txt")
set(NEXT_LIBC_STDIO_GROUP_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-stdio-groups.rb")
set(NEXT_LIBC_STDIO_GROUP_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-stdio-groups.rb")
foreach(input NEXT_LIBC_STDIO_SOURCE_MANIFEST NEXT_LIBC_STDIO_GROUP_CHECKER
    NEXT_LIBC_STDIO_GROUP_TEST)
  if(NOT EXISTS "${${input}}" OR IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "Missing original stdio input ${input}: ${${input}}")
  endif()
endforeach()

set(next_libc_stdio_root "${NEXT_SOURCE_ROOT}/libc-34.1/libc")
set(next_libc_stdio_makefiles
  "${next_libc_stdio_root}/stdio/Makefile"
  "${next_libc_stdio_root}/next/stdio/Makefile")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${next_libc_stdio_makefiles}
  "${NEXT_LIBC_STDIO_SOURCE_MANIFEST}"
  "${NEXT_LIBC_STDIO_GROUP_CHECKER}"
  "${NEXT_LIBC_STDIO_GROUP_TEST}")

set(next_libc_stdio_check_args
  --source-root "${NEXT_SOURCE_ROOT}"
  --manifest "${NEXT_LIBC_STDIO_SOURCE_MANIFEST}")
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_STDIO_GROUP_CHECKER}"
    ${next_libc_stdio_check_args}
  COMMAND_ERROR_IS_FATAL ANY)
add_custom_target(nextstep-original-libc-stdio-source-identity
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_STDIO_GROUP_CHECKER}"
    ${next_libc_stdio_check_args}
  DEPENDS "${NEXT_LIBC_STDIO_GROUP_CHECKER}"
    "${NEXT_LIBC_STDIO_SOURCE_MANIFEST}" ${next_libc_stdio_makefiles}
  VERBATIM)
add_dependencies(nextstep-original-libc-stdio-source-identity
  nextstep-original-libc-mach-mig-identity)

set(next_libc_stdio_sources)
set(next_libc_next_stdio_sources)
file(STRINGS "${NEXT_LIBC_STDIO_SOURCE_MANIFEST}"
  next_libc_stdio_manifest_lines)
foreach(line IN LISTS next_libc_stdio_manifest_lines)
  if(line STREQUAL "" OR line MATCHES "^#")
    continue()
  endif()
  string(REGEX MATCH "^([^ \t]+)[ \t]+([0-9a-f]+)$" matched "${line}")
  if(NOT matched OR NOT CMAKE_MATCH_1 OR NOT CMAKE_MATCH_2)
    message(FATAL_ERROR "Malformed original stdio manifest row: ${line}")
  endif()
  string(LENGTH "${CMAKE_MATCH_2}" hash_length)
  if(NOT hash_length EQUAL 64)
    message(FATAL_ERROR "Malformed original stdio SHA-256: ${line}")
  endif()
  set(relative_source "${CMAKE_MATCH_1}")
  set(source "${next_libc_stdio_root}/${relative_source}")
  if(NOT EXISTS "${source}" OR IS_DIRECTORY "${source}")
    message(FATAL_ERROR "Missing original stdio source: ${source}")
  endif()
  if(relative_source MATCHES "^stdio/")
    list(APPEND next_libc_stdio_sources "${source}")
  elseif(relative_source MATCHES "^next/stdio/")
    list(APPEND next_libc_next_stdio_sources "${source}")
  else()
    message(FATAL_ERROR "Unexpected original stdio group path: ${relative_source}")
  endif()
endforeach()
list(LENGTH next_libc_stdio_sources next_libc_stdio_count)
list(LENGTH next_libc_next_stdio_sources next_libc_next_stdio_count)
if(NOT next_libc_stdio_count EQUAL 38 OR NOT next_libc_next_stdio_count EQUAL 1)
  message(FATAL_ERROR
    "Original stdio manifest must contain exactly 38 stdio C files and 1 next/stdio C file")
endif()

set(next_libc_stdio_includes
  "${NEXT_SOURCE_ROOT}/libc-34.1/libc"
  "${NEXT_SOURCE_ROOT}/libc-34.1/usr.include"
  "${NEXT_LIBC_MACH_KERNEL_ROOT}"
  "${NEXT_LIBC_MACH_MIG_DIR}"
  "${NEXT_LIBC_MACH_RELEASE_DIR}"
  "${NEXT_SYSROOT}/usr/include/ansi"
  "${NEXT_SYSROOT}/usr/include/bsd")
foreach(include_dir IN LISTS next_libc_stdio_includes)
  if(NOT IS_DIRECTORY "${include_dir}")
    message(FATAL_ERROR "Missing original stdio include directory: ${include_dir}")
  endif()
endforeach()

add_library(next_original_libc_stdio_group STATIC EXCLUDE_FROM_ALL
  ${next_libc_stdio_sources})
set_target_properties(next_original_libc_stdio_group PROPERTIES
  OUTPUT_NAME next-original-libc-stdio-group)
target_include_directories(next_original_libc_stdio_group PRIVATE
  ${next_libc_stdio_includes})
target_compile_definitions(next_original_libc_stdio_group PRIVATE EXPORT_BOOLEAN)
target_compile_options(next_original_libc_stdio_group PRIVATE
  -fnext-pointer-target-qualifier-compat)
target_link_libraries(next_original_libc_stdio_group PRIVATE next_original_policy)
add_dependencies(next_original_libc_stdio_group
  nextstep-original-libc-stdio-source-identity)

set(next_libc_fread "${next_libc_stdio_root}/stdio/fread.c")
set(next_libc_fwrite "${next_libc_stdio_root}/stdio/fwrite.c")
set_source_files_properties(${next_libc_fread} ${next_libc_fwrite}
  PROPERTIES COMPILE_OPTIONS -fgnu-lvalue-casts)

add_library(next_original_libc_next_stdio_machine STATIC EXCLUDE_FROM_ALL
  ${next_libc_next_stdio_sources})
set_target_properties(next_original_libc_next_stdio_machine PROPERTIES
  OUTPUT_NAME next-original-libc-next-stdio-machine)
target_include_directories(next_original_libc_next_stdio_machine PRIVATE
  ${next_libc_stdio_includes})
target_compile_definitions(next_original_libc_next_stdio_machine PRIVATE
  EXPORT_BOOLEAN)
target_compile_options(next_original_libc_next_stdio_machine PRIVATE
  -fnext-pointer-target-qualifier-compat)
target_link_libraries(next_original_libc_next_stdio_machine PRIVATE
  next_original_policy)
add_dependencies(next_original_libc_next_stdio_machine
  nextstep-original-libc-stdio-source-identity)

add_custom_target(nextstep-original-libc-stdio-group
  DEPENDS next_original_libc_stdio_group)
add_custom_target(nextstep-original-libc-next-stdio-machine
  DEPENDS next_original_libc_next_stdio_machine)
add_custom_target(nextstep-original-libc-stdio-groups
  DEPENDS nextstep-original-libc-stdio-group
    nextstep-original-libc-next-stdio-machine)
add_custom_target(nextstep-test-original-libc-stdio-groups
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_STDIO_GROUP_TEST}"
  DEPENDS "${NEXT_LIBC_STDIO_GROUP_CHECKER}"
    "${NEXT_LIBC_STDIO_GROUP_TEST}"
  VERBATIM)

message(STATUS
  "Configuring original stdio groups: libc/stdio (38 CFILES) and libc/next/stdio (1 CFILE); no complete-libc claim")
