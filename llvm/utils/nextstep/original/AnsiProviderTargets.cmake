# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# A bounded group of seven original libc providers; the opt-in repair profile
# can select only its hash-verified staged strcmp.s input.
option(NEXT_ENABLE_ORIGINAL_LIBC_ANSI_PROVIDERS
  "Build the selected original libc ANSI and machine-provider objects" OFF)
include("${CMAKE_CURRENT_LIST_DIR}/LibcSourceRepairProfile.cmake")
if(NOT NEXT_ENABLE_ORIGINAL_LIBC_ANSI_PROVIDERS)
  return()
endif()

if(NOT NEXT_SOURCE_ROOT OR NOT IS_DIRECTORY "${NEXT_SOURCE_ROOT}")
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_ANSI_PROVIDERS requires the original NEXT_SOURCE_ROOT")
endif()
if(NOT NEXT_LIBC_MACH_KERNEL_ROOT OR
   NOT IS_DIRECTORY "${NEXT_LIBC_MACH_KERNEL_ROOT}")
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_ANSI_PROVIDERS requires matching kernel headers via NEXT_LIBC_MACH_KERNEL_ROOT")
endif()
if(NOT TARGET next_original_common_policy OR
   NOT TARGET next_original_soft_float_policy)
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_ANSI_PROVIDERS requires the original common and soft-float policies")
endif()

file(REAL_PATH "${NEXT_SOURCE_ROOT}" next_libc_ansi_provider_source_root)
file(REAL_PATH "${NEXT_LIBC_MACH_KERNEL_ROOT}"
  next_libc_ansi_provider_kernel_root)
file(REAL_PATH "${CMAKE_BINARY_DIR}" next_libc_ansi_provider_output)
foreach(input next_libc_ansi_provider_source_root
    next_libc_ansi_provider_kernel_root)
  cmake_path(IS_PREFIX ${input}
    "${next_libc_ansi_provider_output}" NORMALIZE
    provider_output_inside_input)
  cmake_path(IS_PREFIX next_libc_ansi_provider_output
    "${${input}}" NORMALIZE provider_input_inside_output)
  if(provider_output_inside_input OR provider_input_inside_output)
    message(FATAL_ERROR
      "Original ANSI provider build directory overlaps ${${input}}")
  endif()
endforeach()

set(NEXT_LIBC_ANSI_PROVIDER_MC "${NEXT_TOOLCHAIN}/bin/llvm-mc" CACHE FILEPATH
  "Native M68k MC assembler for original libc ANSI providers")
set(NEXT_LIBC_ANSI_PROVIDER_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm" CACHE FILEPATH
  "Native symbol inspector for original libc ANSI providers")
foreach(tool NEXT_CLANG NEXT_LIBC_ANSI_PROVIDER_MC
    NEXT_LIBC_ANSI_PROVIDER_NM NEXT_RUBY)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR "Missing original ANSI provider tool ${tool}: ${${tool}}")
  endif()
  file(REAL_PATH "${${tool}}" ${tool}_REAL)
  cmake_path(IS_PREFIX next_libc_ansi_provider_output
    "${${tool}_REAL}" NORMALIZE provider_output_contains_tool)
  if(provider_output_contains_tool)
    message(FATAL_ERROR
      "Original ANSI provider build directory overlaps ${tool}: ${${tool}_REAL}")
  endif()
endforeach()

set(next_libc_ansi_provider_manifest
  "${CMAKE_CURRENT_LIST_DIR}/libc-ansi-provider-manifest.txt")
set(next_libc_ansi_provider_checker
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-ansi-providers.rb")
set(next_libc_ansi_provider_test
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-ansi-providers.rb")
foreach(input "${CMAKE_CURRENT_LIST_DIR}/AnsiProviderTargets.cmake"
    "${next_libc_ansi_provider_manifest}"
    "${next_libc_ansi_provider_checker}"
    "${next_libc_ansi_provider_test}")
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing original ANSI provider input: ${input}")
  endif()
endforeach()

set(next_libc_ansi_provider_check_args
  --source-root "${next_libc_ansi_provider_source_root}"
  --kernel-root "${next_libc_ansi_provider_kernel_root}"
  --manifest "${next_libc_ansi_provider_manifest}")
execute_process(
  COMMAND "${NEXT_RUBY}" "${next_libc_ansi_provider_checker}"
    ${next_libc_ansi_provider_check_args}
  RESULT_VARIABLE next_libc_ansi_provider_identity_status
  OUTPUT_VARIABLE next_libc_ansi_provider_identity_output
  ERROR_VARIABLE next_libc_ansi_provider_identity_error)
if(NOT next_libc_ansi_provider_identity_status EQUAL 0)
  message(FATAL_ERROR
    "Original ANSI provider source identity check failed:\n${next_libc_ansi_provider_identity_output}${next_libc_ansi_provider_identity_error}")
endif()

set(next_libc_ansi_provider_source_dir
  "${next_libc_ansi_provider_source_root}/libc-34.1/libc")
set(next_libc_ansi_provider_sources
  "${next_libc_ansi_provider_source_dir}/gen/atoi.c"
  "${next_libc_ansi_provider_source_dir}/next/gen/strcmp.s"
  "${next_libc_ansi_provider_source_dir}/next/ansi/memcpy.s"
  "${next_libc_ansi_provider_source_dir}/next/ansi/remove.s"
  "${next_libc_ansi_provider_source_dir}/next/sys/access.s"
  "${next_libc_ansi_provider_source_dir}/next/sys/getrusage.s"
  "${next_libc_ansi_provider_source_dir}/next/sys/open.s")
set(next_libc_ansi_provider_makefiles
  "${next_libc_ansi_provider_source_root}/libc-34.1/Makefile"
  "${next_libc_ansi_provider_source_dir}/Makefile"
  "${next_libc_ansi_provider_source_dir}/gen/Makefile"
  "${next_libc_ansi_provider_source_dir}/next/Makefile"
  "${next_libc_ansi_provider_source_dir}/next/gen/Makefile"
  "${next_libc_ansi_provider_source_dir}/next/ansi/Makefile"
  "${next_libc_ansi_provider_source_dir}/next/sys/Makefile"
  "${next_libc_ansi_provider_source_dir}/compat-sys5/Makefile")
set(next_libc_ansi_provider_headers
  "${next_libc_ansi_provider_source_dir}/next/cframe.h"
  "${next_libc_ansi_provider_source_dir}/next/sys/cframe.h"
  "${next_libc_ansi_provider_source_dir}/next/sys/SYS.h"
  "${next_libc_ansi_provider_source_dir}/next/sys/syscall.h"
  "${next_libc_ansi_provider_kernel_root}/next/syscall_sw.h")
set(next_libc_ansi_provider_inputs
  ${next_libc_ansi_provider_sources}
  ${next_libc_ansi_provider_makefiles}
  ${next_libc_ansi_provider_headers})
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_LIST_DIR}/AnsiProviderTargets.cmake"
  "${next_libc_ansi_provider_checker}"
  "${next_libc_ansi_provider_test}"
  "${next_libc_ansi_provider_manifest}"
  "${NEXT_CLANG}" "${NEXT_LIBC_ANSI_PROVIDER_MC}"
  "${NEXT_LIBC_ANSI_PROVIDER_NM}" "${NEXT_RUBY}"
  ${next_libc_ansi_provider_inputs})
set(next_libc_ansi_provider_repair_dependency)
if(NEXT_ENABLE_APPROVED_LIBC_SOURCE_REPAIRS)
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
    "${NEXT_APPROVED_LIBC_REPAIR_STRCMP_SOURCE}")
  list(APPEND next_libc_ansi_provider_repair_dependency
    nextstep-approved-libc-source-repairs-identity)
endif()

add_custom_target(nextstep-original-libc-ansi-provider-source-identity
  COMMAND "${NEXT_RUBY}" "${next_libc_ansi_provider_checker}"
    ${next_libc_ansi_provider_check_args}
  DEPENDS "${next_libc_ansi_provider_checker}"
    "${next_libc_ansi_provider_manifest}"
    ${next_libc_ansi_provider_inputs}
  VERBATIM)

# libc/gen's original C recipe adds only usr.include. Use both the generic
# historical compiler policy and the existing soft-float policy.
add_library(next_original_libc_ansi_provider_atoi OBJECT EXCLUDE_FROM_ALL
  "${next_libc_ansi_provider_source_dir}/gen/atoi.c")
target_include_directories(next_original_libc_ansi_provider_atoi BEFORE PRIVATE
  "${next_libc_ansi_provider_source_root}/libc-34.1/usr.include")
target_link_libraries(next_original_libc_ansi_provider_atoi PRIVATE
  next_original_common_policy next_original_soft_float_policy)
add_dependencies(next_original_libc_ansi_provider_atoi
  nextstep-original-libc-ansi-provider-source-identity)

# Resolve each group's original CFLAGS relative to its STD_OBJS working
# directory. The matching mk root follows those original paths only where
# the source includes <next/syscall_sw.h>.
set(next_libc_ansi_provider_next_gen_include_dirs
  "${next_libc_ansi_provider_source_dir}/next"
  "${next_libc_ansi_provider_source_root}/libc-34.1/usr.include")
set(next_libc_ansi_provider_next_ansi_include_dirs
  "${next_libc_ansi_provider_source_dir}/next"
  "${next_libc_ansi_provider_source_dir}/next/sys"
  "${next_libc_ansi_provider_source_root}/libc-34.1/usr.include")
set(next_libc_ansi_provider_next_sys_include_dirs
  "${next_libc_ansi_provider_source_root}/libc-34.1/usr.include")

set(next_libc_ansi_provider_build_dir
  "${CMAKE_BINARY_DIR}/libc-ansi-providers")
file(MAKE_DIRECTORY "${next_libc_ansi_provider_build_dir}")
set(next_libc_ansi_provider_asm_objects)
foreach(source IN LISTS next_libc_ansi_provider_sources)
  if(NOT source MATCHES "[.]s$")
    continue()
  endif()
  set(assembly_source "${source}")
  if(NEXT_ENABLE_APPROVED_LIBC_SOURCE_REPAIRS AND
     source STREQUAL "${next_libc_ansi_provider_source_dir}/next/gen/strcmp.s")
    set(assembly_source "${NEXT_APPROVED_LIBC_REPAIR_STRCMP_SOURCE}")
  endif()
  if(source MATCHES "/next/gen/")
    # next/gen/Makefile: -I../.. then -I../../../../usr.include.
    set(source_asm_include_dirs
      ${next_libc_ansi_provider_next_gen_include_dirs})
  elseif(source MATCHES "/next/ansi/")
    # next/ansi/Makefile: -I../.., -I../../sys, then usr.include.
    set(source_asm_include_dirs
      ${next_libc_ansi_provider_next_ansi_include_dirs})
  elseif(source MATCHES "/next/sys/")
    # next/sys/Makefile: -I../../../../usr.include only.
    set(source_asm_include_dirs
      ${next_libc_ansi_provider_next_sys_include_dirs})
  else()
    message(FATAL_ERROR "No original ANSI provider assembly recipe for ${source}")
  endif()
  if(source MATCHES "/next/ansi/remove[.]s$" OR
     source MATCHES "/next/sys/")
    list(APPEND source_asm_include_dirs
      "${next_libc_ansi_provider_kernel_root}")
  endif()
  get_filename_component(stem "${source}" NAME_WE)
  set(preprocessed "${next_libc_ansi_provider_build_dir}/${stem}.pp.s")
  set(object "${next_libc_ansi_provider_build_dir}/${stem}.o")
  set(include_flags)
  foreach(include_dir IN LISTS source_asm_include_dirs)
    if(NOT IS_DIRECTORY "${include_dir}")
      message(FATAL_ERROR
        "Missing original ANSI provider include directory: ${include_dir}")
    endif()
    list(APPEND include_flags "-I${include_dir}")
  endforeach()
  add_custom_command(OUTPUT "${preprocessed}"
    COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep
      -E -x assembler-with-cpp -DASSEMBLER -D__GNU__=1
      -fgnu-escaped-hash ${include_flags}
      -MD -MF "${preprocessed}.d" "${assembly_source}" -o "${preprocessed}"
    DEPENDS "${source}" "${assembly_source}" "${NEXT_CLANG}"
      nextstep-original-libc-ansi-provider-source-identity
      ${next_libc_ansi_provider_repair_dependency}
    DEPFILE "${preprocessed}.d" VERBATIM)
  add_custom_command(OUTPUT "${object}"
    COMMAND "${NEXT_LIBC_ANSI_PROVIDER_MC}"
      -triple=m68k-next-nextstep -mcpu=M68040
      -m68k-register-prefix-optional -filetype=obj
      "${preprocessed}" -o "${object}"
    DEPENDS "${preprocessed}" "${NEXT_LIBC_ANSI_PROVIDER_MC}"
    VERBATIM)
  list(APPEND next_libc_ansi_provider_asm_objects "${object}")
endforeach()

set(next_libc_ansi_provider_objects_json
  "${next_libc_ansi_provider_build_dir}/objects.json")
set(next_libc_ansi_provider_objects_content
  "{\n  \"object_paths\": [\n    \"$<TARGET_OBJECTS:next_original_libc_ansi_provider_atoi>\"")
foreach(object IN LISTS next_libc_ansi_provider_asm_objects)
  string(REPLACE "\\" "\\\\" json_object "${object}")
  string(REPLACE "\"" "\\\"" json_object "${json_object}")
  string(APPEND next_libc_ansi_provider_objects_content
    ",\n    \"${json_object}\"")
endforeach()
string(APPEND next_libc_ansi_provider_objects_content "\n  ]\n}\n")
file(GENERATE OUTPUT "${next_libc_ansi_provider_objects_json}"
  CONTENT "${next_libc_ansi_provider_objects_content}")

add_custom_target(nextstep-original-libc-ansi-providers
  COMMAND "${NEXT_RUBY}" "${next_libc_ansi_provider_checker}"
    ${next_libc_ansi_provider_check_args}
    --objects-json "${next_libc_ansi_provider_objects_json}"
    --nm "${NEXT_LIBC_ANSI_PROVIDER_NM}"
  DEPENDS next_original_libc_ansi_provider_atoi
    ${next_libc_ansi_provider_asm_objects}
    nextstep-original-libc-ansi-provider-source-identity
    ${next_libc_ansi_provider_repair_dependency}
    "${next_libc_ansi_provider_checker}"
    "${next_libc_ansi_provider_manifest}"
    "${NEXT_LIBC_ANSI_PROVIDER_NM}"
  VERBATIM)
add_custom_target(nextstep-test-original-libc-ansi-providers
  COMMAND "${NEXT_RUBY}" "${next_libc_ansi_provider_test}"
    ${next_libc_ansi_provider_check_args}
  DEPENDS "${next_libc_ansi_provider_checker}"
    "${next_libc_ansi_provider_test}"
    "${next_libc_ansi_provider_manifest}"
  VERBATIM)

if(NEXT_ENABLE_APPROVED_LIBC_SOURCE_REPAIRS)
  message(STATUS
    "Configuring seven original libc ANSI provider objects with approved strcmp repair; no complete ANSI archive or runtime claim")
else()
  message(STATUS
    "Configuring seven original libc ANSI provider objects only; no complete ANSI archive or runtime claim")
endif()
