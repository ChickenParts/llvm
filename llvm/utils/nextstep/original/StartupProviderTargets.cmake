# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# The exact 30-source closure prerequisite set measured from original startup reachability.
option(NEXT_ENABLE_ORIGINAL_LIBC_STARTUP_PROVIDERS
  "Build the pinned original libc startup-closure provider subset" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_LIBC_STARTUP_PROVIDERS)
  return()
endif()

foreach(input NEXT_SYSROOT NEXT_LIBC_MACH_KERNEL_ROOT
    NEXT_LIBC_MACH_RELEASE_DIR NEXT_LIBC_MACH_MIG_DIR
    NEXT_LIBC_MACH_MIG_RECEIPT)
  if(NOT EXISTS "${${input}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_STARTUP_PROVIDERS requires explicit original input ${input}")
  endif()
  if(input STREQUAL "NEXT_LIBC_MACH_MIG_RECEIPT")
    if(IS_DIRECTORY "${${input}}")
      message(FATAL_ERROR "${input} must name the qualified MIG receipt file")
    endif()
  elseif(NOT IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "${input} must name an original input directory")
  endif()
  file(REAL_PATH "${${input}}" ${input})
  cmake_path(IS_PREFIX next_output "${${input}}" NORMALIZE
    output_contains_startup_input)
  cmake_path(IS_PREFIX ${input} "${next_output}" NORMALIZE
    startup_input_contains_output)
  if(output_contains_startup_input OR startup_input_contains_output)
    message(FATAL_ERROR
      "Startup provider build directory overlaps original input ${input}")
  endif()
endforeach()
if(NOT TARGET next_original_policy)
  message(FATAL_ERROR
    "Original startup providers require next_original_policy")
endif()
if(NOT TARGET nextstep-original-libc-mach-mig-identity)
  message(FATAL_ERROR
    "Original startup providers require qualified original MIG inputs")
endif()

set(NEXT_LIBC_STARTUP_PROVIDER_MC "${NEXT_TOOLCHAIN}/bin/llvm-mc"
  CACHE FILEPATH "Native MC assembler for original libc startup providers")
set(NEXT_LIBC_STARTUP_PROVIDER_AR "${NEXT_TOOLCHAIN}/bin/llvm-ar"
  CACHE FILEPATH "Native archiver for original libc startup providers")
set(NEXT_LIBC_STARTUP_PROVIDER_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm"
  CACHE FILEPATH "Native symbol inspector for original libc startup providers")
foreach(tool NEXT_CLANG NEXT_LIBC_STARTUP_PROVIDER_MC
    NEXT_LIBC_STARTUP_PROVIDER_AR NEXT_LIBC_STARTUP_PROVIDER_NM NEXT_RUBY)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR "Missing original startup provider tool ${tool}: ${${tool}}")
  endif()
  file(REAL_PATH "${${tool}}" ${tool}_REAL)
  cmake_path(IS_PREFIX next_output "${${tool}_REAL}" NORMALIZE
    output_contains_startup_tool)
  if(output_contains_startup_tool)
    message(FATAL_ERROR "Startup provider build directory overlaps ${tool}")
  endif()
endforeach()
file(REAL_PATH "${NEXT_TOOLCHAIN}/bin/llvm-ar" next_startup_expected_ar)
file(REAL_PATH "${CMAKE_AR}" next_startup_cmake_ar)
file(REAL_PATH "${NEXT_LIBC_STARTUP_PROVIDER_AR}" next_startup_checker_ar)
if(NOT next_startup_cmake_ar STREQUAL next_startup_expected_ar OR
   NOT next_startup_checker_ar STREQUAL next_startup_expected_ar)
  message(FATAL_ERROR
    "Startup provider archives must use NEXT_TOOLCHAIN llvm-ar (${next_startup_expected_ar})")
endif()

set(next_startup_libc_root "${NEXT_SOURCE_ROOT}/libc-34.1/libc")
set(next_startup_manifest
  "${CMAKE_CURRENT_LIST_DIR}/libc-startup-provider-manifest.txt")
set(next_startup_checker
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-startup-providers.rb")
set(next_startup_test
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-startup-providers.rb")
foreach(input "${next_startup_manifest}" "${next_startup_checker}"
    "${next_startup_test}")
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing original startup provider input: ${input}")
  endif()
endforeach()

set(next_startup_roots
  --source-root "${NEXT_SOURCE_ROOT}"
  --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT}"
  --mig-dir "${NEXT_LIBC_MACH_MIG_DIR}"
  --release-dir "${NEXT_LIBC_MACH_RELEASE_DIR}"
  --sysroot "${NEXT_SYSROOT}"
  --manifest "${next_startup_manifest}")
execute_process(
  COMMAND "${NEXT_RUBY}" "${next_startup_checker}" ${next_startup_roots}
  COMMAND_ERROR_IS_FATAL ANY)

set(next_startup_c_sources)
set(next_startup_asm_sources)
set(next_startup_makefiles)
set(next_startup_headers)
file(STRINGS "${next_startup_manifest}" next_startup_manifest_lines)
foreach(line IN LISTS next_startup_manifest_lines)
  if(line STREQUAL "" OR line MATCHES "^#")
    continue()
  endif()
  if(line MATCHES "^SOURCE[ \t]+([^ \t]+)[ \t]+[0-9a-f]+$")
    set(relative_source "${CMAKE_MATCH_1}")
    set(source "${next_startup_libc_root}/${relative_source}")
    if(relative_source MATCHES "\\.c$")
      list(APPEND next_startup_c_sources "${source}")
    elseif(relative_source MATCHES "\\.s$")
      list(APPEND next_startup_asm_sources "${source}")
    else()
      message(FATAL_ERROR "Unexpected startup provider source: ${relative_source}")
    endif()
  elseif(line MATCHES "^MAKEFILE[ \t]+([^ \t]+)[ \t]+[0-9a-f]+$")
    list(APPEND next_startup_makefiles
      "${next_startup_libc_root}/${CMAKE_MATCH_1}")
  elseif(line MATCHES "^HEADER[ \t]+([^ \t]+)[ \t]+([^ \t]+)[ \t]+[0-9a-f]+$")
    set(header_root "${CMAKE_MATCH_1}")
    set(header_relative "${CMAKE_MATCH_2}")
    if(header_root STREQUAL "libc")
      set(header_base "${next_startup_libc_root}")
    elseif(header_root STREQUAL "usr")
      set(header_base "${NEXT_SOURCE_ROOT}/libc-34.1/usr.include")
    elseif(header_root STREQUAL "kernel")
      set(header_base "${NEXT_LIBC_MACH_KERNEL_ROOT}")
    elseif(header_root STREQUAL "mig")
      set(header_base "${NEXT_LIBC_MACH_MIG_DIR}")
    elseif(header_root STREQUAL "release")
      set(header_base "${NEXT_LIBC_MACH_RELEASE_DIR}")
    elseif(header_root STREQUAL "sysroot")
      set(header_base "${NEXT_SYSROOT}")
    else()
      message(FATAL_ERROR "Unexpected startup provider header root: ${header_root}")
    endif()
    list(APPEND next_startup_headers "${header_base}/${header_relative}")
  endif()
endforeach()
list(LENGTH next_startup_c_sources next_startup_c_count)
list(LENGTH next_startup_asm_sources next_startup_asm_count)
list(LENGTH next_startup_makefiles next_startup_makefile_count)
list(LENGTH next_startup_headers next_startup_header_count)
if(NOT next_startup_c_count EQUAL 15 OR NOT next_startup_asm_count EQUAL 15 OR
   NOT next_startup_makefile_count EQUAL 5 OR NOT next_startup_header_count EQUAL 20)
  message(FATAL_ERROR
    "Startup provider manifest must contain 15 C sources, 15 assembly sources, five Makefiles, and 20 headers")
endif()
set(next_startup_identity_inputs
  ${next_startup_c_sources} ${next_startup_asm_sources}
  ${next_startup_makefiles} ${next_startup_headers}
  "${next_startup_manifest}" "${next_startup_checker}" "${next_startup_test}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_CLANG}" "${NEXT_LIBC_STARTUP_PROVIDER_MC}"
  ${next_startup_identity_inputs})
add_custom_target(nextstep-original-libc-startup-provider-source-identity
  COMMAND "${NEXT_RUBY}" "${next_startup_checker}" ${next_startup_roots}
  DEPENDS ${next_startup_identity_inputs}
  VERBATIM)
add_dependencies(nextstep-original-libc-startup-provider-source-identity
  nextstep-original-libc-mach-mig-identity)

set(next_startup_c_include_dirs
  "${NEXT_SOURCE_ROOT}/libc-34.1/libc"
  "${NEXT_SOURCE_ROOT}/libc-34.1/usr.include"
  "${NEXT_LIBC_MACH_KERNEL_ROOT}"
  "${NEXT_LIBC_MACH_MIG_DIR}"
  "${NEXT_LIBC_MACH_RELEASE_DIR}")
set(next_startup_asm_common_include_dirs
  "${NEXT_SOURCE_ROOT}/libc-34.1/usr.include"
  "${NEXT_SOURCE_ROOT}/libc-34.1/libc/next/sys"
  "${NEXT_SOURCE_ROOT}/libc-34.1/libc/next"
  "${NEXT_LIBC_MACH_KERNEL_ROOT}"
  "${NEXT_LIBC_MACH_MIG_DIR}"
  "${NEXT_LIBC_MACH_RELEASE_DIR}")
foreach(include_dir IN LISTS next_startup_c_include_dirs
    next_startup_asm_common_include_dirs)
  if(NOT IS_DIRECTORY "${include_dir}")
    message(FATAL_ERROR
      "Missing original startup provider include directory: ${include_dir}")
  endif()
endforeach()

set(next_startup_build_dir "${CMAKE_BINARY_DIR}/libc-startup-providers")
file(MAKE_DIRECTORY "${next_startup_build_dir}")
set(next_startup_asm_objects)
foreach(source IN LISTS next_startup_asm_sources)
  file(RELATIVE_PATH relative_source "${next_startup_libc_root}" "${source}")
  string(REPLACE "/" "-" stem "${relative_source}")
  string(REGEX REPLACE "\\.s$" "" stem "${stem}")
  set(preprocessed "${next_startup_build_dir}/${stem}.pp.s")
  set(object "${next_startup_build_dir}/${stem}.o")
  get_filename_component(source_dir "${source}" DIRECTORY)
  set(include_dirs "${source_dir}" ${next_startup_asm_common_include_dirs})
  list(REMOVE_DUPLICATES include_dirs)
  set(include_flags)
  foreach(include_dir IN LISTS include_dirs)
    list(APPEND include_flags "-I${include_dir}")
  endforeach()
  add_custom_command(OUTPUT "${preprocessed}"
    COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep
      -E -x assembler-with-cpp -DASSEMBLER -D__GNU__=1
      -fgnu-escaped-hash ${include_flags}
      -MD -MF "${preprocessed}.d" "${source}" -o "${preprocessed}"
    DEPENDS "${source}" "${NEXT_CLANG}"
      nextstep-original-libc-startup-provider-source-identity
    DEPFILE "${preprocessed}.d" VERBATIM)
  add_custom_command(OUTPUT "${object}"
    COMMAND "${NEXT_LIBC_STARTUP_PROVIDER_MC}"
      -triple=m68k-next-nextstep -mcpu=M68040
      -m68k-register-prefix-optional -filetype=obj
      "${preprocessed}" -o "${object}"
    DEPENDS "${preprocessed}" "${NEXT_LIBC_STARTUP_PROVIDER_MC}"
    VERBATIM)
  list(APPEND next_startup_asm_objects "${object}")
endforeach()
set_source_files_properties(${next_startup_asm_objects}
  PROPERTIES GENERATED TRUE EXTERNAL_OBJECT TRUE)

add_library(next_original_libc_startup_providers STATIC EXCLUDE_FROM_ALL
  ${next_startup_c_sources} ${next_startup_asm_objects})
set_target_properties(next_original_libc_startup_providers PROPERTIES
  OUTPUT_NAME next-original-libc-startup-providers)
add_dependencies(next_original_libc_startup_providers
  nextstep-original-libc-startup-provider-source-identity)
target_include_directories(next_original_libc_startup_providers BEFORE PRIVATE
  ${next_startup_c_include_dirs})
target_compile_definitions(next_original_libc_startup_providers PRIVATE
  EXPORT_BOOLEAN)
target_compile_options(next_original_libc_startup_providers PRIVATE
  -fnext-pointer-target-qualifier-compat)
target_link_libraries(next_original_libc_startup_providers PRIVATE
  next_original_policy)

add_custom_target(nextstep-original-libc-startup-providers
  COMMAND "${NEXT_RUBY}" "${next_startup_checker}"
    ${next_startup_roots}
    --archive "$<TARGET_FILE:next_original_libc_startup_providers>"
    --ar "${NEXT_LIBC_STARTUP_PROVIDER_AR}"
    --nm "${NEXT_LIBC_STARTUP_PROVIDER_NM}"
  DEPENDS next_original_libc_startup_providers
    nextstep-original-libc-startup-provider-source-identity
    "${next_startup_checker}" "${next_startup_manifest}"
  VERBATIM)
add_dependencies(nextstep-original-libc-startup-providers
  nextstep-original-libc-mach-mig-identity)
add_custom_target(nextstep-test-original-libc-startup-providers
  COMMAND "${NEXT_RUBY}" "${next_startup_test}"
  DEPENDS "${next_startup_checker}" "${next_startup_test}"
    "${next_startup_manifest}"
  VERBATIM)

message(STATUS
  "Configuring the exact 30-source original startup provider subset; no complete libc or runtime claim")
