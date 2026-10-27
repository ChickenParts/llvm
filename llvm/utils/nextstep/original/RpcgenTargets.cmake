# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Build the unchanged sgcmds-18 rpcgen sources with their genuine vers.c.
option(NEXT_ENABLE_ORIGINAL_RPCGEN
  "Build the pinned original NeXT rpcgen bootstrap" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_RPCGEN)
  return()
endif()

if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "Original rpcgen targets require Ninja")
endif()
foreach(input NEXT_SOURCE_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN)
  if(NOT DEFINED ${input} OR "${${input}}" STREQUAL "" OR
     NOT IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_RPCGEN requires ${input} to name an existing directory")
  endif()
  file(REAL_PATH "${${input}}" ${input}_REAL)
endforeach()
foreach(input NEXT_CLANG NEXT_LINKER NEXT_RUBY CMAKE_C_COMPILER
    CMAKE_MAKE_PROGRAM NEXT_BUILTINS_ARCHIVE)
  if(NOT DEFINED ${input} OR "${${input}}" STREQUAL "" OR
     NOT EXISTS "${${input}}" OR IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_RPCGEN requires ${input} to name an existing file")
  endif()
  file(REAL_PATH "${${input}}" ${input}_REAL)
endforeach()
if(NOT TARGET next_original_policy)
  message(FATAL_ERROR
    "Original rpcgen requires the parent-defined next_original_policy")
endif()
if(NOT CMAKE_C_COMPILER_TARGET STREQUAL "m68k-next-nextstep")
  message(FATAL_ERROR "Original rpcgen requires target m68k-next-nextstep")
endif()
if(NOT NEXT_CLANG_REAL STREQUAL CMAKE_C_COMPILER_REAL)
  message(FATAL_ERROR
    "Original rpcgen requires the configured Clang target driver: ${NEXT_CLANG_REAL}")
endif()
cmake_path(IS_PREFIX NEXT_TOOLCHAIN_REAL "${NEXT_LINKER_REAL}" NORMALIZE
  rpcgen_linker_inside_toolchain)
if(NOT rpcgen_linker_inside_toolchain)
  message(FATAL_ERROR
    "Original rpcgen requires NEXT_LINKER inside NEXT_TOOLCHAIN: ${NEXT_LINKER_REAL}")
endif()

file(REAL_PATH "${CMAKE_BINARY_DIR}" next_rpcgen_output_root)
if(NOT CMAKE_BINARY_DIR STREQUAL next_rpcgen_output_root)
  message(FATAL_ERROR
    "Original rpcgen requires a canonical, non-symlinked CMake build path")
endif()
set(next_rpcgen_input_roots
  NEXT_SOURCE_ROOT_REAL NEXT_SYSROOT_REAL NEXT_TOOLCHAIN_REAL)
foreach(input IN LISTS next_rpcgen_input_roots)
  cmake_path(IS_PREFIX ${input} "${next_rpcgen_output_root}" NORMALIZE
    rpcgen_output_inside_input)
  cmake_path(IS_PREFIX next_rpcgen_output_root "${${input}}" NORMALIZE
    rpcgen_input_inside_output)
  if(rpcgen_output_inside_input OR rpcgen_input_inside_output)
    message(FATAL_ERROR
      "Original rpcgen build directory overlaps read-only ${${input}}")
  endif()
endforeach()
file(REAL_PATH "${CMAKE_CURRENT_LIST_DIR}" next_rpcgen_module_root)
cmake_path(IS_PREFIX next_rpcgen_module_root "${next_rpcgen_output_root}"
  NORMALIZE rpcgen_output_inside_module)
cmake_path(IS_PREFIX next_rpcgen_output_root "${next_rpcgen_module_root}"
  NORMALIZE rpcgen_module_inside_output)
if(rpcgen_output_inside_module OR rpcgen_module_inside_output)
  message(FATAL_ERROR "Original rpcgen build directory overlaps its source inputs")
endif()
set(next_rpcgen_tool_paths
  "${NEXT_CLANG_REAL}" "${NEXT_LINKER_REAL}" "${NEXT_RUBY_REAL}"
  "${CMAKE_C_COMPILER_REAL}" "${CMAKE_MAKE_PROGRAM_REAL}"
  "${NEXT_BUILTINS_ARCHIVE_REAL}")
foreach(tool_path IN LISTS next_rpcgen_tool_paths)
  cmake_path(IS_PREFIX next_rpcgen_output_root "${tool_path}" NORMALIZE
    rpcgen_output_contains_tool)
  cmake_path(IS_PREFIX tool_path "${next_rpcgen_output_root}" NORMALIZE
    rpcgen_tool_contains_output)
  if(rpcgen_output_contains_tool OR rpcgen_tool_contains_output)
    message(FATAL_ERROR
      "Original rpcgen build directory overlaps tool/runtime input ${tool_path}")
  endif()
endforeach()

set(NEXT_RPCGEN_VERSION_DIR "" CACHE PATH
  "Directory containing genuine original rpcgen vers.c and receipt.json")
if(NEXT_RPCGEN_VERSION_DIR)
  if(NOT IS_DIRECTORY "${NEXT_RPCGEN_VERSION_DIR}")
    message(FATAL_ERROR "NEXT_RPCGEN_VERSION_DIR must name an existing directory")
  endif()
  file(REAL_PATH "${NEXT_RPCGEN_VERSION_DIR}" NEXT_RPCGEN_VERSION_DIR_REAL)
  if(NOT NEXT_RPCGEN_VERSION_DIR STREQUAL NEXT_RPCGEN_VERSION_DIR_REAL)
    message(FATAL_ERROR
      "NEXT_RPCGEN_VERSION_DIR must be a canonical, non-symlinked path")
  endif()
  foreach(input IN LISTS next_rpcgen_input_roots)
    cmake_path(IS_PREFIX ${input} "${NEXT_RPCGEN_VERSION_DIR_REAL}" NORMALIZE
      rpcgen_version_inside_input)
    cmake_path(IS_PREFIX NEXT_RPCGEN_VERSION_DIR_REAL "${${input}}" NORMALIZE
      rpcgen_input_inside_version)
    if(rpcgen_version_inside_input OR rpcgen_input_inside_version)
      message(FATAL_ERROR
        "rpcgen version receipt directory overlaps read-only ${${input}}")
    endif()
  endforeach()
  cmake_path(IS_PREFIX next_rpcgen_output_root "${NEXT_RPCGEN_VERSION_DIR_REAL}"
    NORMALIZE rpcgen_output_contains_version)
  cmake_path(IS_PREFIX NEXT_RPCGEN_VERSION_DIR_REAL "${next_rpcgen_output_root}"
    NORMALIZE rpcgen_version_contains_output)
  if(rpcgen_output_contains_version OR rpcgen_version_contains_output)
    message(FATAL_ERROR
      "Original rpcgen build directory overlaps NEXT_RPCGEN_VERSION_DIR")
  endif()
  cmake_path(IS_PREFIX next_rpcgen_module_root "${NEXT_RPCGEN_VERSION_DIR_REAL}"
    NORMALIZE rpcgen_version_inside_module)
  cmake_path(IS_PREFIX NEXT_RPCGEN_VERSION_DIR_REAL "${next_rpcgen_module_root}"
    NORMALIZE rpcgen_module_inside_version)
  if(rpcgen_version_inside_module OR rpcgen_module_inside_version)
    message(FATAL_ERROR
      "rpcgen version receipt directory overlaps its source checker inputs")
  endif()
  foreach(tool_path IN LISTS next_rpcgen_tool_paths)
    cmake_path(IS_PREFIX tool_path "${NEXT_RPCGEN_VERSION_DIR_REAL}"
      NORMALIZE rpcgen_version_inside_tool)
    cmake_path(IS_PREFIX NEXT_RPCGEN_VERSION_DIR_REAL "${tool_path}"
      NORMALIZE rpcgen_tool_inside_version)
    if(rpcgen_version_inside_tool OR rpcgen_tool_inside_version)
      message(FATAL_ERROR
        "rpcgen version receipt directory overlaps tool/runtime input ${tool_path}")
    endif()
  endforeach()
  set(next_rpcgen_version_source "${NEXT_RPCGEN_VERSION_DIR_REAL}/vers.c")
  set(next_rpcgen_version_receipt "${NEXT_RPCGEN_VERSION_DIR_REAL}/receipt.json")
  foreach(input "${next_rpcgen_version_source}" "${next_rpcgen_version_receipt}")
    if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
      message(FATAL_ERROR "Missing genuine original rpcgen version input: ${input}")
    endif()
  endforeach()
endif()

set(next_rpcgen_manifest "${CMAKE_CURRENT_LIST_DIR}/rpcgen-source-manifest.txt")
set(next_rpcgen_checker "${CMAKE_CURRENT_LIST_DIR}/check-rpcgen.rb")
set(next_rpcgen_test "${CMAKE_CURRENT_LIST_DIR}/test-rpcgen.rb")
set(next_rpcgen_output_validator
  "${CMAKE_CURRENT_LIST_DIR}/validate-provider-outputs.rb")
foreach(input "${CMAKE_CURRENT_LIST_FILE}" "${next_rpcgen_manifest}"
    "${next_rpcgen_checker}" "${next_rpcgen_test}"
    "${next_rpcgen_output_validator}")
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing original rpcgen input: ${input}")
  endif()
endforeach()

set(next_rpcgen_check_args
  --source-root "${NEXT_SOURCE_ROOT_REAL}"
  --sdk-root "${NEXT_SYSROOT_REAL}"
  --toolchain-root "${NEXT_TOOLCHAIN_REAL}"
  --manifest "${next_rpcgen_manifest}"
  --builtins "${NEXT_BUILTINS_ARCHIVE_REAL}")
if(NEXT_RPCGEN_VERSION_DIR_REAL)
  list(APPEND next_rpcgen_check_args
    --version-dir "${NEXT_RPCGEN_VERSION_DIR_REAL}")
endif()
execute_process(
  COMMAND "${NEXT_RUBY_REAL}" "${next_rpcgen_checker}"
    ${next_rpcgen_check_args}
  RESULT_VARIABLE next_rpcgen_identity_status
  OUTPUT_VARIABLE next_rpcgen_identity_output
  ERROR_VARIABLE next_rpcgen_identity_error)
if(NOT next_rpcgen_identity_status EQUAL 0)
  message(FATAL_ERROR
    "Original rpcgen source identity check failed:\n${next_rpcgen_identity_output}${next_rpcgen_identity_error}")
endif()

set(next_rpcgen_source_dir
  "${NEXT_SOURCE_ROOT_REAL}/sgcmds-18/usr.bin/rpcgen")
set(next_rpcgen_sources)
foreach(source rpc_clntout.c rpc_cout.c rpc_hout.c rpc_main.c rpc_parse.c
    rpc_scan.c rpc_svcout.c rpc_util.c)
  list(APPEND next_rpcgen_sources "${next_rpcgen_source_dir}/${source}")
endforeach()
set(next_rpcgen_include_dirs
  "${next_rpcgen_source_dir}"
  "${NEXT_SYSROOT_REAL}/usr/include/ansi"
  "${NEXT_SYSROOT_REAL}/usr/include/bsd")
set(next_rpcgen_identity_inputs
  "${next_rpcgen_source_dir}/Makefile"
  "${next_rpcgen_source_dir}/rpc_parse.h"
  "${next_rpcgen_source_dir}/rpc_scan.h"
  "${next_rpcgen_source_dir}/rpc_util.h"
  "${NEXT_SYSROOT_REAL}/usr/include/ansi/ctype.h"
  "${NEXT_SYSROOT_REAL}/usr/include/ansi/standards.h"
  "${NEXT_SYSROOT_REAL}/usr/include/ansi/stdio.h"
  "${NEXT_SYSROOT_REAL}/usr/include/bsd/strings.h"
  "${NEXT_SYSROOT_REAL}/usr/include/bsd/sys/fcntl.h"
  "${NEXT_SYSROOT_REAL}/usr/include/bsd/sys/file.h"
  "${NEXT_SYSROOT_REAL}/usr/lib/crt0.o"
  "${NEXT_SYSROOT_REAL}/usr/lib/libsys_s.a"
  "${NEXT_SOURCE_ROOT_REAL}/sgcmds-18/usr.bin/vers_string/vers_string.csh"
  "${NEXT_BUILTINS_ARCHIVE_REAL}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_LIST_FILE}" "${next_rpcgen_checker}"
  "${next_rpcgen_test}" "${next_rpcgen_manifest}"
  "${next_rpcgen_output_validator}" ${next_rpcgen_identity_inputs}
  ${next_rpcgen_sources})
if(NEXT_RPCGEN_VERSION_DIR_REAL)
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
    "${next_rpcgen_version_source}" "${next_rpcgen_version_receipt}")
endif()

set(next_rpcgen_build_dir "${next_rpcgen_output_root}/rpcgen")
set(next_rpcgen_guards_json "${next_rpcgen_build_dir}/output-guards.json")
set(next_rpcgen_objects_json "${next_rpcgen_build_dir}/objects.json")
set(next_rpcgen_output "${next_rpcgen_output_root}/bin/rpcgen")
set(next_rpcgen_declared_output_args
  --directory "${next_rpcgen_build_dir}"
  --directory "${next_rpcgen_output_root}/CMakeFiles/next_rpcgen_objects.dir"
  --path "${next_rpcgen_objects_json}"
  --path "${next_rpcgen_guards_json}")
if(NEXT_RPCGEN_VERSION_DIR_REAL)
  list(APPEND next_rpcgen_declared_output_args
    --directory "${next_rpcgen_output_root}/CMakeFiles/next_rpcgen_version.dir"
    --path "${next_rpcgen_output}")
endif()
execute_process(
  COMMAND "${NEXT_RUBY_REAL}" "${next_rpcgen_output_validator}"
    --root "${next_rpcgen_output_root}"
    ${next_rpcgen_declared_output_args}
  RESULT_VARIABLE next_rpcgen_output_status
  OUTPUT_VARIABLE next_rpcgen_output_output
  ERROR_VARIABLE next_rpcgen_output_error)
if(NOT next_rpcgen_output_status EQUAL 0)
  message(FATAL_ERROR
    "Original rpcgen output path validation failed:\n${next_rpcgen_output_output}${next_rpcgen_output_error}")
endif()
file(MAKE_DIRECTORY "${next_rpcgen_build_dir}")

add_custom_target(nextstep-original-rpcgen-source-identity
  COMMAND "${NEXT_RUBY_REAL}" "${next_rpcgen_checker}"
    ${next_rpcgen_check_args}
  DEPENDS "${next_rpcgen_checker}" "${next_rpcgen_manifest}"
    ${next_rpcgen_identity_inputs}
  VERBATIM)

add_library(next_rpcgen_objects OBJECT EXCLUDE_FROM_ALL ${next_rpcgen_sources})
target_include_directories(next_rpcgen_objects BEFORE PRIVATE
  ${next_rpcgen_include_dirs})
target_compile_definitions(next_rpcgen_objects PRIVATE
  NeXT_MOD __STRICT_BSD__)
target_compile_options(next_rpcgen_objects PRIVATE -g)
target_link_libraries(next_rpcgen_objects PRIVATE next_original_policy)
add_dependencies(next_rpcgen_objects nextstep-original-rpcgen-source-identity)

if(NEXT_RPCGEN_VERSION_DIR_REAL)
  add_library(next_rpcgen_version OBJECT EXCLUDE_FROM_ALL
    "${next_rpcgen_version_source}")
  target_include_directories(next_rpcgen_version BEFORE PRIVATE
    ${next_rpcgen_include_dirs})
  target_compile_definitions(next_rpcgen_version PRIVATE
    NeXT_MOD __STRICT_BSD__)
  target_compile_options(next_rpcgen_version PRIVATE -g)
  target_link_libraries(next_rpcgen_version PRIVATE next_original_policy)
  add_dependencies(next_rpcgen_version nextstep-original-rpcgen-source-identity)

  add_executable(next_rpcgen EXCLUDE_FROM_ALL
    $<TARGET_OBJECTS:next_rpcgen_version>
    $<TARGET_OBJECTS:next_rpcgen_objects>)
  add_dependencies(next_rpcgen next_rpcgen_version next_rpcgen_objects)
  set_target_properties(next_rpcgen PROPERTIES OUTPUT_NAME rpcgen)
  target_link_libraries(next_rpcgen PRIVATE next_original_policy -lsys_s)
  set_property(TARGET next_rpcgen APPEND PROPERTY LINK_DEPENDS
    "${next_rpcgen_version_receipt}"
    "${NEXT_SOURCE_ROOT_REAL}/sgcmds-18/usr.bin/vers_string/vers_string.csh"
    "${NEXT_SYSROOT_REAL}/usr/lib/crt0.o"
    "${NEXT_SYSROOT_REAL}/usr/lib/libsys_s.a"
    "${NEXT_BUILTINS_ARCHIVE_REAL}")

  file(GENERATE OUTPUT "${next_rpcgen_guards_json}"
    CONTENT "{\n  \"object_paths\": [\n    \"$<JOIN:$<TARGET_OBJECTS:next_rpcgen_objects>,\",\n    \">\",\n    \"$<JOIN:$<TARGET_OBJECTS:next_rpcgen_version>,\",\n    \">\",\n    \"$<TARGET_FILE:next_rpcgen>\"\n  ]\n}\n")
  file(GENERATE OUTPUT "${next_rpcgen_objects_json}"
    CONTENT "{\n  \"object_paths\": [\n    \"$<JOIN:$<TARGET_OBJECTS:next_rpcgen_objects>,\",\n    \">\",\n    \"$<JOIN:$<TARGET_OBJECTS:next_rpcgen_version>,\",\n    \">\"\n  ]\n}\n")
else()
  file(GENERATE OUTPUT "${next_rpcgen_guards_json}"
    CONTENT "{\n  \"object_paths\": [\n    \"$<JOIN:$<TARGET_OBJECTS:next_rpcgen_objects>,\",\n    \">\"\n  ]\n}\n")
  file(GENERATE OUTPUT "${next_rpcgen_objects_json}"
    CONTENT "{\n  \"object_paths\": [\n    \"$<JOIN:$<TARGET_OBJECTS:next_rpcgen_objects>,\",\n    \">\"\n  ]\n}\n")
endif()

add_custom_target(nextstep-original-rpcgen-output-path-identity
  COMMAND "${NEXT_RUBY_REAL}" "${next_rpcgen_output_validator}"
    --root "${next_rpcgen_output_root}"
    --objects-json "${next_rpcgen_guards_json}"
  DEPENDS "${next_rpcgen_output_validator}"
    "${next_rpcgen_objects_json}" "${next_rpcgen_guards_json}"
  VERBATIM)
add_dependencies(next_rpcgen_objects
  nextstep-original-rpcgen-output-path-identity)
if(NEXT_RPCGEN_VERSION_DIR_REAL)
  add_dependencies(next_rpcgen_version
    nextstep-original-rpcgen-output-path-identity)
endif()
add_custom_target(nextstep-original-rpcgen-objects
  DEPENDS next_rpcgen_objects)

set(next_rpcgen_test_args
  --source-root "${NEXT_SOURCE_ROOT_REAL}"
  --sdk-root "${NEXT_SYSROOT_REAL}"
  --toolchain-root "${NEXT_TOOLCHAIN_REAL}"
  --manifest "${next_rpcgen_manifest}")
if(NEXT_RPCGEN_VERSION_DIR_REAL)
  list(APPEND next_rpcgen_test_args
    --version-dir "${NEXT_RPCGEN_VERSION_DIR_REAL}")
endif()
add_custom_target(nextstep-test-original-rpcgen
  COMMAND "${NEXT_RUBY_REAL}" "${next_rpcgen_test}"
    ${next_rpcgen_test_args}
  DEPENDS "${next_rpcgen_checker}" "${next_rpcgen_test}"
    "${next_rpcgen_manifest}" "${next_rpcgen_output_validator}"
  VERBATIM)

if(NEXT_RPCGEN_VERSION_DIR_REAL)
  add_custom_command(TARGET next_rpcgen POST_BUILD
    COMMAND "${NEXT_RUBY_REAL}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      --allow-fvmlib "$<TARGET_FILE:next_rpcgen>"
    COMMAND "${NEXT_RUBY_REAL}" "${next_rpcgen_output_validator}"
      --root "${next_rpcgen_output_root}"
      --path "$<TARGET_FILE:next_rpcgen>"
    VERBATIM)
  add_custom_target(nextstep-original-rpcgen
    DEPENDS next_rpcgen nextstep-original-rpcgen-source-identity
      nextstep-original-rpcgen-output-path-identity)
  message(STATUS
    "Configuring original rpcgen with genuine vers.c; retained guest runtime: /usr/shlib/libsys_s.B.shlib")
else()
  message(STATUS
    "Configuring original rpcgen diagnosis objects only; set NEXT_RPCGEN_VERSION_DIR to enable the genuine-version link target")
endif()
