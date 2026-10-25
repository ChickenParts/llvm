# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Ten source-preserving original providers that close the measured #217 pool.
option(NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_RESIDUAL
  "Build the selected original libc residual default providers" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_RESIDUAL)
  return()
endif()

if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "Original libc residual providers require Ninja")
endif()
foreach(input NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SYSROOT
    NEXT_TOOLCHAIN)
  if(NOT DEFINED ${input} OR "${${input}}" STREQUAL "" OR
     NOT IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_RESIDUAL requires ${input} to name an existing directory")
  endif()
  file(REAL_PATH "${${input}}" ${input}_REAL)
endforeach()
if(NOT NEXT_RUBY OR NOT EXISTS "${NEXT_RUBY}" OR IS_DIRECTORY "${NEXT_RUBY}")
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_RESIDUAL requires NEXT_RUBY")
endif()
if(NOT TARGET next_original_common_policy OR
   NOT TARGET next_original_soft_float_policy)
  message(FATAL_ERROR
    "Original residual defaults require next_original_common_policy and next_original_soft_float_policy")
endif()

set(NEXT_LIBC_DEFAULTS_RESIDUAL_MC "${NEXT_TOOLCHAIN_REAL}/bin/llvm-mc"
  CACHE FILEPATH "Native M68k MC assembler for original residual providers")
set(NEXT_LIBC_DEFAULTS_RESIDUAL_NM "${NEXT_TOOLCHAIN_REAL}/bin/llvm-nm"
  CACHE FILEPATH "Native symbol inspector for original residual providers")
foreach(tool NEXT_CLANG NEXT_LIBC_DEFAULTS_RESIDUAL_MC
    NEXT_LIBC_DEFAULTS_RESIDUAL_NM NEXT_RUBY)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR
      "Missing original residual provider tool ${tool}: ${${tool}}")
  endif()
  file(REAL_PATH "${${tool}}" ${tool}_REAL)
endforeach()

file(REAL_PATH "${CMAKE_BINARY_DIR}" next_residual_output_root)
foreach(input NEXT_SOURCE_ROOT_REAL NEXT_LIBC_MACH_KERNEL_ROOT_REAL
    NEXT_SYSROOT_REAL NEXT_TOOLCHAIN_REAL)
  cmake_path(IS_PREFIX ${input} "${next_residual_output_root}" NORMALIZE
    residual_output_inside_input)
  cmake_path(IS_PREFIX next_residual_output_root "${${input}}" NORMALIZE
    residual_input_inside_output)
  if(residual_output_inside_input OR residual_input_inside_output)
    message(FATAL_ERROR
      "Original residual provider build directory overlaps ${${input}}")
  endif()
endforeach()
foreach(tool NEXT_CLANG NEXT_LIBC_DEFAULTS_RESIDUAL_MC
    NEXT_LIBC_DEFAULTS_RESIDUAL_NM NEXT_RUBY)
  cmake_path(IS_PREFIX next_residual_output_root "${${tool}_REAL}"
    NORMALIZE output_contains_residual_tool)
  cmake_path(IS_PREFIX ${tool}_REAL "${next_residual_output_root}"
    NORMALIZE residual_tool_contains_output)
  if(output_contains_residual_tool OR residual_tool_contains_output)
    message(FATAL_ERROR
      "Original residual provider build directory overlaps ${tool}: ${${tool}_REAL}")
  endif()
endforeach()

set(next_residual_manifest
  "${CMAKE_CURRENT_LIST_DIR}/libc-defaults-residual-manifest.txt")
set(next_residual_checker
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-defaults-residual.rb")
set(next_residual_test
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-defaults-residual.rb")
set(next_residual_output_validator
  "${CMAKE_CURRENT_LIST_DIR}/validate-provider-outputs.rb")
foreach(input "${CMAKE_CURRENT_LIST_FILE}" "${next_residual_manifest}"
    "${next_residual_checker}" "${next_residual_test}"
    "${next_residual_output_validator}")
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing original residual provider input: ${input}")
  endif()
endforeach()

set(next_residual_check_args
  --source-root "${NEXT_SOURCE_ROOT_REAL}"
  --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_REAL}"
  --sdk-root "${NEXT_SYSROOT_REAL}"
  --toolchain-root "${NEXT_TOOLCHAIN_REAL}"
  --manifest "${next_residual_manifest}")
execute_process(
  COMMAND "${NEXT_RUBY}" "${next_residual_checker}"
    ${next_residual_check_args}
  RESULT_VARIABLE next_residual_identity_status
  OUTPUT_VARIABLE next_residual_identity_output
  ERROR_VARIABLE next_residual_identity_error)
if(NOT next_residual_identity_status EQUAL 0)
  message(FATAL_ERROR
    "Original libc residual source identity check failed:\n${next_residual_identity_output}${next_residual_identity_error}")
endif()

file(STRINGS "${next_residual_manifest}" next_residual_manifest_lines)
set(next_residual_sources)
set(next_residual_identity_inputs)
foreach(line IN LISTS next_residual_manifest_lines)
  if(line STREQUAL "" OR line MATCHES "^#")
    continue()
  endif()
  string(REPLACE "|" ";" fields "${line}")
  list(GET fields 0 kind)
  list(GET fields 1 root_name)
  list(GET fields 2 relative_path)
  if(root_name STREQUAL "source")
    set(root "${NEXT_SOURCE_ROOT_REAL}")
  elseif(root_name STREQUAL "kernel")
    set(root "${NEXT_LIBC_MACH_KERNEL_ROOT_REAL}")
  elseif(root_name STREQUAL "sdk")
    set(root "${NEXT_SYSROOT_REAL}")
  else()
    continue()
  endif()
  if(kind STREQUAL "source")
    list(APPEND next_residual_sources "${root}/${relative_path}")
  elseif(kind STREQUAL "makefile" OR kind STREQUAL "header")
    list(APPEND next_residual_identity_inputs "${root}/${relative_path}")
  endif()
endforeach()
list(LENGTH next_residual_sources next_residual_source_count)
if(NOT next_residual_source_count EQUAL 10)
  message(FATAL_ERROR
    "Original libc residual manifest must select exactly ten source objects")
endif()

set(next_residual_libc_source_dir "${NEXT_SOURCE_ROOT_REAL}/libc-34.1/libc")
set(next_residual_gen_source "${next_residual_libc_source_dir}/gen/timezone.c")
set(next_residual_index_source
  "${next_residual_libc_source_dir}/next/gen/index.s")
set(next_residual_sys_sources
  "${next_residual_libc_source_dir}/next/sys/fcntl.s"
  "${next_residual_libc_source_dir}/next/sys/getdirentries.s"
  "${next_residual_libc_source_dir}/next/sys/lstat.s"
  "${next_residual_libc_source_dir}/next/sys/sendto.s"
  "${next_residual_libc_source_dir}/next/sys/setitimer.s"
  "${next_residual_libc_source_dir}/next/sys/socket.s"
  "${next_residual_libc_source_dir}/next/sys/wait.s"
  "${next_residual_libc_source_dir}/next/sys/fork.s")

set(next_residual_include_dirs
  "${next_residual_libc_source_dir}"
  "${NEXT_SOURCE_ROOT_REAL}/libc-34.1/usr.include"
  "${NEXT_LIBC_MACH_KERNEL_ROOT_REAL}"
  "${NEXT_SYSROOT_REAL}/usr/include"
  "${NEXT_SYSROOT_REAL}/usr/include/ansi"
  "${NEXT_SYSROOT_REAL}/usr/include/bsd"
  "${NEXT_SYSROOT_REAL}/usr/include/defaults")
foreach(include_dir IN LISTS next_residual_include_dirs)
  if(NOT IS_DIRECTORY "${include_dir}")
    message(FATAL_ERROR
      "Missing original residual provider include directory: ${include_dir}")
  endif()
endforeach()
set(next_residual_nextgen_include_dirs
  "${next_residual_libc_source_dir}/next"
  "${NEXT_SOURCE_ROOT_REAL}/libc-34.1/usr.include")
set(next_residual_sys_include_dirs
  "${NEXT_SOURCE_ROOT_REAL}/libc-34.1/usr.include"
  "${NEXT_LIBC_MACH_KERNEL_ROOT_REAL}")

set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_LIST_FILE}" "${next_residual_checker}"
  "${next_residual_test}" "${next_residual_manifest}"
  "${next_residual_output_validator}" "${NEXT_CLANG}"
  "${NEXT_LIBC_DEFAULTS_RESIDUAL_MC}" "${NEXT_LIBC_DEFAULTS_RESIDUAL_NM}"
  "${NEXT_RUBY}" ${next_residual_sources} ${next_residual_identity_inputs})

add_custom_target(nextstep-original-libc-defaults-residual-source-identity
  COMMAND "${NEXT_RUBY}" "${next_residual_checker}"
    ${next_residual_check_args}
  DEPENDS "${next_residual_checker}" "${next_residual_manifest}"
    ${next_residual_sources} ${next_residual_identity_inputs}
  VERBATIM)

set(next_residual_build_dir "${CMAKE_BINARY_DIR}/libc-defaults-residual")
set(next_residual_objects_json "${next_residual_build_dir}/objects.json")
set(next_residual_guards_json "${next_residual_build_dir}/output-guards.json")
set(next_residual_asm_sources "${next_residual_index_source}" ${next_residual_sys_sources})
set(next_residual_asm_objects)
set(next_residual_preprocessed_paths)
set(next_residual_asm_depfile_paths)
set(next_residual_declared_output_args
  --root "${next_residual_output_root}"
  --directory "${next_residual_build_dir}"
  --path "${next_residual_objects_json}"
  --path "${next_residual_guards_json}")
foreach(source IN LISTS next_residual_asm_sources)
  get_filename_component(stem "${source}" NAME_WE)
  set(preprocessed "${next_residual_build_dir}/${stem}.pp.s")
  set(depfile "${preprocessed}.d")
  set(object "${next_residual_build_dir}/${stem}.o")
  if(source STREQUAL next_residual_index_source)
    set(source_include_dirs ${next_residual_nextgen_include_dirs})
  else()
    set(source_include_dirs ${next_residual_sys_include_dirs})
  endif()
  set(include_flags)
  foreach(include_dir IN LISTS source_include_dirs)
    list(APPEND include_flags "-I${include_dir}")
  endforeach()
  list(APPEND next_residual_asm_objects "${object}")
  list(APPEND next_residual_preprocessed_paths "${preprocessed}")
  list(APPEND next_residual_asm_depfile_paths "${depfile}")
  list(APPEND next_residual_declared_output_args
    --path "${preprocessed}" --path "${depfile}" --path "${object}")
endforeach()
execute_process(
  COMMAND "${NEXT_RUBY}" "${next_residual_output_validator}"
    ${next_residual_declared_output_args}
  RESULT_VARIABLE next_residual_output_status
  OUTPUT_VARIABLE next_residual_output_output
  ERROR_VARIABLE next_residual_output_error)
if(NOT next_residual_output_status EQUAL 0)
  message(FATAL_ERROR
    "Original libc residual output validation failed:\n${next_residual_output_output}${next_residual_output_error}")
endif()
file(MAKE_DIRECTORY "${next_residual_build_dir}")

set(next_residual_objects_content "{\n  \"object_paths\": [")
set(next_residual_objects_first TRUE)
set(next_residual_all_object_items
  "$<TARGET_OBJECTS:next_original_libc_defaults_residual_timezone>"
  ${next_residual_asm_objects})
foreach(object IN LISTS next_residual_all_object_items)
  string(REPLACE "\\" "\\\\" json_object "${object}")
  string(REPLACE "\"" "\\\"" json_object "${json_object}")
  if(next_residual_objects_first)
    string(APPEND next_residual_objects_content "\n    \"${json_object}\"")
    set(next_residual_objects_first FALSE)
  else()
    string(APPEND next_residual_objects_content ",\n    \"${json_object}\"")
  endif()
endforeach()
string(APPEND next_residual_objects_content
  "\n  ],\n  \"preprocessed_paths\": [")
set(next_residual_objects_first TRUE)
foreach(path IN LISTS next_residual_preprocessed_paths)
  string(REPLACE "\\" "\\\\" json_path "${path}")
  string(REPLACE "\"" "\\\"" json_path "${json_path}")
  if(next_residual_objects_first)
    string(APPEND next_residual_objects_content "\n    \"${json_path}\"")
    set(next_residual_objects_first FALSE)
  else()
    string(APPEND next_residual_objects_content ",\n    \"${json_path}\"")
  endif()
endforeach()
string(APPEND next_residual_objects_content
  "\n  ],\n  \"depfile_paths\": [\n    \"$<TARGET_OBJECTS:next_original_libc_defaults_residual_timezone>.d\"")
foreach(path IN LISTS next_residual_asm_depfile_paths)
  string(REPLACE "\\" "\\\\" json_path "${path}")
  string(REPLACE "\"" "\\\"" json_path "${json_path}")
  string(APPEND next_residual_objects_content ",\n    \"${json_path}\"")
endforeach()
string(APPEND next_residual_objects_content "\n  ]\n}\n")
file(GENERATE OUTPUT "${next_residual_objects_json}"
  CONTENT "${next_residual_objects_content}")
set(next_residual_guard_paths
  "$<TARGET_OBJECTS:next_original_libc_defaults_residual_timezone>"
  "$<TARGET_OBJECTS:next_original_libc_defaults_residual_timezone>.d"
  "${next_residual_objects_json}" "${next_residual_guards_json}"
  ${next_residual_preprocessed_paths} ${next_residual_asm_depfile_paths}
  ${next_residual_asm_objects})
set(next_residual_guards_content "{\n  \"object_paths\": [")
set(next_residual_guards_first TRUE)
foreach(path IN LISTS next_residual_guard_paths)
  string(REPLACE "\\" "\\\\" json_path "${path}")
  string(REPLACE "\"" "\\\"" json_path "${json_path}")
  if(next_residual_guards_first)
    string(APPEND next_residual_guards_content "\n    \"${json_path}\"")
    set(next_residual_guards_first FALSE)
  else()
    string(APPEND next_residual_guards_content ",\n    \"${json_path}\"")
  endif()
endforeach()
string(APPEND next_residual_guards_content "\n  ]\n}\n")
file(GENERATE OUTPUT "${next_residual_guards_json}"
  CONTENT "${next_residual_guards_content}")

add_custom_target(nextstep-original-libc-defaults-residual-output-path-identity
  COMMAND "${NEXT_RUBY}" "${next_residual_output_validator}"
    --root "${next_residual_output_root}"
    --directory "${next_residual_build_dir}"
    --objects-json "${next_residual_guards_json}"
  DEPENDS "${next_residual_output_validator}"
    "${next_residual_objects_json}" "${next_residual_guards_json}"
  VERBATIM)

foreach(source IN LISTS next_residual_asm_sources)
  get_filename_component(stem "${source}" NAME_WE)
  set(preprocessed "${next_residual_build_dir}/${stem}.pp.s")
  set(depfile "${preprocessed}.d")
  set(object "${next_residual_build_dir}/${stem}.o")
  if(source STREQUAL next_residual_index_source)
    set(source_include_dirs ${next_residual_nextgen_include_dirs})
  else()
    set(source_include_dirs ${next_residual_sys_include_dirs})
  endif()
  set(include_flags)
  foreach(include_dir IN LISTS source_include_dirs)
    list(APPEND include_flags "-I${include_dir}")
  endforeach()
  add_custom_command(OUTPUT "${preprocessed}"
    COMMAND "${NEXT_RUBY}" "${next_residual_output_validator}"
      --root "${next_residual_output_root}"
      --objects-json "${next_residual_guards_json}"
    COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep
      -E -x assembler-with-cpp -DASSEMBLER -D__GNU__=1
      -fgnu-escaped-hash -O -g ${include_flags}
      -MD -MF "${depfile}" "${source}" -o "${preprocessed}"
    DEPENDS "${source}" "${NEXT_CLANG}"
      nextstep-original-libc-defaults-residual-source-identity
      nextstep-original-libc-defaults-residual-output-path-identity
    DEPFILE "${depfile}" VERBATIM)
  add_custom_command(OUTPUT "${object}"
    COMMAND "${NEXT_RUBY}" "${next_residual_output_validator}"
      --root "${next_residual_output_root}"
      --objects-json "${next_residual_guards_json}"
    COMMAND "${NEXT_LIBC_DEFAULTS_RESIDUAL_MC}"
      -triple=m68k-next-nextstep -mcpu=M68040
      -m68k-register-prefix-optional -filetype=obj
      "${preprocessed}" -o "${object}"
    DEPENDS "${preprocessed}" "${NEXT_LIBC_DEFAULTS_RESIDUAL_MC}"
      nextstep-original-libc-defaults-residual-output-path-identity
    VERBATIM)
endforeach()
set_source_files_properties(${next_residual_asm_objects}
  PROPERTIES GENERATED TRUE EXTERNAL_OBJECT TRUE)

add_library(next_original_libc_defaults_residual_timezone OBJECT EXCLUDE_FROM_ALL
  "${next_residual_gen_source}")
target_include_directories(next_original_libc_defaults_residual_timezone
  BEFORE PRIVATE ${next_residual_include_dirs})
target_link_libraries(next_original_libc_defaults_residual_timezone PRIVATE
  next_original_common_policy next_original_soft_float_policy)
target_compile_options(next_original_libc_defaults_residual_timezone PRIVATE -g)
add_dependencies(next_original_libc_defaults_residual_timezone
  nextstep-original-libc-defaults-residual-source-identity
  nextstep-original-libc-defaults-residual-output-path-identity)

add_custom_target(next_original_libc_defaults_residual
  DEPENDS next_original_libc_defaults_residual_timezone
    ${next_residual_asm_objects})
add_custom_target(nextstep-original-libc-defaults-residual
  COMMAND "${NEXT_RUBY}" "${next_residual_checker}"
    ${next_residual_check_args}
    --objects-json "${next_residual_objects_json}"
    --build-root "${CMAKE_BINARY_DIR}"
    --ninja "${CMAKE_MAKE_PROGRAM}"
    --nm "${NEXT_LIBC_DEFAULTS_RESIDUAL_NM}"
  DEPENDS next_original_libc_defaults_residual
    nextstep-original-libc-defaults-residual-source-identity
    nextstep-original-libc-defaults-residual-output-path-identity
    "${next_residual_checker}" "${next_residual_manifest}"
    "${NEXT_LIBC_DEFAULTS_RESIDUAL_NM}"
  VERBATIM)
add_custom_target(nextstep-test-original-libc-defaults-residual
  COMMAND "${NEXT_RUBY}" "${next_residual_test}"
    ${next_residual_check_args}
  DEPENDS "${next_residual_checker}" "${next_residual_test}"
    "${next_residual_manifest}"
  VERBATIM)

message(STATUS
  "Configuring ten unchanged original libc residual provider objects; no archive or runtime claim")
