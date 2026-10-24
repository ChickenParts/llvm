# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Original libc/mach SFILES, kept separate from the sixteen C members.
if(NOT NEXT_LIBC_MACH_KERNEL_ROOT OR NOT NEXT_LIBC_MACH_RELEASE_DIR)
  return()
endif()
if(NOT IS_DIRECTORY "${NEXT_LIBC_MACH_RELEASE_DIR}")
  message(FATAL_ERROR "NEXT_LIBC_MACH_RELEASE_DIR must name matching release headers")
endif()
file(REAL_PATH "${NEXT_LIBC_MACH_RELEASE_DIR}" next_mach_trap_release)
cmake_path(IS_PREFIX next_output "${next_mach_trap_release}" NORMALIZE output_contains_trap_release)
cmake_path(IS_PREFIX next_mach_trap_release "${next_output}" NORMALIZE trap_release_contains_output)
if(output_contains_trap_release OR trap_release_contains_output)
  message(FATAL_ERROR "Mach trap build directory overlaps release header input")
endif()
set(NEXT_LIBC_MACH_MC "${NEXT_TOOLCHAIN}/bin/llvm-mc" CACHE FILEPATH
  "Native assembler for original Mach trap sources")
if(NOT EXISTS "${NEXT_LIBC_MACH_MC}" OR IS_DIRECTORY "${NEXT_LIBC_MACH_MC}")
  message(FATAL_ERROR "NEXT_LIBC_MACH_MC must name an existing llvm-mc")
endif()
file(REAL_PATH "${NEXT_LIBC_MACH_MC}" next_mach_mc_real)
cmake_path(IS_PREFIX next_output "${next_mach_mc_real}" NORMALIZE output_contains_mach_mc)
if(output_contains_mach_mc)
  message(FATAL_ERROR "Mach trap build directory overlaps assembler")
endif()
set(next_mach_trap_dir "${CMAKE_BINARY_DIR}/libc-mach-traps")
file(MAKE_DIRECTORY "${next_mach_trap_dir}")
set(next_mach_trap_pp "${next_mach_trap_dir}/mach_traps.pp.s")
set(next_mach_trap_obj "${next_mach_trap_dir}/mach_traps.o")
set(NEXT_MACH_TRAPS_ARCHIVE "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}/libnext-original-libc-mach-traps.a")
add_custom_command(OUTPUT "${next_mach_trap_pp}"
  COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep -E -x assembler-with-cpp
    -DASSEMBLER -fgnu-escaped-hash
    "-I${NEXT_SOURCE_ROOT}/libc-34.1/usr.include"
    "-I${NEXT_LIBC_MACH_KERNEL_ROOT}" "-I${NEXT_LIBC_MACH_RELEASE_DIR}"
    -MD -MF "${next_mach_trap_pp}.d"
    "${NEXT_SOURCE_ROOT}/libc-34.1/libc/mach/mach_traps.s"
    -o "${next_mach_trap_pp}"
  DEPENDS "${NEXT_SOURCE_ROOT}/libc-34.1/libc/mach/mach_traps.s" "${NEXT_CLANG}"
  DEPFILE "${next_mach_trap_pp}.d" VERBATIM)
add_custom_command(OUTPUT "${next_mach_trap_obj}"
  COMMAND "${NEXT_LIBC_MACH_MC}" -triple=m68k-next-nextstep -mcpu=M68040
    -m68k-register-prefix-optional -filetype=obj
    "${next_mach_trap_pp}" -o "${next_mach_trap_obj}"
  DEPENDS "${next_mach_trap_pp}" "${NEXT_LIBC_MACH_MC}" VERBATIM)
add_custom_command(OUTPUT "${NEXT_MACH_TRAPS_ARCHIVE}"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}"
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${NEXT_MACH_TRAPS_ARCHIVE}"
  COMMAND "${NEXT_TOOLCHAIN}/bin/llvm-ar" rcs "${NEXT_MACH_TRAPS_ARCHIVE}"
    "${next_mach_trap_obj}"
  DEPENDS "${next_mach_trap_obj}" "${NEXT_TOOLCHAIN}/bin/llvm-ar" VERBATIM)
add_custom_target(next_original_libc_mach_traps DEPENDS "${NEXT_MACH_TRAPS_ARCHIVE}")
add_custom_target(nextstep-original-libc-mach-traps DEPENDS next_original_libc_mach_traps)
