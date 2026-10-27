# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Nine unchanged RPC/inet members; as-built receipts require live verification.
# Only mcast_args uses the established qualifier compatibility option.
# Archive qualification does not establish server or guest runtime acceptance.
option(NEXT_ENABLE_ORIGINAL_RPC_SUPPORT
  "Build selected original RPC and inet provider archives" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_RPC_SUPPORT)
  return()
endif()
if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "RPC support providers require Ninja")
endif()
file(REAL_PATH "${CMAKE_BINARY_DIR}" rpc_build_root)
# Reject overlap before touching a previous receipt, even on a failed configure.
if(NOT CMAKE_BINARY_DIR STREQUAL rpc_build_root)
  message(FATAL_ERROR "RPC support build path must be canonical and non-symlinked")
endif()
file(REAL_PATH "${CMAKE_CURRENT_LIST_DIR}" rpc_module_root)
cmake_path(IS_PREFIX rpc_module_root "${rpc_build_root}" NORMALIZE module_contains_output)
cmake_path(IS_PREFIX rpc_build_root "${rpc_module_root}" NORMALIZE output_contains_module)
if(module_contains_output OR output_contains_module)
  message(FATAL_ERROR "RPC support output overlaps maintained module inputs")
endif()
foreach(tool NEXT_CLANG NEXT_RUBY CMAKE_AR CMAKE_MAKE_PROGRAM)
  if(EXISTS "${${tool}}")
    file(REAL_PATH "${${tool}}" rpc_tool_path)
    cmake_path(IS_PREFIX rpc_build_root "${rpc_tool_path}" NORMALIZE output_contains_tool)
    if(output_contains_tool)
      message(FATAL_ERROR "RPC support output contains ${tool}")
    endif()
  endif()
endforeach()

foreach(item NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN)
  if(IS_DIRECTORY "${${item}}")
    file(REAL_PATH "${${item}}" ${item}_RPC_REAL)
    cmake_path(IS_PREFIX ${item}_RPC_REAL "${rpc_build_root}" NORMALIZE input_contains_output)
    cmake_path(IS_PREFIX rpc_build_root "${${item}_RPC_REAL}" NORMALIZE output_contains_input)
    if(input_contains_output OR output_contains_input)
      message(FATAL_ERROR "RPC support output overlaps ${item}")
    endif()
  endif()
endforeach()
set(rpc_output_dir "${CMAKE_BINARY_DIR}/rpc-support")
set(rpc_objects_json "${rpc_output_dir}/objects.json")
set(rpc_receipt "${rpc_output_dir}/receipt.json")
set(rpc_validator "${CMAKE_CURRENT_LIST_DIR}/validate-provider-outputs.rb")
if(NOT EXISTS "${rpc_validator}")
  message(FATAL_ERROR "RPC support receipt invalidation requires the output validator")
endif()
if(EXISTS "${NEXT_RUBY}" AND NOT IS_DIRECTORY "${NEXT_RUBY}")
  set(rpc_guard_ruby "${NEXT_RUBY}")
else()
  find_program(rpc_guard_ruby ruby REQUIRED)
endif()
execute_process(COMMAND "${rpc_guard_ruby}" "${rpc_validator}" --root "${rpc_build_root}"
  --directory "${rpc_output_dir}" --path "${rpc_receipt}"
  RESULT_VARIABLE receipt_guard_status ERROR_VARIABLE receipt_guard_error)
if(NOT receipt_guard_status EQUAL 0)
  message(FATAL_ERROR "Invalid RPC support receipt output: ${receipt_guard_error}")
endif()
file(REMOVE "${rpc_receipt}")
foreach(item NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN)
  if(NOT IS_DIRECTORY "${${item}}")
    message(FATAL_ERROR "RPC support providers require ${item}")
  endif()
endforeach()
add_custom_target(nextstep-original-rpc-support-invalidate-receipt
  COMMAND "${NEXT_RUBY}" "${rpc_validator}" --root "${rpc_build_root}"
    --directory "${rpc_output_dir}" --path "${rpc_receipt}"
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${rpc_receipt}"
  DEPENDS "${rpc_validator}" VERBATIM)
foreach(target next_original_common_policy next_original_soft_float_policy next_original_legacy_diagnostics_policy)
  if(NOT TARGET ${target})
    message(FATAL_ERROR "RPC support providers require ${target}")
  endif()
endforeach()
foreach(tool NEXT_RUBY NEXT_CLANG)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR "RPC support providers require ${tool}")
  endif()
endforeach()
file(REAL_PATH "${NEXT_CLANG}" rpc_clang_real)
file(REAL_PATH "${NEXT_TOOLCHAIN}/bin/clang" rpc_toolchain_clang)
if(NOT rpc_clang_real STREQUAL rpc_toolchain_clang)
  message(FATAL_ERROR "RPC support providers require the selected NEXT_TOOLCHAIN clang")
endif()
file(REAL_PATH "${CMAKE_AR}" rpc_cmake_ar)
file(REAL_PATH "${NEXT_TOOLCHAIN}/bin/llvm-ar" rpc_toolchain_ar)
if(NOT rpc_cmake_ar STREQUAL rpc_toolchain_ar)
  message(FATAL_ERROR "RPC support providers require NEXT_TOOLCHAIN llvm-ar as CMAKE_AR")
endif()
set(rpc_manifest "${CMAKE_CURRENT_LIST_DIR}/libc-rpc-support-manifest.json")
set(rpc_checker "${CMAKE_CURRENT_LIST_DIR}/check-rpc-support.rb")
set(rpc_test "${CMAKE_CURRENT_LIST_DIR}/test-rpc-support-inputs.rb")
set(rpc_nm "${NEXT_TOOLCHAIN}/bin/llvm-nm")
set(rpc_ar "${NEXT_TOOLCHAIN}/bin/llvm-ar")
file(REAL_PATH "${rpc_ar}" rpc_ar_real)
file(REAL_PATH "${rpc_nm}" rpc_nm_real)
foreach(path "${rpc_manifest}" "${rpc_checker}" "${rpc_test}" "${rpc_nm}" "${rpc_ar}" "${rpc_validator}")
  if(NOT EXISTS "${path}" OR IS_DIRECTORY "${path}")
    message(FATAL_ERROR "Missing RPC support input ${path}")
  endif()
endforeach()
set(rpc_check "${rpc_checker}" --manifest "${rpc_manifest}"
  --source-root "${NEXT_SOURCE_ROOT_RPC_REAL}"
  --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_RPC_REAL}"
  --sdk-root "${NEXT_SYSROOT_RPC_REAL}")
execute_process(COMMAND "${NEXT_RUBY}" ${rpc_check}
  RESULT_VARIABLE status ERROR_VARIABLE errors OUTPUT_VARIABLE output)
if(NOT status EQUAL 0)
  message(FATAL_ERROR "RPC support input identity failed: ${output}${errors}")
endif()
file(READ "${rpc_manifest}" rpc_json)
string(JSON input_count LENGTH "${rpc_json}" inputs)
math(EXPR input_last "${input_count}-1")
set(rpc_inputs)
foreach(i RANGE 0 ${input_last})
  string(JSON root GET "${rpc_json}" inputs ${i} root)
  string(JSON path GET "${rpc_json}" inputs ${i} path)
  if(root STREQUAL "source")
    set(root_path "${NEXT_SOURCE_ROOT_RPC_REAL}")
  elseif(root STREQUAL "kernel")
    set(root_path "${NEXT_LIBC_MACH_KERNEL_ROOT_RPC_REAL}")
  elseif(root STREQUAL "sdk")
    set(root_path "${NEXT_SYSROOT_RPC_REAL}")
  else()
    message(FATAL_ERROR "Invalid RPC support input root")
  endif()
  list(APPEND rpc_inputs "${root_path}/${path}")
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${rpc_manifest}" "${rpc_checker}" ${rpc_inputs})
add_custom_target(nextstep-original-rpc-support-input-identity
  COMMAND "${NEXT_RUBY}" ${rpc_check}
  DEPENDS "${rpc_manifest}" "${rpc_checker}" ${rpc_inputs} VERBATIM)
add_dependencies(nextstep-original-rpc-support-input-identity nextstep-original-rpc-support-invalidate-receipt)
if(NOT DEFINED NEXT_OPTIMIZATION_LEVEL OR NOT NEXT_OPTIMIZATION_LEVEL MATCHES "^(0|1)$")
  message(FATAL_ERROR "RPC support providers require NEXT_OPTIMIZATION_LEVEL=0 or 1")
endif()
if(NOT NEXT_LEGACY_DIAGNOSTICS)
  message(FATAL_ERROR "RPC support providers require NEXT_LEGACY_DIAGNOSTICS=ON for original GNU89 return diagnostics")
endif()
set(rpc_compile "${CMAKE_CURRENT_LIST_DIR}/compile-direct-c-provider.rb")
if(NOT EXISTS "${rpc_compile}")
  message(FATAL_ERROR "Missing RPC support compile wrapper")
endif()
execute_process(COMMAND "${NEXT_RUBY}" "${rpc_validator}" --root "${rpc_build_root}"
  --directory "${rpc_output_dir}" --path "${rpc_objects_json}" --path "${rpc_receipt}"
  RESULT_VARIABLE output_status ERROR_VARIABLE output_errors)
if(NOT output_status EQUAL 0)
  message(FATAL_ERROR "Invalid RPC support output: ${output_errors}")
endif()
file(MAKE_DIRECTORY "${rpc_output_dir}")
set(rpc_base "${NEXT_SOURCE_ROOT_RPC_REAL}/libc-34.1/libc")
set(rpc_object_paths)
set(rpc_plan_pairs)
set(rpc_output_checks --path "${rpc_receipt}")
set(rpc_archiver "${CMAKE_CURRENT_LIST_DIR}/archive-group-providers.rb")
execute_process(COMMAND "${NEXT_RUBY}" -rrbconfig -e "print File.realpath(RbConfig.ruby)"
  OUTPUT_VARIABLE rpc_ruby_real RESULT_VARIABLE rpc_ruby_status)
if(NOT rpc_ruby_status EQUAL 0 OR NOT EXISTS "${rpc_archiver}")
  message(FATAL_ERROR "Missing RPC support archiver or real Ruby")
endif()
if(CMAKE_ARCHIVE_OUTPUT_DIRECTORY)
  set(rpc_archive_dir "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}")
else()
  set(rpc_archive_dir "${CMAKE_BINARY_DIR}")
endif()

foreach(group rpc inet)
  set(id "${group}")
  set(rpc_objects)
  set(includes "${rpc_base}" "${NEXT_SOURCE_ROOT_RPC_REAL}/libc-34.1/usr.include" "${NEXT_LIBC_MACH_KERNEL_ROOT_RPC_REAL}" "${NEXT_SYSROOT_RPC_REAL}/usr/include/defaults")
  string(JOIN "\",\"" includes_json ${includes})
  if(group STREQUAL "rpc")
    set(names auth_unix authunix_prot clnt_perror clnt_tcp mcast_args rpc_callmsg xdr_rec)
  else()
    set(names inet_addr inet_ntoa)
  endif()
  foreach(name IN LISTS names)
    set(source "${rpc_base}/${group}/${name}.c")
    set(rpc_compat_flag "")
    if(name STREQUAL "mcast_args")
      set(rpc_compat_flag "-fnext-pointer-target-qualifier-compat")
    endif()
    set(object "${rpc_output_dir}/${group}/${name}.c.o")
    set(sidecar "${object}.json")
    set(depfile "${object}.d")
    set(plan "${rpc_output_dir}/${group}-${name}-plan.json")
    execute_process(COMMAND "${NEXT_RUBY}" "${rpc_validator}" --root "${rpc_build_root}"
      --path "${plan}" --path "${object}" --path "${sidecar}" --path "${depfile}"
      RESULT_VARIABLE path_status ERROR_VARIABLE path_errors)
    if(NOT path_status EQUAL 0)
      message(FATAL_ERROR "Invalid RPC support object output: ${path_errors}")
    endif()
    file(GENERATE OUTPUT "${plan}" CONTENT "{\"ruby\":\"${NEXT_RUBY}\",\"checker\":\"${rpc_checker}\",\"manifest\":\"${rpc_manifest}\",\"source_root\":\"${NEXT_SOURCE_ROOT_RPC_REAL}\",\"kernel_root\":\"${NEXT_LIBC_MACH_KERNEL_ROOT_RPC_REAL}\",\"sdk_root\":\"${NEXT_SYSROOT_RPC_REAL}\",\"compiler\":\"${NEXT_CLANG}\",\"target\":\"m68k-next-nextstep\",\"profile\":\"${NEXT_OPTIMIZATION_LEVEL}\",\"source\":\"${source}\",\"object\":\"${object}\",\"sidecar\":\"${sidecar}\",\"depfile\":\"${depfile}\",\"include_dirs\":[\"${includes_json}\"],\"flags\":[\"${rpc_compat_flag}\",\"$<JOIN:$<TARGET_PROPERTY:next_original_common_policy,INTERFACE_COMPILE_OPTIONS>,\",\">\",\"$<JOIN:$<TARGET_PROPERTY:next_original_soft_float_policy,INTERFACE_COMPILE_OPTIONS>,\",\">\",\"$<JOIN:$<TARGET_PROPERTY:next_original_legacy_diagnostics_policy,INTERFACE_COMPILE_OPTIONS>,\",\">\"]}\n")
    add_custom_command(OUTPUT "${object}" "${sidecar}" BYPRODUCTS "${depfile}"
      COMMAND "${NEXT_RUBY}" "${rpc_compile}" "${plan}"
      DEPENDS nextstep-original-rpc-support-invalidate-receipt "${source}" "${plan}" "${rpc_compile}" "${rpc_checker}" "${rpc_manifest}" "${NEXT_CLANG}" "${rpc_clang_real}" "${rpc_ruby_real}" "${NEXT_RUBY}" ${rpc_inputs}
      DEPFILE "${depfile}" VERBATIM)
    list(APPEND rpc_objects "${object}")
    list(APPEND rpc_object_paths "${object}")
    list(APPEND rpc_plan_pairs "\"${object}\":\"${plan}\"")
    list(APPEND rpc_output_checks --path "${plan}" --path "${object}" --path "${sidecar}" --path "${depfile}")
  endforeach()
  add_custom_target(next_rpc_${id}_compile DEPENDS ${rpc_objects})
  set(archive "${rpc_archive_dir}/${CMAKE_STATIC_LIBRARY_PREFIX}next-original-rpc-support-${group}${CMAKE_STATIC_LIBRARY_SUFFIX}")
  add_custom_command(OUTPUT "${archive}" "${archive}.json"
    COMMAND "${CMAKE_COMMAND}" -E make_directory "${rpc_archive_dir}"
    COMMAND "${NEXT_RUBY}" "${rpc_archiver}" "${rpc_ar}" "${archive}" "${archive}.json" ${rpc_objects}
    DEPENDS nextstep-original-rpc-support-invalidate-receipt next_rpc_${id}_compile
      ${rpc_objects} "${rpc_archiver}" "${rpc_ar}" "${rpc_ar_real}" "${rpc_ruby_real}" "${NEXT_RUBY}" VERBATIM)
  add_custom_target(next_rpc_${id} DEPENDS "${archive}" "${archive}.json")
  list(APPEND rpc_archive_pairs "\"${group}\":\"${archive}\"")
  list(APPEND rpc_output_checks --path "${archive}" --path "${archive}.json")
endforeach()
string(JOIN "\",\"" object_json ${rpc_object_paths})
string(JOIN "," plans_json ${rpc_plan_pairs})
string(JOIN "," archives_json ${rpc_archive_pairs})
file(GENERATE OUTPUT "${rpc_objects_json}" CONTENT "{\"object_paths\":[\"${object_json}\"],\"plans\":{${plans_json}},\"archives\":{${archives_json}}}\n")
add_custom_target(nextstep-original-rpc-support-output-identity
  COMMAND "${NEXT_RUBY}" "${rpc_validator}" --root "${rpc_build_root}"
    --objects-json "${rpc_objects_json}" --directory "${rpc_archive_dir}" ${rpc_output_checks}
  DEPENDS "${rpc_objects_json}" "${rpc_validator}" VERBATIM)
add_dependencies(nextstep-original-rpc-support-output-identity nextstep-original-rpc-support-invalidate-receipt)
foreach(id rpc inet)
  add_dependencies(next_rpc_${id}_compile nextstep-original-rpc-support-input-identity nextstep-original-rpc-support-output-identity)
  add_dependencies(next_rpc_${id} nextstep-original-rpc-support-output-identity nextstep-original-rpc-support-invalidate-receipt)
endforeach()
add_custom_target(nextstep-original-rpc-support
  COMMAND "${NEXT_RUBY}" "${rpc_validator}" --root "${rpc_build_root}" --objects-json "${rpc_objects_json}" --path "${rpc_receipt}"
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${rpc_receipt}"
  COMMAND "${NEXT_RUBY}" ${rpc_check} --objects-json "${rpc_objects_json}" --nm "${rpc_nm}" --ar "${rpc_ar}" --clang "${NEXT_CLANG}" --receipt "${rpc_receipt}"
  DEPENDS next_rpc_rpc next_rpc_inet "${rpc_objects_json}" "${rpc_checker}" "${rpc_nm}" "${rpc_nm_real}" "${rpc_ar}" "${rpc_ar_real}" "${rpc_ruby_real}" "${NEXT_RUBY}" ${rpc_inputs} VERBATIM)
add_custom_target(nextstep-test-original-rpc-support-inputs
  COMMAND "${NEXT_RUBY}" "${rpc_test}" "${rpc_checker}" "${rpc_manifest}"
    --source-root "${NEXT_SOURCE_ROOT_RPC_REAL}" --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_RPC_REAL}" --sdk-root "${NEXT_SYSROOT_RPC_REAL}"
  DEPENDS "${rpc_test}" "${rpc_checker}" "${rpc_manifest}" VERBATIM)
message(STATUS "Configuring nine original RPC/inet provider members; no runtime claim")
add_custom_target(nextstep-test-original-rpc-support-object-identity
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-rpc-support-object-identity.rb"
    "${rpc_checker}" "${rpc_objects_json}" --manifest "${rpc_manifest}"
    --source-root "${NEXT_SOURCE_ROOT_RPC_REAL}" --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_RPC_REAL}"
    --sdk-root "${NEXT_SYSROOT_RPC_REAL}" --nm "${rpc_nm}" --ar "${rpc_ar}" --clang "${NEXT_CLANG}"
  DEPENDS nextstep-original-rpc-support "${CMAKE_CURRENT_LIST_DIR}/test-rpc-support-object-identity.rb" VERBATIM)
add_custom_target(nextstep-test-original-rpc-support-provenance
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-rpc-support-provenance.rb"
    "${rpc_output_dir}/rpc-mcast_args-plan.json" "${rpc_manifest}" "${rpc_ar}" "${rpc_nm}" "${rpc_compile}" "${rpc_archiver}"
  DEPENDS nextstep-original-rpc-support "${CMAKE_CURRENT_LIST_DIR}/test-rpc-support-provenance.rb" VERBATIM)
add_custom_target(nextstep-test-original-rpc-support-archive-evidence
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-rpc-support-archive-evidence.rb"
    "${rpc_manifest}" "${rpc_objects_json}" "${rpc_checker}" "${rpc_ar}" "${rpc_archiver}"
    --manifest "${rpc_manifest}" --source-root "${NEXT_SOURCE_ROOT_RPC_REAL}"
    --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_RPC_REAL}" --sdk-root "${NEXT_SYSROOT_RPC_REAL}"
    --nm "${rpc_nm}" --clang "${NEXT_CLANG}"
  DEPENDS nextstep-original-rpc-support "${CMAKE_CURRENT_LIST_DIR}/test-rpc-support-archive-evidence.rb" VERBATIM)
add_custom_target(nextstep-test-original-rpc-support-receipt-invalidation
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-rpc-support-receipt-invalidation.rb"
    "${CMAKE_CURRENT_LIST_FILE}" "${rpc_manifest}" "${NEXT_SOURCE_ROOT_RPC_REAL}"
    "${NEXT_LIBC_MACH_KERNEL_ROOT_RPC_REAL}" "${NEXT_SYSROOT_RPC_REAL}" "${NEXT_TOOLCHAIN_RPC_REAL}"
    "${rpc_build_root}"
  DEPENDS "${CMAKE_CURRENT_LIST_DIR}/test-rpc-support-receipt-invalidation.rb" "${rpc_manifest}" "${rpc_checker}" "${rpc_compile}" VERBATIM)
