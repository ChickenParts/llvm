# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Build source-derived NeXT libc PROF component archives in the output tree.

set(NEXT_LIBC_PROF_GROUP_DIR "${CMAKE_BINARY_DIR}/libc-34.1-prof/groups")
set(NEXT_LIBC_PROF_GROUP_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-prof-archive.rb")
set(NEXT_LIBC_PROF_GROUP_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libc-static-archive-manifest.txt")

add_custom_target(nextstep-test-libc-prof-archive-check
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_PROF_GROUP_CHECKER}" --self-test
  DEPENDS "${NEXT_LIBC_PROF_GROUP_CHECKER}"
  VERBATIM)

function(next_libc_prof_clone_component source_target profile_target archive_name)
  if(NOT TARGET "${source_target}")
    message(FATAL_ERROR "Missing original libc source component ${source_target}")
  endif()
  get_target_property(sources "${source_target}" SOURCES)
  if(NOT sources)
    message(FATAL_ERROR "Original libc component ${source_target} has no sources")
  endif()

  set(omitted_sources ${ARGN})
  set(profile_sources)
  foreach(source IN LISTS sources)
    get_filename_component(source_name "${source}" NAME)
    if(NOT source_name IN_LIST omitted_sources)
      list(APPEND profile_sources "${source}")
    endif()
  endforeach()

  add_library("${profile_target}" STATIC EXCLUDE_FROM_ALL ${profile_sources})
  set_target_properties("${profile_target}" PROPERTIES
    OUTPUT_NAME "${archive_name}"
    ARCHIVE_OUTPUT_DIRECTORY "${NEXT_LIBC_PROF_GROUP_DIR}")

  foreach(property COMPILE_DEFINITIONS COMPILE_OPTIONS)
    get_target_property(value "${source_target}" "${property}")
    if(value AND NOT value MATCHES "-NOTFOUND$")
      if(property STREQUAL "COMPILE_DEFINITIONS")
        target_compile_definitions("${profile_target}" PRIVATE ${value})
      else()
        target_compile_options("${profile_target}" PRIVATE ${value})
      endif()
    endif()
  endforeach()

  get_target_property(include_dirs "${source_target}" INCLUDE_DIRECTORIES)
  if(include_dirs AND NOT include_dirs MATCHES "-NOTFOUND$")
    target_include_directories("${profile_target}" BEFORE PRIVATE ${include_dirs})
  endif()
  get_target_property(system_include_dirs "${source_target}" SYSTEM_INCLUDE_DIRECTORIES)
  if(system_include_dirs AND NOT system_include_dirs MATCHES "-NOTFOUND$")
    target_include_directories("${profile_target}" SYSTEM PRIVATE ${system_include_dirs})
  endif()
  get_target_property(link_libraries "${source_target}" LINK_LIBRARIES)
  if(link_libraries AND NOT link_libraries MATCHES "-NOTFOUND$")
    target_link_libraries("${profile_target}" PRIVATE ${link_libraries})
  endif()
  target_compile_options("${profile_target}" PRIVATE
    -pg -fno-omit-frame-pointer)
endfunction()

function(next_libc_prof_group_check group target)
  set(receipt "${NEXT_LIBC_PROF_GROUP_DIR}/${group}-receipt.json")
  set(omitted_sources ${ARGN})
  set(omitted_args)
  foreach(source IN LISTS omitted_sources)
    list(APPEND omitted_args --omit-source "${source}")
  endforeach()
  string(REPLACE "/" "-" target_group "${group}")
  add_custom_command(OUTPUT "${receipt}"
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_PROF_GROUP_CHECKER}"
      --group "${group}"
      --archive "$<TARGET_FILE:${target}>"
      --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
      --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
      --libc-root "${NEXT_LIBC_ROOT}/libc"
      --manifest "${NEXT_LIBC_PROF_GROUP_MANIFEST}"
      --receipt "${receipt}"
      ${omitted_args}
    DEPENDS "${target}" "$<TARGET_FILE:${target}>"
      "${NEXT_LIBC_PROF_GROUP_CHECKER}"
      "${NEXT_LIBC_PROF_GROUP_MANIFEST}"
      "${NEXT_LIBC_ROOT}/libc/${group}/Makefile"
      "${NEXT_TOOLCHAIN}/bin/llvm-ar"
      "${NEXT_TOOLCHAIN}/bin/llvm-nm"
      "${NEXT_RUBY}"
    COMMENT "Checking original libc/${group} PROF members and mcount hooks"
    VERBATIM)
  add_custom_target("nextstep-original-libc-prof-${target_group}"
    DEPENDS "${target}" "${receipt}")
  if("gmon.c" IN_LIST omitted_sources)
    add_dependencies("nextstep-original-libc-prof-${target_group}"
      nextstep-original-libc-gmon-prof-runtime)
  endif()
  string(REPLACE "/" "_" asm_target_group "${group}")
  set(asm_target "next_libc_${asm_target_group}_prof_asm")
  if(TARGET "${asm_target}")
    add_dependencies("nextstep-original-libc-prof-${target_group}"
      "${asm_target}")
  endif()
  # next/sys has its own generated 127-member PROF archive rather than an
  # extra-assembly target. Keep the C group receipt behind that recipe gate so
  # the PROF group target cannot appear complete while its SFILES are absent.
  if(group STREQUAL "next/sys")
    add_dependencies("nextstep-original-libc-prof-${target_group}"
      nextstep-original-libc-next-sys-asm-check)
  endif()
  if(group STREQUAL "mach")
    add_dependencies("nextstep-original-libc-prof-${target_group}"
      next_original_libc_prof_mach_traps)
  endif()
endfunction()

# Each profile C archive mirrors the corresponding maintained STD component's
# sources, definitions, include paths, and source-scoped options. The archived
# Makefile's CFILES list and hash still gate every resulting member list.
next_libc_prof_clone_component(next_libc_ansi next_libc_prof_ansi
  "next-original-libc-prof-ansi")
next_libc_prof_group_check(ansi next_libc_prof_ansi)

next_libc_prof_clone_component(next_libc_des next_libc_prof_des
  "next-original-libc-prof-des")
next_libc_prof_group_check(des next_libc_prof_des)
next_libc_prof_clone_component(next_libc_gen next_libc_prof_gen
  "next-original-libc-prof-gen" debug_malloc.c)
next_libc_prof_group_check(gen next_libc_prof_gen debug_malloc.c)
next_libc_prof_clone_component(next_libc_inet next_libc_prof_inet
  "next-original-libc-prof-inet")
next_libc_prof_group_check(inet next_libc_prof_inet)
next_libc_prof_clone_component(next_libc_net next_libc_prof_net
  "next-original-libc-prof-net")
next_libc_prof_group_check(net next_libc_prof_net)
next_libc_prof_clone_component(next_libc_ns next_libc_prof_ns
  "next-original-libc-prof-ns")
next_libc_prof_group_check(ns next_libc_prof_ns)
next_libc_prof_clone_component(next_libc_stdio next_libc_prof_stdio
  "next-original-libc-prof-stdio")
next_libc_prof_group_check(stdio next_libc_prof_stdio)
next_libc_prof_clone_component(next_libc_next_gen next_libc_prof_next_gen
  "next-original-libc-prof-next-gen" gmon.c)
next_libc_prof_group_check(next/gen next_libc_prof_next_gen gmon.c)
next_libc_prof_clone_component(next_libc_next_stdio next_libc_prof_next_stdio
  "next-original-libc-prof-next-stdio")
next_libc_prof_group_check(next/stdio next_libc_prof_next_stdio)
next_libc_prof_clone_component(next_libc_next_sys next_libc_prof_next_sys
  "next-original-libc-prof-next-sys")
next_libc_prof_group_check(next/sys next_libc_prof_next_sys)
next_libc_prof_clone_component(next_libc_next_ansi next_libc_prof_next_ansi
  "next-original-libc-prof-next-ansi")
next_libc_prof_group_check(next/ansi next_libc_prof_next_ansi)
next_libc_prof_clone_component(next_libc_compat_41 next_libc_prof_compat_41
  "next-original-libc-prof-compat-4.1")
next_libc_prof_group_check(compat-4.1 next_libc_prof_compat_41)
next_libc_prof_clone_component(next_libc_compat_sys5 next_libc_prof_compat_sys5
  "next-original-libc-prof-compat-sys5")
next_libc_prof_group_check(compat-sys5 next_libc_prof_compat_sys5)
next_libc_prof_clone_component(next_libc_gnu next_libc_prof_gnu
  "next-original-libc-prof-gnu")
next_libc_prof_group_check(gnu next_libc_prof_gnu)
next_libc_prof_clone_component(next_libc_rpc next_libc_prof_rpc
  "next-original-libc-prof-rpc")
next_libc_prof_group_check(rpc next_libc_prof_rpc)
next_libc_prof_clone_component(next_libc_yp next_libc_prof_yp
  "next-original-libc-prof-yp")
next_libc_prof_group_check(yp next_libc_prof_yp)
next_libc_prof_clone_component(next_libc_netinfo next_libc_prof_netinfo
  "next-original-libc-prof-netinfo")
next_libc_prof_group_check(netinfo next_libc_prof_netinfo)
next_libc_prof_clone_component(next_libc_mach next_libc_prof_mach
  "next-original-libc-prof-mach")
next_libc_prof_group_check(mach next_libc_prof_mach)
next_libc_prof_clone_component(next_libc_internat next_libc_prof_internat
  "next-original-libc-prof-internat")
next_libc_prof_group_check(internat next_libc_prof_internat)

# These original libc groups have SFILES but no CFILES.
add_custom_target(nextstep-original-libc-prof-next-compat-4.1
  DEPENDS next_libc_next_compat-4.1_prof_asm)
add_custom_target(nextstep-original-libc-prof-next-net
  DEPENDS next_libc_next_net_prof_asm)

set(NEXT_LIBC_PROF_THREADS_CHECK_RECEIPT
  "${NEXT_LIBC_PROF_GROUP_DIR}/threads-receipt.json")
add_custom_command(OUTPUT "${NEXT_LIBC_PROF_THREADS_CHECK_RECEIPT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_PROF_GROUP_CHECKER}"
    --group threads --archive "${NEXT_THREADS_PROF_ARCHIVE}"
    --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
    --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
    --libc-root "${NEXT_LIBC_ROOT}/libc"
    --manifest "${NEXT_LIBC_PROF_GROUP_MANIFEST}"
    --receipt "${NEXT_LIBC_PROF_THREADS_CHECK_RECEIPT}"
    --threads-object-members
  DEPENDS nextstep-original-libc-prof-threads-build
    "${NEXT_THREADS_PROF_ARCHIVE}" "${NEXT_THREADS_PROF_BUILD_RECEIPT}"
    "${NEXT_LIBC_PROF_GROUP_CHECKER}" "${NEXT_LIBC_PROF_GROUP_MANIFEST}"
    "${NEXT_LIBC_ROOT}/libc/threads/Makefile"
    "${NEXT_TOOLCHAIN}/bin/llvm-ar" "${NEXT_TOOLCHAIN}/bin/llvm-nm"
    "${NEXT_RUBY}"
  COMMENT "Checking original libc/threads PROF C hooks and PROF-preprocessed assembly members"
  VERBATIM)
add_custom_target(nextstep-original-libc-prof-threads
  DEPENDS nextstep-original-libc-prof-threads-build
    "${NEXT_LIBC_PROF_THREADS_CHECK_RECEIPT}")
