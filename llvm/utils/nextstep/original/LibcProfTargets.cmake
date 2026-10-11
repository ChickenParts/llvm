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

  add_library("${profile_target}" STATIC EXCLUDE_FROM_ALL ${sources})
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
  add_custom_command(OUTPUT "${receipt}"
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_PROF_GROUP_CHECKER}"
      --group "${group}"
      --archive "$<TARGET_FILE:${target}>"
      --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
      --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
      --libc-root "${NEXT_LIBC_ROOT}/libc"
      --manifest "${NEXT_LIBC_PROF_GROUP_MANIFEST}"
      --receipt "${receipt}"
    DEPENDS "${target}" "$<TARGET_FILE:${target}>"
      "${NEXT_LIBC_PROF_GROUP_CHECKER}"
      "${NEXT_LIBC_PROF_GROUP_MANIFEST}"
      "${NEXT_LIBC_ROOT}/libc/${group}/Makefile"
      "${NEXT_TOOLCHAIN}/bin/llvm-ar"
      "${NEXT_TOOLCHAIN}/bin/llvm-nm"
      "${NEXT_RUBY}"
    COMMENT "Checking original libc/${group} PROF members and mcount hooks"
    VERBATIM)
  add_custom_target("nextstep-original-libc-prof-${group}"
    DEPENDS "${target}" "${receipt}")
endfunction()

# First source-derived profile group. The same clone helper is shared by the
# remaining groups as their full pool is enabled.
next_libc_prof_clone_component(next_libc_ansi next_libc_prof_ansi
  "next-original-libc-prof-ansi")
next_libc_prof_group_check(ansi next_libc_prof_ansi)
