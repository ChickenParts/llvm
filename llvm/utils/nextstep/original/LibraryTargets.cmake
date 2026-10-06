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
    DEPENDS next_libdb next_libdb_smoke)
endif()

if(NOT TARGET next_libm)
  # Compile the original SDK math headers into a build-only compatibility
  # overlay. The archived 1992 compiler treated __const__ on a function
  # declaration as a declaration attribute; current compilers interpret it as
  # a qualified scalar return type and reject several original definitions.
  set(NEXT_LIBM_SDK_ADAPTER_DIR "${CMAKE_BINARY_DIR}/libm-sdk-adapter")
  set(NEXT_LIBM_SDK_ADAPTER_HELPER "${CMAKE_CURRENT_LIST_DIR}/prepare-libm-sdk.rb")
  execute_process(
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBM_SDK_ADAPTER_HELPER}"
      --sysroot "${NEXT_SYSROOT}"
      --work-dir "${CMAKE_BINARY_DIR}"
      --output-dir "${NEXT_LIBM_SDK_ADAPTER_DIR}"
    COMMAND_ERROR_IS_FATAL ANY)

  add_library(next_libm_policy INTERFACE)
  target_link_libraries(next_libm_policy INTERFACE
    next_original_common_policy next_original_legacy_diagnostics_policy)
  if(NEXT_LIBM_NATIVE_FPU)
    target_compile_options(next_libm_policy INTERFACE
      "SHELL:-Xclang -target-feature -Xclang +native-fpu")
    if(NEXT_LIBM_FPU_EMULATION)
      target_compile_options(next_libm_policy INTERFACE
        "SHELL:-Xclang -target-feature -Xclang +fpu-emulation")
    endif()
  else()
    target_link_libraries(next_libm_policy INTERFACE
      next_original_soft_float_policy)
  endif()

  set(NEXT_LIBM_SOURCE_FILES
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
  add_library(next_libm STATIC EXCLUDE_FROM_ALL ${NEXT_LIBM_SOURCE_FILES})
  set_target_properties(next_libm PROPERTIES OUTPUT_NAME "next-original-m")
  target_compile_definitions(next_libm PRIVATE IEEE NeXT_MOD INLINE_MATH)
  target_include_directories(next_libm BEFORE PRIVATE
    "${NEXT_LIBM_SDK_ADAPTER_DIR}")
  target_link_libraries(next_libm PRIVATE next_libm_policy)

  set(NEXT_LIBM_SDK_HEADER_INPUTS
    "${NEXT_SYSROOT}/usr/include/ansi/math.h"
    "${NEXT_SYSROOT}/usr/include/ansi/m68k/math.h")
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
    "${CMAKE_C_COMPILER}"
    "${NEXT_LIBM_SDK_ADAPTER_HELPER}"
    "${CMAKE_CURRENT_LIST_DIR}/libm-smoke.c"
    "${CMAKE_CURRENT_LIST_DIR}/libm-inline-smoke.c"
    ${NEXT_LIBM_SDK_HEADER_INPUTS}
    ${NEXT_LIBM_SOURCE_FILES})

  if(NOT TARGET next_libm_smoke)
    add_library(next_libm_inline_fixture OBJECT EXCLUDE_FROM_ALL
      "${CMAKE_CURRENT_LIST_DIR}/libm-inline-smoke.c")
    target_include_directories(next_libm_inline_fixture BEFORE PRIVATE
      "${NEXT_LIBM_SDK_ADAPTER_DIR}")
    target_link_libraries(next_libm_inline_fixture PRIVATE next_libm_policy)

    add_executable(next_libm_smoke EXCLUDE_FROM_ALL
      "${CMAKE_CURRENT_LIST_DIR}/libm-smoke.c")
    target_include_directories(next_libm_smoke BEFORE PRIVATE
      "${NEXT_LIBM_SDK_ADAPTER_DIR}")
    # Keep the status-checking caller on the ordinary soft-float policy so
    # caller-side argument setup does not disturb FPSR after a libm return.
    target_link_libraries(next_libm_smoke PRIVATE
      next_libm next_original_policy next_libm_inline_fixture)
    set(NEXT_LIBM_LINK_MAP "${CMAKE_BINARY_DIR}/next_libm_smoke.map")
    target_link_options(next_libm_smoke PRIVATE
      "LINKER:-map,${NEXT_LIBM_LINK_MAP}")
    add_custom_command(TARGET next_libm_smoke POST_BUILD
      COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
        --allow-fvmlib "$<TARGET_FILE:next_libm_smoke>"
      COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/check-libm-link.rb"
        --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
        --binary "$<TARGET_FILE:next_libm_smoke>"
        --map "${NEXT_LIBM_LINK_MAP}"
        --archive "$<TARGET_FILE:next_libm>"
      VERBATIM)
  endif()

  if(NOT TARGET nextstep-original-libm)
    add_custom_target(nextstep-original-libm
      DEPENDS next_libm next_libm_smoke)
  endif()
endif()

if(NOT TARGET next_objc_runtime)
  if(NOT CMAKE_SIZEOF_VOID_P EQUAL 4)
    message(FATAL_ERROR
      "objc-34 selector tags require the original 32-bit M68k pointer representation")
  endif()
  set(NEXT_OBJC_SOURCE_DIR "${NEXT_SOURCE_ROOT}/objc-34")
  set(NEXT_OBJC_STAGING_DIR "${CMAKE_BINARY_DIR}/original-objc/objc-34-compat")
  set(NEXT_OBJC_SDK_HEADER "${NEXT_SYSROOT}/usr/include/objc/objc-class.h")
  set(NEXT_OBJC_UNITS
    Object.m HashTable.m List.m Storage.m StreamTable.m NXStringTable.m
    objc-runtime.m objc-class.m hashtable.m typedstream.m objc-globaltext.m
    objc-globaldata.m objc-utils.m objc-sel.m objc-load.m except.c objc-msg.s)
  set(NEXT_OBJC_HEADERS
    HashTable.h List.h NXStringTable.h Object.h Storage.h StreamTable.h
    error.h hashtable.h objc-class.h objc-dispatch.h objc-load.h objc-private.h
    objc-runtime.h objc.h typedstream.h typedstreamprivate.h vectors.h)
  set(NEXT_OBJC_CONFIGURE_INPUTS ${NEXT_OBJC_UNITS} ${NEXT_OBJC_HEADERS} Makefile)
  list(TRANSFORM NEXT_OBJC_CONFIGURE_INPUTS PREPEND "${NEXT_OBJC_SOURCE_DIR}/")
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
    ${NEXT_OBJC_CONFIGURE_INPUTS} "${NEXT_OBJC_SDK_HEADER}"
    "${CMAKE_CURRENT_LIST_DIR}/prepare-objc.rb"
    "${CMAKE_CURRENT_LIST_DIR}/test-objc-adapter.rb"
    "${CMAKE_CURRENT_LIST_DIR}/check-objc-dispatch.rb"
    "${CMAKE_CURRENT_LIST_DIR}/objc-original-smoke.m"
    "${CMAKE_CURRENT_LIST_DIR}/objc-original-load-smoke.m"
    "${CMAKE_CURRENT_LIST_DIR}/objc-link-map.rb"
    "${CMAKE_CURRENT_LIST_DIR}/check-objc-link.rb"
    "${CMAKE_CURRENT_LIST_DIR}/test-objc-link-map.rb")
  file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/original-objc")
  execute_process(
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/prepare-objc.rb"
      --source-dir "${NEXT_OBJC_SOURCE_DIR}"
      --sdk-header "${NEXT_OBJC_SDK_HEADER}"
      --work-dir "${CMAKE_BINARY_DIR}"
      --staging-dir "${NEXT_OBJC_STAGING_DIR}"
    COMMAND_ERROR_IS_FATAL ANY)
  set(NEXT_OBJC_STAGED_SOURCES ${NEXT_OBJC_UNITS})
  list(TRANSFORM NEXT_OBJC_STAGED_SOURCES PREPEND "${NEXT_OBJC_STAGING_DIR}/")
  add_library(next_objc_runtime STATIC EXCLUDE_FROM_ALL ${NEXT_OBJC_STAGED_SOURCES})
  set_target_properties(next_objc_runtime PROPERTIES OUTPUT_NAME "next-original-objc")
  # Use the output-only source/header adaptations before the unchanged SDK.
  target_include_directories(next_objc_runtime BEFORE PRIVATE
    "${NEXT_OBJC_STAGING_DIR}"
    "${NEXT_SYSROOT}/usr/include/objc" "${NEXT_SYSROOT}/usr/include/mach"
    "${NEXT_SYSROOT}/usr/include/mach-o" "${CMAKE_BINARY_DIR}/archival-include")
  target_link_libraries(next_objc_runtime PRIVATE next_original_policy)
  # Re-run the archive's post-build object check whenever its checker changes.
  set_property(SOURCE "${NEXT_OBJC_STAGING_DIR}/objc-msg.s" APPEND PROPERTY OBJECT_DEPENDS
    "${CMAKE_CURRENT_LIST_DIR}/check-objc-dispatch.rb")
  add_custom_command(TARGET next_objc_runtime POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/check-objc-dispatch.rb"
      --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
      --objdump "${NEXT_TOOLCHAIN}/bin/llvm-objdump"
      --archive "$<TARGET_FILE:next_objc_runtime>"
    VERBATIM)
  add_custom_target(nextstep-original-objc DEPENDS next_objc_runtime)
  add_custom_target(nextstep-test-original-objc-adapter
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-objc-adapter.rb"
      --source-dir "${NEXT_OBJC_SOURCE_DIR}"
      --sdk-header "${NEXT_OBJC_SDK_HEADER}"
      --work-dir "${CMAKE_BINARY_DIR}/objc-adapter-test"
    VERBATIM)
  add_custom_target(nextstep-test-original-objc-link-map
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-objc-link-map.rb"
    VERBATIM)

  if(NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL)
    # This archive-backed candidate exercises dispatch against the exact
    # original archive. Guest execution is an independent acceptance step.
    add_library(next_objc_original_smoke_object OBJECT EXCLUDE_FROM_ALL
      "${CMAKE_CURRENT_LIST_DIR}/objc-original-smoke.m")
    target_include_directories(next_objc_original_smoke_object PRIVATE
      "${NEXT_SYSROOT}/usr/include")
    target_link_libraries(next_objc_original_smoke_object PRIVATE
      next_original_policy)

    add_executable(next_objc_original_smoke EXCLUDE_FROM_ALL
      "$<TARGET_OBJECTS:next_objc_original_smoke_object>")
    target_link_options(next_objc_original_smoke PRIVATE -nodefaultlibs
      "LINKER:-map,${CMAKE_BINARY_DIR}/next_objc_original_smoke.map")
    target_link_libraries(next_objc_original_smoke PRIVATE
      next_objc_runtime next_original_policy
      "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}" "${NEXT_BUILTINS_ARCHIVE}")
    set(NEXT_OBJC_LINK_MAP "${CMAKE_BINARY_DIR}/next_objc_original_smoke.map")
    set_property(TARGET next_objc_original_smoke APPEND PROPERTY LINK_DEPENDS
      "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      "${CMAKE_CURRENT_LIST_DIR}/check-objc-link.rb"
      "${CMAKE_CURRENT_LIST_DIR}/objc-link-map.rb"
      "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}" "${NEXT_BUILTINS_ARCHIVE}")
    add_custom_command(TARGET next_objc_original_smoke POST_BUILD
      COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
        --allow-fvmlib "$<TARGET_FILE:next_objc_original_smoke>"
      COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/check-objc-link.rb"
        --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
        --objdump "${NEXT_TOOLCHAIN}/bin/llvm-objdump"
        --binary "$<TARGET_FILE:next_objc_original_smoke>"
        --object "$<TARGET_OBJECTS:next_objc_original_smoke_object>"
        --map "${NEXT_OBJC_LINK_MAP}"
        --archive "$<TARGET_FILE:next_objc_runtime>"
      VERBATIM)
    add_custom_target(nextstep-original-objc-fixture
      DEPENDS next_objc_runtime next_objc_original_smoke)

    # This separate guest oracle sends to a compiler-generated class reference
    # from +load, before main begins. Keep the six-check fixture unchanged.
    add_library(next_objc_original_load_smoke_object OBJECT EXCLUDE_FROM_ALL
      "${CMAKE_CURRENT_LIST_DIR}/objc-original-load-smoke.m")
    target_include_directories(next_objc_original_load_smoke_object PRIVATE
      "${NEXT_SYSROOT}/usr/include")
    target_link_libraries(next_objc_original_load_smoke_object PRIVATE
      next_original_policy)

    add_executable(next_objc_original_load_smoke EXCLUDE_FROM_ALL
      "$<TARGET_OBJECTS:next_objc_original_load_smoke_object>")
    target_link_options(next_objc_original_load_smoke PRIVATE -nodefaultlibs
      "LINKER:-map,${CMAKE_BINARY_DIR}/next_objc_original_load_smoke.map")
    target_link_libraries(next_objc_original_load_smoke PRIVATE
      next_objc_runtime next_original_policy
      "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}" "${NEXT_BUILTINS_ARCHIVE}")
    set_property(TARGET next_objc_original_load_smoke APPEND PROPERTY LINK_DEPENDS
      "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}" "${NEXT_BUILTINS_ARCHIVE}")
    add_custom_command(TARGET next_objc_original_load_smoke POST_BUILD
      COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
        --allow-fvmlib "$<TARGET_FILE:next_objc_original_load_smoke>"
      VERBATIM)
    add_custom_target(nextstep-original-objc-load-fixture
      DEPENDS next_objc_runtime next_objc_original_load_smoke)
  else()
    add_custom_target(nextstep-original-objc-fixture
      COMMAND "${NEXT_RUBY}" -e
        "abort('Configure with -DNEXT_LIBC_ANSI_SYSTEM_ARCHIVE=/path/to/sdk/usr/lib/libsys_s.a')"
      VERBATIM)
    add_custom_target(nextstep-original-objc-load-fixture
      COMMAND "${NEXT_RUBY}" -e
        "abort('Configure with -DNEXT_LIBC_ANSI_SYSTEM_ARCHIVE=/path/to/sdk/usr/lib/libsys_s.a')"
      VERBATIM)
  endif()
endif()
