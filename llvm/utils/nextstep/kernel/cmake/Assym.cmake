# The original recipe executes genassym for the target ABI; never run it here.
set(NEXT_KERNEL_LIBC_HEADERS "" CACHE PATH "Original libc headers for the kernel offset generator")
if(NOT NEXT_KERNEL_RELEASE_DIR OR NOT NEXT_KERNEL_LIBC_HEADERS)
  return()
endif()
if(NOT IS_DIRECTORY "${NEXT_KERNEL_LIBC_HEADERS}" OR NOT EXISTS "${NEXT_KERNEL_LIBC_HEADERS}/stdio.h")
  message(FATAL_ERROR "NEXT_KERNEL_LIBC_HEADERS must contain original stdio.h")
endif()
file(REAL_PATH "${NEXT_KERNEL_LIBC_HEADERS}" NEXT_KERNEL_LIBC_HEADERS)
cmake_path(IS_PREFIX NEXT_KERNEL_LIBC_HEADERS "${output_root}" NORMALIZE assym_headers_contain_output)
cmake_path(IS_PREFIX output_root "${NEXT_KERNEL_LIBC_HEADERS}" NORMALIZE output_contains_assym_headers)
if(assym_headers_contain_output OR output_contains_assym_headers)
  message(FATAL_ERROR "Build output overlaps original genassym libc headers")
endif()
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/assym")
add_custom_command(OUTPUT assym/genassym.o
  BYPRODUCTS assym/genassym.d
  COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040 -std=gnu89 -O0
    -fcommon -fwritable-strings -fno-builtin -fno-stack-protector
    -fno-pic -fno-unwind-tables -fno-asynchronous-unwind-tables -msoft-float
    -nostdinc "-isystem${resource_dir}/include" "-I${NEXT_KERNEL_RELEASE_DIR}"
    "-I${NEXT_MACH_ROOT}" "-I${CMAKE_BINARY_DIR}/layout/RELEASE"
    "-idirafter${NEXT_KERNEL_LIBC_HEADERS}" -DKERNEL ${release_defines} ${kernel_extra_flags}
    -MD -MF assym/genassym.d -c "${NEXT_MACH_ROOT}/next/genassym.c" -o assym/genassym.o
  DEPENDS "${NEXT_MACH_ROOT}/next/genassym.c" "${clang}" "${NEXT_KERNEL_RELEASE_RECEIPT}"
    kernel-source-identity kernel-release-identity
  DEPFILE assym/genassym.d VERBATIM)
add_custom_target(kernel-genassym-object DEPENDS assym/genassym.o)
add_custom_command(OUTPUT assym/genassym.m68k
  COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040
    "--sysroot=${NEXT_SYSROOT}" "-fuse-ld=${NEXT_TOOLCHAIN_ROOT}/bin/ld64.lld"
    assym/genassym.o -o assym/genassym.m68k
  DEPENDS assym/genassym.o "${clang}" "${NEXT_TOOLCHAIN_ROOT}/bin/ld64.lld"
    "${NEXT_SYSROOT}/usr/lib/crt0.o" "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
  VERBATIM)
add_custom_target(kernel-genassym-target DEPENDS assym/genassym.m68k)

set(NEXT_KERNEL_ASSYM_DIR "" CACHE PATH "Verified target-executed original genassym outputs")
if(NOT NEXT_KERNEL_ASSYM_DIR)
  return()
endif()
file(REAL_PATH "${NEXT_KERNEL_ASSYM_DIR}" NEXT_KERNEL_ASSYM_DIR)
cmake_path(IS_PREFIX NEXT_KERNEL_ASSYM_DIR "${output_root}" NORMALIZE assym_contains_output)
cmake_path(IS_PREFIX output_root "${NEXT_KERNEL_ASSYM_DIR}" NORMALIZE output_contains_assym)
if(assym_contains_output OR output_contains_assym)
  message(FATAL_ERROR "Build output overlaps read-only assym inputs")
endif()
if(NOT EXISTS "${NEXT_KERNEL_ASSYM_DIR}/receipt.json")
  message(FATAL_ERROR "Original assym receipt.json is required")
endif()
set(assym_verifier "${CMAKE_CURRENT_LIST_DIR}/../generated-assym.rb")
add_custom_target(kernel-assym-identity
  COMMAND "${RUBY}" "${assym_verifier}" "${NEXT_MACH_ROOT}" "${NEXT_KERNEL_ASSYM_DIR}"
    "${CMAKE_BINARY_DIR}/assym/genassym.m68k" "${CMAKE_BINARY_DIR}/assym/genassym.d"
    "${NEXT_KERNEL_RELEASE_RECEIPT}"
  VERBATIM)
add_dependencies(kernel-assym-identity kernel-genassym-target)
add_custom_command(OUTPUT assym/assym.s
  COMMAND "${RUBY}" "${assym_verifier}" "${NEXT_MACH_ROOT}" "${NEXT_KERNEL_ASSYM_DIR}"
    "${CMAKE_BINARY_DIR}/assym/genassym.m68k" "${CMAKE_BINARY_DIR}/assym/genassym.d"
    "${NEXT_KERNEL_RELEASE_RECEIPT}"
    "${CMAKE_BINARY_DIR}/assym/assym.s"
  DEPENDS kernel-assym-identity "${assym_verifier}" "${NEXT_KERNEL_ASSYM_DIR}/receipt.json"
    "${NEXT_KERNEL_ASSYM_DIR}/assym.s" "${NEXT_KERNEL_ASSYM_DIR}/assym-repeat.s"
  VERBATIM)
# Exact original cat recipe: assym.s + next/locore.s + next/scb.s.
add_custom_command(OUTPUT assym/locore.c
  COMMAND "${RUBY}" -e "File.binwrite(ARGV.shift, ARGV.map { |p| File.binread(p) }.join)"
    "${CMAKE_BINARY_DIR}/assym/locore.c" "${CMAKE_BINARY_DIR}/assym/assym.s"
    "${NEXT_MACH_ROOT}/next/locore.s" "${NEXT_MACH_ROOT}/next/scb.s"
  DEPENDS assym/assym.s "${NEXT_MACH_ROOT}/next/locore.s" "${NEXT_MACH_ROOT}/next/scb.s"
  VERBATIM)
add_custom_target(kernel-locore-input DEPENDS assym/locore.c)
add_custom_command(OUTPUT assym/locore.i
  # The original .c suffix holds concatenated assembly. Select Clang's assembly
  # preprocessor so punctuation concatenation retains assembly semantics.
  COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040 -E -x assembler-with-cpp
    -nostdinc "-isystem${resource_dir}/include" "-I${NEXT_KERNEL_RELEASE_DIR}"
    "-I${NEXT_MACH_ROOT}" "-I${NEXT_MACH_ROOT}/next" "-I${CMAKE_BINARY_DIR}/layout/RELEASE"
    -DLOCORE -DKERNEL -DASSEMBLER ${release_defines} ${kernel_asm_flags}
    -MD -MF assym/locore.d assym/locore.c -o assym/locore.i
  DEPENDS assym/locore.c "${clang}" kernel-assym-identity
  DEPFILE assym/locore.d VERBATIM)
add_custom_target(kernel-locore-preprocess DEPENDS assym/locore.i)
add_custom_command(OUTPUT assym/locore.o
  COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040 -x assembler
    ${kernel_asm_flags} -c assym/locore.i -o assym/locore.o
  DEPENDS assym/locore.i "${clang}" VERBATIM)
add_custom_target(kernel-locore-object DEPENDS assym/locore.o)
