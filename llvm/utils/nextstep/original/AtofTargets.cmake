# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Two unchanged original objects that provide NeXT's packed-decimal atof path.
option(NEXT_ENABLE_ORIGINAL_LIBC_ATOF
  "Build the selected original libc atof and packed-decimal conversion objects" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_LIBC_ATOF)
  return()
endif()

if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "Original libc atof providers require Ninja")
endif()
foreach(input NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SYSROOT
    NEXT_TOOLCHAIN)
  if(NOT DEFINED ${input} OR "${${input}}" STREQUAL "" OR
     NOT IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_ATOF requires ${input} to name an existing directory")
  endif()
  file(REAL_PATH "${${input}}" ${input}_REAL)
endforeach()
if(NOT NEXT_RUBY OR NOT EXISTS "${NEXT_RUBY}" OR IS_DIRECTORY "${NEXT_RUBY}")
  message(FATAL_ERROR "NEXT_ENABLE_ORIGINAL_LIBC_ATOF requires NEXT_RUBY")
endif()
if(NOT NEXT_CLANG OR NOT EXISTS "${NEXT_CLANG}" OR IS_DIRECTORY "${NEXT_CLANG}")
  message(FATAL_ERROR "NEXT_ENABLE_ORIGINAL_LIBC_ATOF requires NEXT_CLANG")
endif()
if(NOT TARGET next_original_common_policy OR
   NOT TARGET next_original_soft_float_policy)
  message(FATAL_ERROR
    "Original atof requires next_original_common_policy and next_original_soft_float_policy")
endif()

set(NEXT_LIBC_ATOF_MC "${NEXT_TOOLCHAIN_REAL}/bin/llvm-mc" CACHE FILEPATH
  "Native M68k MC assembler for original libc atof")
set(NEXT_LIBC_ATOF_NM "${NEXT_TOOLCHAIN_REAL}/bin/llvm-nm" CACHE FILEPATH
  "Native symbol inspector for original libc atof")
foreach(tool NEXT_CLANG NEXT_LIBC_ATOF_MC NEXT_LIBC_ATOF_NM NEXT_RUBY
    CMAKE_C_COMPILER CMAKE_MAKE_PROGRAM)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR
      "Missing original libc atof tool ${tool}: ${${tool}}")
  endif()
  file(REAL_PATH "${${tool}}" ${tool}_REAL)
endforeach()
foreach(tool NEXT_LIBC_ATOF_MC NEXT_LIBC_ATOF_NM)
  cmake_path(IS_PREFIX NEXT_TOOLCHAIN_REAL "${${tool}_REAL}" NORMALIZE
    atof_native_tool_inside_toolchain)
  if(NOT atof_native_tool_inside_toolchain)
    message(FATAL_ERROR
      "Original libc atof requires native ${tool} inside NEXT_TOOLCHAIN: ${${tool}_REAL}")
  endif()
endforeach()

file(REAL_PATH "${CMAKE_BINARY_DIR}" next_atof_output_root)
if(NOT CMAKE_BINARY_DIR STREQUAL next_atof_output_root)
  message(FATAL_ERROR
    "Original libc atof requires a canonical, non-symlinked CMake build path")
endif()
set(next_atof_input_roots
  NEXT_SOURCE_ROOT_REAL NEXT_LIBC_MACH_KERNEL_ROOT_REAL NEXT_SYSROOT_REAL
  NEXT_TOOLCHAIN_REAL)
foreach(input IN LISTS next_atof_input_roots)
  cmake_path(IS_PREFIX ${input} "${next_atof_output_root}" NORMALIZE
    atof_output_inside_input)
  cmake_path(IS_PREFIX next_atof_output_root "${${input}}" NORMALIZE
    atof_input_inside_output)
  if(atof_output_inside_input OR atof_input_inside_output)
    message(FATAL_ERROR
      "Original libc atof build directory overlaps ${${input}}")
  endif()
endforeach()
file(REAL_PATH "${CMAKE_CURRENT_LIST_DIR}" next_atof_module_root)
cmake_path(IS_PREFIX next_atof_module_root "${next_atof_output_root}"
  NORMALIZE atof_output_inside_module)
cmake_path(IS_PREFIX next_atof_output_root "${next_atof_module_root}"
  NORMALIZE atof_module_inside_output)
if(atof_output_inside_module OR atof_module_inside_output)
  message(FATAL_ERROR "Original libc atof build directory overlaps its inputs")
endif()
set(next_atof_tool_paths
  "${NEXT_CLANG_REAL}" "${NEXT_LIBC_ATOF_MC_REAL}"
  "${NEXT_LIBC_ATOF_NM_REAL}" "${NEXT_RUBY_REAL}"
  "${CMAKE_C_COMPILER_REAL}" "${CMAKE_MAKE_PROGRAM_REAL}")
foreach(tool_path IN LISTS next_atof_tool_paths)
  cmake_path(IS_PREFIX next_atof_output_root "${tool_path}" NORMALIZE
    atof_output_contains_tool)
  cmake_path(IS_PREFIX tool_path "${next_atof_output_root}" NORMALIZE
    atof_tool_contains_output)
  if(atof_output_contains_tool OR atof_tool_contains_output)
    message(FATAL_ERROR
      "Original libc atof build directory overlaps tool ${tool_path}")
  endif()
endforeach()

set(next_atof_manifest
  "${CMAKE_CURRENT_LIST_DIR}/libc-atof-manifest.txt")
set(next_atof_checker "${CMAKE_CURRENT_LIST_DIR}/check-libc-atof.rb")
set(next_atof_test "${CMAKE_CURRENT_LIST_DIR}/test-libc-atof.rb")
set(next_atof_output_validator
  "${CMAKE_CURRENT_LIST_DIR}/validate-provider-outputs.rb")
foreach(input "${CMAKE_CURRENT_LIST_FILE}" "${next_atof_manifest}"
    "${next_atof_checker}" "${next_atof_test}"
    "${next_atof_output_validator}")
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing original libc atof provider input: ${input}")
  endif()
endforeach()

set(next_atof_check_args
  --source-root "${NEXT_SOURCE_ROOT_REAL}"
  --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_REAL}"
  --sdk-root "${NEXT_SYSROOT_REAL}"
  --toolchain-root "${NEXT_TOOLCHAIN_REAL}"
  --manifest "${next_atof_manifest}")
execute_process(
  COMMAND "${NEXT_RUBY_REAL}" "${next_atof_checker}"
    ${next_atof_check_args}
  RESULT_VARIABLE next_atof_identity_status
  OUTPUT_VARIABLE next_atof_identity_output
  ERROR_VARIABLE next_atof_identity_error)
if(NOT next_atof_identity_status EQUAL 0)
  message(FATAL_ERROR
    "Original libc atof source identity check failed:\n${next_atof_identity_output}${next_atof_identity_error}")
endif()

set(next_atof_libc_dir "${NEXT_SOURCE_ROOT_REAL}/libc-34.1/libc")
set(next_atof_c_source "${next_atof_libc_dir}/next/gen/atof.c")
set(next_atof_asm_source "${next_atof_libc_dir}/next/gen/_pdfptodbl.s")
set(next_atof_include_dirs
  "${next_atof_libc_dir}"
  "${NEXT_SOURCE_ROOT_REAL}/libc-34.1/usr.include"
  "${NEXT_LIBC_MACH_KERNEL_ROOT_REAL}"
  "${NEXT_SYSROOT_REAL}/usr/include"
  "${NEXT_SYSROOT_REAL}/usr/include/ansi"
  "${NEXT_SYSROOT_REAL}/usr/include/bsd"
  "${NEXT_SYSROOT_REAL}/usr/include/defaults")
foreach(include_dir IN LISTS next_atof_include_dirs)
  if(NOT IS_DIRECTORY "${include_dir}")
    message(FATAL_ERROR
      "Missing original libc atof include directory: ${include_dir}")
  endif()
endforeach()
set(next_atof_asm_include_dirs
  "${next_atof_libc_dir}/next"
  "${NEXT_SOURCE_ROOT_REAL}/libc-34.1/usr.include")
set(next_atof_identity_inputs
  "${NEXT_SOURCE_ROOT_REAL}/libc-34.1/libc/next/gen/Makefile"
  "${next_atof_c_source}" "${next_atof_asm_source}"
  "${NEXT_SOURCE_ROOT_REAL}/libc-34.1/usr.include/ctype.h"
  "${NEXT_SOURCE_ROOT_REAL}/libc-34.1/usr.include/stddef.h"
  "${NEXT_LIBC_MACH_KERNEL_ROOT_REAL}/sys/errno.h")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_LIST_FILE}" "${next_atof_checker}" "${next_atof_test}"
  "${next_atof_manifest}" "${next_atof_output_validator}"
  ${next_atof_identity_inputs} ${next_atof_tool_paths})

set(next_atof_build_dir "${next_atof_output_root}/libc-atof")
set(next_atof_objects_json "${next_atof_build_dir}/objects.json")
set(next_atof_guards_json "${next_atof_build_dir}/output-guards.json")
set(next_atof_preprocessed "${next_atof_build_dir}/_pdfptodbl.pp.s")
set(next_atof_asm_depfile "${next_atof_preprocessed}.d")
set(next_atof_asm_object "${next_atof_build_dir}/_pdfptodbl.o")
set(next_atof_declared_output_args
  --root "${next_atof_output_root}"
  --directory "${next_atof_build_dir}"
  --path "${next_atof_objects_json}"
  --path "${next_atof_guards_json}"
  --path "${next_atof_preprocessed}"
  --path "${next_atof_asm_depfile}"
  --path "${next_atof_asm_object}")
execute_process(
  COMMAND "${NEXT_RUBY_REAL}" "${next_atof_output_validator}"
    ${next_atof_declared_output_args}
  RESULT_VARIABLE next_atof_output_status
  OUTPUT_VARIABLE next_atof_output_output
  ERROR_VARIABLE next_atof_output_error)
if(NOT next_atof_output_status EQUAL 0)
  message(FATAL_ERROR
    "Original libc atof output validation failed:\n${next_atof_output_output}${next_atof_output_error}")
endif()
file(MAKE_DIRECTORY "${next_atof_build_dir}")

add_custom_target(nextstep-original-libc-atof-source-identity
  COMMAND "${NEXT_RUBY_REAL}" "${next_atof_checker}"
    ${next_atof_check_args}
  DEPENDS "${next_atof_checker}" "${next_atof_manifest}"
    ${next_atof_identity_inputs}
  VERBATIM)

file(GENERATE OUTPUT "${next_atof_guards_json}"
  CONTENT "{\n  \"object_paths\": [\n    \"$<TARGET_OBJECTS:next_original_libc_atof_c>\",\n    \"${next_atof_asm_object}\"\n  ]\n}\n")
file(GENERATE OUTPUT "${next_atof_objects_json}"
  CONTENT "{\n  \"object_paths\": [\n    \"$<TARGET_OBJECTS:next_original_libc_atof_c>\",\n    \"${next_atof_asm_object}\"\n  ],\n  \"preprocessed_paths\": [\n    \"${next_atof_preprocessed}\"\n  ],\n  \"depfile_paths\": [\n    \"$<TARGET_OBJECTS:next_original_libc_atof_c>.d\",\n    \"${next_atof_asm_depfile}\"\n  ]\n}\n")

add_custom_target(nextstep-original-libc-atof-output-path-identity
  COMMAND "${NEXT_RUBY_REAL}" "${next_atof_output_validator}"
    --root "${next_atof_output_root}"
    --objects-json "${next_atof_guards_json}"
  DEPENDS "${next_atof_output_validator}"
    "${next_atof_objects_json}" "${next_atof_guards_json}"
  VERBATIM)

set(next_atof_asm_include_flags)
foreach(include_dir IN LISTS next_atof_asm_include_dirs)
  list(APPEND next_atof_asm_include_flags "-I${include_dir}")
endforeach()
add_custom_command(OUTPUT "${next_atof_preprocessed}"
  COMMAND "${NEXT_RUBY_REAL}" "${next_atof_output_validator}"
    --root "${next_atof_output_root}"
    --objects-json "${next_atof_guards_json}"
  COMMAND "${NEXT_CLANG_REAL}" --target=m68k-next-nextstep
    -E -x assembler-with-cpp -DASSEMBLER -D__GNU__=1
    -fgnu-escaped-hash -O -g ${next_atof_asm_include_flags}
    -MD -MF "${next_atof_asm_depfile}" "${next_atof_asm_source}"
    -o "${next_atof_preprocessed}"
  DEPENDS "${next_atof_asm_source}" "${NEXT_CLANG_REAL}"
    nextstep-original-libc-atof-source-identity
    nextstep-original-libc-atof-output-path-identity
  DEPFILE "${next_atof_asm_depfile}" VERBATIM)
add_custom_command(OUTPUT "${next_atof_asm_object}"
  COMMAND "${NEXT_RUBY_REAL}" "${next_atof_output_validator}"
    --root "${next_atof_output_root}"
    --objects-json "${next_atof_guards_json}"
  COMMAND "${NEXT_LIBC_ATOF_MC_REAL}"
    -triple=m68k-next-nextstep -mcpu=M68040
    -m68k-register-prefix-optional -filetype=obj
    "${next_atof_preprocessed}" -o "${next_atof_asm_object}"
  DEPENDS "${next_atof_preprocessed}" "${NEXT_LIBC_ATOF_MC_REAL}"
    nextstep-original-libc-atof-output-path-identity
  VERBATIM)
set_source_files_properties("${next_atof_asm_object}"
  PROPERTIES GENERATED TRUE EXTERNAL_OBJECT TRUE)

add_library(next_original_libc_atof_c OBJECT EXCLUDE_FROM_ALL
  "${next_atof_c_source}")
target_include_directories(next_original_libc_atof_c BEFORE PRIVATE
  ${next_atof_include_dirs})
target_link_libraries(next_original_libc_atof_c PRIVATE
  next_original_common_policy next_original_soft_float_policy)
target_compile_options(next_original_libc_atof_c PRIVATE -g)
add_dependencies(next_original_libc_atof_c
  nextstep-original-libc-atof-source-identity
  nextstep-original-libc-atof-output-path-identity)

add_custom_target(next_original_libc_atof
  DEPENDS next_original_libc_atof_c "${next_atof_asm_object}")
add_custom_target(nextstep-original-libc-atof
  COMMAND "${NEXT_RUBY_REAL}" "${next_atof_checker}"
    ${next_atof_check_args}
    --objects-json "${next_atof_objects_json}"
    --build-root "${next_atof_output_root}"
    --ninja "${CMAKE_MAKE_PROGRAM_REAL}"
    --nm "${NEXT_LIBC_ATOF_NM_REAL}"
  DEPENDS next_original_libc_atof
    nextstep-original-libc-atof-source-identity
    nextstep-original-libc-atof-output-path-identity
    "${next_atof_checker}" "${next_atof_manifest}"
    "${NEXT_LIBC_ATOF_NM_REAL}" "${CMAKE_MAKE_PROGRAM_REAL}"
  VERBATIM)
add_custom_target(nextstep-test-original-libc-atof
  COMMAND "${NEXT_RUBY_REAL}" "${next_atof_test}"
    ${next_atof_check_args}
  DEPENDS "${next_atof_checker}" "${next_atof_test}"
    "${next_atof_manifest}" "${next_atof_output_validator}"
  VERBATIM)

message(STATUS
  "Configuring two unchanged original libc atof objects; no archive or runtime claim")
