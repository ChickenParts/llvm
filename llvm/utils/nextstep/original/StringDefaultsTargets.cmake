# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Focused native object providers for the original NeXTSTEP string routines.
option(NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_STRINGS
  "Build selected unchanged original NeXTSTEP libc string providers" OFF)
option(NEXT_ENABLE_APPROVED_STRCHR_CHAR_REPAIR
  "Use the hash-verified approved derived strchr source" OFF)
if(NEXT_ENABLE_APPROVED_STRCHR_CHAR_REPAIR AND
   NOT NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_STRINGS)
  message(FATAL_ERROR
    "NEXT_ENABLE_APPROVED_STRCHR_CHAR_REPAIR requires NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_STRINGS=ON")
endif()
if(NOT NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_STRINGS)
  return()
endif()
if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "Original defaults string providers require the Ninja generator")
endif()

foreach(required NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SYSROOT
    NEXT_TOOLCHAIN)
  if(NOT DEFINED ${required} OR NOT IS_DIRECTORY "${${required}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_STRINGS requires ${required} to name an existing input directory")
  endif()
  file(REAL_PATH "${${required}}" "${required}_REAL")
endforeach()
file(REAL_PATH "${CMAKE_BINARY_DIR}" next_defaults_strings_output)
foreach(input NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SYSROOT
    NEXT_TOOLCHAIN)
  set(next_defaults_strings_input "${${input}_REAL}")
  cmake_path(IS_PREFIX next_defaults_strings_input
    "${next_defaults_strings_output}" NORMALIZE output_inside_input)
  cmake_path(IS_PREFIX next_defaults_strings_output
    "${next_defaults_strings_input}" NORMALIZE input_inside_output)
  if(output_inside_input OR input_inside_output)
    message(FATAL_ERROR
      "Original defaults strings build directory overlaps canonical ${input}: ${next_defaults_strings_input}")
  endif()
endforeach()

function(next_defaults_strings_reject_symlink_components path description)
  get_filename_component(path_absolute "${path}" ABSOLUTE)
  cmake_path(IS_PREFIX next_defaults_strings_output
    "${path_absolute}" NORMALIZE inside_output)
  if(NOT inside_output)
    message(FATAL_ERROR
      "Original defaults strings ${description} is outside its managed output root: ${path_absolute}")
  endif()
  set(cursor "${path_absolute}")
  while(TRUE)
    if(IS_SYMLINK "${cursor}")
      message(FATAL_ERROR
        "Original defaults strings ${description} contains symlink component: ${cursor}")
    endif()
    if(cursor STREQUAL next_defaults_strings_output)
      break()
    endif()
    get_filename_component(parent "${cursor}" DIRECTORY)
    if(parent STREQUAL cursor)
      message(FATAL_ERROR
        "Original defaults strings ${description} does not reach the managed output root")
    endif()
    set(cursor "${parent}")
  endwhile()
endfunction()

set(next_defaults_strings_build_dir
  "${next_defaults_strings_output}/libc-defaults-strings")
next_defaults_strings_reject_symlink_components(
  "${next_defaults_strings_build_dir}" "build directory")
foreach(managed_file objects.json symbols.json
    strcat.pp.s strcat.pp.s.d strcat.o
    strncat.pp.s strncat.pp.s.d strncat.o
    strchr.pp.s strchr.pp.s.d strchr.o)
  next_defaults_strings_reject_symlink_components(
    "${next_defaults_strings_build_dir}/${managed_file}" "output file")
endforeach()

if(NOT TARGET next_original_common_policy OR
   NOT TARGET next_original_soft_float_policy)
  message(FATAL_ERROR
    "Original defaults string providers require next_original_common_policy and next_original_soft_float_policy")
endif()
foreach(required NEXT_CLANG NEXT_RUBY)
  if(NOT DEFINED ${required} OR NOT EXISTS "${${required}}" OR
     IS_DIRECTORY "${${required}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_STRINGS requires ${required}")
  endif()
endforeach()
set(NEXT_LIBC_DEFAULTS_STRINGS_MC "${NEXT_TOOLCHAIN}/bin/llvm-mc"
  CACHE FILEPATH "Native M68k MC assembler for original string providers")
set(NEXT_LIBC_DEFAULTS_STRINGS_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm"
  CACHE FILEPATH "Native symbol inspector for original string providers")
set(NEXT_LIBC_DEFAULTS_STRINGS_READOBJ "${NEXT_TOOLCHAIN}/bin/llvm-readobj"
  CACHE FILEPATH "Native object ABI inspector for original string providers")
foreach(tool NEXT_CLANG NEXT_LIBC_DEFAULTS_STRINGS_MC
    NEXT_LIBC_DEFAULTS_STRINGS_NM NEXT_LIBC_DEFAULTS_STRINGS_READOBJ
    NEXT_RUBY CMAKE_MAKE_PROGRAM)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR
      "Missing original defaults string provider tool ${tool}: ${${tool}}")
  endif()
  file(REAL_PATH "${${tool}}" next_defaults_strings_tool)
  cmake_path(IS_PREFIX next_defaults_strings_output
    "${next_defaults_strings_tool}" NORMALIZE output_contains_tool)
  if(output_contains_tool)
    message(FATAL_ERROR
      "Original defaults strings build directory overlaps ${tool}: ${next_defaults_strings_tool}")
  endif()
endforeach()

set(next_defaults_strings_manifest
  "${CMAKE_CURRENT_LIST_DIR}/libc-defaults-strings-manifest.txt")
set(next_defaults_strings_checker
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-defaults-strings.rb")
set(next_defaults_strings_test
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-defaults-strings.rb")
set(next_defaults_strings_output_validator
  "${CMAKE_CURRENT_LIST_DIR}/validate-provider-outputs.rb")
foreach(input "${CMAKE_CURRENT_LIST_FILE}"
    "${next_defaults_strings_manifest}"
    "${next_defaults_strings_checker}" "${next_defaults_strings_test}"
    "${next_defaults_strings_output_validator}")
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing original defaults string input: ${input}")
  endif()
endforeach()

set(next_defaults_strings_identity_inputs)
file(STRINGS "${next_defaults_strings_manifest}"
  next_defaults_strings_manifest_lines)
foreach(line IN LISTS next_defaults_strings_manifest_lines)
  if(line STREQUAL "" OR line MATCHES "^#")
    continue()
  endif()
  string(REPLACE "|" ";" fields "${line}")
  list(GET fields 0 kind)
  if(kind STREQUAL "makefile" OR kind STREQUAL "source" OR
     kind STREQUAL "header")
    list(GET fields 1 root_name)
    list(GET fields 2 relative_path)
    if(root_name STREQUAL "source")
      set(root "${NEXT_SOURCE_ROOT_REAL}")
    elseif(root_name STREQUAL "kernel")
      set(root "${NEXT_LIBC_MACH_KERNEL_ROOT_REAL}")
    elseif(root_name STREQUAL "sdk")
      set(root "${NEXT_SYSROOT_REAL}")
    else()
      message(FATAL_ERROR
        "Unsupported defaults string manifest root: ${root_name}")
    endif()
    list(APPEND next_defaults_strings_identity_inputs
      "${root}/${relative_path}")
  endif()
endforeach()

set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_LIST_FILE}"
  "${next_defaults_strings_manifest}"
  "${next_defaults_strings_checker}"
  "${next_defaults_strings_test}"
  "${next_defaults_strings_output_validator}"
  "${NEXT_CLANG}" "${NEXT_LIBC_DEFAULTS_STRINGS_MC}"
  "${NEXT_LIBC_DEFAULTS_STRINGS_NM}" "${NEXT_LIBC_DEFAULTS_STRINGS_READOBJ}"
  "${NEXT_RUBY}" "${CMAKE_MAKE_PROGRAM}"
  ${next_defaults_strings_identity_inputs})

set(next_defaults_strings_check_args
  --source-root "${NEXT_SOURCE_ROOT_REAL}"
  --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_REAL}"
  --sysroot "${NEXT_SYSROOT_REAL}"
  --manifest "${next_defaults_strings_manifest}")
execute_process(
  COMMAND "${NEXT_RUBY}" "${next_defaults_strings_checker}"
    ${next_defaults_strings_check_args}
  RESULT_VARIABLE next_defaults_strings_identity_status
  OUTPUT_VARIABLE next_defaults_strings_identity_output
  ERROR_VARIABLE next_defaults_strings_identity_error)
if(NOT next_defaults_strings_identity_status EQUAL 0)
  message(FATAL_ERROR
    "Original defaults string source identity check failed:\n${next_defaults_strings_identity_output}${next_defaults_strings_identity_error}")
endif()

include("${CMAKE_CURRENT_LIST_DIR}/StrchrCharRepairProfile.cmake")
if(NEXT_ENABLE_APPROVED_STRCHR_CHAR_REPAIR)
  next_defaults_strings_reject_symlink_components(
    "${NEXT_STRCHR_CHAR_REPAIR_OUTPUT_DIR}" "approved strchr repair directory")
  next_defaults_strings_reject_symlink_components(
    "${NEXT_APPROVED_STRCHR_CHAR_REPAIR_SOURCE}" "approved strchr repair source")
endif()

add_custom_target(nextstep-original-libc-defaults-strings-source-identity
  COMMAND "${NEXT_RUBY}" "${next_defaults_strings_checker}"
    ${next_defaults_strings_check_args}
  DEPENDS "${next_defaults_strings_checker}"
    "${next_defaults_strings_manifest}" ${next_defaults_strings_identity_inputs}
  VERBATIM)

set(next_defaults_strings_source_dir
  "${NEXT_SOURCE_ROOT_REAL}/libc-34.1/libc")
set(next_defaults_strings_asm_dir
  "${next_defaults_strings_source_dir}/next/gen")
set(next_defaults_strings_ansi_dir
  "${next_defaults_strings_source_dir}/next/ansi")
set(next_defaults_strings_compat_dir
  "${next_defaults_strings_source_dir}/compat-sys5")
set(next_defaults_strings_usr_include
  "${NEXT_SOURCE_ROOT_REAL}/libc-34.1/usr.include")
set(next_defaults_strings_gen_include_dirs
  "${next_defaults_strings_source_dir}/next"
  "${next_defaults_strings_usr_include}")
set(next_defaults_strings_ansi_include_dirs
  "${next_defaults_strings_source_dir}/next"
  "${next_defaults_strings_source_dir}/next/sys"
  "${next_defaults_strings_usr_include}")
set(next_defaults_strings_compat_include_dirs
  "${next_defaults_strings_usr_include}")
foreach(include_dir IN LISTS next_defaults_strings_gen_include_dirs
    next_defaults_strings_ansi_include_dirs
    next_defaults_strings_compat_include_dirs)
  if(NOT IS_DIRECTORY "${include_dir}")
    message(FATAL_ERROR
      "Missing original defaults string recipe include directory: ${include_dir}")
  endif()
endforeach()

set(next_defaults_strings_objects_json
  "${next_defaults_strings_build_dir}/objects.json")
set(next_defaults_strings_declared_output_args
  --root "${next_defaults_strings_output}"
  --directory "${next_defaults_strings_build_dir}")
foreach(managed_file objects.json symbols.json
    strcat.pp.s strcat.pp.s.d strcat.o
    strncat.pp.s strncat.pp.s.d strncat.o
    strchr.pp.s strchr.pp.s.d strchr.o)
  list(APPEND next_defaults_strings_declared_output_args
    --path "${next_defaults_strings_build_dir}/${managed_file}")
endforeach()
list(APPEND next_defaults_strings_declared_output_args
  ${next_defaults_strings_strchr_repair_output_args})
execute_process(
  COMMAND "${NEXT_RUBY}" "${next_defaults_strings_output_validator}"
    ${next_defaults_strings_declared_output_args}
  RESULT_VARIABLE next_defaults_strings_output_status
  OUTPUT_VARIABLE next_defaults_strings_output_output
  ERROR_VARIABLE next_defaults_strings_output_error)
if(NOT next_defaults_strings_output_status EQUAL 0)
  message(FATAL_ERROR
    "Original defaults string output path validation failed:\n${next_defaults_strings_output_output}${next_defaults_strings_output_error}")
endif()

file(MAKE_DIRECTORY "${next_defaults_strings_build_dir}")
add_custom_target(nextstep-original-libc-defaults-strings-output-path-identity
  COMMAND "${NEXT_RUBY}" "${next_defaults_strings_output_validator}"
    --root "${next_defaults_strings_output}"
    --objects-json "${next_defaults_strings_objects_json}"
    --path "${next_defaults_strings_build_dir}/strcat.pp.s"
    --path "${next_defaults_strings_build_dir}/strcat.pp.s.d"
    --path "${next_defaults_strings_build_dir}/strncat.pp.s"
    --path "${next_defaults_strings_build_dir}/strncat.pp.s.d"
    --path "${next_defaults_strings_build_dir}/strchr.pp.s"
    --path "${next_defaults_strings_build_dir}/strchr.pp.s.d"
    ${next_defaults_strings_strchr_repair_output_args}
  DEPENDS "${next_defaults_strings_output_validator}"
    "${next_defaults_strings_objects_json}"
  VERBATIM)

set(next_defaults_strings_asm_sources
  "${next_defaults_strings_asm_dir}/strcat.s"
  "${next_defaults_strings_asm_dir}/strncat.s")
if(NEXT_ENABLE_APPROVED_STRCHR_CHAR_REPAIR)
  list(APPEND next_defaults_strings_asm_sources
    "${NEXT_APPROVED_STRCHR_CHAR_REPAIR_SOURCE}")
  set(next_defaults_strings_source_identity_targets
    nextstep-original-libc-defaults-strings-source-identity
    nextstep-approved-strchr-char-repair-identity)
else()
  list(APPEND next_defaults_strings_asm_sources
    "${next_defaults_strings_ansi_dir}/strchr.s")
  set(next_defaults_strings_source_identity_targets
    nextstep-original-libc-defaults-strings-source-identity)
endif()
set(next_defaults_strings_asm_objects)
foreach(source IN LISTS next_defaults_strings_asm_sources)
  if(source MATCHES "/next/gen/")
    # next/gen/Makefile: -I../.. then -I../../../../usr.include.
    set(source_include_dirs ${next_defaults_strings_gen_include_dirs})
  else()
    # next/ansi/Makefile: -I../.., -I../../sys, then usr.include.
    set(source_include_dirs ${next_defaults_strings_ansi_include_dirs})
  endif()
  set(include_flags)
  foreach(include_dir IN LISTS source_include_dirs)
    list(APPEND include_flags "-I${include_dir}")
  endforeach()
  get_filename_component(stem "${source}" NAME_WE)
  set(preprocessed "${next_defaults_strings_build_dir}/${stem}.pp.s")
  set(object "${next_defaults_strings_build_dir}/${stem}.o")
  next_defaults_strings_reject_symlink_components(
    "${preprocessed}" "preprocessor output")
  next_defaults_strings_reject_symlink_components(
    "${preprocessed}.d" "preprocessor depfile")
  next_defaults_strings_reject_symlink_components(
    "${object}" "assembler output")
  add_custom_command(OUTPUT "${preprocessed}"
    COMMAND "${NEXT_RUBY}" "${next_defaults_strings_output_validator}"
      --root "${next_defaults_strings_output}"
      --objects-json "${next_defaults_strings_objects_json}"
      --path "${next_defaults_strings_build_dir}/strcat.pp.s"
      --path "${next_defaults_strings_build_dir}/strcat.pp.s.d"
      --path "${next_defaults_strings_build_dir}/strncat.pp.s"
      --path "${next_defaults_strings_build_dir}/strncat.pp.s.d"
      --path "${next_defaults_strings_build_dir}/strchr.pp.s"
      --path "${next_defaults_strings_build_dir}/strchr.pp.s.d"
      ${next_defaults_strings_strchr_repair_output_args}
    COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep
      "--sysroot=${NEXT_SYSROOT_REAL}"
      -E -x assembler-with-cpp -DASSEMBLER -D__GNU__=1
      -fgnu-escaped-hash ${include_flags}
      -MD -MF "${preprocessed}.d" -MT "${stem}.pp.s"
      "${source}" -o "${preprocessed}"
    DEPENDS "${source}" "${NEXT_CLANG}"
      ${next_defaults_strings_source_identity_targets}
    DEPFILE "${preprocessed}.d" VERBATIM)
  add_custom_command(OUTPUT "${object}"
    COMMAND "${NEXT_RUBY}" "${next_defaults_strings_output_validator}"
      --root "${next_defaults_strings_output}"
      --objects-json "${next_defaults_strings_objects_json}"
      --path "${next_defaults_strings_build_dir}/strcat.pp.s"
      --path "${next_defaults_strings_build_dir}/strcat.pp.s.d"
      --path "${next_defaults_strings_build_dir}/strncat.pp.s"
      --path "${next_defaults_strings_build_dir}/strncat.pp.s.d"
      --path "${next_defaults_strings_build_dir}/strchr.pp.s"
      --path "${next_defaults_strings_build_dir}/strchr.pp.s.d"
      ${next_defaults_strings_strchr_repair_output_args}
    COMMAND "${NEXT_LIBC_DEFAULTS_STRINGS_MC}"
      -triple=m68k-next-nextstep -mcpu=M68040
      -m68k-register-prefix-optional -filetype=obj
      "${preprocessed}" -o "${object}"
    DEPENDS "${preprocessed}" "${NEXT_LIBC_DEFAULTS_STRINGS_MC}"
    VERBATIM)
  list(APPEND next_defaults_strings_asm_objects "${object}")
endforeach()
set_source_files_properties(${next_defaults_strings_asm_objects}
  PROPERTIES GENERATED TRUE EXTERNAL_OBJECT TRUE)

set(next_defaults_strings_strrchr
  "${next_defaults_strings_compat_dir}/strrchr.c")
add_library(next_original_libc_defaults_strings_strrchr OBJECT EXCLUDE_FROM_ALL
  "${next_defaults_strings_strrchr}")
target_include_directories(next_original_libc_defaults_strings_strrchr
  BEFORE PRIVATE ${next_defaults_strings_compat_include_dirs})
target_compile_options(next_original_libc_defaults_strings_strrchr PRIVATE -g)
target_link_libraries(next_original_libc_defaults_strings_strrchr PRIVATE
  next_original_common_policy next_original_soft_float_policy)
add_dependencies(next_original_libc_defaults_strings_strrchr
  nextstep-original-libc-defaults-strings-output-path-identity
  nextstep-original-libc-defaults-strings-source-identity)

set(next_defaults_strings_strtok
  "${next_defaults_strings_compat_dir}/strtok.c")
add_library(next_original_libc_defaults_strings_strtok OBJECT EXCLUDE_FROM_ALL
  "${next_defaults_strings_strtok}")
target_include_directories(next_original_libc_defaults_strings_strtok
  BEFORE PRIVATE ${next_defaults_strings_compat_include_dirs})
target_compile_options(next_original_libc_defaults_strings_strtok PRIVATE -g)
# The pinned NeXT header declares strtok's delimiter as const char *, while
# the unchanged original definition uses char *. Keep the already-qualified
# NeXT pointer-target compatibility mode on this source target alone.
target_compile_options(next_original_libc_defaults_strings_strtok PRIVATE
  -fnext-pointer-target-qualifier-compat)
target_link_libraries(next_original_libc_defaults_strings_strtok PRIVATE
  next_original_common_policy next_original_soft_float_policy)
add_dependencies(next_original_libc_defaults_strings_strtok
  nextstep-original-libc-defaults-strings-output-path-identity
  nextstep-original-libc-defaults-strings-source-identity)

set(next_defaults_strings_object_items
  ${next_defaults_strings_asm_objects}
  "$<TARGET_OBJECTS:next_original_libc_defaults_strings_strrchr>"
  "$<TARGET_OBJECTS:next_original_libc_defaults_strings_strtok>")
set(next_defaults_strings_objects_content "{\n  \"object_paths\": [")
set(next_defaults_strings_first_object TRUE)
foreach(object IN LISTS next_defaults_strings_object_items)
  string(REPLACE "\\" "\\\\" json_object "${object}")
  string(REPLACE "\"" "\\\"" json_object "${json_object}")
  if(next_defaults_strings_first_object)
    string(APPEND next_defaults_strings_objects_content
      "\n    \"${json_object}\"")
    set(next_defaults_strings_first_object FALSE)
  else()
    string(APPEND next_defaults_strings_objects_content
      ",\n    \"${json_object}\"")
  endif()
endforeach()
string(APPEND next_defaults_strings_objects_content "\n  ]\n}\n")
file(GENERATE OUTPUT "${next_defaults_strings_objects_json}"
  CONTENT "${next_defaults_strings_objects_content}")

add_custom_target(nextstep-original-libc-defaults-strings
  COMMAND "${NEXT_RUBY}" "${next_defaults_strings_checker}"
    ${next_defaults_strings_check_args}
    ${next_defaults_strings_strchr_repair_check_args}
    --objects-json "${next_defaults_strings_objects_json}"
    --build-root "${CMAKE_BINARY_DIR}"
    --nm "${NEXT_LIBC_DEFAULTS_STRINGS_NM}"
    --readobj "${NEXT_LIBC_DEFAULTS_STRINGS_READOBJ}"
    --ninja "${CMAKE_MAKE_PROGRAM}"
    --symbol-report "${next_defaults_strings_build_dir}/symbols.json"
  DEPENDS ${next_defaults_strings_asm_objects}
    next_original_libc_defaults_strings_strrchr
    next_original_libc_defaults_strings_strtok
    ${next_defaults_strings_source_identity_targets}
    "${next_defaults_strings_checker}" "${next_defaults_strings_manifest}"
    "${NEXT_LIBC_DEFAULTS_STRINGS_NM}"
    "${NEXT_LIBC_DEFAULTS_STRINGS_READOBJ}" "${CMAKE_MAKE_PROGRAM}"
  VERBATIM)
add_custom_target(nextstep-test-original-libc-defaults-strings
  COMMAND "${NEXT_RUBY}" "${next_defaults_strings_test}"
    --source-root "${NEXT_SOURCE_ROOT_REAL}"
    --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_REAL}"
    --sysroot "${NEXT_SYSROOT_REAL}"
    --manifest "${next_defaults_strings_manifest}"
    --test-root "${next_defaults_strings_build_dir}"
  DEPENDS "${next_defaults_strings_checker}"
    "${next_defaults_strings_test}" "${next_defaults_strings_manifest}"
    ${next_defaults_strings_identity_inputs}
  VERBATIM)

message(STATUS
  "Configuring five unchanged original string provider objects; compat-sys5 strrchr wins the historical flat overwrite, with no archive or runtime claim")
