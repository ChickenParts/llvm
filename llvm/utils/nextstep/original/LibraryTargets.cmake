# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Exact CFILES membership from the archived libdb-25/Makefile. Staging copies
# these source and header bytes unchanged; native compiler support is required
# for the target to build.
if(NOT DEFINED NEXT_SOURCE_ROOT)
  message(FATAL_ERROR "LibraryTargets.cmake requires parent-defined NEXT_SOURCE_ROOT (external NeXTSrc archive root).")
endif()
if(NOT TARGET next_original_policy)
  message(FATAL_ERROR "LibraryTargets.cmake requires parent-defined INTERFACE target next_original_policy.")
endif()

if(NOT TARGET next_libdb)
  # Keep build-directory staging byte-identical to the read-only archive.
  # If LLVM cannot compile the historical GNU cast-lvalue macros in internal.h,
  # leave that assembler/compiler limitation visible instead of editing C.
  set(NEXT_LIBDB_SOURCE_DIR "${NEXT_SOURCE_ROOT}/libdb-25")
  set(NEXT_LIBDB_STAGING_DIR "${CMAKE_BINARY_DIR}/libdb-25-source")
  set(NEXT_LIBDB_PREPARE "${CMAKE_CURRENT_LIST_DIR}/prepare-libdb.rb")
  if(NOT EXISTS "${NEXT_LIBDB_PREPARE}")
    message(FATAL_ERROR "Missing libdb staging helper: ${NEXT_LIBDB_PREPARE}")
  endif()
  # Identity staging preserves timestamps when the pinned sources are unchanged.
  execute_process(
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBDB_PREPARE}"
      --source-dir "${NEXT_LIBDB_SOURCE_DIR}"
      --staging-dir "${NEXT_LIBDB_STAGING_DIR}"
    COMMAND_ERROR_IS_FATAL ANY)
  # Exact historical libdb-25/Makefile CFILES membership (eleven C files).
  set(NEXT_LIBDB_CFILES
    db.c
    dbInit.c
    dbError.c
    dbCat.c
    defaults.c
    dbUnlink.c
    dbLock.c
    dbPrint.c
    dbData.c
    dbExists.c
    dbGlobals.c)
  set(NEXT_LIBDB_STAGED_SOURCES "")
  foreach(next_libdb_file IN LISTS NEXT_LIBDB_CFILES)
    if(NOT EXISTS "${NEXT_LIBDB_STAGING_DIR}/${next_libdb_file}")
      message(FATAL_ERROR "Missing staged libdb source: ${NEXT_LIBDB_STAGING_DIR}/${next_libdb_file}")
    endif()
    list(APPEND NEXT_LIBDB_STAGED_SOURCES
      "${NEXT_LIBDB_STAGING_DIR}/${next_libdb_file}")
  endforeach()
  add_library(next_libdb STATIC EXCLUDE_FROM_ALL
    ${NEXT_LIBDB_STAGED_SOURCES}
  )
  set_target_properties(next_libdb PROPERTIES OUTPUT_NAME "next-original-db")
  target_include_directories(next_libdb PRIVATE "${NEXT_LIBDB_STAGING_DIR}")
  target_link_libraries(next_libdb PRIVATE next_original_policy)
endif()

if(NOT TARGET next_libdb_source_identity_test)
  add_custom_target(next_libdb_source_identity_test
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-libdb-source-identity.rb"
    DEPENDS "${CMAKE_CURRENT_LIST_DIR}/prepare-libdb.rb"
            "${CMAKE_CURRENT_LIST_DIR}/test-libdb-source-identity.rb"
    VERBATIM)
endif()

if(NOT TARGET next_libdb_smoke)
  # Guest-runnable fixture from the maintained overlay (not the archive).
  # Uses the original public db.h include path and links the experimental
  # archive so the static link really references next_libdb.
  add_executable(next_libdb_smoke EXCLUDE_FROM_ALL
    "${CMAKE_CURRENT_LIST_DIR}/libdb-smoke.c")
  target_include_directories(next_libdb_smoke PRIVATE
    "${NEXT_LIBDB_STAGING_DIR}")
  target_link_libraries(next_libdb_smoke PRIVATE
    next_libdb next_original_policy)
  set(NEXT_LIBDB_LINK_MAP "${CMAKE_BINARY_DIR}/next_libdb_smoke.map")
  target_link_options(next_libdb_smoke PRIVATE
    "LINKER:-map,${NEXT_LIBDB_LINK_MAP}")
  set_property(TARGET next_libdb_smoke APPEND PROPERTY LINK_DEPENDS
    "${CMAKE_CURRENT_LIST_DIR}/check-libdb-link.rb"
    "${NEXT_LIBDB_SOURCE_DIR}/Makefile")
  add_custom_command(TARGET next_libdb_smoke POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      --allow-fvmlib "$<TARGET_FILE:next_libdb_smoke>"
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/check-libdb-link.rb"
      --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
      --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
      --binary "$<TARGET_FILE:next_libdb_smoke>"
      --map "${NEXT_LIBDB_LINK_MAP}"
      --archive "$<TARGET_FILE:next_libdb>"
      --makefile "${NEXT_LIBDB_SOURCE_DIR}/Makefile"
      --fixture "${CMAKE_CURRENT_LIST_DIR}/libdb-smoke.c"
    VERBATIM)
endif()

if(NOT TARGET nextstep-original-libdb)
  add_custom_target(nextstep-original-libdb
    DEPENDS next_libdb next_libdb_smoke next_libdb_source_identity_test)
endif()
