# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Exercise the original Objective-C runtime from the source-built PROF pool.

if(NOT TARGET nextstep-original-libsys-prof-install)
  message(FATAL_ERROR
    "LibsysProfObjcRuntimeTargets.cmake requires nextstep-original-libsys-prof-install")
endif()

foreach(next_required NEXT_LIBSYS_PROF_INSTALL_SYSROOT
    NEXT_LIBSYS_PROF_INSTALL_RECEIPT NEXT_LIBSYS_PROF_AGGREGATE_ARCHIVE
    NEXT_LIBC_PROF_GCRT0_OBJECT NEXT_BUILTINS_ARCHIVE NEXT_TOOLCHAIN
    NEXT_CLANG NEXT_RUBY NEXT_OPTIMIZATION_LEVEL NEXT_LINKER)
  if(NOT DEFINED ${next_required} OR "${${next_required}}" STREQUAL "")
    message(FATAL_ERROR
      "LibsysProfObjcRuntimeTargets.cmake requires ${next_required}")
  endif()
endforeach()
foreach(next_input NEXT_LIBSYS_PROF_INSTALL_SYSROOT NEXT_LIBSYS_PROF_INSTALL_RECEIPT
    NEXT_LIBSYS_PROF_AGGREGATE_ARCHIVE NEXT_LIBC_PROF_GCRT0_OBJECT
    NEXT_BUILTINS_ARCHIVE NEXT_TOOLCHAIN NEXT_CLANG NEXT_RUBY NEXT_LINKER)
  if(NOT EXISTS "${${next_input}}")
    message(FATAL_ERROR
      "LibsysProfObjcRuntimeTargets.cmake requires existing ${next_input}: ${${next_input}}")
  endif()
endforeach()
foreach(next_tool llvm-ar llvm-nm llvm-objdump)
  if(NOT EXISTS "${NEXT_TOOLCHAIN}/bin/${next_tool}")
    message(FATAL_ERROR
      "LibsysProfObjcRuntimeTargets.cmake requires ${NEXT_TOOLCHAIN}/bin/${next_tool}")
  endif()
endforeach()

set(NEXT_LIBSYS_PROF_OBJC_RUNTIME_FIXTURE
  "${CMAKE_CURRENT_LIST_DIR}/objc-original-runtime-smoke.m")
set(NEXT_LIBSYS_PROF_OBJC_RUNTIME_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libsys-prof-objc-runtime.rb")
foreach(next_input NEXT_LIBSYS_PROF_OBJC_RUNTIME_FIXTURE
    NEXT_LIBSYS_PROF_OBJC_RUNTIME_CHECKER)
  if(NOT EXISTS "${${next_input}}")
    message(FATAL_ERROR
      "LibsysProfObjcRuntimeTargets.cmake is missing ${next_input}")
  endif()
endforeach()

set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_LIBSYS_PROF_OBJC_RUNTIME_FIXTURE}"
  "${NEXT_LIBSYS_PROF_OBJC_RUNTIME_CHECKER}"
  "${CMAKE_CURRENT_LIST_DIR}/objc-link-map.rb"
  "${CMAKE_CURRENT_LIST_DIR}/check-libsys-prof-install.rb")

set(NEXT_LIBSYS_PROF_OBJC_RUNTIME_BINARY
  "${CMAKE_BINARY_DIR}/bin/next_libsys_prof_objc_runtime_smoke")
set(NEXT_LIBSYS_PROF_OBJC_RUNTIME_MAP
  "${CMAKE_BINARY_DIR}/next_libsys_prof_objc_runtime_smoke.map")
set(NEXT_LIBSYS_PROF_OBJC_RUNTIME_ARCHIVE
  "${NEXT_LIBSYS_PROF_INSTALL_SYSROOT}/usr/lib/libsys_p.a")
set(NEXT_LIBSYS_PROF_OBJC_RUNTIME_GCRT0
  "${NEXT_LIBSYS_PROF_INSTALL_SYSROOT}/usr/lib/gcrt0.o")

add_library(next_libsys_prof_objc_runtime_smoke_object OBJECT EXCLUDE_FROM_ALL
  "${NEXT_LIBSYS_PROF_OBJC_RUNTIME_FIXTURE}")
target_include_directories(next_libsys_prof_objc_runtime_smoke_object BEFORE PRIVATE
  "${NEXT_LIBSYS_PROF_INSTALL_SYSROOT}/usr/include")
target_compile_options(next_libsys_prof_objc_runtime_smoke_object PRIVATE
  "--target=m68k-next-nextstep"
  "--sysroot=${NEXT_LIBSYS_PROF_INSTALL_SYSROOT}")
target_link_libraries(next_libsys_prof_objc_runtime_smoke_object PRIVATE
  next_original_policy)

add_executable(next_libsys_prof_objc_runtime_smoke EXCLUDE_FROM_ALL
  "$<TARGET_OBJECTS:next_libsys_prof_objc_runtime_smoke_object>")
set_target_properties(next_libsys_prof_objc_runtime_smoke PROPERTIES
  LINKER_LANGUAGE OBJC
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin")
target_link_options(next_libsys_prof_objc_runtime_smoke PRIVATE
  "--target=m68k-next-nextstep"
  "--sysroot=${NEXT_LIBSYS_PROF_INSTALL_SYSROOT}"
  -pg --rtlib=compiler-rt
  "-fuse-ld=${NEXT_LINKER}"
  "LINKER:-map,${NEXT_LIBSYS_PROF_OBJC_RUNTIME_MAP}")
target_link_libraries(next_libsys_prof_objc_runtime_smoke PRIVATE
  next_original_policy)
add_dependencies(next_libsys_prof_objc_runtime_smoke
  nextstep-original-libsys-prof-install)
set_property(TARGET next_libsys_prof_objc_runtime_smoke APPEND PROPERTY LINK_DEPENDS
  "${NEXT_CLANG}"
  "${NEXT_LIBSYS_PROF_AGGREGATE_ARCHIVE}"
  "${NEXT_LIBSYS_PROF_INSTALL_RECEIPT}"
  "${NEXT_LIBSYS_PROF_OBJC_RUNTIME_ARCHIVE}"
  "${NEXT_LIBSYS_PROF_OBJC_RUNTIME_GCRT0}"
  "${NEXT_BUILTINS_ARCHIVE}"
  "${NEXT_LIBSYS_PROF_OBJC_RUNTIME_CHECKER}"
  "${CMAKE_CURRENT_LIST_DIR}/objc-link-map.rb"
  "${CMAKE_CURRENT_LIST_DIR}/check-libsys-prof-install.rb")
add_custom_command(TARGET next_libsys_prof_objc_runtime_smoke POST_BUILD
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
    "$<TARGET_FILE:next_libsys_prof_objc_runtime_smoke>"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_PROF_OBJC_RUNTIME_CHECKER}"
    --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
    --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
    --objdump "${NEXT_TOOLCHAIN}/bin/llvm-objdump"
    --binary "$<TARGET_FILE:next_libsys_prof_objc_runtime_smoke>"
    --object "$<TARGET_OBJECTS:next_libsys_prof_objc_runtime_smoke_object>"
    --map "${NEXT_LIBSYS_PROF_OBJC_RUNTIME_MAP}"
    --stage-root "${NEXT_LIBSYS_PROF_INSTALL_SYSROOT}"
    --builtins "${NEXT_BUILTINS_ARCHIVE}"
  VERBATIM)

add_custom_target(nextstep-original-libsys-prof-objc-runtime
  DEPENDS next_libsys_prof_objc_runtime_smoke)
add_dependencies(nextstep-original-libsys-prof-objc-runtime
  nextstep-original-libsys-prof-install)
add_custom_target(nextstep-test-original-libsys-prof-objc-runtime
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_PROF_OBJC_RUNTIME_CHECKER}" --self-test
  VERBATIM)
