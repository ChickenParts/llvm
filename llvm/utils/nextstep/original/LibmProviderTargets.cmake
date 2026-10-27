# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Bounded original C providers; this is not the historical versioned library.
option(NEXT_ENABLE_ORIGINAL_LIBM_PROVIDERS "Build original libm C providers" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_LIBM_PROVIDERS)
  return()
endif()
# Invalidate an earlier receipt even if later input validation fails. Check
# existing roots for overlap first and validate the receipt path separately,
# without parsing the possibly malformed manifest.
file(REAL_PATH "${CMAKE_BINARY_DIR}" next_libm_build)
if(NOT CMAKE_BINARY_DIR STREQUAL next_libm_build)
  message(FATAL_ERROR "Original libm build path must be canonical")
endif()
foreach(input NEXT_SOURCE_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN)
  if(IS_DIRECTORY "${${input}}")
    file(REAL_PATH "${${input}}" next_libm_existing_input)
    cmake_path(IS_PREFIX next_libm_existing_input "${next_libm_build}" NORMALIZE contains_build)
    cmake_path(IS_PREFIX next_libm_build "${next_libm_existing_input}" NORMALIZE contains_input)
    if(contains_build OR contains_input)
      message(FATAL_ERROR "Original libm build overlaps ${input}")
    endif()
  endif()
endforeach()
set(dir "${next_libm_build}/libm-providers")
set(archive "${dir}/libnext-original-libm-providers.a")
set(receipt "${dir}/receipt.json")
set(next_libm_validator "${CMAKE_CURRENT_LIST_DIR}/validate-provider-outputs.rb")
execute_process(COMMAND "${NEXT_RUBY}" "${next_libm_validator}"
    --root "${next_libm_build}" --directory "${dir}" --path "${receipt}"
  RESULT_VARIABLE status OUTPUT_VARIABLE output ERROR_VARIABLE error)
if(NOT status EQUAL 0)
  message(FATAL_ERROR "Original libm receipt output check failed: ${output}${error}")
endif()
file(REMOVE "${receipt}")
if(NOT TARGET next_original_common_policy)
  message(FATAL_ERROR "Original libm providers require next_original_common_policy")
endif()
foreach(variable NEXT_SOURCE_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN)
  if(NOT IS_DIRECTORY "${${variable}}")
    message(FATAL_ERROR "Original libm providers require ${variable}")
  endif()
  file(REAL_PATH "${${variable}}" ${variable})
endforeach()
set(next_libm_manifest "${CMAKE_CURRENT_LIST_DIR}/libm-provider-manifest.json")
set(next_libm_checker "${CMAKE_CURRENT_LIST_DIR}/check-libm-providers.rb")
set(next_libm_compile "${CMAKE_CURRENT_LIST_DIR}/compile-libm-provider.rb")
set(next_libm_test "${CMAKE_CURRENT_LIST_DIR}/test-libm-providers.rb")
set(next_libm_ar "${NEXT_TOOLCHAIN}/bin/llvm-ar")
set(next_libm_nm "${NEXT_TOOLCHAIN}/bin/llvm-nm")
set(next_libm_resource_arg)
if(NEXT_RUNTIME_RESOURCE_DIR_FLAG)
  list(APPEND next_libm_resource_arg --resource-flag "${NEXT_RUNTIME_RESOURCE_DIR_FLAG}")
endif()
set(next_libm_check --source-root "${NEXT_SOURCE_ROOT}" --sdk "${NEXT_SYSROOT}" --manifest "${next_libm_manifest}")
file(READ "${next_libm_manifest}" manifest)
string(JSON count LENGTH "${manifest}" files)
math(EXPR last "${count} - 1")
set(inputs)
foreach(index RANGE 0 ${last})
  string(JSON root GET "${manifest}" files ${index} root)
  string(JSON path GET "${manifest}" files ${index} path)
  if(root STREQUAL "source")
    list(APPEND inputs "${NEXT_SOURCE_ROOT}/${path}")
  elseif(root STREQUAL "sdk")
    list(APPEND inputs "${NEXT_SYSROOT}/${path}")
  else()
    message(FATAL_ERROR "Unknown libm input root: ${root}")
  endif()
endforeach()
set(objects)
set(guard --root "${next_libm_build}" --directory "${dir}" --path "${archive}" --path "${receipt}")
foreach(index RANGE 0 29)
  string(JSON name GET "${manifest}" sources ${index} name)
  list(APPEND objects "${dir}/${name}.o")
  list(APPEND next_libm_sidecars "${dir}/${name}.o.d" "${dir}/${name}.o.provenance.json")
  list(APPEND guard --path "${dir}/${name}.o" --path "${dir}/${name}.o.d" --path "${dir}/${name}.o.provenance.json")
endforeach()
execute_process(COMMAND "${NEXT_RUBY}" "${next_libm_validator}" ${guard}
  RESULT_VARIABLE status OUTPUT_VARIABLE output ERROR_VARIABLE error)
if(NOT status EQUAL 0)
  message(FATAL_ERROR "Original libm output check failed: ${output}${error}")
endif()
if(NOT NEXT_OPTIMIZATION_LEVEL STREQUAL "0")
  message(FATAL_ERROR "Original libm providers are qualified only at O0")
endif()
execute_process(COMMAND "${NEXT_RUBY}" "${next_libm_checker}" ${next_libm_check}
  RESULT_VARIABLE status OUTPUT_VARIABLE output ERROR_VARIABLE error)
if(NOT status EQUAL 0)
  message(FATAL_ERROR "Original libm identity check failed: ${output}${error}")
endif()
file(MAKE_DIRECTORY "${dir}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_LIST_FILE}" "${next_libm_manifest}" "${next_libm_checker}" ${inputs})
add_custom_target(nextstep-original-libm-provider-inputs
  COMMAND "${NEXT_RUBY}" "${next_libm_validator}" ${guard}
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${receipt}"
  COMMAND "${NEXT_RUBY}" "${next_libm_checker}" ${next_libm_check} VERBATIM)
foreach(index RANGE 0 29)
  string(JSON name GET "${manifest}" sources ${index} name)
  string(JSON path GET "${manifest}" sources ${index} path)
  set(object "${dir}/${name}.o")
  add_custom_command(OUTPUT "${object}" "${object}.d" "${object}.provenance.json"
    COMMAND "${NEXT_RUBY}" "${next_libm_compile}" "${object}.provenance.json" "${object}" "${NEXT_CLANG}" --target=m68k-next-nextstep "--sysroot=${NEXT_SYSROOT}"
      "-I${NEXT_SOURCE_ROOT}/libc-34.1/usr.include" "-I${NEXT_SOURCE_ROOT}/cc-31.1/include"
      -DIEEE -DINLINE_MATH -DNeXT_MOD
      -Xclang -target-feature -Xclang +native-fpu -Xclang -target-feature -Xclang +fpu-emulation
      $<TARGET_PROPERTY:next_original_common_policy,INTERFACE_COMPILE_OPTIONS>
      -MD -MF "${object}.d" -c "${NEXT_SOURCE_ROOT}/${path}" -o "${object}"
    DEPENDS ${inputs} "${NEXT_CLANG}" "${next_libm_compile}" nextstep-original-libm-provider-inputs
    COMMAND_EXPAND_LISTS VERBATIM)
endforeach()
add_custom_command(OUTPUT "${archive}"
  COMMAND "${NEXT_RUBY}" "${next_libm_validator}" ${guard}
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${archive}"
  COMMAND "${next_libm_ar}" qc "${archive}" ${objects}
  DEPENDS ${objects} ${next_libm_sidecars} "${next_libm_ar}" VERBATIM)
add_custom_target(nextstep-original-libm-provider-archive DEPENDS "${archive}")
add_custom_target(nextstep-original-libm-providers
  COMMAND "${NEXT_RUBY}" "${next_libm_validator}" ${guard}
  COMMAND "${NEXT_RUBY}" "${next_libm_checker}" ${next_libm_check}
    --build-root "${next_libm_build}" --archive "${archive}" --compiler "${NEXT_CLANG}"
    --ar "${next_libm_ar}" --nm "${next_libm_nm}" --receipt "${receipt}" ${next_libm_resource_arg}
  DEPENDS nextstep-original-libm-provider-archive VERBATIM)
add_custom_target(nextstep-test-original-libm-providers
  COMMAND "${CMAKE_COMMAND}" -E env "NEXT_SOURCE_ROOT=${NEXT_SOURCE_ROOT}" "NEXT_SYSROOT=${NEXT_SYSROOT}" "NEXT_LIBM_BUILD=${next_libm_build}" "NEXT_TOOLCHAIN=${NEXT_TOOLCHAIN}" "NEXT_CLANG=${NEXT_CLANG}" "NEXT_RUNTIME_RESOURCE_DIR_FLAG=${NEXT_RUNTIME_RESOURCE_DIR_FLAG}"
    "${NEXT_RUBY}" "${next_libm_test}"
  COMMAND "${CMAKE_COMMAND}" -E env "NEXT_SOURCE_ROOT=${NEXT_SOURCE_ROOT}" "NEXT_SYSROOT=${NEXT_SYSROOT}" "NEXT_TOOLCHAIN=${NEXT_TOOLCHAIN}" "NEXT_CLANG=${NEXT_CLANG}" "NEXT_RUNTIME_RESOURCE_DIR_FLAG=${NEXT_RUNTIME_RESOURCE_DIR_FLAG}" "NEXT_CMAKE=${CMAKE_COMMAND}" "NEXT_NINJA=${CMAKE_MAKE_PROGRAM}"
    "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-libm-provider-config.rb"
  DEPENDS nextstep-original-libm-providers VERBATIM)
