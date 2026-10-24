# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# A bounded original libc/next/sys provider archive, not the complete syslib.
option(NEXT_ENABLE_ORIGINAL_LIBC_SYSCALL_PROVIDERS
  "Build the selected original libc/next/sys syscall providers" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_LIBC_SYSCALL_PROVIDERS)
  return()
endif()

foreach(input NEXT_SYSROOT NEXT_LIBC_MACH_KERNEL_ROOT
    NEXT_LIBC_MACH_RELEASE_DIR NEXT_LIBC_MACH_MIG_DIR
    NEXT_LIBC_MACH_MIG_RECEIPT)
  if(NOT EXISTS "${${input}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_SYSCALL_PROVIDERS requires explicit original input ${input}")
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
    output_contains_syscall_input)
  cmake_path(IS_PREFIX ${input} "${next_output}" NORMALIZE
    syscall_input_contains_output)
  if(output_contains_syscall_input OR syscall_input_contains_output)
    message(FATAL_ERROR
      "Syscall provider build directory overlaps original input ${input}")
  endif()
endforeach()
if(NOT TARGET next_original_policy)
  message(FATAL_ERROR
    "Original syscall providers require next_original_policy")
endif()
if(NOT TARGET nextstep-original-libc-mach-mig-identity)
  message(FATAL_ERROR
    "Original syscall providers require qualified original MIG inputs")
endif()

set(NEXT_LIBC_SYSCALL_PROVIDER_MC "${NEXT_TOOLCHAIN}/bin/llvm-mc"
  CACHE FILEPATH "Native MC assembler for original libc/next/sys providers")
set(NEXT_LIBC_SYSCALL_PROVIDER_AR "${NEXT_TOOLCHAIN}/bin/llvm-ar"
  CACHE FILEPATH "Native archiver for original libc/next/sys providers")
set(NEXT_LIBC_SYSCALL_PROVIDER_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm"
  CACHE FILEPATH "Native symbol inspector for original libc/next/sys providers")
foreach(tool NEXT_CLANG NEXT_LIBC_SYSCALL_PROVIDER_MC
    NEXT_LIBC_SYSCALL_PROVIDER_AR NEXT_LIBC_SYSCALL_PROVIDER_NM NEXT_RUBY)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR "Missing original syscall provider tool ${tool}: ${${tool}}")
  endif()
  file(REAL_PATH "${${tool}}" ${tool}_REAL)
  cmake_path(IS_PREFIX next_output "${${tool}_REAL}" NORMALIZE
    output_contains_syscall_tool)
  if(output_contains_syscall_tool)
    message(FATAL_ERROR
      "Syscall provider build directory overlaps ${tool}")
  endif()
endforeach()

set(next_syscall_source_dir "${NEXT_SOURCE_ROOT}/libc-34.1/libc/next/sys")
set(next_syscall_makefile "${next_syscall_source_dir}/Makefile")
set(next_syscall_manifest
  "${CMAKE_CURRENT_LIST_DIR}/libc-syscall-provider-manifest.txt")
set(next_syscall_checker
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-syscall-providers.rb")
set(next_syscall_test
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-syscall-providers.rb")
foreach(input "${next_syscall_makefile}" "${next_syscall_manifest}"
    "${next_syscall_checker}" "${next_syscall_test}")
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing original syscall provider input: ${input}")
  endif()
endforeach()

set(next_syscall_sources
  "${next_syscall_source_dir}/gettimeofday.c"
  "${next_syscall_source_dir}/getrlimit.s"
  "${next_syscall_source_dir}/write.s"
  "${next_syscall_source_dir}/_exit.s"
  "${next_syscall_source_dir}/cerror.s")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_CLANG}" "${NEXT_LIBC_SYSCALL_PROVIDER_MC}"
  "${next_syscall_makefile}" "${next_syscall_manifest}"
  "${next_syscall_checker}" "${next_syscall_test}" ${next_syscall_sources})

set(next_syscall_source_check_args
  --source-root "${NEXT_SOURCE_ROOT}"
  --manifest "${next_syscall_manifest}")
execute_process(
  COMMAND "${NEXT_RUBY}" "${next_syscall_checker}"
    ${next_syscall_source_check_args}
  COMMAND_ERROR_IS_FATAL ANY)
add_custom_target(nextstep-original-libc-syscall-provider-source-identity
  COMMAND "${NEXT_RUBY}" "${next_syscall_checker}"
    ${next_syscall_source_check_args}
  DEPENDS "${next_syscall_checker}" "${next_syscall_manifest}"
    "${next_syscall_makefile}" ${next_syscall_sources}
  VERBATIM)
add_dependencies(nextstep-original-libc-syscall-provider-source-identity
  nextstep-original-libc-mach-mig-identity)

set(next_syscall_c_source "${next_syscall_source_dir}/gettimeofday.c")
set(next_syscall_asm_sources
  "${next_syscall_source_dir}/getrlimit.s"
  "${next_syscall_source_dir}/write.s"
  "${next_syscall_source_dir}/_exit.s"
  "${next_syscall_source_dir}/cerror.s")
set(next_syscall_asm_include_dirs
  "${NEXT_SOURCE_ROOT}/libc-34.1/usr.include"
  "${NEXT_SOURCE_ROOT}/libc-34.1/libc/next/sys"
  "${NEXT_SOURCE_ROOT}/libc-34.1/libc/next"
  "${NEXT_LIBC_MACH_KERNEL_ROOT}"
  "${NEXT_LIBC_MACH_MIG_DIR}"
  "${NEXT_LIBC_MACH_RELEASE_DIR}")
set(next_syscall_c_include_dirs
  "${NEXT_SOURCE_ROOT}/libc-34.1/libc"
  "${NEXT_SOURCE_ROOT}/libc-34.1/usr.include"
  "${NEXT_LIBC_MACH_KERNEL_ROOT}"
  "${NEXT_LIBC_MACH_MIG_DIR}"
  "${NEXT_LIBC_MACH_RELEASE_DIR}")
foreach(include_dir IN LISTS next_syscall_asm_include_dirs
    next_syscall_c_include_dirs)
  if(NOT IS_DIRECTORY "${include_dir}")
    message(FATAL_ERROR
      "Missing original syscall provider include directory: ${include_dir}")
  endif()
endforeach()

set(next_syscall_build_dir "${CMAKE_BINARY_DIR}/libc-syscall-providers")
file(MAKE_DIRECTORY "${next_syscall_build_dir}")
set(next_syscall_asm_objects)
foreach(source IN LISTS next_syscall_asm_sources)
  get_filename_component(stem "${source}" NAME_WE)
  set(preprocessed "${next_syscall_build_dir}/${stem}.pp.s")
  set(object "${next_syscall_build_dir}/${stem}.o")
  set(include_flags)
  foreach(include_dir IN LISTS next_syscall_asm_include_dirs)
    list(APPEND include_flags "-I${include_dir}")
  endforeach()
  add_custom_command(OUTPUT "${preprocessed}"
    COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep
      -E -x assembler-with-cpp -DASSEMBLER -D__GNU__=1
      -fgnu-escaped-hash ${include_flags}
      -MD -MF "${preprocessed}.d" "${source}" -o "${preprocessed}"
    DEPENDS "${source}" "${NEXT_CLANG}"
      nextstep-original-libc-syscall-provider-source-identity
    DEPFILE "${preprocessed}.d" VERBATIM)
  add_custom_command(OUTPUT "${object}"
    COMMAND "${NEXT_LIBC_SYSCALL_PROVIDER_MC}"
      -triple=m68k-next-nextstep -mcpu=M68040
      -m68k-register-prefix-optional -filetype=obj
      "${preprocessed}" -o "${object}"
    DEPENDS "${preprocessed}" "${NEXT_LIBC_SYSCALL_PROVIDER_MC}"
    VERBATIM)
  list(APPEND next_syscall_asm_objects "${object}")
endforeach()
set_source_files_properties(${next_syscall_asm_objects}
  PROPERTIES GENERATED TRUE EXTERNAL_OBJECT TRUE)

add_library(next_original_libc_syscall_providers STATIC EXCLUDE_FROM_ALL
  "${next_syscall_c_source}" ${next_syscall_asm_objects})
set_target_properties(next_original_libc_syscall_providers PROPERTIES
  OUTPUT_NAME next-original-libc-syscall-providers)
add_dependencies(next_original_libc_syscall_providers
  nextstep-original-libc-syscall-provider-source-identity)
target_include_directories(next_original_libc_syscall_providers BEFORE PRIVATE
  ${next_syscall_c_include_dirs})
target_compile_definitions(next_original_libc_syscall_providers PRIVATE
  EXPORT_BOOLEAN)
target_compile_options(next_original_libc_syscall_providers PRIVATE
  -fnext-pointer-target-qualifier-compat)
target_link_libraries(next_original_libc_syscall_providers PRIVATE
  next_original_policy)

add_custom_target(nextstep-original-libc-syscall-providers
  COMMAND "${NEXT_RUBY}" "${next_syscall_checker}"
    ${next_syscall_source_check_args}
    --archive "$<TARGET_FILE:next_original_libc_syscall_providers>"
    --ar "${NEXT_LIBC_SYSCALL_PROVIDER_AR}"
    --nm "${NEXT_LIBC_SYSCALL_PROVIDER_NM}"
  DEPENDS next_original_libc_syscall_providers
    nextstep-original-libc-syscall-provider-source-identity
    "${next_syscall_checker}" "${next_syscall_manifest}"
  VERBATIM)
add_dependencies(nextstep-original-libc-syscall-providers
  nextstep-original-libc-mach-mig-identity)
add_custom_target(nextstep-test-original-libc-syscall-providers
  COMMAND "${NEXT_RUBY}" "${next_syscall_test}"
  DEPENDS "${next_syscall_checker}" "${next_syscall_test}"
  VERBATIM)

message(STATUS
  "Configuring five original libc/next/sys provider sources only; no complete syslib or runtime claim")
