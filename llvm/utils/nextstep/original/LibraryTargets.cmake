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
  add_library(next_libdb STATIC EXCLUDE_FROM_ALL
    "${NEXT_SOURCE_ROOT}/libdb-25/db.c"
    "${NEXT_SOURCE_ROOT}/libdb-25/dbInit.c"
    "${NEXT_SOURCE_ROOT}/libdb-25/dbError.c"
    "${NEXT_SOURCE_ROOT}/libdb-25/dbCat.c"
    "${NEXT_SOURCE_ROOT}/libdb-25/defaults.c"
    "${NEXT_SOURCE_ROOT}/libdb-25/dbUnlink.c"
    "${NEXT_SOURCE_ROOT}/libdb-25/dbLock.c"
    "${NEXT_SOURCE_ROOT}/libdb-25/dbPrint.c"
    "${NEXT_SOURCE_ROOT}/libdb-25/dbData.c"
    "${NEXT_SOURCE_ROOT}/libdb-25/dbExists.c"
    "${NEXT_SOURCE_ROOT}/libdb-25/dbGlobals.c"
  )
  set_target_properties(next_libdb PROPERTIES OUTPUT_NAME "next-original-db")
  target_include_directories(next_libdb PRIVATE "${NEXT_SOURCE_ROOT}/libdb-25")
  # dbLock.c relied on an errno declaration transitively provided by an older
  # sys/file.h. Supply the original SDK declaration without altering the archive.
  set_source_files_properties("${NEXT_SOURCE_ROOT}/libdb-25/dbLock.c"
    PROPERTIES COMPILE_OPTIONS "-include;errno.h")
  target_link_libraries(next_libdb PRIVATE next_original_policy)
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
