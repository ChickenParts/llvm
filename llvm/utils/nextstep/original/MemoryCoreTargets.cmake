# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# A bounded original assembly prerequisite, not a replacement libc archive.
option(NEXT_LIBC_BUILD_MEMORY_CORE
  "Build original STD memory/string and non-signal jump primitives" OFF)
if(NOT NEXT_LIBC_BUILD_MEMORY_CORE)
  return()
endif()
set(next_memory_dir "${CMAKE_BINARY_DIR}/libc-memory-core")
file(MAKE_DIRECTORY "${next_memory_dir}")
set(next_memory_objects)
foreach(relative gen/bcopy gen/bzero gen/strncpy gen/_setjmp ansi/memmove)
  get_filename_component(name "${relative}" NAME)
  set(source "${NEXT_SOURCE_ROOT}/libc-34.1/libc/next/${relative}.s")
  set(pp "${next_memory_dir}/${name}.pp.s")
  set(object "${next_memory_dir}/${name}.o")
  # cc-31.1/cc/gcc.c's .s recipe supplies __GNU__. This selects cframe.h's
  # original ## macros, rather than its non-GNU comment-concatenation branch.
  add_custom_command(OUTPUT "${pp}"
    COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep
      -E -x assembler-with-cpp -DASSEMBLER -D__GNU__=1 -fgnu-escaped-hash
      "-I${NEXT_SOURCE_ROOT}/libc-34.1/usr.include"
      "-I${NEXT_SOURCE_ROOT}/libc-34.1/libc/next"
      -MD -MF "${pp}.d" "${source}" -o "${pp}"
    DEPENDS "${source}" "${NEXT_CLANG}" DEPFILE "${pp}.d" VERBATIM)
  add_custom_command(OUTPUT "${object}"
    COMMAND "${NEXT_CSU_MC}" -triple=m68k-next-nextstep -mcpu=M68040
      -m68k-register-prefix-optional -filetype=obj "${pp}" -o "${object}"
    DEPENDS "${pp}" "${NEXT_CSU_MC}" VERBATIM)
  list(APPEND next_memory_objects "${object}")
endforeach()
set(NEXT_MEMORY_CORE_ARCHIVE
  "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}/libnext-original-libc-memory-core.a")
add_custom_command(OUTPUT "${NEXT_MEMORY_CORE_ARCHIVE}"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}"
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${NEXT_MEMORY_CORE_ARCHIVE}"
  COMMAND "${NEXT_TOOLCHAIN}/bin/llvm-ar" rcs "${NEXT_MEMORY_CORE_ARCHIVE}"
    ${next_memory_objects}
  DEPENDS ${next_memory_objects} "${NEXT_TOOLCHAIN}/bin/llvm-ar" VERBATIM)
add_custom_target(nextstep-original-libc-memory-core
  DEPENDS "${NEXT_MEMORY_CORE_ARCHIVE}")
