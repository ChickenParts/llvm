# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Optional source-preserving libc/threads STD archive prerequisite.
option(NEXT_ENABLE_ORIGINAL_LIBC_THREADS
  "Build the original MTHREAD libc/threads archive with native tools" OFF)
option(NEXT_LIBC_THREADS_MACHINE_STD_OPTIMIZATION
  "Compile only original libc/threads/next/thread.c at the STD -O level" OFF)
if(NEXT_LIBC_THREADS_MACHINE_STD_OPTIMIZATION AND
   NOT NEXT_ENABLE_ORIGINAL_LIBC_THREADS)
  message(FATAL_ERROR
    "NEXT_LIBC_THREADS_MACHINE_STD_OPTIMIZATION requires NEXT_ENABLE_ORIGINAL_LIBC_THREADS")
endif()
if(NOT NEXT_ENABLE_ORIGINAL_LIBC_THREADS)
  return()
endif()

foreach(input NEXT_LIBC_MACH_KERNEL_ROOT NEXT_LIBC_MACH_RELEASE_DIR
    NEXT_LIBC_MACH_MIG_DIR NEXT_LIBC_MACH_MIG_RECEIPT)
  if(NOT EXISTS "${${input}}")
    message(FATAL_ERROR
      "NEXT_ENABLE_ORIGINAL_LIBC_THREADS requires explicit original input ${input}")
  endif()
  file(REAL_PATH "${${input}}" ${input})
  cmake_path(IS_PREFIX next_output "${${input}}" NORMALIZE
    output_contains_thread_input)
  cmake_path(IS_PREFIX ${input} "${next_output}" NORMALIZE
    thread_input_contains_output)
  if(output_contains_thread_input OR thread_input_contains_output)
    message(FATAL_ERROR
      "Thread archive build directory overlaps original input ${input}")
  endif()
endforeach()
if(NOT TARGET nextstep-original-libc-mach-mig-identity)
  message(FATAL_ERROR
    "The original thread archive requires qualified original MIG outputs")
endif()

set(NEXT_LIBC_THREADS_CLANG "${NEXT_CLANG}" CACHE FILEPATH
  "Native Clang for original libc/threads sources")
set(NEXT_LIBC_THREADS_MC "${NEXT_TOOLCHAIN}/bin/llvm-mc" CACHE FILEPATH
  "Native MC assembler for original libc/threads sources")
set(NEXT_LIBC_THREADS_AR "${NEXT_TOOLCHAIN}/bin/llvm-ar" CACHE FILEPATH
  "Native archiver for original libc/threads sources")
set(NEXT_LIBC_THREADS_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm" CACHE FILEPATH
  "Native symbol inspector for original libc/threads archive")
foreach(tool NEXT_LIBC_THREADS_CLANG NEXT_LIBC_THREADS_MC
    NEXT_LIBC_THREADS_AR NEXT_LIBC_THREADS_NM)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR "Missing original thread build tool ${tool}: ${${tool}}")
  endif()
  file(REAL_PATH "${${tool}}" ${tool}_REAL)
  cmake_path(IS_PREFIX next_output "${${tool}_REAL}" NORMALIZE
    output_contains_thread_tool)
  if(output_contains_thread_tool)
    message(FATAL_ERROR "Thread archive build directory overlaps ${tool}")
  endif()
endforeach()

set(next_threads_source_dir "${NEXT_SOURCE_ROOT}/libc-34.1/libc/threads")
set(next_threads_machine_dir "${next_threads_source_dir}/next")
set(next_threads_archive_checker
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-threads-archive.rb")
foreach(input "${next_threads_source_dir}/Makefile" "${next_threads_archive_checker}")
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing original thread recipe input: ${input}")
  endif()
endforeach()

if(NEXT_LIBC_THREADS_MACHINE_STD_OPTIMIZATION)
  set(next_threads_machine_abi_manifest
    "${CMAKE_CURRENT_LIST_DIR}/libc-threads-machine-abi-manifest.txt")
  set(next_threads_machine_abi_checker
    "${CMAKE_CURRENT_LIST_DIR}/check-libc-threads-machine-abi.rb")
  set(next_threads_machine_abi_test
    "${CMAKE_CURRENT_LIST_DIR}/test-libc-threads-machine-abi.rb")
  foreach(input "${next_threads_machine_abi_manifest}"
      "${next_threads_machine_abi_checker}" "${next_threads_machine_abi_test}")
    if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
      message(FATAL_ERROR "Missing original machine-thread ABI input: ${input}")
    endif()
  endforeach()

  set(NEXT_LIBC_THREADS_OBJDUMP "${NEXT_TOOLCHAIN}/bin/llvm-objdump"
    CACHE FILEPATH "Object inspector for the original machine-thread ABI guard")
  if(NOT EXISTS "${NEXT_LIBC_THREADS_OBJDUMP}" OR
     IS_DIRECTORY "${NEXT_LIBC_THREADS_OBJDUMP}")
    message(FATAL_ERROR
      "Missing original machine-thread ABI tool NEXT_LIBC_THREADS_OBJDUMP: ${NEXT_LIBC_THREADS_OBJDUMP}")
  endif()
  file(REAL_PATH "${NEXT_LIBC_THREADS_OBJDUMP}" next_threads_abi_objdump_real)
  cmake_path(IS_PREFIX next_output "${next_threads_abi_objdump_real}" NORMALIZE
    output_contains_thread_abi_tool)
  if(output_contains_thread_abi_tool)
    message(FATAL_ERROR
      "Thread archive build directory overlaps NEXT_LIBC_THREADS_OBJDUMP")
  endif()

  set(next_threads_machine_abi_inputs
    "${NEXT_SOURCE_ROOT}/libc-34.1/libc/threads/Makefile"
    "${NEXT_SOURCE_ROOT}/libc-34.1/libc/threads/next/thread.c"
    "${NEXT_SOURCE_ROOT}/libc-34.1/libc/threads/cthread_internals.h"
    "${NEXT_SOURCE_ROOT}/libc-34.1/usr.include/cthreads.h"
    "${next_threads_machine_abi_manifest}"
    "${next_threads_machine_abi_checker}"
    "${next_threads_machine_abi_test}")
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
    ${next_threads_machine_abi_inputs} "${NEXT_LIBC_THREADS_OBJDUMP}")
  execute_process(
    COMMAND "${NEXT_RUBY}" "${next_threads_machine_abi_checker}"
      --source-root "${NEXT_SOURCE_ROOT}"
      --manifest "${next_threads_machine_abi_manifest}"
    COMMAND_ERROR_IS_FATAL ANY)
  add_custom_target(nextstep-original-libc-threads-machine-o1-input-identity
    COMMAND "${NEXT_RUBY}" "${next_threads_machine_abi_checker}"
      --source-root "${NEXT_SOURCE_ROOT}"
      --manifest "${next_threads_machine_abi_manifest}"
    DEPENDS ${next_threads_machine_abi_inputs}
    VERBATIM)
  add_dependencies(nextstep-original-libc-threads-machine-o1-input-identity
    nextstep-original-libc-mach-mig-identity)
endif()

set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${next_threads_source_dir}/Makefile")

# These are the archived Makefile CFILES in their original order. The two
# machine-specific sources remain at their original next/ paths; no staging or
# source edits are performed.
set(next_threads_cfiles
  cprocs.c cthreads.c threads_data.c mig_support.c stack.c cthreads_sync.c
  cthreads_time.c sched.c ipc.c unix.c spin.c thread.c)
set(next_threads_objects)
set(next_threads_includes
  "${NEXT_SOURCE_ROOT}/libc-34.1/libc"
  "${NEXT_SOURCE_ROOT}/libc-34.1/usr.include"
  "${NEXT_LIBC_MACH_KERNEL_ROOT}"
  "${NEXT_LIBC_MACH_MIG_DIR}"
  "${NEXT_LIBC_MACH_RELEASE_DIR}"
  "${NEXT_SYSROOT}/usr/include/ansi"
  "${NEXT_SYSROOT}/usr/include/bsd"
  "${next_threads_source_dir}")
set(next_threads_include_flags)
foreach(include_dir IN LISTS next_threads_includes)
  list(APPEND next_threads_include_flags "-I${include_dir}")
endforeach()
set(next_threads_compile_flags
  --target=m68k-next-nextstep "--sysroot=${NEXT_SYSROOT}"
  -mcpu=M68040 -std=gnu89 -fcommon -fwritable-strings -fno-builtin
  -fno-stack-protector -fno-pic -fno-unwind-tables
  -fno-asynchronous-unwind-tables "-O${NEXT_OPTIMIZATION_LEVEL}"
  -msoft-float -fnext-pointer-target-qualifier-compat
  -DEXPORT_BOOLEAN -DMTHREAD ${next_threads_include_flags})

set(next_threads_build_dir "${CMAKE_BINARY_DIR}/libc-threads")
file(MAKE_DIRECTORY "${next_threads_build_dir}")
set(next_threads_c_objects)
foreach(cfile IN LISTS next_threads_cfiles)
  if(cfile STREQUAL "spin.c" OR cfile STREQUAL "thread.c")
    set(source "${next_threads_machine_dir}/${cfile}")
  else()
    set(source "${next_threads_source_dir}/${cfile}")
  endif()
  if(NOT EXISTS "${source}" OR IS_DIRECTORY "${source}")
    message(FATAL_ERROR "Missing original libc/threads CFILE: ${source}")
  endif()
  get_filename_component(stem "${cfile}" NAME_WE)
  set(object "${next_threads_build_dir}/${stem}.o")
  set(c_compile_flags ${next_threads_compile_flags})
  set(c_compile_dependencies "${source}" "${NEXT_LIBC_THREADS_CLANG}")
  if(cfile STREQUAL "thread.c" AND
     NEXT_LIBC_THREADS_MACHINE_STD_OPTIMIZATION)
    # The original threads STD_COPTS selects -O; this profile applies its O1
    # optimization level only to the machine-specific thread implementation.
    list(APPEND c_compile_flags -O1)
    list(APPEND c_compile_dependencies
      nextstep-original-libc-threads-machine-o1-input-identity)
  endif()
  add_custom_command(OUTPUT "${object}"
    COMMAND "${NEXT_LIBC_THREADS_CLANG}" ${c_compile_flags}
      -c -MD -MF "${object}.d" "${source}" -o "${object}"
    DEPENDS ${c_compile_dependencies}
    DEPFILE "${object}.d" VERBATIM)
  list(APPEND next_threads_c_objects "${object}")
  list(APPEND next_threads_objects "${object}")
endforeach()
add_custom_target(next_original_libc_threads_c_objects
  DEPENDS ${next_threads_c_objects})
add_dependencies(next_original_libc_threads_c_objects
  nextstep-original-libc-mach-mig-identity)
add_custom_target(nextstep-original-libc-threads-c-objects
  DEPENDS next_original_libc_threads_c_objects)

# The original Makefile maps csw.s to next/null_csw.s and lock.s to
# next/lock.s. Keep both inputs and preserve lock.s's real function bodies.
# The Makefile's cthread_inline pass is intentionally not applied: it expects
# compiler-specific jbsr assembly and the archived NeXT awk extension. This
# object target records direct Clang C objects, not exact historical recipe
# parity or runtime qualification.
set(next_threads_sfiles "csw|${next_threads_machine_dir}/null_csw.s"
  "lock|${next_threads_machine_dir}/lock.s")
foreach(entry IN LISTS next_threads_sfiles)
  string(REPLACE "|" ";" fields "${entry}")
  list(GET fields 0 stem)
  list(GET fields 1 source)
  if(NOT EXISTS "${source}" OR IS_DIRECTORY "${source}")
    message(FATAL_ERROR "Missing original libc/threads SFILE: ${source}")
  endif()
  set(preprocessed "${next_threads_build_dir}/${stem}.compiler.s")
  set(object "${next_threads_build_dir}/${stem}.o")
  add_custom_command(OUTPUT "${preprocessed}"
    COMMAND "${NEXT_LIBC_THREADS_CLANG}" --target=m68k-next-nextstep
      "--sysroot=${NEXT_SYSROOT}" -mcpu=M68040 -E
      -x assembler-with-cpp -DASSEMBLER -DMTHREAD ${next_threads_include_flags}
      -MD -MF "${preprocessed}.d" "${source}" -o "${preprocessed}"
    DEPENDS "${source}" "${NEXT_LIBC_THREADS_CLANG}"
    DEPFILE "${preprocessed}.d" VERBATIM)
  add_custom_command(OUTPUT "${object}"
    COMMAND "${NEXT_LIBC_THREADS_MC}" -triple=m68k-next-nextstep
      -mcpu=M68040 -m68k-register-prefix-optional -filetype=obj
      "${preprocessed}" -o "${object}"
    DEPENDS "${preprocessed}" "${NEXT_LIBC_THREADS_MC}" VERBATIM)
  list(APPEND next_threads_objects "${object}")
endforeach()
add_custom_target(next_original_libc_threads_s_objects
  DEPENDS "${next_threads_build_dir}/csw.o"
    "${next_threads_build_dir}/lock.o")
add_dependencies(next_original_libc_threads_s_objects
  nextstep-original-libc-mach-mig-identity)
add_custom_target(nextstep-original-libc-threads-s-objects
  DEPENDS next_original_libc_threads_s_objects)

if(NEXT_LIBC_THREADS_MACHINE_STD_OPTIMIZATION)
  set(next_threads_machine_abi_stamp
    "${next_threads_build_dir}/machine-o1-abi.checked")
  set(next_threads_machine_object "${next_threads_build_dir}/thread.o")
  add_custom_command(OUTPUT "${next_threads_machine_abi_stamp}"
    COMMAND "${NEXT_RUBY}" "${next_threads_machine_abi_checker}"
      --source-root "${NEXT_SOURCE_ROOT}"
      --manifest "${next_threads_machine_abi_manifest}"
      --object "${next_threads_machine_object}"
      --objdump "${NEXT_LIBC_THREADS_OBJDUMP}"
    COMMAND "${CMAKE_COMMAND}" -E touch "${next_threads_machine_abi_stamp}"
    DEPENDS "${next_threads_machine_object}"
      nextstep-original-libc-threads-machine-o1-input-identity
      "${next_threads_machine_abi_manifest}"
      "${next_threads_machine_abi_checker}" "${NEXT_LIBC_THREADS_OBJDUMP}"
    VERBATIM)
  add_custom_target(nextstep-original-libc-threads-machine-o1-abi
    DEPENDS "${next_threads_machine_abi_stamp}")
  add_custom_target(nextstep-test-original-libc-threads-machine-o1-abi
    COMMAND "${NEXT_RUBY}" "${next_threads_machine_abi_test}"
    DEPENDS "${next_threads_machine_abi_checker}"
      "${next_threads_machine_abi_manifest}" "${next_threads_machine_abi_test}"
    VERBATIM)
endif()

set(NEXT_THREADS_ARCHIVE
  "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}/libnext-original-libc-threads.a")
set(next_threads_archive_dependencies ${next_threads_objects}
  "${NEXT_LIBC_THREADS_AR}" "${next_threads_archive_checker}")
if(NEXT_LIBC_THREADS_MACHINE_STD_OPTIMIZATION)
  list(APPEND next_threads_archive_dependencies
    nextstep-original-libc-threads-machine-o1-abi)
endif()
add_custom_command(OUTPUT "${NEXT_THREADS_ARCHIVE}"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}"
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${NEXT_THREADS_ARCHIVE}"
  COMMAND "${NEXT_LIBC_THREADS_AR}" rcs "${NEXT_THREADS_ARCHIVE}"
    ${next_threads_objects}
  COMMAND "${NEXT_RUBY}" "${next_threads_archive_checker}"
    --ar "${NEXT_LIBC_THREADS_AR}" --nm "${NEXT_LIBC_THREADS_NM}"
    --archive "${NEXT_THREADS_ARCHIVE}"
  DEPENDS ${next_threads_archive_dependencies}
  COMMAND_EXPAND_LISTS VERBATIM)
add_custom_target(next_original_libc_threads DEPENDS "${NEXT_THREADS_ARCHIVE}")
add_dependencies(next_original_libc_threads
  nextstep-original-libc-mach-mig-identity
  next_original_libc_threads_c_objects
  next_original_libc_threads_s_objects)
add_custom_target(nextstep-original-libc-threads
  DEPENDS next_original_libc_threads)
