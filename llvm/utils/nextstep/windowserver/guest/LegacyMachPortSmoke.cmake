# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Include after the legacy Mach compatibility targets are declared.

set(NEXT_LEGACY_MACH_SMOKE_SOURCE
  "${CMAKE_CURRENT_LIST_DIR}/legacy-mach-port-smoke.c")
set(NEXT_LEGACY_MACH_SMOKE_OBJECT
  "${CMAKE_BINARY_DIR}/generated/legacy-mach/legacy-mach-port-smoke.o")
set(NEXT_LEGACY_MACH_SMOKE_EXECUTABLE
  "${CMAKE_BINARY_DIR}/generated/legacy-mach/legacy-mach-port-smoke")
set(NEXT_LEGACY_MACH_SMOKE_MAP
  "${NEXT_LEGACY_MACH_SMOKE_EXECUTABLE}.map")
set(NEXT_LEGACY_MACH_DIAGNOSTIC_OBJECT
  "${CMAKE_BINARY_DIR}/generated/legacy-mach/legacy-mach-port-diagnostic.o")
set(NEXT_LEGACY_MACH_DIAGNOSTIC_EXECUTABLE
  "${CMAKE_BINARY_DIR}/generated/legacy-mach/legacy-mach-port-diagnostic")
set(NEXT_LEGACY_MACH_DIAGNOSTIC_MAP
  "${NEXT_LEGACY_MACH_DIAGNOSTIC_EXECUTABLE}.map")
set(NEXT_LEGACY_MACH_SMOKE_INCLUDE_FLAGS)
foreach(include_dir IN LISTS NEXT_ALL_STAGE_INCLUDE_DIRS)
  list(APPEND NEXT_LEGACY_MACH_SMOKE_INCLUDE_FLAGS "-I${include_dir}")
endforeach()
list(APPEND NEXT_LEGACY_MACH_SMOKE_INCLUDE_FLAGS
  "-I${NEXT_PUBLIC_INCLUDE_ROOT}")

add_custom_command(
  OUTPUT "${NEXT_LEGACY_MACH_SMOKE_OBJECT}"
  COMMAND "${CMAKE_COMMAND}" -E make_directory
    "${CMAKE_BINARY_DIR}/generated/legacy-mach"
  COMMAND "${NEXT_TOOLCHAIN}/bin/clang"
    --target=m68k-next-nextstep
    "--sysroot=${NEXT_SYSROOT}"
    -mcpu=M68020 -m68881 -std=gnu89 -fcommon -fno-builtin
    -fno-stack-protector -fno-pic -O0
    ${NEXT_LEGACY_MACH_SMOKE_INCLUDE_FLAGS}
    -c "${NEXT_LEGACY_MACH_SMOKE_SOURCE}"
    -o "${NEXT_LEGACY_MACH_SMOKE_OBJECT}"
  DEPENDS "${NEXT_LEGACY_MACH_SMOKE_SOURCE}"
    "${CMAKE_CURRENT_LIST_DIR}/../adapters/mach.h"
    "${NEXT_PUBLIC_INCLUDE_ROOT}/stdio.h"
    "${NEXT_PUBLIC_INCLUDE_ROOT}/mach_extra.h"
    "${NEXT_SYSROOT}/usr/include/mach/mach.h"
    "${NEXT_TOOLCHAIN}/bin/clang"
  COMMENT "Compiling the original Mach compatibility guest smoke"
  VERBATIM)

add_custom_command(
  OUTPUT "${NEXT_LEGACY_MACH_SMOKE_EXECUTABLE}" "${NEXT_LEGACY_MACH_SMOKE_MAP}"
  COMMAND "${NEXT_LINKER}" -arch m68k -static
    -o "${NEXT_LEGACY_MACH_SMOKE_EXECUTABLE}"
    -u libsys_s -alias _exit _os_exit
    "${NEXT_COMPAT_STARTUP_OBJECT}"
    "${NEXT_LEGACY_MACH_SMOKE_OBJECT}"
    "${NEXT_COMPAT_ARCHIVE}"
    -seglinkedit -segprot __LINKEDIT rwx r
    -why_load -map "${NEXT_LEGACY_MACH_SMOKE_MAP}"
    "${NEXT_COMPILER_RT}"
    "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
  DEPENDS "${NEXT_LEGACY_MACH_SMOKE_OBJECT}"
    "${NEXT_COMPAT_STARTUP_OBJECT}"
    "${NEXT_COMPAT_ARCHIVE}"
    "${NEXT_COMPAT_STARTUP_REPORT}"
    "${NEXT_COMPILER_RT}"
    "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
    "${NEXT_LINKER}"
  COMMENT "Linking the original Mach compatibility guest smoke"
  VERBATIM)

add_custom_target(nextstep-windowserver-legacy-mach-compat-guest-smoke
  DEPENDS "${NEXT_LEGACY_MACH_SMOKE_EXECUTABLE}"
    "${NEXT_LEGACY_MACH_SMOKE_MAP}")
add_dependencies(nextstep-windowserver-legacy-mach-compat-guest-smoke
  nextstep-windowserver-legacy-mach-compat)

add_custom_command(
  OUTPUT "${NEXT_LEGACY_MACH_DIAGNOSTIC_OBJECT}"
  COMMAND "${CMAKE_COMMAND}" -E make_directory
    "${CMAKE_BINARY_DIR}/generated/legacy-mach"
  COMMAND "${NEXT_TOOLCHAIN}/bin/clang"
    --target=m68k-next-nextstep
    "--sysroot=${NEXT_SYSROOT}"
    -mcpu=M68020 -m68881 -std=gnu89 -fcommon -fno-builtin
    -fno-stack-protector -fno-pic -O0
    -DNEXTSTEP_LEGACY_MACH_DIAGNOSTICS=1
    ${NEXT_LEGACY_MACH_SMOKE_INCLUDE_FLAGS}
    -c "${NEXT_LEGACY_MACH_SMOKE_SOURCE}"
    -o "${NEXT_LEGACY_MACH_DIAGNOSTIC_OBJECT}"
  DEPENDS "${NEXT_LEGACY_MACH_SMOKE_SOURCE}"
    "${CMAKE_CURRENT_LIST_DIR}/../adapters/mach.h"
    "${NEXT_PUBLIC_INCLUDE_ROOT}/stdio.h"
    "${NEXT_PUBLIC_INCLUDE_ROOT}/mach_extra.h"
    "${NEXT_SYSROOT}/usr/include/mach/mach.h"
    "${NEXT_TOOLCHAIN}/bin/clang"
  COMMENT "Compiling the raw-write legacy Mach port diagnostic"
  VERBATIM)

add_custom_command(
  OUTPUT "${NEXT_LEGACY_MACH_DIAGNOSTIC_EXECUTABLE}"
    "${NEXT_LEGACY_MACH_DIAGNOSTIC_MAP}"
  COMMAND "${NEXT_LINKER}" -arch m68k -static
    -o "${NEXT_LEGACY_MACH_DIAGNOSTIC_EXECUTABLE}"
    -u libsys_s -alias _exit _os_exit
    "${NEXT_COMPAT_STARTUP_OBJECT}"
    "${NEXT_LEGACY_MACH_DIAGNOSTIC_OBJECT}"
    "${NEXT_COMPAT_ARCHIVE}"
    -seglinkedit -segprot __LINKEDIT rwx r
    -why_load -map "${NEXT_LEGACY_MACH_DIAGNOSTIC_MAP}"
    "${NEXT_COMPILER_RT}"
    "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
  DEPENDS "${NEXT_LEGACY_MACH_DIAGNOSTIC_OBJECT}"
    "${NEXT_COMPAT_STARTUP_OBJECT}"
    "${NEXT_COMPAT_ARCHIVE}"
    "${NEXT_COMPAT_STARTUP_REPORT}"
    "${NEXT_COMPILER_RT}"
    "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
    "${NEXT_LINKER}"
  COMMENT "Linking the raw-write legacy Mach port diagnostic"
  VERBATIM)

add_custom_target(nextstep-windowserver-legacy-mach-compat-guest-diagnostic
  DEPENDS "${NEXT_LEGACY_MACH_DIAGNOSTIC_EXECUTABLE}"
    "${NEXT_LEGACY_MACH_DIAGNOSTIC_MAP}")
add_dependencies(nextstep-windowserver-legacy-mach-compat-guest-diagnostic
  nextstep-windowserver-legacy-mach-compat)

# This candidate records startup callback/hook state and values using raw
# writes only. Its startup object is separate from the normal acceptance path.
set(NEXT_LEGACY_MACH_STATE_DIAG_SOURCE
  "${CMAKE_CURRENT_LIST_DIR}/legacy-mach-state-diagnostic.c")
set(NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_SOURCE
  "${CMAKE_BINARY_DIR}/generated/legacy-mach/crt0.compat.state-diagnostic.S")
set(NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_REPORT
  "${NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_SOURCE}.receipt.json")
set(NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_OBJECT
  "${CMAKE_BINARY_DIR}/generated/legacy-mach/pscrt0.compat.state-diagnostic.o")
set(NEXT_LEGACY_MACH_STATE_DIAG_OBJECT
  "${CMAKE_BINARY_DIR}/generated/legacy-mach/legacy-mach-port-state-diagnostic.o")
set(NEXT_LEGACY_MACH_STATE_DIAG_EXECUTABLE
  "${CMAKE_BINARY_DIR}/generated/legacy-mach/legacy-mach-port-state-diagnostic")
set(NEXT_LEGACY_MACH_STATE_DIAG_MAP
  "${NEXT_LEGACY_MACH_STATE_DIAG_EXECUTABLE}.map")

set_source_files_properties("${NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_SOURCE}"
  PROPERTIES GENERATED TRUE)
add_custom_command(
  OUTPUT "${NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_SOURCE}"
    "${NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_REPORT}"
  COMMAND "${NEXT_RUBY}"
    "${CMAKE_CURRENT_LIST_DIR}/../scripts/instrument_compat_startup_diagnostic.rb"
    --input "${NEXT_COMPAT_ADAPTED_STARTUP}"
    --output "${NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_SOURCE}"
    --report "${NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_REPORT}"
  DEPENDS "${CMAKE_CURRENT_LIST_DIR}/../scripts/instrument_compat_startup_diagnostic.rb"
    "${NEXT_COMPAT_ADAPTED_STARTUP}" "${NEXT_COMPAT_STARTUP_REPORT}"
  COMMENT "Adding isolated raw-state markers around the legacy Mach startup hook"
  VERBATIM)

add_library(nextws_legacy_mach_state_diagnostic_startup_objects OBJECT
  "${NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_SOURCE}"
  "${NEXT_STARTUP_ROOT}/init_shlibs.c")
target_link_libraries(nextws_legacy_mach_state_diagnostic_startup_objects
  PRIVATE nextws_original_policy)
target_compile_definitions(nextws_legacy_mach_state_diagnostic_startup_objects
  PRIVATE
    "$<$<COMPILE_LANGUAGE:ASM>:CRT0>"
    "$<$<COMPILE_LANGUAGE:ASM>:POSTSCRIPT>"
    "$<$<COMPILE_LANGUAGE:ASM>:ASSEMBLER>")
target_include_directories(nextws_legacy_mach_state_diagnostic_startup_objects
  PRIVATE "${NEXT_PUBLIC_INCLUDE_ROOT}")
add_dependencies(nextws_legacy_mach_state_diagnostic_startup_objects
  nextws_compat_startup_source)

set(NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_INPUTS
  "$<TARGET_OBJECTS:nextws_legacy_mach_state_diagnostic_startup_objects>")
add_custom_command(
  OUTPUT "${NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_OBJECT}"
  COMMAND "${NEXT_LINKER}" -arch m68k -r -X
    -o "${NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_OBJECT}"
    ${NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_INPUTS}
  DEPENDS nextws_legacy_mach_state_diagnostic_startup_objects
    ${NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_INPUTS}
  COMMAND_EXPAND_LISTS
  COMMENT "Combining the state-diagnostic startup with original init_shlibs"
  VERBATIM)

add_custom_command(
  OUTPUT "${NEXT_LEGACY_MACH_STATE_DIAG_OBJECT}"
  COMMAND "${CMAKE_COMMAND}" -E make_directory
    "${CMAKE_BINARY_DIR}/generated/legacy-mach"
  COMMAND "${NEXT_TOOLCHAIN}/bin/clang"
    --target=m68k-next-nextstep
    "--sysroot=${NEXT_SYSROOT}"
    -mcpu=M68020 -m68881 -std=gnu89 -fcommon -fno-builtin
    -fno-stack-protector -fno-pic -O0
    ${NEXT_LEGACY_MACH_SMOKE_INCLUDE_FLAGS}
    -c "${NEXT_LEGACY_MACH_STATE_DIAG_SOURCE}"
    -o "${NEXT_LEGACY_MACH_STATE_DIAG_OBJECT}"
  DEPENDS "${NEXT_LEGACY_MACH_STATE_DIAG_SOURCE}"
    "${CMAKE_CURRENT_LIST_DIR}/../adapters/mach.h"
    "${NEXT_PUBLIC_INCLUDE_ROOT}/mach_extra.h"
    "${NEXT_SYSROOT}/usr/include/mach/mach.h"
    "${NEXT_TOOLCHAIN}/bin/clang"
  COMMENT "Compiling the raw state-only legacy Mach startup diagnostic"
  VERBATIM)

add_custom_command(
  OUTPUT "${NEXT_LEGACY_MACH_STATE_DIAG_EXECUTABLE}"
    "${NEXT_LEGACY_MACH_STATE_DIAG_MAP}"
  COMMAND "${NEXT_LINKER}" -arch m68k -static
    -o "${NEXT_LEGACY_MACH_STATE_DIAG_EXECUTABLE}"
    -u libsys_s -alias _exit _os_exit
    "${NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_OBJECT}"
    "${NEXT_LEGACY_MACH_STATE_DIAG_OBJECT}"
    "${NEXT_COMPAT_ARCHIVE}"
    -seglinkedit -segprot __LINKEDIT rwx r
    -why_load -map "${NEXT_LEGACY_MACH_STATE_DIAG_MAP}"
    "${NEXT_COMPILER_RT}"
    "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
  DEPENDS "${NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_OBJECT}"
    "${NEXT_LEGACY_MACH_STATE_DIAG_STARTUP_REPORT}"
    "${NEXT_LEGACY_MACH_STATE_DIAG_OBJECT}"
    "${NEXT_COMPAT_ARCHIVE}"
    "${NEXT_COMPILER_RT}"
    "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
    "${NEXT_LINKER}"
  COMMENT "Linking the raw state-only legacy Mach diagnostic candidate"
  VERBATIM)

add_custom_target(nextstep-windowserver-legacy-mach-compat-guest-state-diagnostic
  DEPENDS "${NEXT_LEGACY_MACH_STATE_DIAG_EXECUTABLE}"
    "${NEXT_LEGACY_MACH_STATE_DIAG_MAP}")
add_dependencies(nextstep-windowserver-legacy-mach-compat-guest-state-diagnostic
  nextstep-windowserver-legacy-mach-compat)
