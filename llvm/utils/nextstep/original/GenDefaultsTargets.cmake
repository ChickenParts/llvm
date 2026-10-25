# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Compile-only closure of fourteen unchanged original libc/gen providers.
option(NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_GEN
  "Build the selected original libc gen default providers" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_GEN)
  return()
endif()

if(NOT NEXT_SOURCE_ROOT OR NOT IS_DIRECTORY "${NEXT_SOURCE_ROOT}")
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_GEN requires the original NEXT_SOURCE_ROOT")
endif()
if(NOT NEXT_LIBC_MACH_KERNEL_ROOT OR
   NOT IS_DIRECTORY "${NEXT_LIBC_MACH_KERNEL_ROOT}")
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_GEN requires matching kernel headers via NEXT_LIBC_MACH_KERNEL_ROOT")
endif()
if(NOT NEXT_SYSROOT OR NOT IS_DIRECTORY "${NEXT_SYSROOT}")
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_GEN requires the matching NeXTSTEP SDK via NEXT_SYSROOT")
endif()
foreach(input NEXT_LIBC_MACH_MIG_DIR NEXT_LIBC_MACH_MIG_RECEIPT
    NEXT_LIBC_MACH_RELEASE_DIR)
  if(NOT EXISTS "${${input}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_GEN requires qualified original input ${input}")
  endif()
endforeach()
if(NOT IS_DIRECTORY "${NEXT_LIBC_MACH_MIG_DIR}" OR
   IS_DIRECTORY "${NEXT_LIBC_MACH_MIG_RECEIPT}" OR
   NOT IS_DIRECTORY "${NEXT_LIBC_MACH_RELEASE_DIR}")
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_GEN requires a MIG output directory, receipt file, and release-header directory")
endif()
if(NOT NEXT_TOOLCHAIN OR NOT IS_DIRECTORY "${NEXT_TOOLCHAIN}")
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_GEN requires the maintained NEXT_TOOLCHAIN")
endif()
if(NOT TARGET next_original_common_policy OR
   NOT TARGET next_original_soft_float_policy)
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_GEN requires the original common and soft-float policies")
endif()

set(NEXT_LIBC_DEFAULTS_GEN_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm"
  CACHE FILEPATH "Native symbol inspector for original libc gen providers")
foreach(tool NEXT_CLANG NEXT_LIBC_DEFAULTS_GEN_NM NEXT_RUBY)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR
      "Missing original libc gen provider tool ${tool}: ${${tool}}")
  endif()
endforeach()

file(REAL_PATH "${NEXT_SOURCE_ROOT}" next_defaults_gen_source_root)
file(REAL_PATH "${NEXT_LIBC_MACH_KERNEL_ROOT}"
  next_defaults_gen_kernel_root)
file(REAL_PATH "${NEXT_SYSROOT}" next_defaults_gen_sdk_root)
file(REAL_PATH "${NEXT_TOOLCHAIN}" next_defaults_gen_toolchain_root)
file(REAL_PATH "${NEXT_LIBC_MACH_MIG_DIR}" next_defaults_gen_mig_root)
file(REAL_PATH "${NEXT_LIBC_MACH_RELEASE_DIR}" next_defaults_gen_release_root)
file(REAL_PATH "${NEXT_LIBC_MACH_MIG_RECEIPT}" next_defaults_gen_mig_receipt)
file(REAL_PATH "${CMAKE_BINARY_DIR}" next_defaults_gen_output_root)
foreach(input next_defaults_gen_source_root next_defaults_gen_kernel_root
    next_defaults_gen_sdk_root next_defaults_gen_toolchain_root
    next_defaults_gen_mig_root next_defaults_gen_release_root)
  cmake_path(IS_PREFIX ${input} "${next_defaults_gen_output_root}"
    NORMALIZE output_inside_gen_input)
  cmake_path(IS_PREFIX next_defaults_gen_output_root "${${input}}"
    NORMALIZE gen_input_inside_output)
  if(output_inside_gen_input OR gen_input_inside_output)
    message(FATAL_ERROR
      "Original libc gen build directory overlaps ${${input}}")
  endif()
endforeach()
cmake_path(IS_PREFIX next_defaults_gen_output_root
  "${next_defaults_gen_mig_receipt}" NORMALIZE output_contains_gen_receipt)
if(output_contains_gen_receipt)
  message(FATAL_ERROR
    "Original libc gen build directory overlaps NEXT_LIBC_MACH_MIG_RECEIPT: ${next_defaults_gen_mig_receipt}")
endif()
foreach(tool NEXT_CLANG NEXT_LIBC_DEFAULTS_GEN_NM NEXT_RUBY)
  file(REAL_PATH "${${tool}}" ${tool}_REAL)
  cmake_path(IS_PREFIX next_defaults_gen_output_root
    "${${tool}_REAL}" NORMALIZE output_contains_gen_tool)
  if(output_contains_gen_tool)
    message(FATAL_ERROR
      "Original libc gen build directory overlaps ${tool}: ${${tool}_REAL}")
  endif()
endforeach()

set(next_defaults_gen_manifest
  "${CMAKE_CURRENT_LIST_DIR}/libc-defaults-gen-manifest.txt")
set(next_defaults_gen_checker
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-defaults-gen.rb")
set(next_defaults_gen_test
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-defaults-gen.rb")
set(next_defaults_gen_output_validator
  "${CMAKE_CURRENT_LIST_DIR}/validate-provider-outputs.rb")
set(next_defaults_gen_mig_checker
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-mach-mig.rb")
foreach(input "${CMAKE_CURRENT_LIST_FILE}" "${next_defaults_gen_manifest}"
    "${next_defaults_gen_checker}" "${next_defaults_gen_test}"
    "${next_defaults_gen_mig_checker}" "${next_defaults_gen_output_validator}")
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing original libc gen input: ${input}")
  endif()
endforeach()

set(next_defaults_gen_mig_check_args
  "${next_defaults_gen_mig_root}"
  "${next_defaults_gen_mig_receipt}"
  "${next_defaults_gen_source_root}"
  "${next_defaults_gen_kernel_root}"
  "${next_defaults_gen_release_root}")
execute_process(
  COMMAND "${NEXT_RUBY}" "${next_defaults_gen_mig_checker}"
    ${next_defaults_gen_mig_check_args}
  RESULT_VARIABLE next_defaults_gen_mig_configure_status
  OUTPUT_VARIABLE next_defaults_gen_mig_configure_output
  ERROR_VARIABLE next_defaults_gen_mig_configure_error)
if(NOT next_defaults_gen_mig_configure_status EQUAL 0)
  message(FATAL_ERROR
    "Original libc gen MIG input identity check failed:\n${next_defaults_gen_mig_configure_output}${next_defaults_gen_mig_configure_error}")
endif()

set(next_defaults_gen_check_args
  --source-root "${next_defaults_gen_source_root}"
  --kernel-root "${next_defaults_gen_kernel_root}"
  --sdk-root "${next_defaults_gen_sdk_root}"
  --mig-root "${next_defaults_gen_mig_root}"
  --manifest "${next_defaults_gen_manifest}")
execute_process(
  COMMAND "${NEXT_RUBY}" "${next_defaults_gen_checker}"
    ${next_defaults_gen_check_args}
  RESULT_VARIABLE next_defaults_gen_configure_status
  OUTPUT_VARIABLE next_defaults_gen_configure_output
  ERROR_VARIABLE next_defaults_gen_configure_error)
if(NOT next_defaults_gen_configure_status EQUAL 0)
  message(FATAL_ERROR
    "Original libc gen source identity check failed:\n${next_defaults_gen_configure_output}${next_defaults_gen_configure_error}")
endif()

file(STRINGS "${next_defaults_gen_manifest}" next_defaults_gen_manifest_lines)
set(next_defaults_gen_sources)
set(next_defaults_gen_identity_inputs)
foreach(line IN LISTS next_defaults_gen_manifest_lines)
  if(line STREQUAL "" OR line MATCHES "^#")
    continue()
  endif()
  string(REPLACE "|" ";" fields "${line}")
  list(GET fields 0 kind)
  list(GET fields 1 root_name)
  list(GET fields 2 relative_path)
  if(root_name STREQUAL "source")
    set(root "${next_defaults_gen_source_root}")
  elseif(root_name STREQUAL "kernel")
    set(root "${next_defaults_gen_kernel_root}")
  elseif(root_name STREQUAL "sdk")
    set(root "${next_defaults_gen_sdk_root}")
  else()
    set(root "${next_defaults_gen_mig_root}")
  endif()
  if(kind STREQUAL "source")
    list(APPEND next_defaults_gen_sources "${root}/${relative_path}")
  elseif(kind STREQUAL "makefile" OR kind STREQUAL "header")
    list(APPEND next_defaults_gen_identity_inputs "${root}/${relative_path}")
  endif()
endforeach()
list(LENGTH next_defaults_gen_sources next_defaults_gen_source_count)
if(NOT next_defaults_gen_source_count EQUAL 14)
  message(FATAL_ERROR
    "Original libc gen manifest must select exactly fourteen CFILES")
endif()

set(next_defaults_gen_include_dirs
  "${next_defaults_gen_source_root}/libc-34.1/libc"
  "${next_defaults_gen_source_root}/libc-34.1/usr.include"
  "${next_defaults_gen_kernel_root}"
  "${next_defaults_gen_sdk_root}/usr/include"
  "${next_defaults_gen_sdk_root}/usr/include/ansi"
  "${next_defaults_gen_sdk_root}/usr/include/bsd"
  "${next_defaults_gen_sdk_root}/usr/include/defaults")
foreach(include_dir IN LISTS next_defaults_gen_include_dirs)
  if(NOT IS_DIRECTORY "${include_dir}")
    message(FATAL_ERROR
      "Missing original libc gen include directory: ${include_dir}")
  endif()
endforeach()

set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_LIST_FILE}"
  "${next_defaults_gen_checker}"
  "${next_defaults_gen_test}"
  "${next_defaults_gen_mig_checker}"
  "${next_defaults_gen_manifest}"
  "${next_defaults_gen_mig_receipt}"
  "${next_defaults_gen_output_validator}"
  "${NEXT_CLANG}" "${NEXT_LIBC_DEFAULTS_GEN_NM}" "${NEXT_RUBY}"
  ${next_defaults_gen_sources} ${next_defaults_gen_identity_inputs})

add_custom_target(nextstep-original-libc-defaults-gen-source-identity
  COMMAND "${NEXT_RUBY}" "${next_defaults_gen_checker}"
    ${next_defaults_gen_check_args}
  DEPENDS "${next_defaults_gen_checker}" "${next_defaults_gen_manifest}"
    ${next_defaults_gen_sources} ${next_defaults_gen_identity_inputs}
  VERBATIM)
add_custom_target(nextstep-original-libc-defaults-gen-mig-identity
  COMMAND "${NEXT_RUBY}" "${next_defaults_gen_mig_checker}"
    ${next_defaults_gen_mig_check_args}
  DEPENDS "${next_defaults_gen_mig_checker}"
    "${next_defaults_gen_mig_receipt}"
    "${next_defaults_gen_mig_root}/mach_interface.h"
    "${next_defaults_gen_mig_root}/mach_host.h"
  VERBATIM)
add_dependencies(nextstep-original-libc-defaults-gen-source-identity
  nextstep-original-libc-defaults-gen-mig-identity)

add_library(next_original_libc_defaults_gen OBJECT EXCLUDE_FROM_ALL
  ${next_defaults_gen_sources})
target_include_directories(next_original_libc_defaults_gen PRIVATE
  ${next_defaults_gen_include_dirs})
target_link_libraries(next_original_libc_defaults_gen PRIVATE
  next_original_common_policy next_original_soft_float_policy)
# The original STD recipe requests -O -g. The shared policy supplies the
# explicitly selected -O0/-O1 profile, while this keeps the original debug info.
target_compile_options(next_original_libc_defaults_gen PRIVATE -g)
# syslog.c's original mutable format parameter differs from the const-qualified
# parameter in the matching mk-108 public prototype. Use the existing explicit
# pointer-target qualifier mode for this source only.
set_source_files_properties(
  "${next_defaults_gen_source_root}/libc-34.1/libc/gen/syslog.c"
  PROPERTIES COMPILE_OPTIONS -fnext-pointer-target-qualifier-compat)
# getenv.c's original file-scope nvmatch declaration precedes a static
# definition; retain the legacy declaration mode only for that translation unit.
set_source_files_properties(
  "${next_defaults_gen_source_root}/libc-34.1/libc/gen/getenv.c"
  PROPERTIES COMPILE_OPTIONS -fgnu-static-redecl)
# closedir.c includes the original headers whose abort declarations differ only
# by the historical volatile-void result qualifier.
set_source_files_properties(
  "${next_defaults_gen_source_root}/libc-34.1/libc/gen/closedir.c"
  PROPERTIES COMPILE_OPTIONS -fnext-pointer-target-qualifier-compat)
set_property(SOURCE
  "${next_defaults_gen_source_root}/libc-34.1/libc/gen/sleep.c"
  APPEND PROPERTY INCLUDE_DIRECTORIES "${next_defaults_gen_mig_root}")
add_dependencies(next_original_libc_defaults_gen
  nextstep-original-libc-defaults-gen-source-identity)

set(next_defaults_gen_build_dir
  "${CMAKE_BINARY_DIR}/libc-defaults-gen")
set(next_defaults_gen_objects_json
  "${next_defaults_gen_build_dir}/objects.json")
execute_process(
  COMMAND "${NEXT_RUBY}" "${next_defaults_gen_output_validator}"
    --root "${next_defaults_gen_output_root}"
    --directory "${next_defaults_gen_build_dir}"
    --path "${next_defaults_gen_objects_json}"
  RESULT_VARIABLE next_defaults_gen_output_status
  OUTPUT_VARIABLE next_defaults_gen_output_output
  ERROR_VARIABLE next_defaults_gen_output_error)
if(NOT next_defaults_gen_output_status EQUAL 0)
  message(FATAL_ERROR
    "Original libc gen output validation failed:\n${next_defaults_gen_output_output}${next_defaults_gen_output_error}")
endif()
file(MAKE_DIRECTORY "${next_defaults_gen_build_dir}")
set(next_defaults_gen_objects_content [=[
{
  "object_paths": [
    "$<JOIN:$<TARGET_OBJECTS:next_original_libc_defaults_gen>,",
    ">"
  ]
}
]=])
file(GENERATE OUTPUT "${next_defaults_gen_objects_json}"
  CONTENT "${next_defaults_gen_objects_content}")

add_custom_target(nextstep-original-libc-defaults-gen-output-path-identity
  COMMAND "${NEXT_RUBY}" "${next_defaults_gen_output_validator}"
    --root "${next_defaults_gen_output_root}"
    --objects-json "${next_defaults_gen_objects_json}"
  DEPENDS "${next_defaults_gen_output_validator}"
    "${next_defaults_gen_objects_json}"
  VERBATIM)
add_dependencies(next_original_libc_defaults_gen
  nextstep-original-libc-defaults-gen-output-path-identity)

add_custom_target(nextstep-original-libc-defaults-gen
  COMMAND "${NEXT_RUBY}" "${next_defaults_gen_checker}"
    ${next_defaults_gen_check_args}
    --objects-json "${next_defaults_gen_objects_json}"
    --nm "${NEXT_LIBC_DEFAULTS_GEN_NM}"
  DEPENDS next_original_libc_defaults_gen
    nextstep-original-libc-defaults-gen-source-identity
    "${next_defaults_gen_checker}" "${next_defaults_gen_manifest}"
    "${NEXT_LIBC_DEFAULTS_GEN_NM}"
  VERBATIM)
add_custom_target(nextstep-test-original-libc-defaults-gen
  COMMAND "${NEXT_RUBY}" "${next_defaults_gen_test}"
    ${next_defaults_gen_check_args}
  DEPENDS "${next_defaults_gen_checker}" "${next_defaults_gen_test}"
    "${next_defaults_gen_manifest}"
  VERBATIM)

message(STATUS
  "Configuring fourteen original libc gen object providers; no archive or runtime claim")
