# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Explicit library membership from libdb-25/Makefile, libm-11/Makefile +
# IEEE/Makefile, and objc-34/Makefile. Generated version stamps/profiling
# variants are outside source acceptance. Archives are experimental.
# libm keeps native FPU branches and objc-msg.s remains a required assembly
# gate. SHLIB-generated headers are not needed by the static variant.
if(NOT DEFINED NEXT_SOURCE_ROOT)
  message(FATAL_ERROR "LibraryTargets.cmake requires parent-defined NEXT_SOURCE_ROOT (external NeXTSrc archive root).")
endif()
if(NOT TARGET next_original_policy)
  message(FATAL_ERROR "LibraryTargets.cmake requires parent-defined INTERFACE target next_original_policy.")
endif()

if(NOT TARGET next_libdb)
  # Bounded original-source compatibility recipe: the archived libdb-25 tree
  # stays read-only. Stage a build-directory copy, apply the checked-in
  # libdb-compat.patch only to that copy (internal.h GNU lvalue-cast fix),
  # and compile next_libdb from the staged sources.
  set(NEXT_LIBDB_SOURCE_DIR "${NEXT_SOURCE_ROOT}/libdb-25")
  set(NEXT_LIBDB_STAGING_DIR "${CMAKE_BINARY_DIR}/libdb-25-compat")
  set(NEXT_LIBDB_COMPAT_PATCH "${CMAKE_CURRENT_LIST_DIR}/libdb-compat.patch")
  set(NEXT_LIBDB_PREPARE "${CMAKE_CURRENT_LIST_DIR}/prepare-libdb.rb")
  if(NOT EXISTS "${NEXT_LIBDB_COMPAT_PATCH}")
    message(FATAL_ERROR "Missing libdb compatibility patch: ${NEXT_LIBDB_COMPAT_PATCH}")
  endif()
  if(NOT EXISTS "${NEXT_LIBDB_PREPARE}")
    message(FATAL_ERROR "Missing libdb staging helper: ${NEXT_LIBDB_PREPARE}")
  endif()
  find_program(NEXT_PATCH_TOOL patch REQUIRED)
  # Fingerprinted staging: leaves the existing staging directory in place
  # and preserves timestamps when inputs plus patch are unchanged.
  execute_process(
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBDB_PREPARE}"
      --source-dir "${NEXT_LIBDB_SOURCE_DIR}"
      --staging-dir "${NEXT_LIBDB_STAGING_DIR}"
      --patch "${NEXT_LIBDB_COMPAT_PATCH}"
      --patch-tool "${NEXT_PATCH_TOOL}"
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
  # The old SDK supplied errno transitively; supply the original SDK
  # declaration explicitly to every original libdb translation unit.
  target_compile_options(next_libdb PRIVATE -include errno.h)
  target_link_libraries(next_libdb PRIVATE next_original_policy)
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
  add_custom_command(TARGET next_libdb_smoke POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      --allow-fvmlib "$<TARGET_FILE:next_libdb_smoke>"
    VERBATIM)
endif()

if(NOT TARGET nextstep-original-libdb)
  add_custom_target(nextstep-original-libdb
    DEPENDS next_libdb next_libdb_smoke)
endif()

if(NOT TARGET next_libm)
  add_library(next_libm STATIC EXCLUDE_FROM_ALL
    "${NEXT_SOURCE_ROOT}/libm-11/acosh.c"
    "${NEXT_SOURCE_ROOT}/libm-11/asincos.c"
    "${NEXT_SOURCE_ROOT}/libm-11/asinh.c"
    "${NEXT_SOURCE_ROOT}/libm-11/atan.c"
    "${NEXT_SOURCE_ROOT}/libm-11/atanh.c"
    "${NEXT_SOURCE_ROOT}/libm-11/cosh.c"
    "${NEXT_SOURCE_ROOT}/libm-11/erf.c"
    "${NEXT_SOURCE_ROOT}/libm-11/exp.c"
    "${NEXT_SOURCE_ROOT}/libm-11/exp__E.c"
    "${NEXT_SOURCE_ROOT}/libm-11/expm1.c"
    "${NEXT_SOURCE_ROOT}/libm-11/floor.c"
    "${NEXT_SOURCE_ROOT}/libm-11/lgamma.c"
    "${NEXT_SOURCE_ROOT}/libm-11/j0.c"
    "${NEXT_SOURCE_ROOT}/libm-11/j1.c"
    "${NEXT_SOURCE_ROOT}/libm-11/jn.c"
    "${NEXT_SOURCE_ROOT}/libm-11/log.c"
    "${NEXT_SOURCE_ROOT}/libm-11/log10.c"
    "${NEXT_SOURCE_ROOT}/libm-11/log1p.c"
    "${NEXT_SOURCE_ROOT}/libm-11/log__L.c"
    "${NEXT_SOURCE_ROOT}/libm-11/pow.c"
    "${NEXT_SOURCE_ROOT}/libm-11/sinh.c"
    "${NEXT_SOURCE_ROOT}/libm-11/signgam.c"
    "${NEXT_SOURCE_ROOT}/libm-11/tanh.c"
    "${NEXT_SOURCE_ROOT}/libm-11/IEEE/atan2.c"
    "${NEXT_SOURCE_ROOT}/libm-11/IEEE/cbrt.c"
    "${NEXT_SOURCE_ROOT}/libm-11/IEEE/trig.c"
    "${NEXT_SOURCE_ROOT}/libm-11/IEEE/cabs.c"
    "${NEXT_SOURCE_ROOT}/libm-11/IEEE/support.c"
    "${NEXT_SOURCE_ROOT}/libm-11/IEEE/fmod.c"
    "${NEXT_SOURCE_ROOT}/libm-11/IEEE/sqrt.c"
  )
  set_target_properties(next_libm PROPERTIES OUTPUT_NAME "next-original-m")
  target_compile_definitions(next_libm PRIVATE IEEE NeXT_MOD INLINE_MATH)
  target_link_libraries(next_libm PRIVATE next_original_policy)
endif()

if(NOT TARGET next_objc_runtime)
  add_library(next_objc_runtime STATIC EXCLUDE_FROM_ALL
    "${NEXT_SOURCE_ROOT}/objc-34/Object.m"
    "${NEXT_SOURCE_ROOT}/objc-34/HashTable.m"
    "${NEXT_SOURCE_ROOT}/objc-34/List.m"
    "${NEXT_SOURCE_ROOT}/objc-34/Storage.m"
    "${NEXT_SOURCE_ROOT}/objc-34/StreamTable.m"
    "${NEXT_SOURCE_ROOT}/objc-34/NXStringTable.m"
    "${NEXT_SOURCE_ROOT}/objc-34/objc-runtime.m"
    "${NEXT_SOURCE_ROOT}/objc-34/objc-class.m"
    "${NEXT_SOURCE_ROOT}/objc-34/hashtable.m"
    "${NEXT_SOURCE_ROOT}/objc-34/typedstream.m"
    "${NEXT_SOURCE_ROOT}/objc-34/objc-globaltext.m"
    "${NEXT_SOURCE_ROOT}/objc-34/objc-globaldata.m"
    "${NEXT_SOURCE_ROOT}/objc-34/objc-utils.m"
    "${NEXT_SOURCE_ROOT}/objc-34/objc-sel.m"
    "${NEXT_SOURCE_ROOT}/objc-34/objc-load.m"
    "${NEXT_SOURCE_ROOT}/objc-34/except.c"
    "${NEXT_SOURCE_ROOT}/objc-34/objc-msg.s"
  )
  set_target_properties(next_objc_runtime PROPERTIES OUTPUT_NAME "next-original-objc")
  # These original SDK headers moved into namespaces after this source release.
  target_include_directories(next_objc_runtime PRIVATE
    "${NEXT_SYSROOT}/usr/include/objc" "${NEXT_SYSROOT}/usr/include/mach"
    "${NEXT_SYSROOT}/usr/include/mach-o" "${CMAKE_BINARY_DIR}/archival-include")
  target_link_libraries(next_objc_runtime PRIVATE next_original_policy)
endif()
