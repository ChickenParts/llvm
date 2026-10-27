# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Thirteen observed original-source C providers; compile/archive only.
option(NEXT_ENABLE_ORIGINAL_DIRECT_C_PROVIDERS
  "Build selected original libc direct C provider archives" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_DIRECT_C_PROVIDERS)
  return()
endif()
if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "Direct C providers require Ninja")
endif()
file(REAL_PATH "${CMAKE_BINARY_DIR}" direct_build_root)
# Reject overlap before touching a previous receipt, even on a failed configure.
foreach(item NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN)
  if(IS_DIRECTORY "${${item}}")
    file(REAL_PATH "${${item}}" ${item}_DIRECT_REAL)
    cmake_path(IS_PREFIX ${item}_DIRECT_REAL "${direct_build_root}" NORMALIZE input_contains_output)
    cmake_path(IS_PREFIX direct_build_root "${${item}_DIRECT_REAL}" NORMALIZE output_contains_input)
    if(input_contains_output OR output_contains_input)
      message(FATAL_ERROR "Direct C output overlaps ${item}")
    endif()
  endif()
endforeach()
set(direct_output_dir "${CMAKE_BINARY_DIR}/direct-c-providers")
set(direct_objects "${direct_output_dir}/objects.json")
set(direct_receipt "${direct_output_dir}/receipt.json")
set(direct_validator "${CMAKE_CURRENT_LIST_DIR}/validate-provider-outputs.rb")
if(NOT EXISTS "${direct_validator}")
  message(FATAL_ERROR "Direct C receipt invalidation requires the output validator")
endif()
if(EXISTS "${NEXT_RUBY}" AND NOT IS_DIRECTORY "${NEXT_RUBY}")
  set(direct_guard_ruby "${NEXT_RUBY}")
else()
  find_program(direct_guard_ruby ruby REQUIRED)
endif()
execute_process(COMMAND "${direct_guard_ruby}" "${direct_validator}" --root "${direct_build_root}"
  --directory "${direct_output_dir}" --path "${direct_receipt}"
  RESULT_VARIABLE receipt_guard_status ERROR_VARIABLE receipt_guard_error)
if(NOT receipt_guard_status EQUAL 0)
  message(FATAL_ERROR "Invalid Direct C receipt output: ${receipt_guard_error}")
endif()
file(REMOVE "${direct_receipt}")
foreach(item NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN)
  if(NOT IS_DIRECTORY "${${item}}")
    message(FATAL_ERROR "Direct C providers require ${item}")
  endif()
endforeach()
add_custom_target(nextstep-original-direct-c-invalidate-receipt
  COMMAND "${NEXT_RUBY}" "${direct_validator}" --root "${direct_build_root}"
    --directory "${direct_output_dir}" --path "${direct_receipt}"
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${direct_receipt}"
  DEPENDS "${direct_validator}" VERBATIM)
foreach(target next_original_common_policy next_original_soft_float_policy next_original_legacy_diagnostics_policy)
  if(NOT TARGET ${target})
    message(FATAL_ERROR "Direct C providers require ${target}")
  endif()
endforeach()
foreach(tool NEXT_RUBY NEXT_CLANG)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR "Direct C providers require ${tool}")
  endif()
endforeach()
file(REAL_PATH "${NEXT_CLANG}" direct_clang_real)
file(REAL_PATH "${NEXT_TOOLCHAIN}/bin/clang" direct_toolchain_clang)
if(NOT direct_clang_real STREQUAL direct_toolchain_clang)
  message(FATAL_ERROR "Direct C providers require the selected NEXT_TOOLCHAIN clang")
endif()
file(REAL_PATH "${CMAKE_AR}" direct_cmake_ar)
file(REAL_PATH "${NEXT_TOOLCHAIN}/bin/llvm-ar" direct_toolchain_ar)
if(NOT direct_cmake_ar STREQUAL direct_toolchain_ar)
  message(FATAL_ERROR "Direct C providers require NEXT_TOOLCHAIN llvm-ar as CMAKE_AR")
endif()
set(direct_manifest "${CMAKE_CURRENT_LIST_DIR}/libc-direct-c-providers-manifest.json")
set(direct_checker "${CMAKE_CURRENT_LIST_DIR}/check-direct-c-providers.rb")
set(direct_test "${CMAKE_CURRENT_LIST_DIR}/test-direct-c-providers.rb")
set(direct_nm "${NEXT_TOOLCHAIN}/bin/llvm-nm")
set(direct_ar "${NEXT_TOOLCHAIN}/bin/llvm-ar")
foreach(path "${direct_manifest}" "${direct_checker}" "${direct_test}" "${direct_nm}" "${direct_ar}" "${direct_validator}")
  if(NOT EXISTS "${path}" OR IS_DIRECTORY "${path}")
    message(FATAL_ERROR "Missing Direct C input ${path}")
  endif()
endforeach()
set(direct_check "${direct_checker}" --manifest "${direct_manifest}"
  --source-root "${NEXT_SOURCE_ROOT_DIRECT_REAL}"
  --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_DIRECT_REAL}"
  --sdk-root "${NEXT_SYSROOT_DIRECT_REAL}")
execute_process(COMMAND "${NEXT_RUBY}" ${direct_check}
  RESULT_VARIABLE status ERROR_VARIABLE errors OUTPUT_VARIABLE output)
if(NOT status EQUAL 0)
  message(FATAL_ERROR "Direct C input identity failed: ${output}${errors}")
endif()
file(READ "${direct_manifest}" direct_json)
string(JSON input_count LENGTH "${direct_json}" inputs)
math(EXPR input_last "${input_count}-1")
set(direct_inputs)
foreach(i RANGE 0 ${input_last})
  string(JSON root GET "${direct_json}" inputs ${i} root)
  string(JSON path GET "${direct_json}" inputs ${i} path)
  if(root STREQUAL "source")
    set(root_path "${NEXT_SOURCE_ROOT_DIRECT_REAL}")
  elseif(root STREQUAL "kernel")
    set(root_path "${NEXT_LIBC_MACH_KERNEL_ROOT_DIRECT_REAL}")
  elseif(root STREQUAL "sdk")
    set(root_path "${NEXT_SYSROOT_DIRECT_REAL}")
  else()
    message(FATAL_ERROR "Invalid Direct C input root")
  endif()
  list(APPEND direct_inputs "${root_path}/${path}")
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${direct_manifest}" "${direct_checker}" ${direct_inputs})
add_custom_target(nextstep-original-direct-c-input-identity
  COMMAND "${NEXT_RUBY}" ${direct_check}
  DEPENDS "${direct_manifest}" "${direct_checker}" ${direct_inputs} VERBATIM)
add_dependencies(nextstep-original-direct-c-input-identity nextstep-original-direct-c-invalidate-receipt)
if(NOT DEFINED NEXT_OPTIMIZATION_LEVEL OR NOT NEXT_OPTIMIZATION_LEVEL MATCHES "^(0|1)$")
  message(FATAL_ERROR "Direct C providers require NEXT_OPTIMIZATION_LEVEL=0 or 1")
endif()
if(NOT NEXT_LEGACY_DIAGNOSTICS)
  message(FATAL_ERROR "Direct C providers require NEXT_LEGACY_DIAGNOSTICS=ON for original GNU89 return diagnostics")
endif()
set(direct_compile "${CMAKE_CURRENT_LIST_DIR}/compile-direct-c-provider.rb")
if(NOT EXISTS "${direct_compile}")
  message(FATAL_ERROR "Missing Direct C compile wrapper")
endif()
execute_process(COMMAND "${NEXT_RUBY}" "${direct_validator}" --root "${direct_build_root}"
  --directory "${direct_output_dir}" --path "${direct_objects}" --path "${direct_receipt}"
  RESULT_VARIABLE output_status ERROR_VARIABLE output_errors)
if(NOT output_status EQUAL 0)
  message(FATAL_ERROR "Invalid Direct C output: ${output_errors}")
endif()
file(MAKE_DIRECTORY "${direct_output_dir}")
set(direct_base "${NEXT_SOURCE_ROOT_DIRECT_REAL}/libc-34.1/libc")
set(direct_object_paths)
set(direct_plan_pairs)
set(direct_output_checks --path "${direct_receipt}")
foreach(group gen next-gen compat-4.1)
  if(group STREQUAL "gen")
    set(subdir gen)
    set(names execvp frexp initgroups mktemp qsort scandir setegid seteuid)
    set(includes "${direct_base}/${subdir}" "${NEXT_SOURCE_ROOT_DIRECT_REAL}/libc-34.1/usr.include" "${NEXT_SOURCE_ROOT_DIRECT_REAL}/cc-31.1/include" "${NEXT_SYSROOT_DIRECT_REAL}/usr/include/defaults")
  elseif(group STREQUAL "next-gen")
    set(subdir next/gen)
    set(names getsecbyname modf fabs ldexp)
    set(includes "${direct_base}/${subdir}" "${direct_base}" "${NEXT_SOURCE_ROOT_DIRECT_REAL}/libc-34.1/usr.include" "${NEXT_SOURCE_ROOT_DIRECT_REAL}/cc-31.1/include" "${NEXT_LIBC_MACH_KERNEL_ROOT_DIRECT_REAL}" "${NEXT_SYSROOT_DIRECT_REAL}/usr/include/defaults")
  else()
    set(subdir compat-4.1)
    set(names times)
    set(includes "${direct_base}/${subdir}" "${direct_base}" "${NEXT_SOURCE_ROOT_DIRECT_REAL}/libc-34.1/usr.include" "${NEXT_SOURCE_ROOT_DIRECT_REAL}/cc-31.1/include" "${NEXT_LIBC_MACH_KERNEL_ROOT_DIRECT_REAL}" "${NEXT_SYSROOT_DIRECT_REAL}/usr/include/defaults")
  endif()
  string(REPLACE "-" "_" id "${group}")
  set(group_objects)
  string(JOIN "\",\"" includes_json ${includes})
  foreach(name IN LISTS names)
    set(source "${direct_base}/${subdir}/${name}.c")
    set(object "${direct_output_dir}/${group}/${name}.c.o")
    set(sidecar "${object}.json")
    set(depfile "${object}.d")
    set(plan "${direct_output_dir}/${group}-${name}-plan.json")
    execute_process(COMMAND "${NEXT_RUBY}" "${direct_validator}" --root "${direct_build_root}"
      --path "${plan}" --path "${object}" --path "${sidecar}" --path "${depfile}"
      RESULT_VARIABLE path_status ERROR_VARIABLE path_errors)
    if(NOT path_status EQUAL 0)
      message(FATAL_ERROR "Invalid Direct C object output: ${path_errors}")
    endif()
    file(GENERATE OUTPUT "${plan}" CONTENT "{\"ruby\":\"${NEXT_RUBY}\",\"checker\":\"${direct_checker}\",\"manifest\":\"${direct_manifest}\",\"source_root\":\"${NEXT_SOURCE_ROOT_DIRECT_REAL}\",\"kernel_root\":\"${NEXT_LIBC_MACH_KERNEL_ROOT_DIRECT_REAL}\",\"sdk_root\":\"${NEXT_SYSROOT_DIRECT_REAL}\",\"compiler\":\"${NEXT_CLANG}\",\"target\":\"m68k-next-nextstep\",\"profile\":\"${NEXT_OPTIMIZATION_LEVEL}\",\"source\":\"${source}\",\"object\":\"${object}\",\"sidecar\":\"${sidecar}\",\"depfile\":\"${depfile}\",\"include_dirs\":[\"${includes_json}\"],\"flags\":[\"$<JOIN:$<TARGET_PROPERTY:next_original_common_policy,INTERFACE_COMPILE_OPTIONS>,\",\">\",\"$<JOIN:$<TARGET_PROPERTY:next_original_soft_float_policy,INTERFACE_COMPILE_OPTIONS>,\",\">\",\"$<JOIN:$<TARGET_PROPERTY:next_original_legacy_diagnostics_policy,INTERFACE_COMPILE_OPTIONS>,\",\">\"]}\n")
    add_custom_command(OUTPUT "${object}" "${sidecar}" BYPRODUCTS "${depfile}"
      COMMAND "${NEXT_RUBY}" "${direct_compile}" "${plan}"
      DEPENDS nextstep-original-direct-c-invalidate-receipt "${source}" "${plan}" "${direct_compile}" "${direct_checker}" "${direct_manifest}" "${NEXT_CLANG}" ${direct_inputs}
      DEPFILE "${depfile}" VERBATIM)
    list(APPEND group_objects "${object}")
    list(APPEND direct_object_paths "${object}")
    list(APPEND direct_plan_pairs "\"${object}\":\"${plan}\"")
    list(APPEND direct_output_checks --path "${plan}" --path "${object}" --path "${sidecar}" --path "${depfile}")
  endforeach()
  set_source_files_properties(${group_objects} PROPERTIES GENERATED TRUE EXTERNAL_OBJECT TRUE)
  add_custom_target(next_direct_${id}_compile DEPENDS ${group_objects})
  add_library(next_direct_${id} STATIC EXCLUDE_FROM_ALL ${group_objects})
  set_target_properties(next_direct_${id} PROPERTIES OUTPUT_NAME "next-original-direct-${group}" LINKER_LANGUAGE C)
  add_dependencies(next_direct_${id} next_direct_${id}_compile)
endforeach()
string(JOIN "\",\"" object_json ${direct_object_paths})
string(JOIN "," plans_json ${direct_plan_pairs})
file(GENERATE OUTPUT "${direct_objects}" CONTENT "{\"object_paths\":[\"${object_json}\"],\"plans\":{${plans_json}},\"archives\":{\"gen\":\"$<TARGET_FILE:next_direct_gen>\",\"next-gen\":\"$<TARGET_FILE:next_direct_next_gen>\",\"compat-4.1\":\"$<TARGET_FILE:next_direct_compat_4.1>\"}}\n")
if(CMAKE_ARCHIVE_OUTPUT_DIRECTORY)
  set(direct_archive_dir "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}")
else()
  set(direct_archive_dir "${CMAKE_BINARY_DIR}")
endif()
add_custom_target(nextstep-original-direct-c-output-identity
  COMMAND "${NEXT_RUBY}" "${direct_validator}" --root "${direct_build_root}"
    --objects-json "${direct_objects}" --directory "${direct_archive_dir}" ${direct_output_checks}
    --path "${direct_archive_dir}/${CMAKE_STATIC_LIBRARY_PREFIX}next-original-direct-gen${CMAKE_STATIC_LIBRARY_SUFFIX}"
    --path "${direct_archive_dir}/${CMAKE_STATIC_LIBRARY_PREFIX}next-original-direct-next-gen${CMAKE_STATIC_LIBRARY_SUFFIX}"
    --path "${direct_archive_dir}/${CMAKE_STATIC_LIBRARY_PREFIX}next-original-direct-compat-4.1${CMAKE_STATIC_LIBRARY_SUFFIX}"
  DEPENDS "${direct_objects}" "${direct_validator}" VERBATIM)
add_dependencies(nextstep-original-direct-c-output-identity nextstep-original-direct-c-invalidate-receipt)
foreach(id gen next_gen compat_4.1)
  add_dependencies(next_direct_${id}_compile nextstep-original-direct-c-input-identity nextstep-original-direct-c-output-identity)
  add_dependencies(next_direct_${id} nextstep-original-direct-c-output-identity nextstep-original-direct-c-invalidate-receipt)
endforeach()
add_custom_target(nextstep-original-direct-c-providers
  COMMAND "${NEXT_RUBY}" "${direct_validator}" --root "${direct_build_root}" --objects-json "${direct_objects}" --path "${direct_receipt}"
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${direct_receipt}"
  COMMAND "${NEXT_RUBY}" ${direct_check} --objects-json "${direct_objects}" --nm "${direct_nm}" --ar "${direct_ar}" --clang "${NEXT_CLANG}" --receipt "${direct_receipt}"
  DEPENDS next_direct_gen next_direct_next_gen next_direct_compat_4.1 "${direct_objects}" "${direct_checker}" ${direct_inputs} VERBATIM)
add_custom_target(nextstep-test-original-direct-c-providers
  COMMAND "${NEXT_RUBY}" "${direct_test}" DEPENDS "${direct_test}" "${direct_checker}" VERBATIM)
message(STATUS "Configuring thirteen original direct C provider objects; no runtime claim")
add_custom_target(nextstep-test-original-direct-c-object-identity
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-direct-c-object-identity.rb"
    "${direct_checker}" "${direct_objects}" --manifest "${direct_manifest}"
    --source-root "${NEXT_SOURCE_ROOT_DIRECT_REAL}" --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_DIRECT_REAL}"
    --sdk-root "${NEXT_SYSROOT_DIRECT_REAL}" --nm "${direct_nm}" --ar "${direct_ar}" --clang "${NEXT_CLANG}"
  DEPENDS nextstep-original-direct-c-providers "${CMAKE_CURRENT_LIST_DIR}/test-direct-c-object-identity.rb" VERBATIM)
add_custom_target(nextstep-test-original-direct-c-provenance
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-direct-c-provenance.rb"
    "${direct_manifest}" "${NEXT_SOURCE_ROOT_DIRECT_REAL}" "${NEXT_LIBC_MACH_KERNEL_ROOT_DIRECT_REAL}"
    "${NEXT_SYSROOT_DIRECT_REAL}" "${NEXT_CLANG}" "${direct_ar}" "${direct_nm}"
    "${direct_checker}" "${direct_compile}"
  DEPENDS "${CMAKE_CURRENT_LIST_DIR}/test-direct-c-provenance.rb" "${direct_checker}" "${direct_compile}" "${direct_manifest}" VERBATIM)
add_custom_target(nextstep-test-original-direct-c-receipt-invalidation
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-direct-c-receipt-invalidation.rb"
    "${CMAKE_CURRENT_LIST_FILE}" "${direct_manifest}" "${NEXT_SOURCE_ROOT_DIRECT_REAL}"
    "${NEXT_LIBC_MACH_KERNEL_ROOT_DIRECT_REAL}" "${NEXT_SYSROOT_DIRECT_REAL}"
    "${NEXT_TOOLCHAIN_DIRECT_REAL}" "${direct_build_root}"
  DEPENDS "${CMAKE_CURRENT_LIST_DIR}/test-direct-c-receipt-invalidation.rb"
    "${direct_manifest}" "${direct_checker}" "${direct_compile}" VERBATIM)
