# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Native CPP half of the original libc usr.include MIG recipes.
set(NEXT_LIBC_MACH_KERNEL_ROOT "" CACHE PATH "Matching original mk source headers")
if(NOT NEXT_LIBC_MACH_KERNEL_ROOT)
  return()
endif()
if(NOT IS_DIRECTORY "${NEXT_LIBC_MACH_KERNEL_ROOT}")
  message(FATAL_ERROR "NEXT_LIBC_MACH_KERNEL_ROOT must name original mk headers")
endif()
file(REAL_PATH "${NEXT_LIBC_MACH_KERNEL_ROOT}" NEXT_LIBC_MACH_KERNEL_ROOT)
cmake_path(IS_PREFIX next_output "${NEXT_LIBC_MACH_KERNEL_ROOT}" NORMALIZE output_contains_mach_kernel)
cmake_path(IS_PREFIX NEXT_LIBC_MACH_KERNEL_ROOT "${next_output}" NORMALIZE mach_kernel_contains_output)
if(output_contains_mach_kernel OR mach_kernel_contains_output)
  message(FATAL_ERROR "MIG input build directory overlaps original mk headers")
endif()
set(next_mig_input_dir "${CMAKE_BINARY_DIR}/libc-mach-mig-inputs")
file(MAKE_DIRECTORY "${next_mig_input_dir}")
set(next_mig_input_outputs)
foreach(interface mach exc mach_host servers/bootstrap servers/netname)
  get_filename_component(name "${interface}" NAME)
  set(definition "${NEXT_SOURCE_ROOT}/libc-34.1/usr.include/${interface}.defs")
  set(output "${next_mig_input_dir}/${name}.i")
  add_custom_command(OUTPUT "${output}"
    COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep -E -x c -nostdinc
      "-I${NEXT_SOURCE_ROOT}/libc-34.1/usr.include"
      "-I${NEXT_LIBC_MACH_KERNEL_ROOT}" "-I${NEXT_LIBC_MACH_KERNEL_ROOT}/kern"
      -MD -MF "${output}.d" "${definition}" -o "${output}"
    DEPENDS "${definition}" "${NEXT_CLANG}"
      "${NEXT_SOURCE_ROOT}/libc-34.1/usr.include/Makefile"
    DEPFILE "${output}.d" VERBATIM)
  list(APPEND next_mig_input_outputs "${output}")
endforeach()
add_custom_target(nextstep-original-libc-mach-mig-inputs
  DEPENDS ${next_mig_input_outputs})
