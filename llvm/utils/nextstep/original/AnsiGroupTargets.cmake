# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Maintained build targets for the original ANSI CFILES; the opt-in repair
# profile can select only its hash-verified staged atexit.c input.
option(NEXT_ENABLE_ORIGINAL_LIBC_ANSI_GROUP
  "Expose the original libc ANSI CFILES as an object group" OFF)
include("${CMAKE_CURRENT_LIST_DIR}/LibcSourceRepairProfile.cmake")
if(NOT NEXT_ENABLE_ORIGINAL_LIBC_ANSI_GROUP)
  return()
endif()

if(NOT TARGET next_original_common_policy OR
   NOT TARGET next_original_soft_float_policy)
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_ANSI_GROUP requires the original common and soft-float policies")
endif()
if(NOT NEXT_LIBC_MACH_KERNEL_ROOT OR
   NOT IS_DIRECTORY "${NEXT_LIBC_MACH_KERNEL_ROOT}")
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_ANSI_GROUP requires matching kernel headers via NEXT_LIBC_MACH_KERNEL_ROOT")
endif()
file(REAL_PATH "${NEXT_LIBC_MACH_KERNEL_ROOT}" next_libc_ansi_kernel_root)

set(NEXT_LIBC_ANSI_SOURCE_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libc-ansi-source-manifest.txt")
set(NEXT_LIBC_ANSI_SOURCE_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-ansi-source-identity.rb")
set(NEXT_LIBC_ANSI_SOURCE_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-ansi-source-identity.rb")
foreach(input NEXT_LIBC_ANSI_SOURCE_MANIFEST NEXT_LIBC_ANSI_SOURCE_CHECKER
    NEXT_LIBC_ANSI_SOURCE_TEST)
  if(NOT EXISTS "${${input}}" OR IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "Missing original ANSI input ${input}: ${${input}}")
  endif()
endforeach()

set(next_libc_ansi_check_args
  --source-root "${NEXT_SOURCE_ROOT}"
  --kernel-root "${next_libc_ansi_kernel_root}"
  --manifest "${NEXT_LIBC_ANSI_SOURCE_MANIFEST}")
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_ANSI_SOURCE_CHECKER}"
    ${next_libc_ansi_check_args}
  RESULT_VARIABLE next_libc_ansi_identity_status
  OUTPUT_VARIABLE next_libc_ansi_identity_output
  ERROR_VARIABLE next_libc_ansi_identity_error)
if(NOT next_libc_ansi_identity_status EQUAL 0)
  message(FATAL_ERROR
    "Original ANSI source identity check failed:\n${next_libc_ansi_identity_output}${next_libc_ansi_identity_error}")
endif()

file(STRINGS "${NEXT_LIBC_ANSI_SOURCE_MANIFEST}"
  next_libc_ansi_manifest_lines)
set(next_libc_ansi_sources)
set(next_libc_ansi_source_inputs)
foreach(line IN LISTS next_libc_ansi_manifest_lines)
  if(line STREQUAL "" OR line MATCHES "^#")
    continue()
  endif()
  string(REPLACE "|" ";" fields "${line}")
  list(GET fields 0 kind)
  list(GET fields 1 relative_path)
  if(kind STREQUAL "kernel")
    list(APPEND next_libc_ansi_source_inputs
      "${next_libc_ansi_kernel_root}/${relative_path}")
  else()
    list(APPEND next_libc_ansi_source_inputs
      "${NEXT_SOURCE_ROOT}/${relative_path}")
    if(kind STREQUAL "cfile")
      list(APPEND next_libc_ansi_sources
        "${NEXT_SOURCE_ROOT}/${relative_path}")
    endif()
  endif()
endforeach()
list(LENGTH next_libc_ansi_sources next_libc_ansi_source_count)
if(NOT next_libc_ansi_source_count EQUAL 42)
  message(FATAL_ERROR
    "Original ANSI source manifest must contain exactly 42 CFILES")
endif()

set(next_libc_ansi_base_sources)
set(next_libc_ansi_localeconv_source "")
set(next_libc_ansi_strftime_source "")
set(next_libc_ansi_pre_localeconv_sources)
set(next_libc_ansi_between_localeconv_strftime_sources)
set(next_libc_ansi_post_strftime_sources)
set(next_libc_ansi_order_segment pre_localeconv)
foreach(source IN LISTS next_libc_ansi_sources)
  get_filename_component(name "${source}" NAME)
  set(build_source "${source}")
  if(NEXT_ENABLE_APPROVED_LIBC_SOURCE_REPAIRS AND
     source STREQUAL "${NEXT_SOURCE_ROOT}/libc-34.1/libc/ansi/atexit.c")
    set(build_source "${NEXT_APPROVED_LIBC_REPAIR_ATEXIT_SOURCE}")
  endif()
  if(name STREQUAL "localeconv.c")
    set(next_libc_ansi_localeconv_source "${source}")
    set(next_libc_ansi_order_segment between_localeconv_strftime)
  elseif(name STREQUAL "strftime.c")
    set(next_libc_ansi_strftime_source "${source}")
    set(next_libc_ansi_order_segment post_strftime)
  else()
    list(APPEND next_libc_ansi_base_sources "${build_source}")
    list(APPEND next_libc_ansi_${next_libc_ansi_order_segment}_sources
      "${build_source}")
  endif()
endforeach()
list(LENGTH next_libc_ansi_base_sources next_libc_ansi_base_count)
if(NOT next_libc_ansi_base_count EQUAL 40 OR
   NOT next_libc_ansi_localeconv_source OR
   NOT next_libc_ansi_strftime_source)
  message(FATAL_ERROR
    "Original ANSI manifest must contain 40 base sources plus localeconv.c and strftime.c")
endif()

set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_SOURCE_DIR}/AnsiGroupTargets.cmake"
  "${NEXT_LIBC_ANSI_SOURCE_CHECKER}"
  "${NEXT_LIBC_ANSI_SOURCE_TEST}"
  "${NEXT_LIBC_ANSI_SOURCE_MANIFEST}"
  ${next_libc_ansi_source_inputs})

add_custom_target(nextstep-original-libc-ansi-source-identity
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_ANSI_SOURCE_CHECKER}"
    ${next_libc_ansi_check_args}
  DEPENDS "${NEXT_LIBC_ANSI_SOURCE_CHECKER}"
    "${NEXT_LIBC_ANSI_SOURCE_MANIFEST}"
  VERBATIM)

set(next_libc_ansi_include_dirs
  "${NEXT_SOURCE_ROOT}/libc-34.1/usr.include"
  "${NEXT_SOURCE_ROOT}/cc-31.1/include"
  "${NEXT_SYSROOT}/usr/include"
  "${NEXT_SYSROOT}/usr/include/ansi"
  "${NEXT_SYSROOT}/usr/include/bsd"
  "${NEXT_SYSROOT}/usr/include/defaults")
foreach(include_dir IN LISTS next_libc_ansi_include_dirs)
  if(NOT IS_DIRECTORY "${include_dir}")
    message(FATAL_ERROR "Missing original ANSI include directory: ${include_dir}")
  endif()
endforeach()

add_library(next_original_libc_ansi_base OBJECT EXCLUDE_FROM_ALL
  ${next_libc_ansi_base_sources})
add_library(next_original_libc_ansi_localeconv OBJECT EXCLUDE_FROM_ALL
  "${next_libc_ansi_localeconv_source}")
add_library(next_original_libc_ansi_strftime OBJECT EXCLUDE_FROM_ALL
  "${next_libc_ansi_strftime_source}")
foreach(target IN ITEMS next_original_libc_ansi_base
    next_original_libc_ansi_localeconv next_original_libc_ansi_strftime)
  target_include_directories(${target} PRIVATE ${next_libc_ansi_include_dirs})
  target_link_libraries(${target} PRIVATE
    next_original_common_policy next_original_soft_float_policy)
  add_dependencies(${target}
    nextstep-original-libc-ansi-source-identity)
  if(NEXT_ENABLE_APPROVED_LIBC_SOURCE_REPAIRS)
    add_dependencies(${target}
      nextstep-approved-libc-source-repairs-identity)
  endif()
endforeach()
target_compile_options(next_original_libc_ansi_localeconv PRIVATE
  -fnext-pointer-target-qualifier-compat
  -idirafter "${next_libc_ansi_kernel_root}")
target_compile_options(next_original_libc_ansi_strftime PRIVATE
  -fgnu-static-redecl -fnext-pointer-target-qualifier-compat)

add_custom_target(nextstep-original-libc-ansi-group
  DEPENDS next_original_libc_ansi_base
    next_original_libc_ansi_localeconv next_original_libc_ansi_strftime)
add_custom_target(nextstep-test-original-libc-ansi-group
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_ANSI_SOURCE_TEST}"
    ${next_libc_ansi_check_args}
  DEPENDS "${NEXT_LIBC_ANSI_SOURCE_CHECKER}"
    "${NEXT_LIBC_ANSI_SOURCE_TEST}"
    "${NEXT_LIBC_ANSI_SOURCE_MANIFEST}"
  VERBATIM)

file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/libc-ansi-group")
foreach(segment IN ITEMS pre_localeconv between_localeconv_strftime
    post_strftime)
  set(stems)
  foreach(source IN LISTS next_libc_ansi_${segment}_sources)
    get_filename_component(stem "${source}" NAME_WE)
    list(APPEND stems "${stem}")
  endforeach()
  string(JOIN "|" next_libc_ansi_${segment}_object_stems ${stems})
  set(next_libc_ansi_${segment}_filter
    "^.*[/](${next_libc_ansi_${segment}_object_stems})[.]c[.].*$")
endforeach()
set(next_libc_ansi_objects_json [=[
{
  "object_paths": [
    "$<JOIN:$<FILTER:$<TARGET_OBJECTS:next_original_libc_ansi_base>,INCLUDE,@next_libc_ansi_pre_localeconv_filter@>,",">",
    "$<TARGET_OBJECTS:next_original_libc_ansi_localeconv>",
    "$<JOIN:$<FILTER:$<TARGET_OBJECTS:next_original_libc_ansi_base>,INCLUDE,@next_libc_ansi_between_localeconv_strftime_filter@>,",">",
    "$<TARGET_OBJECTS:next_original_libc_ansi_strftime>",
    "$<JOIN:$<FILTER:$<TARGET_OBJECTS:next_original_libc_ansi_base>,INCLUDE,@next_libc_ansi_post_strftime_filter@>,",">"
  ]
}
]=])
string(CONFIGURE "${next_libc_ansi_objects_json}"
  next_libc_ansi_objects_json @ONLY)
file(GENERATE
  OUTPUT "${CMAKE_BINARY_DIR}/libc-ansi-group/objects.json"
  CONTENT "${next_libc_ansi_objects_json}")

if(NEXT_ENABLE_APPROVED_LIBC_SOURCE_REPAIRS)
  message(STATUS
    "Configuring original libc ANSI source group: 42 CFILES; approved atexit repair staged as an object input")
else()
  message(STATUS
    "Configuring original libc ANSI source group: 42 CFILES (40 base, localeconv, strftime); original source objects only")
endif()
