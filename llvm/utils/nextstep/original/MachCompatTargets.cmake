# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# A supplied archive must come from the original IND_LIST/indr recipe.
# This fixture does not synthesize aliases or call compat_init itself.
set(NEXT_LIBC_MACH_INDIRECT_ARCHIVE "" CACHE FILEPATH
  "Original IND_LIST-indirected Mach runtime archive for guest qualification")
if(NOT NEXT_LIBC_MACH_INDIRECT_ARCHIVE)
  return()
endif()
if(NOT EXISTS "${NEXT_LIBC_MACH_INDIRECT_ARCHIVE}" OR
   IS_DIRECTORY "${NEXT_LIBC_MACH_INDIRECT_ARCHIVE}")
  message(FATAL_ERROR "Missing NEXT_LIBC_MACH_INDIRECT_ARCHIVE")
endif()
file(REAL_PATH "${NEXT_LIBC_MACH_INDIRECT_ARCHIVE}"
  NEXT_LIBC_MACH_INDIRECT_ARCHIVE_REAL)
cmake_path(IS_PREFIX next_output "${NEXT_LIBC_MACH_INDIRECT_ARCHIVE_REAL}"
  NORMALIZE output_contains_mach_archive)
if(output_contains_mach_archive)
  message(FATAL_ERROR "Mach runtime archive must be an external read-only input")
endif()
set(NEXT_MACH_COMPAT_MAP "${CMAKE_BINARY_DIR}/next_mach_compat_smoke.map")
add_executable(next_mach_compat_smoke EXCLUDE_FROM_ALL
  "${CMAKE_CURRENT_LIST_DIR}/libc-mach-compat-smoke.c")
target_include_directories(next_mach_compat_smoke PRIVATE
  "${NEXT_SYSROOT}/usr/include/mach")
target_link_options(next_mach_compat_smoke PRIVATE -nodefaultlibs
  "-Wl,-map,${NEXT_MACH_COMPAT_MAP}")
target_link_libraries(next_mach_compat_smoke PRIVATE next_original_policy
  "${NEXT_LIBC_MACH_INDIRECT_ARCHIVE_REAL}"
  "${NEXT_SYSROOT}/usr/lib/libsys_s.a" "${NEXT_BUILTINS_ARCHIVE}")
set_property(TARGET next_mach_compat_smoke APPEND PROPERTY LINK_DEPENDS
  "${NEXT_SYSROOT}/usr/lib/crt0.o"
  "${NEXT_LIBC_MACH_INDIRECT_ARCHIVE_REAL}"
  "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb")
add_custom_command(TARGET next_mach_compat_smoke POST_BUILD
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
    --allow-fvmlib "$<TARGET_FILE:next_mach_compat_smoke>"
  VERBATIM)
add_custom_target(nextstep-original-mach-compat-fixture
  DEPENDS next_mach_compat_smoke)
