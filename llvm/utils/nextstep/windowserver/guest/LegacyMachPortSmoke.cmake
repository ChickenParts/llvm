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

add_custom_command(
  OUTPUT "${NEXT_LEGACY_MACH_SMOKE_OBJECT}"
  COMMAND "${CMAKE_COMMAND}" -E make_directory
    "${CMAKE_BINARY_DIR}/generated/legacy-mach"
  COMMAND "${NEXT_TOOLCHAIN}/bin/clang"
    --target=m68k-next-nextstep
    "--sysroot=${NEXT_SYSROOT}"
    -mcpu=M68020 -m68881 -std=gnu89 -fcommon -fno-builtin
    -fno-stack-protector -fno-pic -O0
    "-I${NEXT_ARCHIVAL_INCLUDE_DIR}"
    "-I${NEXT_LIBC_SOURCE_ROOT}/usr.include"
    "-I${NEXT_KERNEL_ROOT}"
    "-I${NEXT_SYSROOT}/usr/include/mach"
    -c "${NEXT_LEGACY_MACH_SMOKE_SOURCE}"
    -o "${NEXT_LEGACY_MACH_SMOKE_OBJECT}"
  DEPENDS "${NEXT_LEGACY_MACH_SMOKE_SOURCE}"
    "${NEXT_ARCHIVAL_INCLUDE_DIR}/mach.h"
    "${NEXT_LIBC_SOURCE_ROOT}/usr.include/stdio.h"
    "${NEXT_SYSROOT}/usr/include/mach/mach.h"
    "${NEXT_KERNEL_ROOT}/mach_extra.h"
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
