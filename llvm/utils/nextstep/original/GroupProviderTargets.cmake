# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Two original-source group lookup providers; compile/archive only.
# NEXT_LIBC_PASSWD_MACH_DIR and NEXT_LIBC_PASSWD_NETINFO_DIR are the same
# byte-pinned original generated inputs accepted by PasswdProviderTargets.
# The archives still require the existing lookup, XDR, Mach and YP closure;
# building them does not qualify a complete runtime or guest execution.
# In the original fallback, _old_setgrfile stores a path but file open uses
# GROUP, and _old_getgrgid calls the public getgrent. These behaviors are
# retained unchanged and require runtime qualification.
# Receipts are as-built attestations: consumers must run live qualification.
# Ninja can reject a missing prerequisite before receipt invalidation executes;
# the presence of an earlier receipt alone is never current acceptance.
option(NEXT_ENABLE_ORIGINAL_GROUP_PROVIDERS
  "Build selected original libc group provider archives" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_GROUP_PROVIDERS)
  return()
endif()
if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "Group providers require Ninja")
endif()
file(REAL_PATH "${CMAKE_BINARY_DIR}" group_build_root)
# Reject overlap before touching a previous receipt, even on a failed configure.
if(NOT CMAKE_BINARY_DIR STREQUAL group_build_root)
  message(FATAL_ERROR "Group build path must be canonical and non-symlinked")
endif()
file(REAL_PATH "${CMAKE_CURRENT_LIST_DIR}" group_module_root)
cmake_path(IS_PREFIX group_module_root "${group_build_root}" NORMALIZE module_contains_output)
cmake_path(IS_PREFIX group_build_root "${group_module_root}" NORMALIZE output_contains_module)
if(module_contains_output OR output_contains_module)
  message(FATAL_ERROR "Group output overlaps maintained module inputs")
endif()
foreach(tool NEXT_CLANG NEXT_RUBY CMAKE_AR CMAKE_MAKE_PROGRAM)
  if(EXISTS "${${tool}}")
    file(REAL_PATH "${${tool}}" group_tool_path)
    cmake_path(IS_PREFIX group_build_root "${group_tool_path}" NORMALIZE output_contains_tool)
    if(output_contains_tool)
      message(FATAL_ERROR "Group output contains ${tool}")
    endif()
  endif()
endforeach()

foreach(item NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN NEXT_LIBC_PASSWD_MACH_DIR NEXT_LIBC_PASSWD_NETINFO_DIR)
  if(IS_DIRECTORY "${${item}}")
    file(REAL_PATH "${${item}}" ${item}_GROUP_REAL)
    cmake_path(IS_PREFIX ${item}_GROUP_REAL "${group_build_root}" NORMALIZE input_contains_output)
    cmake_path(IS_PREFIX group_build_root "${${item}_GROUP_REAL}" NORMALIZE output_contains_input)
    if(input_contains_output OR output_contains_input)
      message(FATAL_ERROR "Group output overlaps ${item}")
    endif()
  endif()
endforeach()
set(group_output_dir "${CMAKE_BINARY_DIR}/group-providers")
set(group_objects_json "${group_output_dir}/objects.json")
set(group_receipt "${group_output_dir}/receipt.json")
set(group_validator "${CMAKE_CURRENT_LIST_DIR}/validate-provider-outputs.rb")
if(NOT EXISTS "${group_validator}")
  message(FATAL_ERROR "Group receipt invalidation requires the output validator")
endif()
if(EXISTS "${NEXT_RUBY}" AND NOT IS_DIRECTORY "${NEXT_RUBY}")
  set(group_guard_ruby "${NEXT_RUBY}")
else()
  find_program(group_guard_ruby ruby REQUIRED)
endif()
execute_process(COMMAND "${group_guard_ruby}" "${group_validator}" --root "${group_build_root}"
  --directory "${group_output_dir}" --path "${group_receipt}"
  RESULT_VARIABLE receipt_guard_status ERROR_VARIABLE receipt_guard_error)
if(NOT receipt_guard_status EQUAL 0)
  message(FATAL_ERROR "Invalid Group receipt output: ${receipt_guard_error}")
endif()
file(REMOVE "${group_receipt}")
foreach(item NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN NEXT_LIBC_PASSWD_MACH_DIR NEXT_LIBC_PASSWD_NETINFO_DIR)
  if(NOT IS_DIRECTORY "${${item}}")
    message(FATAL_ERROR "Group providers require ${item}")
  endif()
endforeach()
add_custom_target(nextstep-original-group-invalidate-receipt
  COMMAND "${NEXT_RUBY}" "${group_validator}" --root "${group_build_root}"
    --directory "${group_output_dir}" --path "${group_receipt}"
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${group_receipt}"
  DEPENDS "${group_validator}" VERBATIM)
foreach(target next_original_common_policy next_original_soft_float_policy next_original_legacy_diagnostics_policy)
  if(NOT TARGET ${target})
    message(FATAL_ERROR "Group providers require ${target}")
  endif()
endforeach()
foreach(tool NEXT_RUBY NEXT_CLANG)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR "Group providers require ${tool}")
  endif()
endforeach()
file(REAL_PATH "${NEXT_CLANG}" group_clang_real)
file(REAL_PATH "${NEXT_TOOLCHAIN}/bin/clang" group_toolchain_clang)
if(NOT group_clang_real STREQUAL group_toolchain_clang)
  message(FATAL_ERROR "Group providers require the selected NEXT_TOOLCHAIN clang")
endif()
file(REAL_PATH "${CMAKE_AR}" group_cmake_ar)
file(REAL_PATH "${NEXT_TOOLCHAIN}/bin/llvm-ar" group_toolchain_ar)
if(NOT group_cmake_ar STREQUAL group_toolchain_ar)
  message(FATAL_ERROR "Group providers require NEXT_TOOLCHAIN llvm-ar as CMAKE_AR")
endif()
set(group_manifest "${CMAKE_CURRENT_LIST_DIR}/libc-group-provider-manifest.json")
set(group_checker "${CMAKE_CURRENT_LIST_DIR}/check-group-providers.rb")
set(group_test "${CMAKE_CURRENT_LIST_DIR}/test-group-provider-inputs.rb")
set(group_nm "${NEXT_TOOLCHAIN}/bin/llvm-nm")
set(group_ar "${NEXT_TOOLCHAIN}/bin/llvm-ar")
file(REAL_PATH "${group_ar}" group_ar_real)
file(REAL_PATH "${group_nm}" group_nm_real)
foreach(path "${group_manifest}" "${group_checker}" "${group_test}" "${group_nm}" "${group_ar}" "${group_validator}")
  if(NOT EXISTS "${path}" OR IS_DIRECTORY "${path}")
    message(FATAL_ERROR "Missing Group input ${path}")
  endif()
endforeach()
set(group_check "${group_checker}" --manifest "${group_manifest}"
  --source-root "${NEXT_SOURCE_ROOT_GROUP_REAL}"
  --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_GROUP_REAL}"
  --sdk-root "${NEXT_SYSROOT_GROUP_REAL}" --mach-root "${NEXT_LIBC_PASSWD_MACH_DIR_GROUP_REAL}" --netinfo-root "${NEXT_LIBC_PASSWD_NETINFO_DIR_GROUP_REAL}")
execute_process(COMMAND "${NEXT_RUBY}" ${group_check}
  RESULT_VARIABLE status ERROR_VARIABLE errors OUTPUT_VARIABLE output)
if(NOT status EQUAL 0)
  message(FATAL_ERROR "Group input identity failed: ${output}${errors}")
endif()
file(READ "${group_manifest}" group_json)
string(JSON input_count LENGTH "${group_json}" inputs)
math(EXPR input_last "${input_count}-1")
set(group_inputs)
foreach(i RANGE 0 ${input_last})
  string(JSON root GET "${group_json}" inputs ${i} root)
  string(JSON path GET "${group_json}" inputs ${i} path)
  if(root STREQUAL "source")
    set(root_path "${NEXT_SOURCE_ROOT_GROUP_REAL}")
  elseif(root STREQUAL "kernel")
    set(root_path "${NEXT_LIBC_MACH_KERNEL_ROOT_GROUP_REAL}")
  elseif(root STREQUAL "sdk")
    set(root_path "${NEXT_SYSROOT_GROUP_REAL}")
  elseif(root STREQUAL "mach")
    set(root_path "${NEXT_LIBC_PASSWD_MACH_DIR_GROUP_REAL}")
  elseif(root STREQUAL "netinfo")
    set(root_path "${NEXT_LIBC_PASSWD_NETINFO_DIR_GROUP_REAL}")
  else()
    message(FATAL_ERROR "Invalid Group input root")
  endif()
  list(APPEND group_inputs "${root_path}/${path}")
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${group_manifest}" "${group_checker}" ${group_inputs})
add_custom_target(nextstep-original-group-input-identity
  COMMAND "${NEXT_RUBY}" ${group_check}
  DEPENDS "${group_manifest}" "${group_checker}" ${group_inputs} VERBATIM)
add_dependencies(nextstep-original-group-input-identity nextstep-original-group-invalidate-receipt)
if(NOT DEFINED NEXT_OPTIMIZATION_LEVEL OR NOT NEXT_OPTIMIZATION_LEVEL MATCHES "^(0|1)$")
  message(FATAL_ERROR "Group providers require NEXT_OPTIMIZATION_LEVEL=0 or 1")
endif()
if(NOT NEXT_LEGACY_DIAGNOSTICS)
  message(FATAL_ERROR "Group providers require NEXT_LEGACY_DIAGNOSTICS=ON for original GNU89 return diagnostics")
endif()
set(group_compile "${CMAKE_CURRENT_LIST_DIR}/compile-group-provider.rb")
if(NOT EXISTS "${group_compile}")
  message(FATAL_ERROR "Missing Group compile wrapper")
endif()
execute_process(COMMAND "${NEXT_RUBY}" "${group_validator}" --root "${group_build_root}"
  --directory "${group_output_dir}" --path "${group_objects_json}" --path "${group_receipt}"
  RESULT_VARIABLE output_status ERROR_VARIABLE output_errors)
if(NOT output_status EQUAL 0)
  message(FATAL_ERROR "Invalid Group output: ${output_errors}")
endif()
file(MAKE_DIRECTORY "${group_output_dir}")
set(group_base "${NEXT_SOURCE_ROOT_GROUP_REAL}/libc-34.1/libc")
set(group_object_paths)
set(group_plan_pairs)
set(group_output_checks --path "${group_receipt}")
set(group_archiver "${CMAKE_CURRENT_LIST_DIR}/archive-group-providers.rb")
execute_process(COMMAND "${NEXT_RUBY}" -rrbconfig -e "print File.realpath(RbConfig.ruby)"
  OUTPUT_VARIABLE group_ruby_real RESULT_VARIABLE group_ruby_status)
if(NOT group_ruby_status EQUAL 0 OR NOT EXISTS "${group_archiver}")
  message(FATAL_ERROR "Missing Group archiver or real Ruby")
endif()
if(CMAKE_ARCHIVE_OUTPUT_DIRECTORY)
  set(group_archive_dir "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}")
else()
  set(group_archive_dir "${CMAKE_BINARY_DIR}")
endif()

foreach(group netinfo gen)
  set(subdir "${group}")
  if(group STREQUAL "netinfo")
    set(names getent_gr)
    set(includes "${NEXT_LIBC_PASSWD_NETINFO_DIR_GROUP_REAL}" "${NEXT_LIBC_PASSWD_MACH_DIR_GROUP_REAL}" "${group_base}" "${NEXT_SOURCE_ROOT_GROUP_REAL}/libc-34.1/usr.include" "${NEXT_LIBC_MACH_KERNEL_ROOT_GROUP_REAL}" "${NEXT_SYSROOT_GROUP_REAL}/usr/include/defaults")
  else()
    set(names getgrent)
    set(includes "${group_base}/gen" "${NEXT_SOURCE_ROOT_GROUP_REAL}/libc-34.1/usr.include" "${NEXT_SOURCE_ROOT_GROUP_REAL}/cc-31.1/include" "${NEXT_SYSROOT_GROUP_REAL}/usr/include/defaults")
  endif()
  string(REPLACE "-" "_" id "${group}")
  set(group_objects)
  string(JOIN "\",\"" includes_json ${includes})
  foreach(name IN LISTS names)
    set(source "${group_base}/${subdir}/${name}.c")
    set(object "${group_output_dir}/${group}/${name}.c.o")
    set(sidecar "${object}.json")
    set(depfile "${object}.d")
    set(plan "${group_output_dir}/${group}-${name}-plan.json")
    execute_process(COMMAND "${NEXT_RUBY}" "${group_validator}" --root "${group_build_root}"
      --path "${plan}" --path "${object}" --path "${sidecar}" --path "${depfile}"
      RESULT_VARIABLE path_status ERROR_VARIABLE path_errors)
    if(NOT path_status EQUAL 0)
      message(FATAL_ERROR "Invalid Group object output: ${path_errors}")
    endif()
    file(GENERATE OUTPUT "${plan}" CONTENT "{\"ruby\":\"${NEXT_RUBY}\",\"checker\":\"${group_checker}\",\"manifest\":\"${group_manifest}\",\"source_root\":\"${NEXT_SOURCE_ROOT_GROUP_REAL}\",\"kernel_root\":\"${NEXT_LIBC_MACH_KERNEL_ROOT_GROUP_REAL}\",\"sdk_root\":\"${NEXT_SYSROOT_GROUP_REAL}\",\"mach_root\":\"${NEXT_LIBC_PASSWD_MACH_DIR_GROUP_REAL}\",\"netinfo_root\":\"${NEXT_LIBC_PASSWD_NETINFO_DIR_GROUP_REAL}\",\"compiler\":\"${NEXT_CLANG}\",\"target\":\"m68k-next-nextstep\",\"profile\":\"${NEXT_OPTIMIZATION_LEVEL}\",\"source\":\"${source}\",\"object\":\"${object}\",\"sidecar\":\"${sidecar}\",\"depfile\":\"${depfile}\",\"include_dirs\":[\"${includes_json}\"],\"flags\":[\"$<JOIN:$<TARGET_PROPERTY:next_original_common_policy,INTERFACE_COMPILE_OPTIONS>,\",\">\",\"$<JOIN:$<TARGET_PROPERTY:next_original_soft_float_policy,INTERFACE_COMPILE_OPTIONS>,\",\">\",\"$<JOIN:$<TARGET_PROPERTY:next_original_legacy_diagnostics_policy,INTERFACE_COMPILE_OPTIONS>,\",\">\"]}\n")
    add_custom_command(OUTPUT "${object}" "${sidecar}" BYPRODUCTS "${depfile}"
      COMMAND "${NEXT_RUBY}" "${group_compile}" "${plan}"
      DEPENDS nextstep-original-group-invalidate-receipt "${source}" "${plan}" "${group_compile}" "${group_checker}" "${group_manifest}" "${NEXT_CLANG}" "${group_clang_real}" "${group_ruby_real}" "${NEXT_RUBY}" ${group_inputs}
      DEPFILE "${depfile}" VERBATIM)
    list(APPEND group_objects "${object}")
    list(APPEND group_object_paths "${object}")
    list(APPEND group_plan_pairs "\"${object}\":\"${plan}\"")
    list(APPEND group_output_checks --path "${plan}" --path "${object}" --path "${sidecar}" --path "${depfile}")
  endforeach()
  add_custom_target(next_group_${id}_compile DEPENDS ${group_objects})
  set(archive "${group_archive_dir}/${CMAKE_STATIC_LIBRARY_PREFIX}next-original-group-${group}${CMAKE_STATIC_LIBRARY_SUFFIX}")
  add_custom_command(OUTPUT "${archive}" "${archive}.json"
    COMMAND "${CMAKE_COMMAND}" -E make_directory "${group_archive_dir}"
    COMMAND "${NEXT_RUBY}" "${group_archiver}" "${group_ar}" "${archive}" "${archive}.json" ${group_objects}
    DEPENDS nextstep-original-group-invalidate-receipt next_group_${id}_compile
      ${group_objects} "${group_archiver}" "${group_ar}" "${group_ar_real}" "${group_ruby_real}" "${NEXT_RUBY}" VERBATIM)
  add_custom_target(next_group_${id} DEPENDS "${archive}" "${archive}.json")
  list(APPEND group_archive_pairs "\"${group}\":\"${archive}\"")
  list(APPEND group_output_checks --path "${archive}" --path "${archive}.json")
endforeach()
string(JOIN "\",\"" object_json ${group_object_paths})
string(JOIN "," plans_json ${group_plan_pairs})
string(JOIN "," archives_json ${group_archive_pairs})
file(GENERATE OUTPUT "${group_objects_json}" CONTENT "{\"object_paths\":[\"${object_json}\"],\"plans\":{${plans_json}},\"archives\":{${archives_json}}}\n")
add_custom_target(nextstep-original-group-output-identity
  COMMAND "${NEXT_RUBY}" "${group_validator}" --root "${group_build_root}"
    --objects-json "${group_objects_json}" --directory "${group_archive_dir}" ${group_output_checks}
  DEPENDS "${group_objects_json}" "${group_validator}" VERBATIM)
add_dependencies(nextstep-original-group-output-identity nextstep-original-group-invalidate-receipt)
foreach(id gen netinfo)
  add_dependencies(next_group_${id}_compile nextstep-original-group-input-identity nextstep-original-group-output-identity)
  add_dependencies(next_group_${id} nextstep-original-group-output-identity nextstep-original-group-invalidate-receipt)
endforeach()
add_custom_target(nextstep-original-group-providers
  COMMAND "${NEXT_RUBY}" "${group_validator}" --root "${group_build_root}" --objects-json "${group_objects_json}" --path "${group_receipt}"
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${group_receipt}"
  COMMAND "${NEXT_RUBY}" ${group_check} --objects-json "${group_objects_json}" --nm "${group_nm}" --ar "${group_ar}" --clang "${NEXT_CLANG}" --receipt "${group_receipt}"
  DEPENDS next_group_gen next_group_netinfo "${group_objects_json}" "${group_checker}" "${group_nm}" "${group_nm_real}" "${group_ar}" "${group_ar_real}" "${group_ruby_real}" "${NEXT_RUBY}" ${group_inputs} VERBATIM)
add_custom_target(nextstep-test-original-group-providers
  COMMAND "${NEXT_RUBY}" "${group_test}" "${group_checker}" "${group_manifest}"
    "${NEXT_SOURCE_ROOT_GROUP_REAL}" "${NEXT_LIBC_MACH_KERNEL_ROOT_GROUP_REAL}"
    "${NEXT_SYSROOT_GROUP_REAL}" "${NEXT_LIBC_PASSWD_MACH_DIR_GROUP_REAL}" "${NEXT_LIBC_PASSWD_NETINFO_DIR_GROUP_REAL}"
  DEPENDS "${group_test}" "${group_checker}" "${group_manifest}" VERBATIM)
message(STATUS "Configuring original group lookup provider objects; no runtime claim")
add_custom_target(nextstep-test-original-group-object-identity
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-group-object-identity.rb"
    "${group_checker}" "${group_objects_json}" --manifest "${group_manifest}"
    --source-root "${NEXT_SOURCE_ROOT_GROUP_REAL}" --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_GROUP_REAL}"
    --sdk-root "${NEXT_SYSROOT_GROUP_REAL}" --mach-root "${NEXT_LIBC_PASSWD_MACH_DIR_GROUP_REAL}"
    --netinfo-root "${NEXT_LIBC_PASSWD_NETINFO_DIR_GROUP_REAL}" --nm "${group_nm}" --ar "${group_ar}" --clang "${NEXT_CLANG}"
  DEPENDS nextstep-original-group-providers "${CMAKE_CURRENT_LIST_DIR}/test-group-object-identity.rb" VERBATIM)
add_custom_target(nextstep-test-original-group-receipt-invalidation
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-group-receipt-invalidation.rb"
    "${CMAKE_CURRENT_LIST_FILE}" "${group_manifest}" "${NEXT_SOURCE_ROOT_GROUP_REAL}"
    "${NEXT_LIBC_MACH_KERNEL_ROOT_GROUP_REAL}" "${NEXT_SYSROOT_GROUP_REAL}" "${NEXT_TOOLCHAIN_GROUP_REAL}"
    "${group_build_root}" "${NEXT_LIBC_PASSWD_MACH_DIR_GROUP_REAL}" "${NEXT_LIBC_PASSWD_NETINFO_DIR_GROUP_REAL}"
  DEPENDS "${CMAKE_CURRENT_LIST_DIR}/test-group-receipt-invalidation.rb" "${group_manifest}" "${group_checker}" "${group_compile}" VERBATIM)
add_custom_target(nextstep-test-original-group-provenance
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-group-provenance.rb"
    "${group_output_dir}/gen-getgrent-plan.json" "${group_manifest}"
    "${group_ar}" "${group_nm}" "${group_compile}" "${group_archiver}"
  DEPENDS nextstep-original-group-providers "${CMAKE_CURRENT_LIST_DIR}/test-group-provenance.rb" VERBATIM)

add_custom_target(nextstep-test-original-group-archive-evidence
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-group-archive-evidence.rb"
    "${group_manifest}" "${group_objects_json}" "${group_checker}" "${group_ar}" "${group_archiver}"
    --manifest "${group_manifest}" --source-root "${NEXT_SOURCE_ROOT_GROUP_REAL}"
    --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_GROUP_REAL}" --sdk-root "${NEXT_SYSROOT_GROUP_REAL}"
    --mach-root "${NEXT_LIBC_PASSWD_MACH_DIR_GROUP_REAL}" --netinfo-root "${NEXT_LIBC_PASSWD_NETINFO_DIR_GROUP_REAL}"
    --nm "${group_nm}" --clang "${NEXT_CLANG}"
  DEPENDS nextstep-original-group-providers "${CMAKE_CURRENT_LIST_DIR}/test-group-archive-evidence.rb" VERBATIM)
