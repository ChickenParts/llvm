# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Bounded M68040 signed division/remainder guest acceptance fixture.

set(NEXT_M68K_DIVREM_SMOKE_SOURCE
  "${CMAKE_CURRENT_LIST_DIR}/m68k-divrem-smoke.c")
set(NEXT_M68K_DIVREM_LINK_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-m68k-divrem-link.rb")
set(NEXT_M68K_DIVREM_LINK_MAP
  "${CMAKE_BINARY_DIR}/next_m68k_divrem_smoke.map")
option(NEXT_M68K_DIVREM_REQUIRE_NATIVE
  "Require candidate sdiv/srem functions to avoid division helper calls" OFF)
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_M68K_DIVREM_SMOKE_SOURCE}"
  "${NEXT_M68K_DIVREM_LINK_CHECKER}")

if(NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL)
  add_executable(next_m68k_divrem_smoke EXCLUDE_FROM_ALL
    "${NEXT_M68K_DIVREM_SMOKE_SOURCE}")
  target_include_directories(next_m68k_divrem_smoke PRIVATE
    "${NEXT_SYSROOT}/usr/include"
    "${NEXT_SYSROOT}/usr/include/ansi"
    "${NEXT_SYSROOT}/usr/include/bsd"
    "${NEXT_SYSROOT}/usr/include/defaults")
  target_link_options(next_m68k_divrem_smoke PRIVATE -nodefaultlibs
    "-Wl,-map,${NEXT_M68K_DIVREM_LINK_MAP}")
  target_link_libraries(next_m68k_divrem_smoke PRIVATE
    next_original_policy
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}"
    "${NEXT_BUILTINS_ARCHIVE}")

  set(NEXT_M68K_DIVREM_LINK_CHECK_ARGS)
  if(NEXT_M68K_DIVREM_REQUIRE_NATIVE)
    list(APPEND NEXT_M68K_DIVREM_LINK_CHECK_ARGS --require-native)
  endif()
  set_property(TARGET next_m68k_divrem_smoke APPEND PROPERTY LINK_DEPENDS
    "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
    "${NEXT_M68K_DIVREM_LINK_CHECKER}"
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}"
    "${NEXT_BUILTINS_ARCHIVE}")
  add_custom_command(TARGET next_m68k_divrem_smoke POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      --allow-fvmlib "$<TARGET_FILE:next_m68k_divrem_smoke>"
    COMMAND "${NEXT_RUBY}" "${NEXT_M68K_DIVREM_LINK_CHECKER}"
      --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
      --objdump "${NEXT_TOOLCHAIN}/bin/llvm-objdump"
      --binary "$<TARGET_FILE:next_m68k_divrem_smoke>"
      --map "${NEXT_M68K_DIVREM_LINK_MAP}"
      --builtins "${NEXT_BUILTINS_ARCHIVE}"
      ${NEXT_M68K_DIVREM_LINK_CHECK_ARGS}
    VERBATIM)
  add_custom_target(nextstep-original-m68k-divrem
    DEPENDS next_m68k_divrem_smoke)
else()
  add_custom_target(nextstep-original-m68k-divrem
    COMMAND "${NEXT_RUBY}" -e
      "abort('Configure with -DNEXT_LIBC_ANSI_SYSTEM_ARCHIVE=/path/to/sdk/usr/lib/libsys_s.a')"
    VERBATIM)
endif()
