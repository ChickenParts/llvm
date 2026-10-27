# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Nine unmodified streams-21 members. Compile/archive evidence only.
option(NEXT_ENABLE_ORIGINAL_STREAMS_PROVIDERS "Build original streams C providers" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_STREAMS_PROVIDERS)
  return()
endif()
if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "Original streams providers require Ninja")
endif()
file(REAL_PATH "${CMAKE_BINARY_DIR}" streams_build)
if(NOT CMAKE_BINARY_DIR STREQUAL streams_build)
  message(FATAL_ERROR "Original streams build path must be canonical")
endif()
foreach(var NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_STREAMS_SOURCE_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN)
  if(NOT IS_DIRECTORY "${${var}}")
    continue()
  endif()
  file(REAL_PATH "${${var}}" ${var}_STREAMS_REAL)
  cmake_path(IS_PREFIX ${var}_STREAMS_REAL "${streams_build}" NORMALIZE input_contains_output)
  cmake_path(IS_PREFIX streams_build "${${var}_STREAMS_REAL}" NORMALIZE output_contains_input)
  if(input_contains_output OR output_contains_input)
    message(FATAL_ERROR "Original streams output overlaps ${var}")
  endif()
endforeach()
set(streams_dir "${streams_build}/streams-providers")
set(streams_archive "${streams_dir}/libnext-original-streams-providers.a")
set(streams_receipt "${streams_dir}/receipt.json")
set(streams_validator "${CMAKE_CURRENT_LIST_DIR}/validate-provider-outputs.rb")
set(streams_checker "${CMAKE_CURRENT_LIST_DIR}/check-streams-providers.rb")
set(streams_manifest "${CMAKE_CURRENT_LIST_DIR}/streams-provider-manifest.json")
set(streams_compile "${CMAKE_CURRENT_LIST_DIR}/compile-libm-provider.rb")
set(streams_archive_helper "${CMAKE_CURRENT_LIST_DIR}/archive-streams-providers.rb")
set(streams_ar "${NEXT_TOOLCHAIN_STREAMS_REAL}/bin/llvm-ar")
set(streams_nm "${NEXT_TOOLCHAIN_STREAMS_REAL}/bin/llvm-nm")
set(streams_names streams streams_internal indir_ops file_funcs ipc_funcs memory_funcs streams_doscan streams_doprnt globals)
set(streams_guard --root "${streams_build}" --directory "${streams_dir}" --path "${streams_archive}" --path "${streams_archive}.provenance.json" --path "${streams_receipt}")
set(streams_objects)
set(streams_sidecars)
foreach(name IN LISTS streams_names)
  set(object "${streams_dir}/${name}.o")
  list(APPEND streams_objects "${object}")
  list(APPEND streams_sidecars "${object}.provenance.json")
  list(APPEND streams_guard --path "${object}" --path "${object}.d" --path "${object}.provenance.json")
endforeach()
execute_process(COMMAND "${NEXT_RUBY}" "${streams_validator}" ${streams_guard}
  RESULT_VARIABLE status ERROR_VARIABLE error)
if(NOT status EQUAL 0)
  message(FATAL_ERROR "Original streams output validation: ${error}")
endif()
file(REMOVE "${streams_receipt}")
foreach(var NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_STREAMS_SOURCE_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN)
  if(NOT IS_DIRECTORY "${${var}}")
    message(FATAL_ERROR "Original streams require ${var}")
  endif()
endforeach()
file(REAL_PATH "${NEXT_CLANG}" streams_compiler_real)
file(REAL_PATH "${NEXT_TOOLCHAIN_STREAMS_REAL}/bin/clang" streams_selected_clang)
if(NOT streams_compiler_real STREQUAL streams_selected_clang)
  message(FATAL_ERROR "Original streams require NEXT_TOOLCHAIN clang")
endif()
if(NOT NEXT_OPTIMIZATION_LEVEL STREQUAL "1")
  message(FATAL_ERROR "Original streams providers are qualified only at O1")
endif()
set(streams_check --manifest "${streams_manifest}" --source-root "${NEXT_SOURCE_ROOT_STREAMS_REAL}" --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_STREAMS_REAL}" --streams-root "${NEXT_STREAMS_SOURCE_ROOT_STREAMS_REAL}" --sdk-root "${NEXT_SYSROOT_STREAMS_REAL}")
execute_process(COMMAND "${NEXT_RUBY}" "${streams_checker}" ${streams_check}
  RESULT_VARIABLE status ERROR_VARIABLE error)
if(NOT status EQUAL 0)
  message(FATAL_ERROR "Original streams input validation: ${error}")
endif()
file(READ "${streams_manifest}" streams_json)
string(JSON streams_count LENGTH "${streams_json}" inputs)
math(EXPR streams_last "${streams_count}-1")
set(streams_inputs)
foreach(i RANGE 0 ${streams_last})
  string(JSON root GET "${streams_json}" inputs ${i} root)
  string(JSON path GET "${streams_json}" inputs ${i} path)
  if(root STREQUAL "source")
    set(base "${NEXT_SOURCE_ROOT_STREAMS_REAL}")
  elseif(root STREQUAL "kernel")
    set(base "${NEXT_LIBC_MACH_KERNEL_ROOT_STREAMS_REAL}")
  elseif(root STREQUAL "streams")
    set(base "${NEXT_STREAMS_SOURCE_ROOT_STREAMS_REAL}")
  elseif(root STREQUAL "sdk")
    set(base "${NEXT_SYSROOT_STREAMS_REAL}")
  else()
    message(FATAL_ERROR "Invalid streams input root")
  endif()
  list(APPEND streams_inputs "${base}/${path}")
endforeach()
file(MAKE_DIRECTORY "${streams_dir}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${streams_manifest}" "${streams_checker}" ${streams_inputs})
add_custom_target(nextstep-original-streams-provider-inputs
  COMMAND "${NEXT_RUBY}" "${streams_validator}" ${streams_guard}
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${streams_receipt}"
  COMMAND "${NEXT_RUBY}" "${streams_checker}" ${streams_check} VERBATIM)
foreach(name IN LISTS streams_names)
  set(object "${streams_dir}/${name}.o")
  add_custom_command(OUTPUT "${object}" "${object}.provenance.json" BYPRODUCTS "${object}.d"
    COMMAND "${NEXT_RUBY}" "${streams_compile}" "${object}.provenance.json" "${object}" "${NEXT_CLANG}" --target=m68k-next-nextstep "--sysroot=${NEXT_SYSROOT_STREAMS_REAL}"
      "-I${NEXT_STREAMS_SOURCE_ROOT_STREAMS_REAL}" "-I${NEXT_SOURCE_ROOT_STREAMS_REAL}/libc-34.1/usr.include" "-I${NEXT_SOURCE_ROOT_STREAMS_REAL}/cc-31.1/include" "-I${NEXT_LIBC_MACH_KERNEL_ROOT_STREAMS_REAL}" "-I${NEXT_LIBC_MACH_KERNEL_ROOT_STREAMS_REAL}/kern"
      -DEXPORT_BOOLEAN -fnext-pointer-target-qualifier-compat -mcpu=M68040 -std=gnu89 -fcommon -fwritable-strings -fno-builtin -fno-stack-protector -fno-pic -fno-unwind-tables -fno-asynchronous-unwind-tables -msoft-float -O1 -MD -MF "${object}.d" -c "${NEXT_STREAMS_SOURCE_ROOT_STREAMS_REAL}/${name}.c" -o "${object}"
    DEPENDS nextstep-original-streams-provider-inputs ${streams_inputs} "${NEXT_CLANG}" "${NEXT_RUBY}" "${streams_compile}" "${streams_validator}" "${streams_checker}"
    DEPFILE "${object}.d" VERBATIM)
endforeach()
add_custom_command(OUTPUT "${streams_archive}" "${streams_archive}.provenance.json"
  COMMAND "${NEXT_RUBY}" "${streams_validator}" ${streams_guard}
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${streams_archive}"
  COMMAND "${NEXT_RUBY}" "${streams_archive_helper}" "${streams_archive}.provenance.json" "${streams_archive}" "${streams_ar}" ${streams_objects}
  DEPENDS ${streams_objects} ${streams_sidecars} "${streams_ar}" "${NEXT_RUBY}" "${streams_archive_helper}" "${streams_validator}" VERBATIM)
add_custom_target(nextstep-original-streams-providers
  COMMAND "${NEXT_RUBY}" "${streams_validator}" ${streams_guard}
  COMMAND "${NEXT_RUBY}" "${streams_checker}" ${streams_check} --build-root "${streams_build}" --compiler "${NEXT_CLANG}" --ar "${streams_ar}" --nm "${streams_nm}" --receipt "${streams_receipt}"
  DEPENDS "${streams_archive}" "${streams_archive}.provenance.json" "${streams_checker}" "${streams_nm}" "${streams_ar}" "${streams_validator}" "${NEXT_RUBY}" VERBATIM)
add_custom_target(nextstep-test-original-streams-providers
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-streams-providers.rb" "${streams_checker}" "${streams_manifest}" "${NEXT_SOURCE_ROOT_STREAMS_REAL}" "${NEXT_LIBC_MACH_KERNEL_ROOT_STREAMS_REAL}" "${NEXT_STREAMS_SOURCE_ROOT_STREAMS_REAL}" "${NEXT_SYSROOT_STREAMS_REAL}"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-streams-receipt.rb" "${streams_checker}" "${streams_manifest}" "${NEXT_SOURCE_ROOT_STREAMS_REAL}" "${NEXT_LIBC_MACH_KERNEL_ROOT_STREAMS_REAL}" "${NEXT_STREAMS_SOURCE_ROOT_STREAMS_REAL}" "${NEXT_SYSROOT_STREAMS_REAL}" "${streams_build}" "${NEXT_CLANG}" "${streams_ar}" "${streams_nm}"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-streams-config.rb" "${CMAKE_CURRENT_LIST_FILE}" "${NEXT_SOURCE_ROOT_STREAMS_REAL}" "${NEXT_LIBC_MACH_KERNEL_ROOT_STREAMS_REAL}" "${NEXT_STREAMS_SOURCE_ROOT_STREAMS_REAL}" "${NEXT_SYSROOT_STREAMS_REAL}" "${NEXT_TOOLCHAIN_STREAMS_REAL}" "${NEXT_CLANG}" "${CMAKE_COMMAND}" "${CMAKE_MAKE_PROGRAM}" "${streams_build}"
  DEPENDS nextstep-original-streams-providers VERBATIM)
