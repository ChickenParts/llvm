# Build the unchanged original FPSP converter as a target executable. Its
# output must later be executed on an owned M68040 guest; it is not a host tool.
set(NEXT_KERNEL_LIBC_HEADERS "" CACHE PATH "Original libc headers for kernel generators")
set(NEXT_KERNEL_FPSP_DIR "" CACHE PATH "Verified original FPSP converter execution root")
set(NEXT_KERNEL_ASM_FLAGS "" CACHE STRING "Explicit additional compiler flags for kernel assembly")

if(NEXT_KERNEL_FPSP_DIR AND NOT NEXT_KERNEL_LIBC_HEADERS)
  message(FATAL_ERROR
    "NEXT_KERNEL_FPSP_DIR requires NEXT_KERNEL_LIBC_HEADERS so the current converter can be built")
endif()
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
  "${fpsp_manifest_helper}" "${fpsp_source}/Makefile" "${fpsp_manifest}")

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

if(NOT NEXT_KERNEL_FPSP_DIR)
  return()
endif()
if(NOT IS_DIRECTORY "${NEXT_KERNEL_FPSP_DIR}" OR IS_SYMLINK "${NEXT_KERNEL_FPSP_DIR}")
  message(FATAL_ERROR "NEXT_KERNEL_FPSP_DIR must be a real execution-root directory")
endif()
cmake_path(ABSOLUTE_PATH NEXT_KERNEL_FPSP_DIR
  BASE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}" NORMALIZE
  OUTPUT_VARIABLE fpsp_execution_path)
file(REAL_PATH "${fpsp_execution_path}" fpsp_execution_real_path)
if(NOT fpsp_execution_path STREQUAL fpsp_execution_real_path)
  message(FATAL_ERROR "NEXT_KERNEL_FPSP_DIR must not contain symlink path components")
endif()
set(NEXT_KERNEL_FPSP_DIR "${fpsp_execution_real_path}")
foreach(required_path
    "${NEXT_KERNEL_FPSP_DIR}/RESULT.json"
    "${NEXT_KERNEL_FPSP_DIR}/guest-output")
  if(NOT EXISTS "${required_path}")
    message(FATAL_ERROR "NEXT_KERNEL_FPSP_DIR is missing ${required_path}")
  endif()
endforeach()
cmake_path(IS_PREFIX NEXT_KERNEL_FPSP_DIR "${output_root}" NORMALIZE fpsp_execution_contains_output)
cmake_path(IS_PREFIX output_root "${NEXT_KERNEL_FPSP_DIR}" NORMALIZE output_contains_fpsp_execution)
if(fpsp_execution_contains_output OR output_contains_fpsp_execution)
  message(FATAL_ERROR "Build output overlaps read-only FPSP execution inputs")
endif()

set(fpsp_output_verifier "${CMAKE_CURRENT_LIST_DIR}/../generated-fpsp.rb")
set(fpsp_guest_root "${NEXT_KERNEL_FPSP_DIR}/guest-output")
set(fpsp_result "${NEXT_KERNEL_FPSP_DIR}/RESULT.json")
file(READ "${fpsp_manifest}" fpsp_manifest_json)
string(JSON fpsp_manifest_format ERROR_VARIABLE fpsp_json_error
  GET "${fpsp_manifest_json}" format)
if(NOT fpsp_json_error STREQUAL "NOTFOUND" OR
   NOT fpsp_manifest_format STREQUAL "next-original-fpsp-source-v1")
  message(FATAL_ERROR "Invalid pinned original FPSP source manifest")
endif()
string(JSON fpsp_sa_count ERROR_VARIABLE fpsp_json_error
  LENGTH "${fpsp_manifest_json}" sa)
if(NOT fpsp_json_error STREQUAL "NOTFOUND" OR NOT fpsp_sa_count EQUAL 36)
  message(FATAL_ERROR "Pinned FPSP source manifest must select 36 assembly streams")
endif()

set(fpsp_output_names fpsp.h)
set(fpsp_source_names Makefile conv.c fpsp.sa)
math(EXPR fpsp_sa_last "${fpsp_sa_count} - 1")
foreach(index RANGE 0 ${fpsp_sa_last})
  string(JSON sa_name ERROR_VARIABLE fpsp_json_error
    GET "${fpsp_manifest_json}" sa ${index})
  if(NOT fpsp_json_error STREQUAL "NOTFOUND" OR
     NOT sa_name MATCHES "^[A-Za-z0-9_]+\\.sa$")
    message(FATAL_ERROR "Unsafe entry in pinned FPSP SA stream order")
  endif()
  if(sa_name STREQUAL "fpsp.sa")
    message(FATAL_ERROR "fpsp.sa is the converter header input, not an object stream")
  endif()
  list(FIND fpsp_source_names "${sa_name}" duplicate_sa_index)
  if(NOT duplicate_sa_index EQUAL -1)
    message(FATAL_ERROR "Duplicate entry in pinned FPSP SA stream order: ${sa_name}")
  endif()
  list(APPEND fpsp_source_names "${sa_name}")
  string(REGEX REPLACE "\\.sa$" ".s" output_name "${sa_name}")
  list(APPEND fpsp_output_names "${output_name}")
endforeach()

set(fpsp_copy_outputs)
set(fpsp_execution_dependencies
  "${fpsp_output_verifier}" "${fpsp_manifest}" "${fpsp_result}"
  "${fpsp_guest_root}/conv" "${fpsp_guest_root}/status.log")
foreach(source_name IN LISTS fpsp_source_names)
  list(APPEND fpsp_execution_dependencies "${fpsp_guest_root}/${source_name}")
endforeach()
foreach(output_name IN LISTS fpsp_output_names)
  list(APPEND fpsp_copy_outputs "fpsp/generated/${output_name}")
  list(APPEND fpsp_execution_dependencies
    "${fpsp_guest_root}/first/${output_name}"
    "${fpsp_guest_root}/repeat/${output_name}")
endforeach()
foreach(input_file IN LISTS fpsp_execution_dependencies)
  if(NOT EXISTS "${input_file}" OR IS_DIRECTORY "${input_file}")
    message(FATAL_ERROR "Missing required original FPSP execution input: ${input_file}")
  endif()
endforeach()

add_custom_target(kernel-fpsp-identity
  COMMAND "${RUBY}" "${fpsp_output_verifier}" "${fpsp_manifest}"
    "${NEXT_KERNEL_FPSP_DIR}" "${CMAKE_BINARY_DIR}/fpsp/conv.m68k"
  DEPENDS ${fpsp_execution_dependencies} "${clang}" "${CMAKE_BINARY_DIR}/fpsp/conv.m68k"
  VERBATIM)
add_dependencies(kernel-fpsp-identity kernel-fpsp-source-identity fpsp-converter-target)

# This target always rechecks the receipt and restores any modified copied
# stream before a preprocessing or assembly consumer can run. The verifier
# writes only to this dedicated build-output directory.
add_custom_target(kernel-fpsp-inputs
  COMMAND "${RUBY}" "${fpsp_output_verifier}" "${fpsp_manifest}"
    "${NEXT_KERNEL_FPSP_DIR}" "${CMAKE_BINARY_DIR}/fpsp/conv.m68k"
    "${CMAKE_BINARY_DIR}/fpsp/generated"
  BYPRODUCTS ${fpsp_copy_outputs}
  DEPENDS ${fpsp_execution_dependencies} "${clang}" "${CMAKE_BINARY_DIR}/fpsp/conv.m68k"
  VERBATIM)
add_dependencies(kernel-fpsp-inputs kernel-fpsp-identity)

file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/fpsp/preprocessed" "${CMAKE_BINARY_DIR}/fpsp/objects")
separate_arguments(fpsp_asm_flags NATIVE_COMMAND "${NEXT_KERNEL_ASM_FLAGS}")
set(fpsp_preprocessed)
set(fpsp_objects)
foreach(output_name IN LISTS fpsp_output_names)
  if(output_name STREQUAL "fpsp.h")
    continue()
  endif()
  get_filename_component(stream_name "${output_name}" NAME_WE)
  set(preprocessed "fpsp/preprocessed/${stream_name}.i")
  add_custom_command(OUTPUT "${preprocessed}"
    COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040
      -E -x assembler-with-cpp -nostdinc -DNeXT -g ${fpsp_asm_flags}
      -MD -MF "fpsp/preprocessed/${stream_name}.d"
      "fpsp/generated/${output_name}" -o "${preprocessed}"
    DEPENDS "fpsp/generated/${output_name}" fpsp/generated/fpsp.h "${clang}"
      kernel-fpsp-inputs
    DEPFILE "fpsp/preprocessed/${stream_name}.d" VERBATIM)
  list(APPEND fpsp_preprocessed "${preprocessed}")
  set(object "fpsp/objects/${stream_name}.o")
  add_custom_command(OUTPUT "${object}"
    COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040
      -x assembler ${fpsp_asm_flags} -c "${preprocessed}" -o "${object}"
    DEPENDS "${preprocessed}" "${clang}" VERBATIM)
  list(APPEND fpsp_objects "${object}")
endforeach()

add_custom_target(kernel-fpsp-preprocess DEPENDS ${fpsp_preprocessed})
add_dependencies(kernel-fpsp-preprocess kernel-fpsp-inputs)
add_custom_target(kernel-fpsp-objects DEPENDS ${fpsp_objects})
add_dependencies(kernel-fpsp-objects kernel-fpsp-preprocess kernel-fpsp-inputs)

# Match the original Makefile's `ld -r ${TRANS} -o fpsp.o` with the established
# M68k NeXTSTEP ld64.lld argument form and the manifest's original stream order.
add_custom_command(OUTPUT fpsp/fpsp.o
  COMMAND "${NEXT_TOOLCHAIN_ROOT}/bin/ld64.lld" -arch m68k -r -o fpsp/fpsp.o
    ${fpsp_objects}
  DEPENDS ${fpsp_objects} "${NEXT_TOOLCHAIN_ROOT}/bin/ld64.lld"
    kernel-fpsp-objects kernel-fpsp-inputs
  VERBATIM)
add_custom_target(kernel-fpsp-relocatable DEPENDS fpsp/fpsp.o)
add_dependencies(kernel-fpsp-relocatable kernel-fpsp-objects kernel-fpsp-inputs)
