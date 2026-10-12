# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Package the accepted normal-driver PROF guest and its independent gmon reader.

foreach(next_required NEXT_RUBY NEXT_TOOLCHAIN)
  if(NOT DEFINED ${next_required} OR NOT EXISTS "${${next_required}}")
    message(FATAL_ERROR "LibsysProfGuestBundleTargets.cmake requires ${next_required}")
  endif()
endforeach()

foreach(next_target nextstep-original-libsys-prof-driver-acceptance
    nextstep-original-libc-prof-gmon-output-probe)
  if(NOT TARGET "${next_target}")
    message(FATAL_ERROR
      "LibsysProfGuestBundleTargets.cmake requires ${next_target}")
  endif()
endforeach()

set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/build-libsys-prof-guest-bundle.rb")
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libsys-prof-guest-bundle.rb")
foreach(next_input NEXT_LIBSYS_PROF_GUEST_BUNDLE_HELPER
    NEXT_LIBSYS_PROF_GUEST_BUNDLE_TEST)
  if(NOT EXISTS "${${next_input}}")
    message(FATAL_ERROR "Missing full PROF guest bundle input ${${next_input}}")
  endif()
endforeach()
foreach(next_tool llvm-nm llvm-objdump)
  if(NOT EXISTS "${NEXT_TOOLCHAIN}/bin/${next_tool}")
    message(FATAL_ERROR "Full PROF guest bundle requires ${next_tool}")
  endif()
endforeach()

# This is normally the current build. An override supports a private packaging
# trial against a separately accepted producer build without rebuilding it.
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT "${CMAKE_BINARY_DIR}" CACHE PATH
  "Build tree containing accepted original libsys PROF guest inputs")
file(REAL_PATH "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT}"
  NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT)
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT
  "${CMAKE_BINARY_DIR}/libsys-prof-guest-bundle")
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_RECEIPT
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}/bundle-receipt.json")
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_DRIVER
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}/bin/libsys-prof-driver-probe")
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_GMON_VERIFIER
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}/bin/libc-prof-gmon-output-probe")
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_ARCHIVE
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}/archive/libsys_p.a")

set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_DRIVER_INPUT
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT}/libsys-prof-install/driver/libsys-prof-driver-probe")
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_DRIVER_VALIDATION
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT}/libsys-prof-install/driver/libsys-prof-driver-validated.json")
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_DRIVER_MAP
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT}/libsys-prof-install/driver/libsys-prof-driver.map")
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_DRIVER_TRACE
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT}/libsys-prof-install/driver/libsys-prof-driver-trace.txt")
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_STAGE_RECEIPT
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT}/libsys-prof-install/sysroot/install-receipt.json")
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_AGGREGATE_ARCHIVE
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT}/libsys-prof-aggregate/libsys_p.a")
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_AGGREGATE_RECEIPT
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT}/libsys-prof-aggregate/libsys_p-receipt.json")
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_GCRT0_OBJECT
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT}/libc-34.1-prof/csu/gcrt0.indr-n.macho")
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_GCRT0_VALIDATION
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT}/libc-34.1-prof/csu/gcrt0-validated.json")
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_GMON_VERIFIER_INPUT
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT}/bin/libc-prof-gmon-output-probe")
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_GMON_VALIDATION
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT}/libc-34.1-prof/libc-prof-gmon-output-probe-validated.json")
set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_GMON_MAP
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT}/libc-34.1-prof/libc-prof-gmon-output-probe.map")

set(NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUTS
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_DRIVER_INPUT}"
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_DRIVER_VALIDATION}"
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_STAGE_RECEIPT}"
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_AGGREGATE_ARCHIVE}"
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_AGGREGATE_RECEIPT}"
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_GCRT0_OBJECT}"
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_GCRT0_VALIDATION}"
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_GMON_VERIFIER_INPUT}"
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_GMON_VALIDATION}"
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_DRIVER_MAP}"
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_DRIVER_TRACE}"
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_GMON_MAP}"
  "${NEXT_LIBC_PROF_GMON_OUTPUT_PROBE_SOURCE}"
  "${NEXT_LIBSYS_PROF_INSTALL_PROBE_SOURCE}"
  "${NEXT_LIBC_PROF_CHECKER}"
  "${NEXT_LIBSYS_PROF_INSTALL_CHECKER}"
  "${NEXT_LIBSYS_PROF_INSTALL_HELPER}"
  "${NEXT_LIBSYS_PROF_AGGREGATE_HELPER}"
  "${NEXT_LIBSYS_PROF_AGGREGATE_MANIFEST}"
  "${NEXT_LIBC_STATIC_CSU_INDR_HELPER}"
  "${NEXT_TOOLCHAIN}/bin/llvm-nm"
  "${NEXT_TOOLCHAIN}/bin/llvm-objdump"
  "${NEXT_TOOLCHAIN}/bin/llvm-ar"
  "${NEXT_CLANG}"
  "${NEXT_BUILTINS_ARCHIVE}")

set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_HELPER}"
  "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_TEST}")

add_custom_command(OUTPUT "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_RECEIPT}"
  BYPRODUCTS
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_DRIVER}"
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_GMON_VERIFIER}"
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ARCHIVE}"
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}/provenance/libsys-prof-driver-validated.json"
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}/provenance/libsys-prof-driver.map"
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}/provenance/libsys-prof-driver-trace.txt"
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}/provenance/libc-prof-caller-probe.c"
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}/provenance/libsys-prof-install-receipt.json"
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}/provenance/libsys_p-receipt.json"
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}/provenance/gcrt0.o"
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}/provenance/gcrt0-validated.json"
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}/provenance/libc-prof-gmon-output-probe-validated.json"
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}/provenance/libc-prof-gmon-output-probe.map"
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}/provenance/libc-prof-gmon-output-probe.c"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_HELPER}"
    --driver-binary "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_DRIVER_INPUT}"
    --driver-validation "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_DRIVER_VALIDATION}"
    --stage-receipt "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_STAGE_RECEIPT}"
    --aggregate-archive "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_AGGREGATE_ARCHIVE}"
    --aggregate-receipt "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_AGGREGATE_RECEIPT}"
    --gcrt0-object "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_GCRT0_OBJECT}"
    --gcrt0-validation "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_GCRT0_VALIDATION}"
    --gmon-probe-binary "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_GMON_VERIFIER_INPUT}"
    --gmon-probe-validation "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_GMON_VALIDATION}"
    --input-build-root "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT}"
    --build-root "${CMAKE_BINARY_DIR}"
    --bundle-root "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}"
    --llvm-nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
    --llvm-objdump "${NEXT_TOOLCHAIN}/bin/llvm-objdump"
    --llvm-ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
  DEPENDS ${NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUTS}
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_HELPER}"
  COMMENT "Packaging the validated full libsys PROF guest bundle"
  VERBATIM)
add_custom_target(nextstep-original-libsys-prof-guest-bundle
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_HELPER}"
    --validate-bundle
    --bundle-root "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_ROOT}"
    --receipt "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_RECEIPT}"
  DEPENDS "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_RECEIPT}"
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_HELPER}"
  COMMENT "Checking bundled PROF guest hashes and provenance"
  VERBATIM)

if(NEXT_LIBSYS_PROF_GUEST_BUNDLE_INPUT_BUILD_ROOT STREQUAL CMAKE_BINARY_DIR)
  add_dependencies(nextstep-original-libsys-prof-guest-bundle
    nextstep-original-libsys-prof-driver-acceptance
    nextstep-original-libc-prof-gmon-output-probe)
endif()

add_custom_target(nextstep-test-original-libsys-prof-guest-bundle
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_HELPER}" --self-test
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_TEST}"
  DEPENDS "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_HELPER}"
    "${NEXT_LIBSYS_PROF_GUEST_BUNDLE_TEST}"
    nextstep-original-libsys-prof-guest-bundle
  COMMENT "Testing the full libsys PROF guest bundle contract"
  VERBATIM)
