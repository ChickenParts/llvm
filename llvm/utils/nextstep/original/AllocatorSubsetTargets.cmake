# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Optional source-preserving three-member libc/gen allocator subset.
option(NEXT_ENABLE_ORIGINAL_LIBC_ALLOCATOR_SUBSET
  "Build the original libc/gen malloc, cfree, and malloc server subset" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_LIBC_ALLOCATOR_SUBSET)
  return()
endif()

foreach(input NEXT_LIBC_MACH_KERNEL_ROOT NEXT_LIBC_MACH_RELEASE_DIR
    NEXT_LIBC_MACH_MIG_DIR NEXT_LIBC_MACH_MIG_RECEIPT)
  if(NOT EXISTS "${${input}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_ALLOCATOR_SUBSET requires explicit original input ${input}")
  endif()
  file(REAL_PATH "${${input}}" ${input})
  cmake_path(IS_PREFIX next_output "${${input}}" NORMALIZE
    output_contains_allocator_input)
  cmake_path(IS_PREFIX ${input} "${next_output}" NORMALIZE
    allocator_input_contains_output)
  if(output_contains_allocator_input OR allocator_input_contains_output)
    message(FATAL_ERROR
      "Allocator subset build directory overlaps original input ${input}")
  endif()
endforeach()
if(NOT TARGET nextstep-original-libc-mach-mig-identity)
  message(FATAL_ERROR
    "The original allocator subset requires qualified original MIG outputs")
endif()

set(NEXT_LIBC_ALLOCATOR_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm" CACHE FILEPATH
  "Native symbol inspector for original libc allocator subset")
foreach(tool NEXT_LIBC_ALLOCATOR_NM CMAKE_AR)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR "Missing original allocator subset tool ${tool}: ${${tool}}")
  endif()
  file(REAL_PATH "${${tool}}" ${tool}_REAL)
  cmake_path(IS_PREFIX next_output "${${tool}_REAL}" NORMALIZE
    output_contains_allocator_tool)
  if(output_contains_allocator_tool)
    message(FATAL_ERROR "Allocator subset build directory overlaps ${tool}")
  endif()
endforeach()
file(REAL_PATH "${NEXT_TOOLCHAIN}/bin/llvm-ar" next_allocator_expected_ar)
if(NOT CMAKE_AR_REAL STREQUAL next_allocator_expected_ar)
  message(FATAL_ERROR
    "The original allocator archive must use NEXT_TOOLCHAIN llvm-ar (${next_allocator_expected_ar})")
endif()

set(next_allocator_source_dir "${NEXT_SOURCE_ROOT}/libc-34.1/libc/gen")
set(next_allocator_makefile "${next_allocator_source_dir}/Makefile")
set(next_allocator_checker
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-allocator-subset.rb")
foreach(input "${next_allocator_makefile}" "${next_allocator_checker}")
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing original allocator subset input: ${input}")
  endif()
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${next_allocator_makefile}")

# These three sources are members of the original libc/gen CFILES. They are a
# bounded subset only; the original genlib contains seventy STD members.
set(next_allocator_sources
  "${next_allocator_source_dir}/malloc.c"
  "${next_allocator_source_dir}/cfree.c"
  "${next_allocator_source_dir}/malloc_server.c")
set(next_allocator_includes
  "${NEXT_SOURCE_ROOT}/libc-34.1/libc"
  "${NEXT_SOURCE_ROOT}/libc-34.1/usr.include"
  "${NEXT_LIBC_MACH_KERNEL_ROOT}"
  "${NEXT_LIBC_MACH_MIG_DIR}"
  "${NEXT_LIBC_MACH_RELEASE_DIR}"
  "${NEXT_SYSROOT}/usr/include/ansi"
  "${NEXT_SYSROOT}/usr/include/bsd")

add_library(next_libc_allocator_subset STATIC EXCLUDE_FROM_ALL
  ${next_allocator_sources})
set_target_properties(next_libc_allocator_subset PROPERTIES
  OUTPUT_NAME next-original-libc-allocator-subset)
add_dependencies(next_libc_allocator_subset
  nextstep-original-libc-mach-mig-identity)
target_link_libraries(next_libc_allocator_subset PRIVATE next_original_policy)
target_include_directories(next_libc_allocator_subset BEFORE PRIVATE
  ${next_allocator_includes})
target_compile_definitions(next_libc_allocator_subset PRIVATE EXPORT_BOOLEAN)
# This is the already-qualified NeXT pointer-target compatibility mode used by
# the direct source probe; it does not change the archived sources or headers.
target_compile_options(next_libc_allocator_subset PRIVATE
  -fnext-pointer-target-qualifier-compat)

add_custom_target(nextstep-original-libc-allocator-subset
  COMMAND "${NEXT_RUBY}" "${next_allocator_checker}"
    --ar "${CMAKE_AR}" --nm "${NEXT_LIBC_ALLOCATOR_NM}"
    --archive "$<TARGET_FILE:next_libc_allocator_subset>"
    --makefile "${next_allocator_makefile}"
  DEPENDS "${next_allocator_checker}" "${next_allocator_makefile}"
  VERBATIM)
add_dependencies(nextstep-original-libc-allocator-subset
  next_libc_allocator_subset
  nextstep-original-libc-mach-mig-identity)
