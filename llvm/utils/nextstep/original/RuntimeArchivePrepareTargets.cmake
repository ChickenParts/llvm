# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage the nine qualified original libc component archives as historical
# basename objects. This unit does not build or index a combined archive.
option(NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_ARCHIVE_PREPARE
  "Prepare the accepted original libc runtime component-object subset" OFF)

set(NEXT_LIBC_RUNTIME_PREPARE_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libc-runtime-archive-prepare-manifest.json")
set(NEXT_LIBC_RUNTIME_PREPARE_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-runtime-archive.rb")
set(NEXT_LIBC_RUNTIME_PREPARE_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-runtime-archive-prepare.rb")
set(NEXT_LIBC_RUNTIME_PREPARE_AR "${NEXT_TOOLCHAIN}/bin/llvm-ar")
set(NEXT_LIBC_RUNTIME_PREPARE_OUTPUT_DIR
  "${CMAKE_BINARY_DIR}/libc-runtime-archive-prepare")
set(NEXT_LIBC_RUNTIME_PREPARE_RECEIPT
  "${NEXT_LIBC_RUNTIME_PREPARE_OUTPUT_DIR}/receipt.json")
foreach(input NEXT_LIBC_RUNTIME_PREPARE_MANIFEST NEXT_LIBC_RUNTIME_PREPARE_HELPER
    NEXT_LIBC_RUNTIME_PREPARE_TEST NEXT_LIBC_RUNTIME_PREPARE_AR)
  if(NOT EXISTS "${${input}}" OR IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR
      "Missing original runtime archive preparation input ${input}: ${${input}}")
  endif()
endforeach()

set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_LIBC_RUNTIME_PREPARE_MANIFEST}"
  "${NEXT_LIBC_RUNTIME_PREPARE_HELPER}"
  "${NEXT_LIBC_RUNTIME_PREPARE_TEST}")

add_custom_target(nextstep-test-original-libc-runtime-archive-prepare
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_RUNTIME_PREPARE_TEST}"
    --ar "${NEXT_LIBC_RUNTIME_PREPARE_AR}"
  DEPENDS "${NEXT_LIBC_RUNTIME_PREPARE_TEST}"
    "${NEXT_LIBC_RUNTIME_PREPARE_HELPER}"
    "${NEXT_LIBC_RUNTIME_PREPARE_MANIFEST}"
  VERBATIM)

if(NOT NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_ARCHIVE_PREPARE)
  return()
endif()

if(NOT NEXT_ENABLE_ORIGINAL_LIBC_STARTUP_PROVIDERS OR
   NOT NEXT_ENABLE_ORIGINAL_LIBC_SYSCALL_PROVIDERS OR
   NOT NEXT_ENABLE_ORIGINAL_LIBC_THREADS OR
   NOT NEXT_LIBC_THREADS_MACHINE_STD_OPTIMIZATION OR
   NOT NEXT_LIBC_BUILD_MEMORY_CORE OR
   NOT NEXT_ENABLE_ORIGINAL_LIBC_ALLOCATOR_SUBSET OR
   NOT NEXT_ENABLE_ORIGINAL_LIBC_STDIO)
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_ARCHIVE_PREPARE requires startup providers, syscall providers, machine-thread O1, memory core, allocator subset, and both stdio groups to be explicitly enabled")
endif()

set(next_runtime_prepare_required_targets
  nextstep-original-libc-mach-mig-identity
  nextstep-original-libc-startup-provider-source-identity
  nextstep-original-libc-syscall-provider-source-identity
  nextstep-original-libc-threads-machine-o1-input-identity
  nextstep-original-libc-stdio-source-identity
  nextstep-original-libc-startup-providers
  nextstep-original-libc-syscall-providers
  next_original_libc_threads
  nextstep-original-libc-mach
  nextstep-original-libc-mach-traps
  nextstep-original-libc-memory-core
  nextstep-original-libc-allocator-subset
  nextstep-original-libc-stdio-group
  nextstep-original-libc-next-stdio-machine)
foreach(target IN LISTS next_runtime_prepare_required_targets)
  if(NOT TARGET ${target})
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_ARCHIVE_PREPARE requires target ${target}; include this module after all accepted component modules")
  endif()
endforeach()
foreach(input NEXT_SOURCE_ROOT NEXT_LIBC_MACH_MIG_DIR)
  if(NOT IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_ARCHIVE_PREPARE requires original input directory ${input}")
  endif()
  file(REAL_PATH "${${input}}" ${input}_REAL)
endforeach()
foreach(input NEXT_THREADS_ARCHIVE NEXT_MACH_TRAPS_ARCHIVE NEXT_MEMORY_CORE_ARCHIVE)
  if(NOT IS_ABSOLUTE "${${input}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_ARCHIVE_PREPARE requires absolute component archive path ${input}")
  endif()
endforeach()

set(next_runtime_prepare_archive_arguments
  --archive "startup_providers=$<TARGET_FILE:next_original_libc_startup_providers>"
  --archive "syscall_providers=$<TARGET_FILE:next_original_libc_syscall_providers>"
  --archive "threads_o1=${NEXT_THREADS_ARCHIVE}"
  --archive "mach_c=$<TARGET_FILE:next_libc_mach>"
  --archive "mach_traps=${NEXT_MACH_TRAPS_ARCHIVE}"
  --archive "memory_core=${NEXT_MEMORY_CORE_ARCHIVE}"
  --archive "allocator_subset=$<TARGET_FILE:next_libc_allocator_subset>"
  --archive "stdio_group=$<TARGET_FILE:next_original_libc_stdio_group>"
  --archive "next_stdio_machine=$<TARGET_FILE:next_original_libc_next_stdio_machine>")

set(next_runtime_prepare_dependencies
  ${next_runtime_prepare_required_targets}
  next_original_libc_startup_providers
  next_original_libc_syscall_providers
  next_libc_mach
  next_original_libc_mach_traps
  next_original_libc_allocator_subset
  next_original_libc_stdio_group
  next_original_libc_next_stdio_machine
  "${NEXT_LIBC_RUNTIME_PREPARE_MANIFEST}"
  "${NEXT_LIBC_RUNTIME_PREPARE_HELPER}"
  "${NEXT_THREADS_ARCHIVE}"
  "${NEXT_MACH_TRAPS_ARCHIVE}"
  "${NEXT_MEMORY_CORE_ARCHIVE}")

file(READ "${NEXT_LIBC_RUNTIME_PREPARE_MANIFEST}"
  next_runtime_prepare_manifest_contents)
set(next_runtime_prepare_identity_inputs)
string(JSON top_makefile_path GET "${next_runtime_prepare_manifest_contents}"
  libc_makefile path)
list(APPEND next_runtime_prepare_identity_inputs
  "${NEXT_SOURCE_ROOT_REAL}/${top_makefile_path}")
string(JSON group_makefile_count LENGTH
  "${next_runtime_prepare_manifest_contents}" group_makefiles)
if(NOT group_makefile_count EQUAL 22)
  message(FATAL_ERROR
    "The accepted runtime preparation manifest must pin all 22 original group Makefiles")
endif()
math(EXPR next_runtime_prepare_last_group "${group_makefile_count} - 1")
foreach(index RANGE 0 ${next_runtime_prepare_last_group})
  string(JSON group_makefile_path GET "${next_runtime_prepare_manifest_contents}"
    group_makefiles ${index} path)
  list(APPEND next_runtime_prepare_identity_inputs
    "${NEXT_SOURCE_ROOT_REAL}/${group_makefile_path}")
endforeach()
string(JSON next_runtime_prepare_member_count LENGTH
  "${next_runtime_prepare_manifest_contents}" members)
if(NOT next_runtime_prepare_member_count EQUAL 113)
  message(FATAL_ERROR
    "The accepted runtime preparation manifest must contain exactly 113 mapped members")
endif()
set(next_runtime_prepare_outputs "${NEXT_LIBC_RUNTIME_PREPARE_RECEIPT}")
math(EXPR next_runtime_prepare_last_member "${next_runtime_prepare_member_count} - 1")
foreach(index RANGE 0 ${next_runtime_prepare_last_member})
  string(JSON historical_member GET "${next_runtime_prepare_manifest_contents}"
    members ${index} historical_archive_member)
  string(JSON source_origin GET "${next_runtime_prepare_manifest_contents}"
    members ${index} source_origin)
  string(JSON source_path GET "${next_runtime_prepare_manifest_contents}"
    members ${index} source)
  if(source_path MATCHES "(^|/)\\.\\.(/|$)" OR source_path MATCHES "^/")
    message(FATAL_ERROR
      "Unsafe source path in runtime preparation manifest: ${source_path}")
  endif()
  if(source_origin STREQUAL "qualified_mig_output")
    set(source_root "${NEXT_LIBC_MACH_MIG_DIR_REAL}")
  elseif(source_origin STREQUAL "original_source" OR
      source_origin STREQUAL "original_makefile_machine_override")
    set(source_root "${NEXT_SOURCE_ROOT_REAL}")
  else()
    message(FATAL_ERROR
      "Unknown source origin in runtime preparation manifest: ${source_origin}")
  endif()
  list(APPEND next_runtime_prepare_identity_inputs "${source_root}/${source_path}")
  if(NOT historical_member MATCHES "^[A-Za-z0-9_.+-]+[.]o$")
    message(FATAL_ERROR
      "Invalid historical object name in runtime preparation manifest: ${historical_member}")
  endif()
  list(APPEND next_runtime_prepare_outputs
    "${NEXT_LIBC_RUNTIME_PREPARE_OUTPUT_DIR}/objects/${historical_member}")
endforeach()
list(REMOVE_DUPLICATES next_runtime_prepare_outputs)
list(APPEND next_runtime_prepare_dependencies ${next_runtime_prepare_identity_inputs})
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${next_runtime_prepare_identity_inputs})

add_custom_command(OUTPUT ${next_runtime_prepare_outputs}
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_RUNTIME_PREPARE_HELPER}"
    --manifest "${NEXT_LIBC_RUNTIME_PREPARE_MANIFEST}"
    --source-root "${NEXT_SOURCE_ROOT_REAL}"
    --mig-dir "${NEXT_LIBC_MACH_MIG_DIR_REAL}"
    --ar "${NEXT_LIBC_RUNTIME_PREPARE_AR}"
    --output-dir "${NEXT_LIBC_RUNTIME_PREPARE_OUTPUT_DIR}"
    ${next_runtime_prepare_archive_arguments}
  DEPENDS ${next_runtime_prepare_dependencies}
  COMMENT "Preparing the accepted original libc runtime object subset"
  COMMAND_EXPAND_LISTS VERBATIM)
add_custom_target(nextstep-original-libc-runtime-prepare
  DEPENDS ${next_runtime_prepare_outputs})
add_dependencies(nextstep-original-libc-runtime-prepare
  nextstep-original-libc-mach-mig-identity)

message(STATUS
  "Configuring preparation of 113 accepted original libc members from nine archives; no combined archive or complete-runtime claim")
