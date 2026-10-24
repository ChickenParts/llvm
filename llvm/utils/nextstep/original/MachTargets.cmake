# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Optional source-preserving libc/mach C archive, not a complete static runtime.
set(NEXT_LIBC_MACH_MIG_DIR "" CACHE PATH "Qualified original libc MIG outputs")
set(NEXT_LIBC_MACH_MIG_RECEIPT "" CACHE FILEPATH "Original libc MIG provenance receipt")
set(NEXT_LIBC_MACH_KERNEL_ROOT "" CACHE PATH "Matching original mk source headers")
set(NEXT_LIBC_MACH_RELEASE_DIR "" CACHE PATH "Matching generated kernel release headers")
if(NOT NEXT_LIBC_MACH_MIG_DIR)
  return()
endif()
foreach(input NEXT_LIBC_MACH_MIG_DIR NEXT_LIBC_MACH_MIG_RECEIPT
    NEXT_LIBC_MACH_KERNEL_ROOT NEXT_LIBC_MACH_RELEASE_DIR)
  if(NOT EXISTS "${${input}}")
    message(FATAL_ERROR "Missing original Mach archive input ${input}")
  endif()
  file(REAL_PATH "${${input}}" ${input})
  cmake_path(IS_PREFIX next_output "${${input}}" NORMALIZE output_contains_mach_input)
  cmake_path(IS_PREFIX ${input} "${next_output}" NORMALIZE mach_input_contains_output)
  if(output_contains_mach_input OR mach_input_contains_output)
    message(FATAL_ERROR "Build directory overlaps original Mach archive input ${input}")
  endif()
endforeach()
set(next_mach_checker "${CMAKE_CURRENT_LIST_DIR}/check-libc-mach-mig.rb")
set(next_mach_check_args "${NEXT_LIBC_MACH_MIG_DIR}"
  "${NEXT_LIBC_MACH_MIG_RECEIPT}" "${NEXT_SOURCE_ROOT}"
  "${NEXT_LIBC_MACH_KERNEL_ROOT}" "${NEXT_LIBC_MACH_RELEASE_DIR}")
execute_process(COMMAND "${NEXT_RUBY}" "${next_mach_checker}"
  ${next_mach_check_args} COMMAND_ERROR_IS_FATAL ANY)
add_custom_target(nextstep-original-libc-mach-mig-identity
  COMMAND "${NEXT_RUBY}" "${next_mach_checker}" ${next_mach_check_args}
  DEPENDS "${next_mach_checker}" "${NEXT_LIBC_MACH_MIG_RECEIPT}" VERBATIM)
set(next_mach_sources)
# Exact expanded original libc/mach/Makefile CFILES, keeping generated servers
# in their original relative directory rather than rewriting include directives.
foreach(name exc_u mach_u mach_host_u exc_server servers/netname_u servers/bootstrap_u)
  list(APPEND next_mach_sources "${NEXT_LIBC_MACH_MIG_DIR}/${name}.c")
endforeach()
foreach(name mach_error mach_init mach_data exception exc_catcher msg sbrk slot_name ts_convert compat)
  list(APPEND next_mach_sources "${NEXT_SOURCE_ROOT}/libc-34.1/libc/mach/${name}.c")
endforeach()
add_library(next_libc_mach STATIC EXCLUDE_FROM_ALL ${next_mach_sources})
set_target_properties(next_libc_mach PROPERTIES OUTPUT_NAME next-original-libc-mach)
add_dependencies(next_libc_mach nextstep-original-libc-mach-mig-identity)
target_link_libraries(next_libc_mach PRIVATE next_original_policy)
target_include_directories(next_libc_mach BEFORE PRIVATE
  "${NEXT_SOURCE_ROOT}/libc-34.1/libc"
  "${NEXT_SOURCE_ROOT}/libc-34.1/usr.include"
  "${NEXT_LIBC_MACH_KERNEL_ROOT}" "${NEXT_LIBC_MACH_MIG_DIR}"
  "${NEXT_LIBC_MACH_RELEASE_DIR}"
  "${NEXT_SYSROOT}/usr/include/ansi" "${NEXT_SYSROOT}/usr/include/bsd")
# The original sys/boolean.h explicitly gates TRUE/FALSE behind this switch.
target_compile_definitions(next_libc_mach PRIVATE EXPORT_BOOLEAN)
# This existing opt-in mode covers this archive's header/definition CV mismatch.
set_source_files_properties(
  "${NEXT_SOURCE_ROOT}/libc-34.1/libc/mach/exception.c" PROPERTIES
  COMPILE_OPTIONS -fnext-pointer-target-qualifier-compat)
add_custom_target(nextstep-original-libc-mach DEPENDS next_libc_mach)
add_custom_target(nextstep-test-original-libc-mach-mig
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-libc-mach-mig.rb"
    ${next_mach_check_args} "${CMAKE_BINARY_DIR}"
  VERBATIM)
