# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Output-only maintained build for the archived libc-34.1/threads STD group.

set(NEXT_THREADS_SOURCE_DIR "${NEXT_SOURCE_ROOT}/libc-34.1/libc/threads")
set(NEXT_THREADS_PUBLIC_INCLUDE_DIR "${NEXT_SOURCE_ROOT}/libc-34.1/usr.include")
set(NEXT_THREADS_COMPILER_INCLUDE_DIR "${NEXT_SOURCE_ROOT}/cc-31.1/include")
set(NEXT_THREADS_MACH_INCLUDE_DIR "${NEXT_SOURCE_ROOT}/../NeXTMach/mk-108.1")
set(NEXT_THREADS_STAGE_DIR "${CMAKE_BINARY_DIR}/libc-34.1-threads-stage")
set(NEXT_THREADS_OBJECT_DIR "${CMAKE_BINARY_DIR}/libc-34.1-threads-objects")
set(NEXT_THREADS_ASSEMBLY_DIR "${CMAKE_BINARY_DIR}/libc-34.1-threads-assembly")
set(NEXT_THREADS_RECEIPT_DIR "${CMAKE_BINARY_DIR}/libc-34.1-threads-provenance")
set(NEXT_THREADS_ADAPTER_HELPER "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-threads.rb")
set(NEXT_THREADS_ADAPTER_TEST "${CMAKE_CURRENT_LIST_DIR}/test-libc-threads-adapter.rb")
set(NEXT_THREADS_INLINE_WRAPPER "${NEXT_THREADS_SOURCE_DIR}/cthread_inline")
# The archived wrapper selects threads/machine/cthread_inline.awk even with MACHINE=next.
set(NEXT_THREADS_INLINE_AWK "${NEXT_THREADS_SOURCE_DIR}/machine/cthread_inline.awk")
set(NEXT_THREADS_AR "${NEXT_TOOLCHAIN}/bin/llvm-ar")
set(NEXT_THREADS_RANLIB "${NEXT_TOOLCHAIN}/bin/llvm-ranlib")

# Exact ordered CFILES/SFILES assignments from libc-34.1/libc/threads/Makefile.
set(NEXT_THREADS_CFILES
  cprocs.c cthreads.c threads_data.c mig_support.c stack.c cthreads_sync.c
  cthreads_time.c sched.c ipc.c unix.c spin.c thread.c)
set(NEXT_THREADS_SFILES csw.s lock.s)
set(NEXT_THREADS_OBJECT_MEMBERS
  cprocs.o cthreads.o threads_data.o mig_support.o stack.o cthreads_sync.o
  cthreads_time.o sched.o ipc.o unix.o spin.o thread.o csw.o lock.o)

foreach(input NEXT_THREADS_SOURCE_DIR NEXT_THREADS_PUBLIC_INCLUDE_DIR
    NEXT_THREADS_COMPILER_INCLUDE_DIR NEXT_THREADS_MACH_INCLUDE_DIR)
  if(NOT IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "Missing original libc threads input directory ${input}: ${${input}}")
  endif()
endforeach()
foreach(input NEXT_THREADS_ADAPTER_HELPER NEXT_THREADS_ADAPTER_TEST
    NEXT_THREADS_INLINE_WRAPPER NEXT_THREADS_INLINE_AWK NEXT_CLANG NEXT_RUBY
    NEXT_THREADS_AR NEXT_THREADS_RANLIB)
  if(NOT EXISTS "${${input}}" OR IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "Missing original libc threads input ${input}: ${${input}}")
  endif()
endforeach()
foreach(input Makefile MakedepMTHREAD cthread_internals.h options.h)
  if(NOT EXISTS "${NEXT_THREADS_SOURCE_DIR}/${input}" OR
     IS_DIRECTORY "${NEXT_THREADS_SOURCE_DIR}/${input}")
    message(FATAL_ERROR "Missing archived libc threads recipe input: ${NEXT_THREADS_SOURCE_DIR}/${input}")
  endif()
endforeach()
foreach(input ${NEXT_THREADS_CFILES} ${NEXT_THREADS_SFILES})
  if(input STREQUAL "spin.c" OR input STREQUAL "thread.c" OR
     input STREQUAL "csw.s" OR input STREQUAL "lock.s")
    continue()
  endif()
  if(NOT EXISTS "${NEXT_THREADS_SOURCE_DIR}/${input}" OR
     IS_DIRECTORY "${NEXT_THREADS_SOURCE_DIR}/${input}")
    message(FATAL_ERROR "Missing archived libc threads recipe input: ${NEXT_THREADS_SOURCE_DIR}/${input}")
  endif()
endforeach()
foreach(input next/spin.c next/thread.c next/null_csw.s next/lock.s)
  if(NOT EXISTS "${NEXT_THREADS_SOURCE_DIR}/${input}" OR
     IS_DIRECTORY "${NEXT_THREADS_SOURCE_DIR}/${input}")
    message(FATAL_ERROR "Missing archived libc threads MACHINE=next input: ${NEXT_THREADS_SOURCE_DIR}/${input}")
  endif()
endforeach()
foreach(input NEXT_THREADS_PUBLIC_INCLUDE_DIR NEXT_THREADS_COMPILER_INCLUDE_DIR
    NEXT_THREADS_MACH_INCLUDE_DIR NEXT_SYSROOT)
  if(NOT IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "Missing original libc threads include root ${input}: ${${input}}")
  endif()
endforeach()
get_filename_component(NEXT_THREADS_COMPILER_BINARY "${NEXT_CLANG}" REALPATH)
if(NOT EXISTS "${NEXT_THREADS_COMPILER_BINARY}" OR
   IS_DIRECTORY "${NEXT_THREADS_COMPILER_BINARY}")
  message(FATAL_ERROR "Missing original libc threads compiler binary ${NEXT_THREADS_COMPILER_BINARY}")
endif()

execute_process(
  COMMAND git -C "${CMAKE_SOURCE_DIR}" rev-parse HEAD
  OUTPUT_VARIABLE NEXT_THREADS_OVERLAY_GIT_HASH
  OUTPUT_STRIP_TRAILING_WHITESPACE
  RESULT_VARIABLE NEXT_THREADS_GIT_RESULT)
string(LENGTH "${NEXT_THREADS_OVERLAY_GIT_HASH}" NEXT_THREADS_GIT_HASH_LENGTH)
if(NOT NEXT_THREADS_GIT_RESULT EQUAL 0 OR
   NOT NEXT_THREADS_GIT_HASH_LENGTH EQUAL 40 OR
   NOT NEXT_THREADS_OVERLAY_GIT_HASH MATCHES "^[0-9a-f]+$")
  message(FATAL_ERROR "Could not identify the maintained LLVM overlay Git revision")
endif()

set(NEXT_THREADS_CONFIGURE_INPUTS
  "${NEXT_THREADS_SOURCE_DIR}/Makefile"
  "${NEXT_THREADS_SOURCE_DIR}/MakedepMTHREAD"
  "${NEXT_THREADS_SOURCE_DIR}/cthread_internals.h"
  "${NEXT_THREADS_SOURCE_DIR}/options.h"
  "${NEXT_THREADS_INLINE_WRAPPER}"
  "${NEXT_THREADS_INLINE_AWK}"
  "${NEXT_THREADS_ADAPTER_HELPER}"
  "${NEXT_THREADS_ADAPTER_TEST}"
  "${NEXT_THREADS_SOURCE_DIR}/next/spin.c"
  "${NEXT_THREADS_SOURCE_DIR}/next/thread.c"
  "${NEXT_THREADS_SOURCE_DIR}/next/null_csw.s"
  "${NEXT_THREADS_SOURCE_DIR}/next/lock.s"
  "${NEXT_THREADS_COMPILER_BINARY}")
foreach(source IN LISTS NEXT_THREADS_CFILES NEXT_THREADS_SFILES)
  if(source STREQUAL "spin.c" OR source STREQUAL "thread.c" OR
     source STREQUAL "csw.s" OR source STREQUAL "lock.s")
    continue()
  endif()
  list(APPEND NEXT_THREADS_CONFIGURE_INPUTS "${NEXT_THREADS_SOURCE_DIR}/${source}")
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_THREADS_CONFIGURE_INPUTS})

set(NEXT_THREADS_STAGE_FILES)
foreach(source IN LISTS NEXT_THREADS_CFILES NEXT_THREADS_SFILES)
  list(APPEND NEXT_THREADS_STAGE_FILES "${NEXT_THREADS_STAGE_DIR}/${source}")
endforeach()
list(APPEND NEXT_THREADS_STAGE_FILES
  "${NEXT_THREADS_STAGE_DIR}/cthread_inline.awk"
  "${NEXT_THREADS_STAGE_DIR}/inputs.json"
  "${NEXT_THREADS_STAGE_DIR}/.prepare-libc-threads-fingerprint")
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_THREADS_ADAPTER_HELPER}"
    --action stage
    --source-dir "${NEXT_THREADS_SOURCE_DIR}"
    --cmake-file "${CMAKE_CURRENT_LIST_FILE}"
    --output-dir "${NEXT_THREADS_STAGE_DIR}"
    --overlay-git-hash "${NEXT_THREADS_OVERLAY_GIT_HASH}"
    --compiler "${NEXT_THREADS_COMPILER_BINARY}"
    --optimization-level "${NEXT_OPTIMIZATION_LEVEL}"
    --sysroot "${NEXT_SYSROOT}"
    --public-include-dir "${NEXT_THREADS_PUBLIC_INCLUDE_DIR}"
    --compiler-include-dir "${NEXT_THREADS_COMPILER_INCLUDE_DIR}"
    --mach-include-dir "${NEXT_THREADS_MACH_INCLUDE_DIR}"
  RESULT_VARIABLE NEXT_THREADS_STAGE_RESULT)
if(NOT NEXT_THREADS_STAGE_RESULT EQUAL 0)
  message(FATAL_ERROR "Could not stage original libc/threads compatibility inputs")
endif()

add_custom_target(nextstep-verify-original-libc-threads-integrity
  COMMAND "${NEXT_RUBY}" "${NEXT_THREADS_ADAPTER_HELPER}"
    --action verify-integrity
    --source-dir "${NEXT_THREADS_SOURCE_DIR}"
    --stage-dir "${NEXT_THREADS_STAGE_DIR}"
    --compiler "${NEXT_THREADS_COMPILER_BINARY}"
  DEPENDS "${NEXT_THREADS_COMPILER_BINARY}" ${NEXT_THREADS_STAGE_FILES}
    "${NEXT_THREADS_ADAPTER_HELPER}"
  COMMENT "Verifying original libc/threads compiler and staged inputs"
  VERBATIM)

set(NEXT_THREADS_OBJECTS)
set(NEXT_THREADS_OBJECT_RECEIPTS)
set(NEXT_THREADS_OBJECT_SOURCES ${NEXT_THREADS_CFILES} ${NEXT_THREADS_SFILES})
foreach(source IN LISTS NEXT_THREADS_OBJECT_SOURCES)
  string(REGEX REPLACE "\\.[cs]$" ".o" member "${source}")
  set(object "${NEXT_THREADS_OBJECT_DIR}/${member}")
  set(assembly "${NEXT_THREADS_ASSEMBLY_DIR}/${member}.s")
  set(depfile "${object}.d")
  set(provenance "${object}.provenance.json")
  if(source MATCHES "\\.c$")
    set(mode c)
  else()
    set(mode asm)
  endif()
  add_custom_command(
    OUTPUT "${object}"
    BYPRODUCTS "${assembly}" "${depfile}" "${provenance}"
    COMMAND "${NEXT_RUBY}" "${NEXT_THREADS_ADAPTER_HELPER}"
      --action build-one
      --source-dir "${NEXT_THREADS_SOURCE_DIR}"
      --stage-dir "${NEXT_THREADS_STAGE_DIR}"
      --source-name "${source}"
      --mode "${mode}"
      --assembly-path "${assembly}"
      --object-path "${object}"
      --depfile "${depfile}"
      --provenance-path "${provenance}"
      --compiler "${NEXT_THREADS_COMPILER_BINARY}"
      --optimization-level "${NEXT_OPTIMIZATION_LEVEL}"
      --sysroot "${NEXT_SYSROOT}"
      --public-include-dir "${NEXT_THREADS_PUBLIC_INCLUDE_DIR}"
      --compiler-include-dir "${NEXT_THREADS_COMPILER_INCLUDE_DIR}"
      --mach-include-dir "${NEXT_THREADS_MACH_INCLUDE_DIR}"
      --resource-dir-flag "${NEXT_RUNTIME_RESOURCE_DIR_FLAG}"
    DEPENDS "${NEXT_THREADS_STAGE_DIR}/${source}"
      "${NEXT_THREADS_STAGE_DIR}/inputs.json"
      "${NEXT_THREADS_STAGE_DIR}/cthread_inline.awk"
      "${NEXT_THREADS_ADAPTER_HELPER}"
      "${NEXT_THREADS_COMPILER_BINARY}"
    DEPFILE "${depfile}"
    COMMENT "Building original libc/threads ${member}"
    VERBATIM)
  list(APPEND NEXT_THREADS_OBJECTS "${object}")
  list(APPEND NEXT_THREADS_OBJECT_RECEIPTS "${provenance}")
endforeach()

set(NEXT_THREADS_ARCHIVE
  "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}/libnext-original-libc-threads.a")
set(NEXT_THREADS_BUILD_RECEIPT
  "${NEXT_THREADS_RECEIPT_DIR}/build-receipt.json")
add_custom_command(
  OUTPUT "${NEXT_THREADS_ARCHIVE}" "${NEXT_THREADS_BUILD_RECEIPT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_THREADS_ADAPTER_HELPER}"
    --action archive
    --manifest "${NEXT_THREADS_STAGE_DIR}/inputs.json"
    --archive "${NEXT_THREADS_ARCHIVE}"
    --receipt "${NEXT_THREADS_BUILD_RECEIPT}"
    --object-dir "${NEXT_THREADS_OBJECT_DIR}"
    --ar "${NEXT_THREADS_AR}"
    --ranlib "${NEXT_THREADS_RANLIB}"
  DEPENDS ${NEXT_THREADS_OBJECTS} ${NEXT_THREADS_OBJECT_RECEIPTS}
    "${NEXT_THREADS_STAGE_DIR}/inputs.json"
    "${NEXT_THREADS_ADAPTER_HELPER}"
  COMMENT "Archiving the original 14-member libc/threads STD component"
  VERBATIM)

add_custom_target(next_original_libc_threads
  DEPENDS "${NEXT_THREADS_ARCHIVE}" "${NEXT_THREADS_BUILD_RECEIPT}")
add_dependencies(next_original_libc_threads
  nextstep-verify-original-libc-threads-integrity)
add_custom_target(nextstep-original-libc-threads-object-check
  DEPENDS ${NEXT_THREADS_OBJECTS} ${NEXT_THREADS_OBJECT_RECEIPTS}
    ${NEXT_THREADS_STAGE_FILES})
add_dependencies(nextstep-original-libc-threads-object-check
  nextstep-verify-original-libc-threads-integrity)
add_custom_target(nextstep-test-original-libc-threads-adapter
  COMMAND "${NEXT_RUBY}" "${NEXT_THREADS_ADAPTER_TEST}"
    --helper "${NEXT_THREADS_ADAPTER_HELPER}"
    --source-dir "${NEXT_THREADS_SOURCE_DIR}"
    --cmake-file "${CMAKE_CURRENT_LIST_FILE}"
    --inline-awk "${NEXT_THREADS_INLINE_AWK}"
  DEPENDS ${NEXT_THREADS_CONFIGURE_INPUTS}
    "${NEXT_THREADS_ADAPTER_HELPER}" "${NEXT_THREADS_ADAPTER_TEST}"
  COMMENT "Checking original libc/threads source recipe and inline provenance"
  VERBATIM)

# The original PROF recipe recompiles C units with -pg and preprocesses
# assembly sources with the same PROF_COPTS. Keep all PROF members separate
# from STD and preserve the archived CFILES then SFILES order.
set(NEXT_THREADS_PROF_OBJECT_DIR
  "${CMAKE_BINARY_DIR}/libc-34.1-threads-prof-objects")
set(NEXT_THREADS_PROF_ASSEMBLY_DIR
  "${CMAKE_BINARY_DIR}/libc-34.1-threads-prof-assembly")
set(NEXT_THREADS_PROF_OBJECTS)
set(NEXT_THREADS_PROF_OBJECT_RECEIPTS)
set(NEXT_THREADS_PROF_SOURCES ${NEXT_THREADS_CFILES} ${NEXT_THREADS_SFILES})
foreach(source IN LISTS NEXT_THREADS_PROF_SOURCES)
  if(source MATCHES "\\.c$")
    set(mode c)
    string(REGEX REPLACE "\\.c$" ".o" member "${source}")
  else()
    set(mode asm)
    string(REGEX REPLACE "\\.s$" ".o" member "${source}")
  endif()
  set(object "${NEXT_THREADS_PROF_OBJECT_DIR}/${member}")
  set(assembly "${NEXT_THREADS_PROF_ASSEMBLY_DIR}/${member}.s")
  set(depfile "${object}.d")
  set(provenance "${object}.provenance.json")
  add_custom_command(
    OUTPUT "${object}"
    BYPRODUCTS "${assembly}" "${depfile}" "${provenance}"
    COMMAND "${NEXT_RUBY}" "${NEXT_THREADS_ADAPTER_HELPER}"
      --action build-one --profile
      --source-dir "${NEXT_THREADS_SOURCE_DIR}"
      --stage-dir "${NEXT_THREADS_STAGE_DIR}"
      --source-name "${source}" --mode "${mode}"
      --assembly-path "${assembly}" --object-path "${object}"
      --depfile "${depfile}" --provenance-path "${provenance}"
      --compiler "${NEXT_THREADS_COMPILER_BINARY}"
      --optimization-level "${NEXT_OPTIMIZATION_LEVEL}"
      --sysroot "${NEXT_SYSROOT}"
      --public-include-dir "${NEXT_THREADS_PUBLIC_INCLUDE_DIR}"
      --compiler-include-dir "${NEXT_THREADS_COMPILER_INCLUDE_DIR}"
      --mach-include-dir "${NEXT_THREADS_MACH_INCLUDE_DIR}"
      --resource-dir-flag "${NEXT_RUNTIME_RESOURCE_DIR_FLAG}"
    DEPENDS "${NEXT_THREADS_STAGE_DIR}/${source}"
      "${NEXT_THREADS_STAGE_DIR}/inputs.json"
      "${NEXT_THREADS_STAGE_DIR}/cthread_inline.awk"
      "${NEXT_THREADS_ADAPTER_HELPER}"
      "${NEXT_THREADS_COMPILER_BINARY}"
    DEPFILE "${depfile}"
    COMMENT "Building original libc/threads PROF ${member}"
    VERBATIM)
  list(APPEND NEXT_THREADS_PROF_OBJECTS "${object}")
  list(APPEND NEXT_THREADS_PROF_OBJECT_RECEIPTS "${provenance}")
endforeach()

set(NEXT_THREADS_PROF_ARCHIVE
  "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}/libnext-original-libc-prof-threads.a")
set(NEXT_THREADS_PROF_BUILD_RECEIPT
  "${CMAKE_BINARY_DIR}/libc-34.1-prof/threads/build-receipt.json")
add_custom_command(
  OUTPUT "${NEXT_THREADS_PROF_ARCHIVE}" "${NEXT_THREADS_PROF_BUILD_RECEIPT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_THREADS_ADAPTER_HELPER}"
    --action archive
    --manifest "${NEXT_THREADS_STAGE_DIR}/inputs.json"
    --archive "${NEXT_THREADS_PROF_ARCHIVE}"
    --receipt "${NEXT_THREADS_PROF_BUILD_RECEIPT}"
    --object-dir "${NEXT_THREADS_OBJECT_DIR}"
    --profile-object-dir "${NEXT_THREADS_PROF_OBJECT_DIR}"
    --ar "${NEXT_THREADS_AR}" --ranlib "${NEXT_THREADS_RANLIB}"
  DEPENDS ${NEXT_THREADS_PROF_OBJECTS} ${NEXT_THREADS_PROF_OBJECT_RECEIPTS}
    "${NEXT_THREADS_STAGE_DIR}/inputs.json"
    "${NEXT_THREADS_ADAPTER_HELPER}"
  COMMENT "Archiving original libc/threads PROF C and preprocessed assembly members"
  VERBATIM)
add_custom_target(nextstep-original-libc-prof-threads-build
  DEPENDS "${NEXT_THREADS_PROF_ARCHIVE}" "${NEXT_THREADS_PROF_BUILD_RECEIPT}")
add_dependencies(nextstep-original-libc-prof-threads-build
  nextstep-verify-original-libc-threads-integrity)
