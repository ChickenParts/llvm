# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Stage the source-derived original libsys_p.a beside validated gcrt0.o and
# exercise the normal -pg Clang driver against that private sysroot.

foreach(next_required NEXT_SYSROOT NEXT_TOOLCHAIN NEXT_CLANG NEXT_BUILTINS_ARCHIVE NEXT_RUBY)
  if(NOT DEFINED ${next_required} OR NOT EXISTS "${${next_required}}")
    message(FATAL_ERROR "LibsysProfInstallTargets.cmake requires ${next_required}")
  endif()
endforeach()
foreach(next_generated NEXT_LIBC_PROF_GCRT0_OBJECT NEXT_LIBC_PROF_GCRT0_VALIDATION)
  if(NOT DEFINED ${next_generated} OR "${${next_generated}}" STREQUAL "")
    message(FATAL_ERROR "LibsysProfInstallTargets.cmake requires ${next_generated}")
  endif()
endforeach()
if(NOT TARGET nextstep-original-libsys-prof-aggregate)
  message(FATAL_ERROR
    "LibsysProfInstallTargets.cmake requires nextstep-original-libsys-prof-aggregate")
endif()
if(NOT DEFINED NEXT_LIBSYS_PROF_AGGREGATE_ARCHIVE OR
   NOT DEFINED NEXT_LIBSYS_PROF_AGGREGATE_RECEIPT)
  message(FATAL_ERROR
    "LibsysProfInstallTargets.cmake requires the aggregate archive and receipt variables")
endif()
if(NOT DEFINED NEXT_LIBC_PROF_GCRT0_OBJECT OR
   NOT DEFINED NEXT_LIBC_PROF_GCRT0_VALIDATION)
  message(FATAL_ERROR
    "LibsysProfInstallTargets.cmake requires the libc PROF GCRT0 variables")
endif()
if(NOT TARGET nextstep-original-libc-gcrt0-relocatable)
  message(FATAL_ERROR
    "LibsysProfInstallTargets.cmake requires nextstep-original-libc-gcrt0-relocatable")
endif()

set(NEXT_LIBSYS_PROF_INSTALL_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libsys-prof-install.rb")
set(NEXT_LIBSYS_PROF_INSTALL_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/build-libsys-prof-install.rb")
set(NEXT_LIBSYS_PROF_INSTALL_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libsys-prof-install.rb")
set(NEXT_LIBSYS_PROF_INSTALL_PROBE_SOURCE
  "${CMAKE_CURRENT_LIST_DIR}/libc-prof-caller-probe.c")

foreach(next_input NEXT_LIBSYS_PROF_INSTALL_CHECKER NEXT_LIBSYS_PROF_INSTALL_HELPER
    NEXT_LIBSYS_PROF_INSTALL_TEST NEXT_LIBSYS_PROF_INSTALL_PROBE_SOURCE)
  if(NOT EXISTS "${${next_input}}")
    message(FATAL_ERROR "Missing libsys PROF install input ${${next_input}}")
  endif()
endforeach()
foreach(next_tool llvm-nm llvm-objdump)
  if(NOT EXISTS "${NEXT_TOOLCHAIN}/bin/${next_tool}")
    message(FATAL_ERROR "LibsysProfInstallTargets.cmake requires ${next_tool}")
  endif()
endforeach()

set(NEXT_LIBSYS_PROF_INSTALL_ROOT
  "${CMAKE_BINARY_DIR}/libsys-prof-install")
set(NEXT_LIBSYS_PROF_INSTALL_SYSROOT
  "${NEXT_LIBSYS_PROF_INSTALL_ROOT}/sysroot")
set(NEXT_LIBSYS_PROF_INSTALL_RECEIPT
  "${NEXT_LIBSYS_PROF_INSTALL_SYSROOT}/install-receipt.json")
set(NEXT_LIBSYS_PROF_INSTALL_DRIVER_DIR
  "${NEXT_LIBSYS_PROF_INSTALL_ROOT}/driver")
set(NEXT_LIBSYS_PROF_INSTALL_DRIVER_BINARY
  "${NEXT_LIBSYS_PROF_INSTALL_DRIVER_DIR}/libsys-prof-driver-probe")
set(NEXT_LIBSYS_PROF_INSTALL_DRIVER_MAP
  "${NEXT_LIBSYS_PROF_INSTALL_DRIVER_DIR}/libsys-prof-driver.map")
set(NEXT_LIBSYS_PROF_INSTALL_DRIVER_TRACE
  "${NEXT_LIBSYS_PROF_INSTALL_DRIVER_DIR}/libsys-prof-driver-trace.txt")
set(NEXT_LIBSYS_PROF_INSTALL_DRIVER_VALIDATION
  "${NEXT_LIBSYS_PROF_INSTALL_DRIVER_DIR}/libsys-prof-driver-validated.json")
set(NEXT_LIBSYS_PROF_INSTALL_DRIVER_TARGET m68k-next-nextstep)
if(CMAKE_C_COMPILER_TARGET)
  set(NEXT_LIBSYS_PROF_INSTALL_DRIVER_TARGET "${CMAKE_C_COMPILER_TARGET}")
endif()

set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_LIBSYS_PROF_INSTALL_CHECKER}"
  "${NEXT_LIBSYS_PROF_INSTALL_HELPER}"
  "${NEXT_LIBSYS_PROF_INSTALL_TEST}"
  "${NEXT_LIBSYS_PROF_INSTALL_PROBE_SOURCE}")

set(NEXT_LIBSYS_PROF_INSTALL_STAGED_ARCHIVE
  "${NEXT_LIBSYS_PROF_INSTALL_SYSROOT}/usr/lib/libsys_p.a")
set(NEXT_LIBSYS_PROF_INSTALL_STAGED_GCRT0
  "${NEXT_LIBSYS_PROF_INSTALL_SYSROOT}/usr/lib/gcrt0.o")
add_custom_command(OUTPUT "${NEXT_LIBSYS_PROF_INSTALL_RECEIPT}"
  BYPRODUCTS "${NEXT_LIBSYS_PROF_INSTALL_STAGED_ARCHIVE}"
             "${NEXT_LIBSYS_PROF_INSTALL_STAGED_GCRT0}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_PROF_INSTALL_HELPER}"
    --stage
    --aggregate-archive "${NEXT_LIBSYS_PROF_AGGREGATE_ARCHIVE}"
    --aggregate-receipt "${NEXT_LIBSYS_PROF_AGGREGATE_RECEIPT}"
    --gcrt0-object "${NEXT_LIBC_PROF_GCRT0_OBJECT}"
    --gcrt0-validation "${NEXT_LIBC_PROF_GCRT0_VALIDATION}"
    --sdk-root "${NEXT_SYSROOT}"
    --build-root "${CMAKE_BINARY_DIR}"
    --stage-root "${NEXT_LIBSYS_PROF_INSTALL_SYSROOT}"
    --stage-receipt "${NEXT_LIBSYS_PROF_INSTALL_RECEIPT}"
  DEPENDS nextstep-original-libsys-prof-aggregate
    nextstep-original-libc-gcrt0-relocatable
    "${NEXT_LIBSYS_PROF_AGGREGATE_ARCHIVE}"
    "${NEXT_LIBSYS_PROF_AGGREGATE_RECEIPT}"
    "${NEXT_LIBC_PROF_GCRT0_OBJECT}"
    "${NEXT_LIBC_PROF_GCRT0_VALIDATION}"
    "${NEXT_SYSROOT}/usr/include"
    "${NEXT_LIBSYS_PROF_INSTALL_CHECKER}"
    "${NEXT_LIBSYS_PROF_INSTALL_HELPER}"
  COMMENT "Staging the original libsys PROF private sysroot"
  VERBATIM)
add_custom_target(nextstep-original-libsys-prof-install
  DEPENDS "${NEXT_LIBSYS_PROF_INSTALL_RECEIPT}")

add_custom_command(OUTPUT "${NEXT_LIBSYS_PROF_INSTALL_DRIVER_VALIDATION}"
  BYPRODUCTS "${NEXT_LIBSYS_PROF_INSTALL_DRIVER_BINARY}"
             "${NEXT_LIBSYS_PROF_INSTALL_DRIVER_MAP}"
             "${NEXT_LIBSYS_PROF_INSTALL_DRIVER_TRACE}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_PROF_INSTALL_HELPER}"
    --driver-link
    --compiler "${NEXT_CLANG}"
    --compiler-target "${NEXT_LIBSYS_PROF_INSTALL_DRIVER_TARGET}"
    --stage-root "${NEXT_LIBSYS_PROF_INSTALL_SYSROOT}"
    --stage-receipt "${NEXT_LIBSYS_PROF_INSTALL_RECEIPT}"
    --aggregate-archive "${NEXT_LIBSYS_PROF_AGGREGATE_ARCHIVE}"
    --gcrt0-object "${NEXT_LIBC_PROF_GCRT0_OBJECT}"
    --builtins "${NEXT_BUILTINS_ARCHIVE}"
    --source "${NEXT_LIBSYS_PROF_INSTALL_PROBE_SOURCE}"
    --build-root "${CMAKE_BINARY_DIR}"
    --output "${NEXT_LIBSYS_PROF_INSTALL_DRIVER_BINARY}"
    --map "${NEXT_LIBSYS_PROF_INSTALL_DRIVER_MAP}"
    --trace "${NEXT_LIBSYS_PROF_INSTALL_DRIVER_TRACE}"
    --receipt "${NEXT_LIBSYS_PROF_INSTALL_DRIVER_VALIDATION}"
    --llvm-nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
    --llvm-objdump "${NEXT_TOOLCHAIN}/bin/llvm-objdump"
  DEPENDS nextstep-original-libsys-prof-install
    "${NEXT_LIBSYS_PROF_INSTALL_RECEIPT}"
    "${NEXT_LIBSYS_PROF_INSTALL_PROBE_SOURCE}"
    "${NEXT_LIBSYS_PROF_INSTALL_CHECKER}"
    "${NEXT_LIBSYS_PROF_INSTALL_HELPER}"
    "${NEXT_CLANG}" "${NEXT_BUILTINS_ARCHIVE}"
    "${NEXT_TOOLCHAIN}/bin/llvm-nm"
    "${NEXT_TOOLCHAIN}/bin/llvm-objdump"
  COMMENT "Validating the normal -pg driver against staged libsys PROF"
  VERBATIM)
add_custom_target(nextstep-original-libsys-prof-driver-acceptance
  DEPENDS "${NEXT_LIBSYS_PROF_INSTALL_DRIVER_VALIDATION}")

add_custom_target(nextstep-test-original-libsys-prof-install
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_PROF_INSTALL_CHECKER}" --self-test
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_PROF_INSTALL_HELPER}" --self-test
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_PROF_INSTALL_TEST}"
  DEPENDS "${NEXT_LIBSYS_PROF_INSTALL_CHECKER}"
    "${NEXT_LIBSYS_PROF_INSTALL_HELPER}"
    "${NEXT_LIBSYS_PROF_INSTALL_TEST}"
  COMMENT "Checking the original libsys PROF install and driver gates"
  VERBATIM)
