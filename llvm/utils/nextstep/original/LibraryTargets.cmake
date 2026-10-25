# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Exact CFILES membership from the archived libdb-25/Makefile. Staging copies
# these source and header bytes unchanged; native compiler support is required
# for the target to build.
if(NOT DEFINED NEXT_SOURCE_ROOT)
  message(FATAL_ERROR "LibraryTargets.cmake requires parent-defined NEXT_SOURCE_ROOT (external NeXTSrc archive root).")
endif()
option(NEXT_ENABLE_ORIGINAL_LIBDB_PROFILE
  "Build libdb-25 with the pinned source profile and original compiler policy" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_LIBDB_PROFILE AND NOT TARGET next_original_policy)
  message(FATAL_ERROR "LibraryTargets.cmake requires parent-defined INTERFACE target next_original_policy.")
endif()
if(NEXT_ENABLE_ORIGINAL_LIBDB_PROFILE AND
   (NOT TARGET next_original_common_policy OR
    NOT TARGET next_original_soft_float_policy))
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBDB_PROFILE requires next_original_common_policy and next_original_soft_float_policy")
endif()
if(NEXT_ENABLE_ORIGINAL_LIBDB_PROFILE AND
   (NOT DEFINED NEXT_RUBY OR NOT EXISTS "${NEXT_RUBY}" OR
    IS_DIRECTORY "${NEXT_RUBY}"))
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBDB_PROFILE requires NEXT_RUBY to name Ruby")
endif()
if(NEXT_ENABLE_ORIGINAL_LIBDB_PROFILE AND
   (NOT NEXT_LIBC_MACH_KERNEL_ROOT OR
    NOT IS_DIRECTORY "${NEXT_LIBC_MACH_KERNEL_ROOT}"))
  message(FATAL_ERROR
    "NEXT_ENABLE_ORIGINAL_LIBDB_PROFILE requires matching headers via NEXT_LIBC_MACH_KERNEL_ROOT")
endif()

set(NEXT_LIBDB_SOURCE_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libdb-source-manifest.txt")
set(NEXT_LIBDB_SOURCE_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libdb-source-identity.rb")
set(NEXT_LIBDB_SOURCE_PROFILE_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libdb-source-profile.rb")
if(NEXT_ENABLE_ORIGINAL_LIBDB_PROFILE)
  set(NEXT_LIBDB_STAGING_DIR "${CMAKE_BINARY_DIR}/libdb-25-source")
  set(NEXT_LIBDB_ORIGINAL_INCLUDE_DIR
    "${NEXT_SOURCE_ROOT}/libc-34.1/usr.include")
  if(NOT IS_DIRECTORY "${NEXT_LIBDB_ORIGINAL_INCLUDE_DIR}")
    message(FATAL_ERROR
      "Missing original libc public headers: ${NEXT_LIBDB_ORIGINAL_INCLUDE_DIR}")
  endif()
  file(REAL_PATH "${NEXT_LIBC_MACH_KERNEL_ROOT}"
    NEXT_LIBDB_MACH_KERNEL_ROOT)
  set(next_libdb_profile_header_inputs)
  foreach(relative_path IN ITEMS sys/time_stamp.h machine/time_stamp.h)
    if(NOT EXISTS "${NEXT_LIBDB_MACH_KERNEL_ROOT}/${relative_path}" OR
       IS_DIRECTORY "${NEXT_LIBDB_MACH_KERNEL_ROOT}/${relative_path}")
      message(FATAL_ERROR
        "Missing matching kernel header ${relative_path} under ${NEXT_LIBDB_MACH_KERNEL_ROOT}")
    endif()
    list(APPEND next_libdb_profile_header_inputs
      "${NEXT_LIBDB_MACH_KERNEL_ROOT}/${relative_path}")
  endforeach()
  foreach(relative_path IN ITEMS stdio.h stddef.h stdlib.h libc.h arpa/inet.h)
    if(NOT EXISTS "${NEXT_LIBDB_ORIGINAL_INCLUDE_DIR}/${relative_path}" OR
       IS_DIRECTORY "${NEXT_LIBDB_ORIGINAL_INCLUDE_DIR}/${relative_path}")
      message(FATAL_ERROR
        "Missing original libc header ${relative_path} under ${NEXT_LIBDB_ORIGINAL_INCLUDE_DIR}")
    endif()
    list(APPEND next_libdb_profile_header_inputs
      "${NEXT_LIBDB_ORIGINAL_INCLUDE_DIR}/${relative_path}")
  endforeach()
  foreach(input NEXT_LIBDB_SOURCE_MANIFEST NEXT_LIBDB_SOURCE_CHECKER
      NEXT_LIBDB_SOURCE_PROFILE_TEST)
    if(NOT EXISTS "${${input}}" OR IS_DIRECTORY "${${input}}")
      message(FATAL_ERROR "Missing original libdb profile input ${input}: ${${input}}")
    endif()
  endforeach()

  set(next_libdb_profile_check_args
    --source-root "${NEXT_SOURCE_ROOT}"
    --manifest "${NEXT_LIBDB_SOURCE_MANIFEST}")
  set(next_libdb_profile_build_check_args
    ${next_libdb_profile_check_args}
    --staging-dir "${NEXT_LIBDB_STAGING_DIR}")
  execute_process(
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBDB_SOURCE_CHECKER}"
      ${next_libdb_profile_check_args}
    RESULT_VARIABLE next_libdb_profile_identity_status
    OUTPUT_VARIABLE next_libdb_profile_identity_output
    ERROR_VARIABLE next_libdb_profile_identity_error)
  if(NOT next_libdb_profile_identity_status EQUAL 0)
    message(FATAL_ERROR
      "Original libdb source identity check failed:\n${next_libdb_profile_identity_output}${next_libdb_profile_identity_error}")
  endif()

  file(STRINGS "${NEXT_LIBDB_SOURCE_MANIFEST}"
    next_libdb_profile_manifest_lines)
  set(next_libdb_profile_source_inputs)
  foreach(line IN LISTS next_libdb_profile_manifest_lines)
    if(line STREQUAL "" OR line MATCHES "^#")
      continue()
    endif()
    string(REPLACE "|" ";" fields "${line}")
    list(GET fields 1 relative_path)
    list(APPEND next_libdb_profile_source_inputs
      "${NEXT_SOURCE_ROOT}/${relative_path}")
  endforeach()
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
    "${CMAKE_CURRENT_LIST_FILE}"
    "${NEXT_LIBDB_SOURCE_CHECKER}"
    "${NEXT_LIBDB_SOURCE_PROFILE_TEST}"
    "${NEXT_LIBDB_SOURCE_MANIFEST}"
    ${next_libdb_profile_header_inputs}
    ${next_libdb_profile_source_inputs})

  add_custom_target(nextstep-original-libdb-source-identity
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBDB_SOURCE_CHECKER}"
      ${next_libdb_profile_build_check_args}
    DEPENDS "${NEXT_LIBDB_SOURCE_CHECKER}"
      "${NEXT_LIBDB_SOURCE_MANIFEST}"
    VERBATIM)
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
  if(NEXT_ENABLE_ORIGINAL_LIBDB_PROFILE)
    target_include_directories(next_libdb BEFORE PRIVATE
      "${NEXT_LIBDB_ORIGINAL_INCLUDE_DIR}")
    target_link_libraries(next_libdb PRIVATE
      next_original_common_policy next_original_soft_float_policy)
    target_compile_options(next_libdb PRIVATE
      -fgnu-lvalue-casts -fnext-pointer-target-qualifier-compat
      -idirafter "${NEXT_LIBDB_MACH_KERNEL_ROOT}")
    add_dependencies(next_libdb nextstep-original-libdb-source-identity)
  else()
    target_link_libraries(next_libdb PRIVATE next_original_policy)
  endif()
endif()

if(NEXT_ENABLE_ORIGINAL_LIBDB_PROFILE)
  add_custom_target(nextstep-test-original-libdb-profile
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBDB_SOURCE_PROFILE_TEST}"
      ${next_libdb_profile_check_args}
    DEPENDS "${NEXT_LIBDB_SOURCE_CHECKER}"
      "${NEXT_LIBDB_SOURCE_PROFILE_TEST}"
      "${NEXT_LIBDB_SOURCE_MANIFEST}"
    VERBATIM)

  file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/libdb-profile")
  file(GENERATE
    OUTPUT "${CMAKE_BINARY_DIR}/libdb-profile/archive.json"
    CONTENT "{\n  \"archive_path\": \"$<TARGET_FILE:next_libdb>\"\n}\n")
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
