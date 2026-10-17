# Build only the unchanged original FPSP converter as a target executable.
# Its output must later be executed on an owned M68040 guest; it is not a host tool.
set(NEXT_KERNEL_LIBC_HEADERS "" CACHE PATH "Original libc headers for kernel generators")

if(NOT NEXT_KERNEL_LIBC_HEADERS)
  return()
endif()
if(NOT IS_DIRECTORY "${NEXT_KERNEL_LIBC_HEADERS}" OR
   NOT EXISTS "${NEXT_KERNEL_LIBC_HEADERS}/stdio.h" OR
   NOT EXISTS "${NEXT_KERNEL_LIBC_HEADERS}/ctype.h")
  message(FATAL_ERROR "NEXT_KERNEL_LIBC_HEADERS must contain original stdio.h and ctype.h")
endif()
file(REAL_PATH "${NEXT_KERNEL_LIBC_HEADERS}" NEXT_KERNEL_LIBC_HEADERS)
cmake_path(IS_PREFIX NEXT_KERNEL_LIBC_HEADERS "${output_root}" NORMALIZE fpsp_headers_contain_output)
cmake_path(IS_PREFIX output_root "${NEXT_KERNEL_LIBC_HEADERS}" NORMALIZE output_contains_fpsp_headers)
if(fpsp_headers_contain_output OR output_contains_fpsp_headers)
  message(FATAL_ERROR "Build output overlaps original FPSP libc headers")
endif()

set(fpsp_source "${NEXT_MACH_ROOT}/fpsp")
if(NOT IS_DIRECTORY "${fpsp_source}")
  message(FATAL_ERROR "Original FPSP source directory is missing: ${fpsp_source}")
endif()
file(REAL_PATH "${fpsp_source}" fpsp_source)
cmake_path(IS_PREFIX fpsp_source "${output_root}" NORMALIZE fpsp_source_contains_output)
cmake_path(IS_PREFIX output_root "${fpsp_source}" NORMALIZE output_contains_fpsp_source)
if(fpsp_source_contains_output OR output_contains_fpsp_source)
  message(FATAL_ERROR "Build output overlaps original FPSP sources")
endif()

foreach(runtime_file
    "${NEXT_SYSROOT}/usr/lib/crt0.o"
    "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
    "${NEXT_TOOLCHAIN_ROOT}/bin/ld64.lld")
  if(NOT EXISTS "${runtime_file}" OR IS_DIRECTORY "${runtime_file}")
    message(FATAL_ERROR "Required retained NeXT runtime or linker is missing: ${runtime_file}")
  endif()
endforeach()

if(NOT DEFINED resource_dir OR NOT IS_DIRECTORY "${resource_dir}/include")
  execute_process(COMMAND "${clang}" -print-resource-dir
    OUTPUT_VARIABLE resource_dir OUTPUT_STRIP_TRAILING_WHITESPACE
    RESULT_VARIABLE fpsp_resource_status)
  if(NOT fpsp_resource_status EQUAL 0 OR NOT IS_DIRECTORY "${resource_dir}/include")
    message(FATAL_ERROR "Compiler resource headers are unavailable for FPSP")
  endif()
endif()

set(fpsp_manifest_helper "${CMAKE_CURRENT_LIST_DIR}/../fpsp-manifest.rb")
set(fpsp_manifest "${CMAKE_BINARY_DIR}/fpsp/source-manifest.json")
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/fpsp")
if(EXISTS "${fpsp_manifest}")
  set(fpsp_manifest_mode --verify)
else()
  set(fpsp_manifest_mode --output)
endif()
execute_process(COMMAND "${RUBY}" "${fpsp_manifest_helper}" "${fpsp_source}"
  "${fpsp_manifest_mode}" "${fpsp_manifest}"
  RESULT_VARIABLE fpsp_manifest_status)
if(NOT fpsp_manifest_status EQUAL 0)
  message(FATAL_ERROR "Original FPSP source identity failed")
endif()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${fpsp_manifest_helper}" "${fpsp_source}/Makefile")

add_custom_target(kernel-fpsp-source-identity
  COMMAND "${RUBY}" "${fpsp_manifest_helper}" "${fpsp_source}"
    --verify "${fpsp_manifest}"
  VERBATIM)
add_dependencies(kernel-fpsp-source-identity kernel-source-identity)

# Match the archived converter's NeXT userspace ABI while keeping its original
# gets() and other legacy C semantics visible to the compiler. The executable
# is linked against the retained SDK runtime and must be run on the guest.
add_custom_command(OUTPUT fpsp/conv.o
  COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040
    "--sysroot=${NEXT_SYSROOT}" -std=gnu89 -g -O0 -fno-builtin -nostdinc
    "-isystem${resource_dir}/include" "-idirafter${NEXT_KERNEL_LIBC_HEADERS}"
    -MD -MF fpsp/conv.d -c "${fpsp_source}/conv.c" -o fpsp/conv.o
  DEPENDS "${fpsp_source}/conv.c" "${clang}" kernel-fpsp-source-identity
  DEPFILE fpsp/conv.d VERBATIM)
add_custom_target(fpsp-converter-object DEPENDS fpsp/conv.o)
add_dependencies(fpsp-converter-object kernel-fpsp-source-identity)

add_custom_command(OUTPUT fpsp/conv.m68k
  COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040
    "--sysroot=${NEXT_SYSROOT}" "-fuse-ld=${NEXT_TOOLCHAIN_ROOT}/bin/ld64.lld"
    fpsp/conv.o -o fpsp/conv.m68k
  DEPENDS fpsp/conv.o "${clang}" "${NEXT_TOOLCHAIN_ROOT}/bin/ld64.lld"
    "${NEXT_SYSROOT}/usr/lib/crt0.o" "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
  VERBATIM)
add_custom_target(fpsp-converter-target DEPENDS fpsp/conv.m68k)
add_dependencies(fpsp-converter-target kernel-fpsp-source-identity)
