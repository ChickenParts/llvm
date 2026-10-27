# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Prepare fresh objects from the maintained expanded original libc components.
option(NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_EXPANDED_PREPARE
  "Prepare the selected expanded original libc runtime object set" OFF)

set(NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libc-runtime-expanded-prepare-manifest.json")
set(NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-runtime-expanded.rb")
set(NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-runtime-expanded-prepare.rb")
set(NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_AR "${NEXT_TOOLCHAIN}/bin/llvm-ar")
set(NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_OUTPUT_DIR
  "${CMAKE_BINARY_DIR}/libc-runtime-expanded-prepare")
set(NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_RECEIPT
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_OUTPUT_DIR}/receipt.json")
set(NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_BINDINGS_DIR
  "${CMAKE_BINARY_DIR}/libc-runtime-expanded-prepare-inputs")
set(NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_BINDINGS
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_BINDINGS_DIR}/bindings.json")
set(NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_DEPFILE
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_BINDINGS_DIR}/provider-inputs.d")

foreach(input NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_MANIFEST
    NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_HELPER
    NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_TEST
    NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_AR)
  if(NOT EXISTS "${${input}}" OR IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR
      "Missing expanded original libc preparation input ${input}: ${${input}}")
  endif()
endforeach()

set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_LIST_FILE}"
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_MANIFEST}"
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_HELPER}"
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_TEST}")

add_custom_target(nextstep-test-original-libc-runtime-expanded-prepare
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_TEST}"
    --ar "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_AR}"
  DEPENDS "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_TEST}"
    "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_HELPER}"
    "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_MANIFEST}"
  VERBATIM)

if(NOT NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_EXPANDED_PREPARE)
  return()
endif()

set(next_expanded_prepare_required_options
  NEXT_ENABLE_ORIGINAL_LIBC_ANSI_GROUP
  NEXT_ENABLE_ORIGINAL_LIBC_ANSI_PROVIDERS
  NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_SYSCALLS
  NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_GEN
  NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_STRINGS
  NEXT_ENABLE_ORIGINAL_LIBC_DEFAULTS_RESIDUAL
  NEXT_ENABLE_ORIGINAL_LIBC_ATOF
  NEXT_ENABLE_ORIGINAL_LIBC_PASSWD_PROVIDERS
  NEXT_ENABLE_ORIGINAL_LIBC_STARTUP_PROVIDERS
  NEXT_ENABLE_ORIGINAL_LIBC_SYSCALL_PROVIDERS
  NEXT_ENABLE_ORIGINAL_LIBC_THREADS
  NEXT_LIBC_THREADS_MACHINE_STD_OPTIMIZATION
  NEXT_LIBC_BUILD_MEMORY_CORE
  NEXT_ENABLE_ORIGINAL_LIBC_ALLOCATOR_SUBSET
  NEXT_ENABLE_ORIGINAL_LIBC_STDIO
  NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_VERSION
  NEXT_ENABLE_APPROVED_LIBC_SOURCE_REPAIRS
  NEXT_ENABLE_APPROVED_STRCHR_CHAR_REPAIR)
foreach(required IN LISTS next_expanded_prepare_required_options)
  if(NOT DEFINED ${required} OR NOT ${required})
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_EXPANDED_PREPARE requires ${required}=ON")
  endif()
endforeach()
if(NOT NEXT_OPTIMIZATION_LEVEL MATCHES "^(0|1)$")
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_EXPANDED_PREPARE requires NEXT_OPTIMIZATION_LEVEL=0 or 1")
endif()
if(NOT NEXT_LIBC_PASSWD_NETINFO_DIR OR
   NOT IS_DIRECTORY "${NEXT_LIBC_PASSWD_NETINFO_DIR}")
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_EXPANDED_PREPARE requires NEXT_LIBC_PASSWD_NETINFO_DIR")
endif()
foreach(input NEXT_SOURCE_ROOT NEXT_LIBC_MACH_MIG_DIR
    NEXT_LIBC_PASSWD_NETINFO_DIR)
  if(NOT IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_EXPANDED_PREPARE requires directory ${input}: ${${input}}")
  endif()
  file(REAL_PATH "${${input}}" ${input}_REAL)
endforeach()
file(REAL_PATH "${CMAKE_BINARY_DIR}" next_expanded_prepare_build_root)
file(REAL_PATH "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_AR}"
  NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_AR_REAL)

set(next_expanded_prepare_output_dir
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_OUTPUT_DIR}")
set(next_expanded_prepare_bindings_dir
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_BINDINGS_DIR}")
foreach(path_var next_expanded_prepare_output_dir
    next_expanded_prepare_bindings_dir)
  cmake_path(ABSOLUTE_PATH ${path_var}
    BASE_DIRECTORY "${next_expanded_prepare_build_root}" NORMALIZE
    OUTPUT_VARIABLE ${path_var}_ABSOLUTE)
  cmake_path(IS_PREFIX next_expanded_prepare_build_root
    "${${path_var}_ABSOLUTE}" NORMALIZE
    ${path_var}_inside_build)
  if(NOT ${path_var}_inside_build OR
     "${${path_var}_ABSOLUTE}" STREQUAL "${next_expanded_prepare_build_root}")
    message(FATAL_ERROR
      "Expanded runtime preparation metadata/output must be in a dedicated build-root directory: ${${path_var}_ABSOLUTE}")
  endif()
endforeach()
cmake_path(IS_PREFIX next_expanded_prepare_output_dir_ABSOLUTE
  "${next_expanded_prepare_bindings_dir_ABSOLUTE}" NORMALIZE
  next_expanded_prepare_output_contains_bindings)
cmake_path(IS_PREFIX next_expanded_prepare_bindings_dir_ABSOLUTE
  "${next_expanded_prepare_output_dir_ABSOLUTE}" NORMALIZE
  next_expanded_prepare_bindings_contains_output)
if(next_expanded_prepare_output_contains_bindings OR
   next_expanded_prepare_bindings_contains_output)
  message(FATAL_ERROR
    "Expanded runtime preparation bindings and staged objects must use separate directories")
endif()
if(IS_SYMLINK "${next_expanded_prepare_output_dir_ABSOLUTE}" OR
   IS_SYMLINK "${next_expanded_prepare_bindings_dir_ABSOLUTE}" OR
   IS_SYMLINK "${next_expanded_prepare_bindings_dir_ABSOLUTE}/bindings.json" OR
   IS_SYMLINK "${next_expanded_prepare_bindings_dir_ABSOLUTE}/provider-inputs.d")
  message(FATAL_ERROR
    "Expanded runtime preparation metadata/output paths cannot be symlinks")
endif()
foreach(path_var next_expanded_prepare_output_dir
    next_expanded_prepare_bindings_dir)
  foreach(input NEXT_SOURCE_ROOT_REAL NEXT_LIBC_MACH_MIG_DIR_REAL
      NEXT_LIBC_PASSWD_NETINFO_DIR_REAL)
    cmake_path(IS_PREFIX ${input} "${${path_var}_ABSOLUTE}"
      NORMALIZE expanded_path_inside_input)
    cmake_path(IS_PREFIX ${path_var}_ABSOLUTE "${${input}}"
      NORMALIZE expanded_input_inside_path)
    if(expanded_path_inside_input OR expanded_input_inside_path)
      message(FATAL_ERROR
        "Expanded runtime preparation metadata/output overlaps read-only ${input}: ${${input}}")
    endif()
  endforeach()
endforeach()
set(NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_OUTPUT_DIR
  "${next_expanded_prepare_output_dir_ABSOLUTE}")
set(NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_RECEIPT
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_OUTPUT_DIR}/receipt.json")
set(NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_BINDINGS_DIR
  "${next_expanded_prepare_bindings_dir_ABSOLUTE}")
set(NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_BINDINGS
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_BINDINGS_DIR}/bindings.json")
set(NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_DEPFILE
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_BINDINGS_DIR}/provider-inputs.d")
file(MAKE_DIRECTORY "${next_expanded_prepare_bindings_dir_ABSOLUTE}")

set(next_expanded_prepare_required_targets
  nextstep-original-libc-startup-providers
  nextstep-original-libc-syscall-providers
  nextstep-original-libc-threads
  nextstep-original-libc-mach
  nextstep-original-libc-mach-traps
  nextstep-original-libc-memory-core
  nextstep-original-libc-allocator-subset
  nextstep-original-libc-stdio-groups
  nextstep-original-libc-ansi-group
  nextstep-original-libc-ansi-providers
  nextstep-original-libc-defaults-syscalls
  nextstep-original-libc-defaults-gen
  nextstep-original-libc-defaults-strings
  nextstep-original-libc-defaults-residual
  nextstep-original-libc-atof
  nextstep-original-libc-passwd-providers
  nextstep-original-libc-runtime-version)
set(next_expanded_prepare_check_targets
  nextstep-approved-libc-source-repairs-identity
  nextstep-original-libc-ansi-source-identity
  nextstep-original-libc-ansi-provider-source-identity
  nextstep-original-libc-defaults-syscall-source-identity
  nextstep-original-libc-defaults-gen-source-identity
  nextstep-original-libc-defaults-gen-mig-identity
  nextstep-original-libc-defaults-gen-output-path-identity
  nextstep-original-libc-defaults-strings-source-identity
  nextstep-original-libc-defaults-strings-output-path-identity
  nextstep-original-libc-defaults-residual-source-identity
  nextstep-original-libc-defaults-residual-output-path-identity
  nextstep-original-libc-atof-source-identity
  nextstep-original-libc-atof-output-path-identity
  nextstep-original-libc-passwd-provider-inputs
  nextstep-original-libc-startup-provider-source-identity
  nextstep-original-libc-syscall-provider-source-identity
  nextstep-original-libc-threads-machine-o1-input-identity
  nextstep-original-libc-mach-mig-identity
  nextstep-original-libc-stdio-source-identity
  nextstep-original-libc-runtime-version-input-identity)
foreach(target IN LISTS next_expanded_prepare_required_targets
    next_expanded_prepare_check_targets)
  if(NOT TARGET ${target})
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_RUNTIME_EXPANDED_PREPARE requires target ${target}; enable the complete maintained O0/O1 component profile")
  endif()
endforeach()

file(READ "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_MANIFEST}"
  next_expanded_prepare_manifest_contents)
string(JSON next_expanded_prepare_manifest_format GET
  "${next_expanded_prepare_manifest_contents}" format)
string(JSON next_expanded_prepare_source_count GET
  "${next_expanded_prepare_manifest_contents}" source_count)
string(JSON next_expanded_prepare_member_count LENGTH
  "${next_expanded_prepare_manifest_contents}" members)
string(JSON next_expanded_prepare_group_count LENGTH
  "${next_expanded_prepare_manifest_contents}" group_makefiles)
if(NOT next_expanded_prepare_manifest_format STREQUAL
    "nextstep-original-libc-expanded-prepare-v1" OR
   NOT next_expanded_prepare_source_count EQUAL 241 OR
   NOT next_expanded_prepare_member_count EQUAL 241 OR
   NOT next_expanded_prepare_group_count EQUAL 22)
  message(FATAL_ERROR
    "Expanded runtime preparation manifest must contain the 241 selected members and 22 original group Makefiles")
endif()

set(next_expanded_prepare_manifest_inputs
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_MANIFEST}"
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_HELPER}"
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_TEST}"
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_AR_REAL}")
string(JSON next_expanded_prepare_top_makefile GET
  "${next_expanded_prepare_manifest_contents}" libc_makefile path)
if(next_expanded_prepare_top_makefile MATCHES "(^|/)\\.\\.(/|$)|^/")
  message(FATAL_ERROR
    "Unsafe top-level Makefile path in expanded preparation manifest: ${next_expanded_prepare_top_makefile}")
endif()
list(APPEND next_expanded_prepare_manifest_inputs
  "${NEXT_SOURCE_ROOT_REAL}/${next_expanded_prepare_top_makefile}")
math(EXPR next_expanded_prepare_last_group
  "${next_expanded_prepare_group_count} - 1")
foreach(index RANGE 0 ${next_expanded_prepare_last_group})
  string(JSON makefile_path GET "${next_expanded_prepare_manifest_contents}"
    group_makefiles ${index} path)
  if(makefile_path MATCHES "(^|/)\\.\\.(/|$)|^/")
    message(FATAL_ERROR
      "Unsafe group Makefile path in expanded preparation manifest: ${makefile_path}")
  endif()
  list(APPEND next_expanded_prepare_manifest_inputs
    "${NEXT_SOURCE_ROOT_REAL}/${makefile_path}")
endforeach()

set(next_expanded_prepare_outputs
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_RECEIPT}")
set(next_expanded_prepare_source_inputs)
math(EXPR next_expanded_prepare_last_member
  "${next_expanded_prepare_member_count} - 1")
foreach(index RANGE 0 ${next_expanded_prepare_last_member})
  string(JSON object_name GET "${next_expanded_prepare_manifest_contents}"
    members ${index} name)
  if(NOT object_name MATCHES "^[A-Za-z0-9_.+-]+[.]o$")
    message(FATAL_ERROR
      "Invalid historical object name in expanded preparation manifest: ${object_name}")
  endif()
  list(APPEND next_expanded_prepare_outputs
    "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_OUTPUT_DIR}/objects/${object_name}")

  string(JSON source_path_type TYPE "${next_expanded_prepare_manifest_contents}"
    members ${index} source_path)
  if(source_path_type STREQUAL "STRING")
    string(JSON source_path GET "${next_expanded_prepare_manifest_contents}"
      members ${index} source_path)
    string(JSON source_root GET "${next_expanded_prepare_manifest_contents}"
      members ${index} source_root)
    if(source_path MATCHES "(^|/)\\.\\.(/|$)|^/")
      message(FATAL_ERROR
        "Unsafe source path in expanded preparation manifest: ${source_path}")
    endif()
    if(source_root STREQUAL "source")
      set(source_root_path "${NEXT_SOURCE_ROOT_REAL}")
    elseif(source_root STREQUAL "mig")
      set(source_root_path "${NEXT_LIBC_MACH_MIG_DIR_REAL}")
    elseif(source_root STREQUAL "netinfo")
      set(source_root_path "${NEXT_LIBC_PASSWD_NETINFO_DIR_REAL}")
    else()
      message(FATAL_ERROR
        "Unknown source root in expanded preparation manifest: ${source_root}")
    endif()
    list(APPEND next_expanded_prepare_source_inputs
      "${source_root_path}/${source_path}")
  elseif(NOT source_path_type STREQUAL "NULL")
    message(FATAL_ERROR
      "Invalid source_path value in expanded preparation manifest row ${index}")
  endif()
endforeach()
list(REMOVE_DUPLICATES next_expanded_prepare_outputs)
list(LENGTH next_expanded_prepare_outputs next_expanded_prepare_output_count)
if(NOT next_expanded_prepare_output_count EQUAL 242)
  message(FATAL_ERROR
    "Expanded runtime preparation must produce a receipt and exactly 241 unique objects")
endif()
list(APPEND next_expanded_prepare_manifest_inputs ${next_expanded_prepare_source_inputs})
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${next_expanded_prepare_manifest_inputs})

set(next_expanded_prepare_inventory_paths
  "${CMAKE_BINARY_DIR}/libc-ansi-group/objects.json"
  "${CMAKE_BINARY_DIR}/libc-ansi-providers/objects.json"
  "${CMAKE_BINARY_DIR}/libc-defaults-syscalls/objects.json"
  "${CMAKE_BINARY_DIR}/libc-defaults-gen/objects.json"
  "${CMAKE_BINARY_DIR}/libc-defaults-strings/objects.json"
  "${CMAKE_BINARY_DIR}/libc-defaults-residual/objects.json"
  "${CMAKE_BINARY_DIR}/libc-atof/objects.json"
  "${CMAKE_BINARY_DIR}/libc-passwd-providers/objects.json")
set(next_expanded_prepare_inventory_ids
  ansi_group ansi_providers defaults_syscalls defaults_gen defaults_strings
  defaults_residual atof passwd)
set(next_expanded_prepare_archive_bindings
  "startup_providers=$<TARGET_FILE:next_original_libc_startup_providers>"
  "syscall_providers=$<TARGET_FILE:next_original_libc_syscall_providers>"
  "threads_o1=${NEXT_THREADS_ARCHIVE}"
  "mach_c=$<TARGET_FILE:next_libc_mach>"
  "mach_traps=${NEXT_MACH_TRAPS_ARCHIVE}"
  "memory_core=${NEXT_MEMORY_CORE_ARCHIVE}"
  "allocator_subset=$<TARGET_FILE:next_libc_allocator_subset>"
  "stdio_group=$<TARGET_FILE:next_original_libc_stdio_group>"
  "next_stdio_machine=$<TARGET_FILE:next_original_libc_next_stdio_machine>")
set(next_expanded_prepare_archive_file_dependencies
  "$<TARGET_FILE:next_original_libc_startup_providers>"
  "$<TARGET_FILE:next_original_libc_syscall_providers>"
  "${NEXT_THREADS_ARCHIVE}"
  "$<TARGET_FILE:next_libc_mach>"
  "${NEXT_MACH_TRAPS_ARCHIVE}"
  "${NEXT_MEMORY_CORE_ARCHIVE}"
  "$<TARGET_FILE:next_libc_allocator_subset>"
  "$<TARGET_FILE:next_original_libc_stdio_group>"
  "$<TARGET_FILE:next_original_libc_next_stdio_machine>")
set(next_expanded_prepare_bindings_json
  "{\n  \"profile\": \"${NEXT_OPTIMIZATION_LEVEL}\",\n  \"inventories\": {\n")
list(LENGTH next_expanded_prepare_inventory_ids next_expanded_prepare_inventory_count)
math(EXPR next_expanded_prepare_last_inventory
  "${next_expanded_prepare_inventory_count} - 1")
foreach(index RANGE 0 ${next_expanded_prepare_last_inventory})
  list(GET next_expanded_prepare_inventory_ids ${index} inventory_id)
  list(GET next_expanded_prepare_inventory_paths ${index} inventory_path)
  string(APPEND next_expanded_prepare_bindings_json
    "    \"${inventory_id}\": \"${inventory_path}\"")
  if(NOT index EQUAL next_expanded_prepare_last_inventory)
    string(APPEND next_expanded_prepare_bindings_json ",")
  endif()
  string(APPEND next_expanded_prepare_bindings_json "\n")
endforeach()
string(APPEND next_expanded_prepare_bindings_json "  },\n  \"archives\": {\n")
list(LENGTH next_expanded_prepare_archive_bindings next_expanded_prepare_archive_count)
math(EXPR next_expanded_prepare_last_archive
  "${next_expanded_prepare_archive_count} - 1")
foreach(index RANGE 0 ${next_expanded_prepare_last_archive})
  list(GET next_expanded_prepare_archive_bindings ${index} archive_binding)
  string(REPLACE "=" ";" archive_fields "${archive_binding}")
  list(GET archive_fields 0 archive_id)
  list(GET archive_fields 1 archive_path)
  string(APPEND next_expanded_prepare_bindings_json
    "    \"${archive_id}\": \"${archive_path}\"")
  if(NOT index EQUAL next_expanded_prepare_last_archive)
    string(APPEND next_expanded_prepare_bindings_json ",")
  endif()
  string(APPEND next_expanded_prepare_bindings_json "\n")
endforeach()
string(APPEND next_expanded_prepare_bindings_json
  "  },\n  \"version\": {\n    \"object\": \"$<JOIN:$<TARGET_OBJECTS:next_original_libc_runtime_version>,>\",\n    \"receipt\": \"${NEXT_LIBC_RUNTIME_VERSION_RECEIPT}\"\n  }\n}\n")
file(GENERATE
  OUTPUT "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_BINDINGS}"
  CONTENT "${next_expanded_prepare_bindings_json}")

set(next_expanded_prepare_dependencies
  ${next_expanded_prepare_required_targets}
  ${next_expanded_prepare_check_targets}
  ${next_expanded_prepare_manifest_inputs}
  ${next_expanded_prepare_inventory_paths}
  ${next_expanded_prepare_archive_file_dependencies}
  "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_BINDINGS}"
  "${NEXT_THREADS_ARCHIVE}" "${NEXT_MACH_TRAPS_ARCHIVE}"
  "${NEXT_MEMORY_CORE_ARCHIVE}" "${NEXT_LIBC_RUNTIME_VERSION_RECEIPT}")
add_custom_command(OUTPUT ${next_expanded_prepare_outputs}
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_HELPER}"
    --manifest "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_MANIFEST}"
    --bindings "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_BINDINGS}"
    --source-root "${NEXT_SOURCE_ROOT_REAL}"
    --mig-dir "${NEXT_LIBC_MACH_MIG_DIR_REAL}"
    --netinfo-dir "${NEXT_LIBC_PASSWD_NETINFO_DIR_REAL}"
    --build-root "${next_expanded_prepare_build_root}"
    --ar "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_AR_REAL}"
    --output-dir "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_OUTPUT_DIR}"
    --depfile "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_DEPFILE}"
  DEPENDS ${next_expanded_prepare_dependencies}
    "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_HELPER}"
    "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_MANIFEST}"
  DEPFILE "${NEXT_LIBC_RUNTIME_EXPANDED_PREPARE_DEPFILE}"
  COMMENT "Preparing fresh original libc runtime objects from maintained component outputs"
  VERBATIM)
add_custom_target(nextstep-original-libc-runtime-expanded-prepare
  DEPENDS ${next_expanded_prepare_outputs})

message(STATUS
  "Configuring fresh preparation of 241 original libc runtime members; no combined archive or runtime acceptance claim")
