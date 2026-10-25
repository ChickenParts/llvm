# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Object-only closure for the thirteen unchanged original next/sys veneers.
option(NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_SYSCALLS
  "Build the selected original libc next/sys default syscall objects" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_SYSCALLS)
  return()
endif()

if(NOT NEXT_SOURCE_ROOT OR NOT IS_DIRECTORY "${NEXT_SOURCE_ROOT}")
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_SYSCALLS requires the original NEXT_SOURCE_ROOT")
endif()
if(NOT NEXT_LIBC_MACH_KERNEL_ROOT OR
   NOT IS_DIRECTORY "${NEXT_LIBC_MACH_KERNEL_ROOT}")
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_SYSCALLS requires matching kernel headers via NEXT_LIBC_MACH_KERNEL_ROOT")
endif()
if(NOT NEXT_TOOLCHAIN OR NOT IS_DIRECTORY "${NEXT_TOOLCHAIN}")
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_SYSCALLS requires the maintained NEXT_TOOLCHAIN")
endif()

set(NEXT_LIBC_DEFAULTS_SYSCALL_MC "${NEXT_TOOLCHAIN}/bin/llvm-mc"
  CACHE FILEPATH "Native M68k MC assembler for original next/sys providers")
set(NEXT_LIBC_DEFAULTS_SYSCALL_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm"
  CACHE FILEPATH "Native symbol inspector for original next/sys providers")
foreach(tool NEXT_CLANG NEXT_LIBC_DEFAULTS_SYSCALL_MC
    NEXT_LIBC_DEFAULTS_SYSCALL_NM NEXT_RUBY)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR
      "Missing original defaults syscall provider tool ${tool}: ${${tool}}")
  endif()
endforeach()

file(REAL_PATH "${NEXT_SOURCE_ROOT}" next_defaults_syscall_source_root)
file(REAL_PATH "${NEXT_LIBC_MACH_KERNEL_ROOT}"
  next_defaults_syscall_kernel_root)
file(REAL_PATH "${NEXT_TOOLCHAIN}"
  next_defaults_syscall_toolchain_root)
file(REAL_PATH "${CMAKE_BINARY_DIR}" next_defaults_syscall_output_root)
foreach(input next_defaults_syscall_source_root
    next_defaults_syscall_kernel_root
    next_defaults_syscall_toolchain_root)
  cmake_path(IS_PREFIX ${input} "${next_defaults_syscall_output_root}"
    NORMALIZE output_inside_syscall_input)
  cmake_path(IS_PREFIX next_defaults_syscall_output_root "${${input}}"
    NORMALIZE syscall_input_inside_output)
  if(output_inside_syscall_input OR syscall_input_inside_output)
    message(FATAL_ERROR
      "Original defaults syscall build directory overlaps ${${input}}")
  endif()
endforeach()
foreach(tool NEXT_CLANG NEXT_LIBC_DEFAULTS_SYSCALL_MC
    NEXT_LIBC_DEFAULTS_SYSCALL_NM NEXT_RUBY)
  file(REAL_PATH "${${tool}}" ${tool}_REAL)
  cmake_path(IS_PREFIX next_defaults_syscall_output_root
    "${${tool}_REAL}" NORMALIZE output_contains_syscall_tool)
  if(output_contains_syscall_tool)
    message(FATAL_ERROR
      "Original defaults syscall build directory overlaps ${tool}: ${${tool}_REAL}")
  endif()
endforeach()

set(next_defaults_syscall_manifest
  "${CMAKE_CURRENT_LIST_DIR}/libc-defaults-syscall-manifest.txt")
set(next_defaults_syscall_checker
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-defaults-syscalls.rb")
set(next_defaults_syscall_test
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-defaults-syscalls.rb")
foreach(input "${CMAKE_CURRENT_LIST_DIR}/DefaultsSyscallTargets.cmake"
    "${next_defaults_syscall_manifest}"
    "${next_defaults_syscall_checker}" "${next_defaults_syscall_test}")
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing original defaults syscall input: ${input}")
  endif()
endforeach()

set(next_defaults_syscall_check_args
  --source-root "${next_defaults_syscall_source_root}"
  --kernel-root "${next_defaults_syscall_kernel_root}"
  --manifest "${next_defaults_syscall_manifest}")
execute_process(
  COMMAND "${NEXT_RUBY}" "${next_defaults_syscall_checker}"
    ${next_defaults_syscall_check_args}
  RESULT_VARIABLE next_defaults_syscall_configure_status
  OUTPUT_VARIABLE next_defaults_syscall_configure_output
  ERROR_VARIABLE next_defaults_syscall_configure_error)
if(NOT next_defaults_syscall_configure_status EQUAL 0)
  message(FATAL_ERROR
    "Original defaults syscall source identity check failed:\n${next_defaults_syscall_configure_output}${next_defaults_syscall_configure_error}")
endif()

set(next_defaults_syscall_manifest_lines)
file(STRINGS "${next_defaults_syscall_manifest}"
  next_defaults_syscall_manifest_lines)
set(next_defaults_syscall_sources)
set(next_defaults_syscall_identity_inputs)
foreach(line IN LISTS next_defaults_syscall_manifest_lines)
  if(line STREQUAL "" OR line MATCHES "^#")
    continue()
  endif()
  string(REPLACE "|" ";" fields "${line}")
  list(GET fields 0 kind)
  list(GET fields 1 root_name)
  list(GET fields 2 relative_path)
  if(root_name STREQUAL "source")
    set(root "${next_defaults_syscall_source_root}")
  else()
    set(root "${next_defaults_syscall_kernel_root}")
  endif()
  if(kind STREQUAL "source")
    list(APPEND next_defaults_syscall_sources "${root}/${relative_path}")
  elseif(kind STREQUAL "makefile" OR kind STREQUAL "header")
    list(APPEND next_defaults_syscall_identity_inputs "${root}/${relative_path}")
  endif()
endforeach()
list(LENGTH next_defaults_syscall_sources next_defaults_syscall_source_count)
if(NOT next_defaults_syscall_source_count EQUAL 13)
  message(FATAL_ERROR
    "Original defaults syscall manifest must select exactly thirteen SFILES")
endif()

set(next_defaults_syscall_include_dirs
  "${next_defaults_syscall_source_root}/libc-34.1/usr.include"
  "${next_defaults_syscall_kernel_root}")
foreach(include_dir IN LISTS next_defaults_syscall_include_dirs)
  if(NOT IS_DIRECTORY "${include_dir}")
    message(FATAL_ERROR
      "Missing original defaults syscall include directory: ${include_dir}")
  endif()
endforeach()

set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_LIST_FILE}"
  "${next_defaults_syscall_checker}"
  "${next_defaults_syscall_test}"
  "${next_defaults_syscall_manifest}"
  "${NEXT_CLANG}" "${NEXT_LIBC_DEFAULTS_SYSCALL_MC}"
  "${NEXT_LIBC_DEFAULTS_SYSCALL_NM}" "${NEXT_RUBY}"
  ${next_defaults_syscall_sources}
  ${next_defaults_syscall_identity_inputs})

add_custom_target(nextstep-original-libc-defaults-syscall-source-identity
  COMMAND "${NEXT_RUBY}" "${next_defaults_syscall_checker}"
    ${next_defaults_syscall_check_args}
  DEPENDS "${next_defaults_syscall_checker}"
    "${next_defaults_syscall_manifest}"
    ${next_defaults_syscall_sources}
    ${next_defaults_syscall_identity_inputs}
  VERBATIM)

set(next_defaults_syscall_build_dir
  "${CMAKE_BINARY_DIR}/libc-defaults-syscalls")
file(MAKE_DIRECTORY "${next_defaults_syscall_build_dir}")
set(next_defaults_syscall_objects)
foreach(source IN LISTS next_defaults_syscall_sources)
  get_filename_component(stem "${source}" NAME_WE)
  set(preprocessed "${next_defaults_syscall_build_dir}/${stem}.pp.s")
  set(object "${next_defaults_syscall_build_dir}/${stem}.o")
  set(include_flags)
  foreach(include_dir IN LISTS next_defaults_syscall_include_dirs)
    list(APPEND include_flags "-I${include_dir}")
  endforeach()
  add_custom_command(OUTPUT "${preprocessed}"
    COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep
      -E -x assembler-with-cpp -DASSEMBLER -D__GNU__=1
      -fgnu-escaped-hash ${include_flags}
      -MD -MF "${preprocessed}.d" "${source}" -o "${preprocessed}"
    DEPENDS "${source}" "${NEXT_CLANG}"
      nextstep-original-libc-defaults-syscall-source-identity
    DEPFILE "${preprocessed}.d" VERBATIM)
  add_custom_command(OUTPUT "${object}"
    COMMAND "${NEXT_LIBC_DEFAULTS_SYSCALL_MC}"
      -triple=m68k-next-nextstep -mcpu=M68040
      -m68k-register-prefix-optional -filetype=obj
      "${preprocessed}" -o "${object}"
    DEPENDS "${preprocessed}" "${NEXT_LIBC_DEFAULTS_SYSCALL_MC}"
    VERBATIM)
  list(APPEND next_defaults_syscall_objects "${object}")
endforeach()

set(next_defaults_syscall_objects_json
  "${next_defaults_syscall_build_dir}/objects.json")
set(next_defaults_syscall_objects_content "{\n  \"object_paths\": [")
set(next_defaults_syscall_first_object TRUE)
foreach(object IN LISTS next_defaults_syscall_objects)
  string(REPLACE "\\" "\\\\" json_object "${object}")
  string(REPLACE "\"" "\\\"" json_object "${json_object}")
  if(next_defaults_syscall_first_object)
    string(APPEND next_defaults_syscall_objects_content
      "\n    \"${json_object}\"")
    set(next_defaults_syscall_first_object FALSE)
  else()
    string(APPEND next_defaults_syscall_objects_content
      ",\n    \"${json_object}\"")
  endif()
endforeach()
string(APPEND next_defaults_syscall_objects_content "\n  ]\n}\n")
file(GENERATE OUTPUT "${next_defaults_syscall_objects_json}"
  CONTENT "${next_defaults_syscall_objects_content}")

add_custom_target(nextstep-original-libc-defaults-syscalls
  COMMAND "${NEXT_RUBY}" "${next_defaults_syscall_checker}"
    ${next_defaults_syscall_check_args}
    --objects-json "${next_defaults_syscall_objects_json}"
    --nm "${NEXT_LIBC_DEFAULTS_SYSCALL_NM}"
  DEPENDS ${next_defaults_syscall_objects}
    nextstep-original-libc-defaults-syscall-source-identity
    "${next_defaults_syscall_checker}"
    "${next_defaults_syscall_manifest}"
    "${NEXT_LIBC_DEFAULTS_SYSCALL_NM}"
  VERBATIM)
add_custom_target(nextstep-test-original-libc-defaults-syscalls
  COMMAND "${NEXT_RUBY}" "${next_defaults_syscall_test}"
    ${next_defaults_syscall_check_args}
  DEPENDS "${next_defaults_syscall_checker}"
    "${next_defaults_syscall_test}"
    "${next_defaults_syscall_manifest}"
  VERBATIM)

message(STATUS
  "Configuring thirteen original next/sys default syscall object providers; no archive or runtime claim")
