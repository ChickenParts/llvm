# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Six original NetInfo client members and genuine guest-generated inputs.
# Receipts attest builds; live qualification is mandatory. No runtime claim.
# Set NEXT_NETINFO_GENERATED_DIR to the genuine extracted guest outputs and
# NEXT_NETINFO_GENERATION_RECEIPT to their pinned generation acceptance JSON.
# Two generated headers are copied byte-for-byte into a guarded build include
# tree; the sources, receipt, generator, CPP and all compile inputs are checked.
# Only ni_glue uses the established pointer qualifier compatibility option.
# The selected client brings additional RPC/network references; archive build
# and diagnostic linking do not qualify a static server or guest runtime.
option(NEXT_ENABLE_ORIGINAL_NETINFO_CLIENT
  "Build selected original NetInfo client providers" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_NETINFO_CLIENT)
  return()
endif()
if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "NetInfo client require Ninja")
endif()
file(REAL_PATH "${CMAKE_BINARY_DIR}" client_build_root)
# Reject overlap before touching a previous receipt, even on a failed configure.
if(NOT CMAKE_BINARY_DIR STREQUAL client_build_root)
  message(FATAL_ERROR "NetInfo client build path must be canonical and non-symlinked")
endif()
file(REAL_PATH "${CMAKE_CURRENT_LIST_DIR}" client_module_root)
cmake_path(IS_PREFIX client_module_root "${client_build_root}" NORMALIZE module_contains_output)
cmake_path(IS_PREFIX client_build_root "${client_module_root}" NORMALIZE output_contains_module)
if(module_contains_output OR output_contains_module)
  message(FATAL_ERROR "NetInfo client output overlaps maintained module inputs")
endif()
foreach(tool NEXT_CLANG NEXT_RUBY CMAKE_AR CMAKE_MAKE_PROGRAM)
  if(EXISTS "${${tool}}")
    file(REAL_PATH "${${tool}}" client_tool_path)
    cmake_path(IS_PREFIX client_build_root "${client_tool_path}" NORMALIZE output_contains_tool)
    if(output_contains_tool)
      message(FATAL_ERROR "NetInfo client output contains ${tool}")
    endif()
  endif()
endforeach()

foreach(item NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN NEXT_NETINFO_GENERATED_DIR)
  if(IS_DIRECTORY "${${item}}")
    file(REAL_PATH "${${item}}" ${item}_CLIENT_REAL)
    cmake_path(IS_PREFIX ${item}_CLIENT_REAL "${client_build_root}" NORMALIZE input_contains_output)
    cmake_path(IS_PREFIX client_build_root "${${item}_CLIENT_REAL}" NORMALIZE output_contains_input)
    if(input_contains_output OR output_contains_input)
      message(FATAL_ERROR "NetInfo client output overlaps ${item}")
    endif()
  endif()
endforeach()
if(EXISTS "${NEXT_NETINFO_GENERATION_RECEIPT}" AND NOT IS_DIRECTORY "${NEXT_NETINFO_GENERATION_RECEIPT}")
  file(REAL_PATH "${NEXT_NETINFO_GENERATION_RECEIPT}" generation_input_real)
  cmake_path(IS_PREFIX client_build_root "${generation_input_real}" NORMALIZE output_contains_generation_input)
  if(output_contains_generation_input)
    message(FATAL_ERROR "NetInfo output contains generation receipt")
  endif()
  file(READ "${generation_input_real}" generation_input_json)
  foreach(kind generator cpp)
    string(JSON generation_tool ERROR_VARIABLE generation_error GET "${generation_input_json}" "${kind}" source)
    if(NOT generation_error AND EXISTS "${generation_tool}")
      file(REAL_PATH "${generation_tool}" generation_tool_real)
      cmake_path(IS_PREFIX client_build_root "${generation_tool_real}" NORMALIZE output_contains_generation_tool)
      if(output_contains_generation_tool)
        message(FATAL_ERROR "NetInfo output contains generation tool")
      endif()
    endif()
  endforeach()
endif()
set(client_output_dir "${CMAKE_BINARY_DIR}/netinfo-client")
set(client_objects_json "${client_output_dir}/objects.json")
set(client_receipt "${client_output_dir}/receipt.json")
set(client_validator "${CMAKE_CURRENT_LIST_DIR}/validate-provider-outputs.rb")
if(NOT EXISTS "${client_validator}")
  message(FATAL_ERROR "NetInfo client receipt invalidation requires the output validator")
endif()
if(EXISTS "${NEXT_RUBY}" AND NOT IS_DIRECTORY "${NEXT_RUBY}")
  set(client_guard_ruby "${NEXT_RUBY}")
else()
  find_program(client_guard_ruby ruby REQUIRED)
endif()
execute_process(COMMAND "${client_guard_ruby}" "${client_validator}" --root "${client_build_root}"
  --directory "${client_output_dir}" --path "${client_receipt}"
  RESULT_VARIABLE receipt_guard_status ERROR_VARIABLE receipt_guard_error)
if(NOT receipt_guard_status EQUAL 0)
  message(FATAL_ERROR "Invalid NetInfo client receipt output: ${receipt_guard_error}")
endif()
file(REMOVE "${client_receipt}")
foreach(item NEXT_SOURCE_ROOT NEXT_LIBC_MACH_KERNEL_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN NEXT_NETINFO_GENERATED_DIR)
  if(NOT IS_DIRECTORY "${${item}}")
    message(FATAL_ERROR "NetInfo client require ${item}")
  endif()
endforeach()
add_custom_target(nextstep-original-netinfo-client-invalidate-receipt
  COMMAND "${NEXT_RUBY}" "${client_validator}" --root "${client_build_root}"
    --directory "${client_output_dir}" --path "${client_receipt}"
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${client_receipt}"
  DEPENDS "${client_validator}" VERBATIM)
foreach(target next_original_common_policy next_original_soft_float_policy next_original_legacy_diagnostics_policy)
  if(NOT TARGET ${target})
    message(FATAL_ERROR "NetInfo client require ${target}")
  endif()
endforeach()
foreach(tool NEXT_RUBY NEXT_CLANG)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR "NetInfo client require ${tool}")
  endif()
endforeach()
file(REAL_PATH "${NEXT_CLANG}" client_clang_real)
file(REAL_PATH "${NEXT_TOOLCHAIN}/bin/clang" client_toolchain_clang)
if(NOT client_clang_real STREQUAL client_toolchain_clang)
  message(FATAL_ERROR "NetInfo client require the selected NEXT_TOOLCHAIN clang")
endif()
file(REAL_PATH "${CMAKE_AR}" client_cmake_ar)
file(REAL_PATH "${NEXT_TOOLCHAIN}/bin/llvm-ar" client_toolchain_ar)
if(NOT client_cmake_ar STREQUAL client_toolchain_ar)
  message(FATAL_ERROR "NetInfo client require NEXT_TOOLCHAIN llvm-ar as CMAKE_AR")
endif()
set(client_manifest "${CMAKE_CURRENT_LIST_DIR}/libc-netinfo-client-manifest.json")
set(client_checker "${CMAKE_CURRENT_LIST_DIR}/check-netinfo-client.rb")
set(client_test "${CMAKE_CURRENT_LIST_DIR}/test-netinfo-client-inputs.rb")
set(client_nm "${NEXT_TOOLCHAIN}/bin/llvm-nm")
set(client_ar "${NEXT_TOOLCHAIN}/bin/llvm-ar")
file(REAL_PATH "${client_ar}" client_ar_real)
file(REAL_PATH "${client_nm}" client_nm_real)
foreach(path "${client_manifest}" "${client_checker}" "${client_test}" "${client_nm}" "${client_ar}" "${client_validator}")
  if(NOT EXISTS "${path}" OR IS_DIRECTORY "${path}")
    message(FATAL_ERROR "Missing NetInfo client input ${path}")
  endif()
endforeach()
if(NOT EXISTS "${NEXT_NETINFO_GENERATION_RECEIPT}" OR IS_DIRECTORY "${NEXT_NETINFO_GENERATION_RECEIPT}")
  message(FATAL_ERROR "NetInfo client requires NEXT_NETINFO_GENERATION_RECEIPT")
endif()
file(REAL_PATH "${NEXT_NETINFO_GENERATION_RECEIPT}" client_generation_receipt)
cmake_path(IS_PREFIX client_build_root "${client_generation_receipt}" NORMALIZE output_contains_receipt_input)
if(output_contains_receipt_input)
  message(FATAL_ERROR "NetInfo output contains its generation receipt input")
endif()
file(READ "${client_generation_receipt}" client_generation_json)
string(JSON client_generator GET "${client_generation_json}" generator source)
string(JSON client_cpp GET "${client_generation_json}" cpp source)
foreach(tool "${client_generator}" "${client_cpp}")
  if(NOT EXISTS "${tool}")
    message(FATAL_ERROR "Missing NetInfo generator input ${tool}")
  endif()
  file(REAL_PATH "${tool}" tool_real)
  cmake_path(IS_PREFIX client_build_root "${tool_real}" NORMALIZE output_contains_generator_tool)
  if(output_contains_generator_tool)
    message(FATAL_ERROR "NetInfo output contains a generation tool")
  endif()
endforeach()
set(client_stage "${client_output_dir}/headers")
set(client_check "${client_checker}" --manifest "${client_manifest}"
  --source-root "${NEXT_SOURCE_ROOT_CLIENT_REAL}"
  --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_CLIENT_REAL}"
  --sdk-root "${NEXT_SYSROOT_CLIENT_REAL}" --generated-root "${NEXT_NETINFO_GENERATED_DIR_CLIENT_REAL}"
  --generation-receipt "${client_generation_receipt}")
execute_process(COMMAND "${NEXT_RUBY}" ${client_check}
  RESULT_VARIABLE status ERROR_VARIABLE errors OUTPUT_VARIABLE output)
if(NOT status EQUAL 0)
  message(FATAL_ERROR "NetInfo client input identity failed: ${output}${errors}")
endif()
execute_process(COMMAND "${NEXT_RUBY}" "${client_validator}" --root "${client_build_root}"
  --directory "${client_stage}" --directory "${client_stage}/netinfo"
  --path "${client_stage}/netinfo/ni_prot.h" --path "${client_stage}/netinfo/nibind_prot.h"
  RESULT_VARIABLE stage_status ERROR_VARIABLE stage_error)
if(NOT stage_status EQUAL 0)
  message(FATAL_ERROR "Invalid NetInfo staged output: ${stage_error}")
endif()
file(MAKE_DIRECTORY "${client_stage}/netinfo")
foreach(header ni_prot.h nibind_prot.h)
  configure_file("${NEXT_NETINFO_GENERATED_DIR_CLIENT_REAL}/${header}" "${client_stage}/netinfo/${header}" COPYONLY)
endforeach()
list(APPEND client_check --stage-root "${client_stage}")
set(client_check_args --source-root "${NEXT_SOURCE_ROOT_CLIENT_REAL}" --kernel-root "${NEXT_LIBC_MACH_KERNEL_ROOT_CLIENT_REAL}" --sdk-root "${NEXT_SYSROOT_CLIENT_REAL}" --generated-root "${NEXT_NETINFO_GENERATED_DIR_CLIENT_REAL}" --stage-root "${client_stage}" --generation-receipt "${client_generation_receipt}")
execute_process(COMMAND "${NEXT_RUBY}" ${client_check} RESULT_VARIABLE stage_status ERROR_VARIABLE stage_error)
if(NOT stage_status EQUAL 0)
  message(FATAL_ERROR "NetInfo staged input identity failed: ${stage_error}")
endif()
file(READ "${client_manifest}" client_json)
string(JSON input_count LENGTH "${client_json}" inputs)
math(EXPR input_last "${input_count}-1")
set(client_inputs)
foreach(i RANGE 0 ${input_last})
  string(JSON root GET "${client_json}" inputs ${i} root)
  string(JSON path GET "${client_json}" inputs ${i} path)
  if(root STREQUAL "source")
    set(root_path "${NEXT_SOURCE_ROOT_CLIENT_REAL}")
  elseif(root STREQUAL "kernel")
    set(root_path "${NEXT_LIBC_MACH_KERNEL_ROOT_CLIENT_REAL}")
  elseif(root STREQUAL "sdk")
    set(root_path "${NEXT_SYSROOT_CLIENT_REAL}")
  elseif(root STREQUAL "generated")
    set(root_path "${NEXT_NETINFO_GENERATED_DIR_CLIENT_REAL}")
  elseif(root STREQUAL "stage")
    set(root_path "${client_stage}")
  else()
    message(FATAL_ERROR "Invalid NetInfo client input root")
  endif()
  list(APPEND client_inputs "${root_path}/${path}")
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${client_manifest}" "${client_checker}" "${client_generation_receipt}" "${client_generator}" "${client_cpp}" ${client_inputs})
add_custom_target(nextstep-original-netinfo-client-input-identity
  COMMAND "${NEXT_RUBY}" ${client_check}
  DEPENDS "${client_manifest}" "${client_checker}" "${client_generation_receipt}" "${client_generator}" "${client_cpp}" ${client_inputs} VERBATIM)
add_dependencies(nextstep-original-netinfo-client-input-identity nextstep-original-netinfo-client-invalidate-receipt)
if(NOT DEFINED NEXT_OPTIMIZATION_LEVEL OR NOT NEXT_OPTIMIZATION_LEVEL MATCHES "^(0|1)$")
  message(FATAL_ERROR "NetInfo client require NEXT_OPTIMIZATION_LEVEL=0 or 1")
endif()
if(NOT NEXT_LEGACY_DIAGNOSTICS)
  message(FATAL_ERROR "NetInfo client require NEXT_LEGACY_DIAGNOSTICS=ON for original GNU89 return diagnostics")
endif()
set(client_compile "${CMAKE_CURRENT_LIST_DIR}/compile-netinfo-client.rb")
if(NOT EXISTS "${client_compile}")
  message(FATAL_ERROR "Missing NetInfo client compile wrapper")
endif()
execute_process(COMMAND "${NEXT_RUBY}" "${client_validator}" --root "${client_build_root}"
  --directory "${client_output_dir}" --path "${client_objects_json}" --path "${client_receipt}"
  RESULT_VARIABLE output_status ERROR_VARIABLE output_errors)
if(NOT output_status EQUAL 0)
  message(FATAL_ERROR "Invalid NetInfo client output: ${output_errors}")
endif()
file(MAKE_DIRECTORY "${client_output_dir}")
set(client_base "${NEXT_SOURCE_ROOT_CLIENT_REAL}/libc-34.1/libc")
set(client_object_paths)
set(client_plan_pairs)
set(client_output_checks --path "${client_receipt}" --directory "${client_stage}" --directory "${client_stage}/netinfo" --path "${client_stage}/netinfo/ni_prot.h" --path "${client_stage}/netinfo/nibind_prot.h")
set(client_archiver "${CMAKE_CURRENT_LIST_DIR}/archive-group-providers.rb")
execute_process(COMMAND "${NEXT_RUBY}" -rrbconfig -e "print File.realpath(RbConfig.ruby)"
  OUTPUT_VARIABLE client_ruby_real RESULT_VARIABLE client_ruby_status)
if(NOT client_ruby_status EQUAL 0 OR NOT EXISTS "${client_archiver}")
  message(FATAL_ERROR "Missing NetInfo client archiver or real Ruby")
endif()
if(CMAKE_ARCHIVE_OUTPUT_DIRECTORY)
  set(client_archive_dir "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}")
else()
  set(client_archive_dir "${CMAKE_BINARY_DIR}")
endif()

foreach(group netinfo)
  set(id netinfo)
  set(client_objects)
  set(includes "${client_base}/netinfo" "${client_base}" "${NEXT_SOURCE_ROOT_CLIENT_REAL}/libc-34.1/usr.include" "${NEXT_LIBC_MACH_KERNEL_ROOT_CLIENT_REAL}" "${client_stage}" "${NEXT_NETINFO_GENERATED_DIR_CLIENT_REAL}" "${NEXT_SYSROOT_CLIENT_REAL}/usr/include/defaults")
  string(JOIN "\",\"" includes_json ${includes})
  foreach(name ni_glue ni_util ni_useful ni_prot_xdr ni_prot_clnt nb_prot_xdr)
    if(name MATCHES "^(ni_glue|ni_util|ni_useful)$")
      set(source "${client_base}/netinfo/${name}.c")
    else()
      set(source "${NEXT_NETINFO_GENERATED_DIR_CLIENT_REAL}/${name}.c")
    endif()
    set(client_compat_flag "")
    if(name STREQUAL "ni_glue")
      set(client_compat_flag "-fnext-pointer-target-qualifier-compat")
    endif()
    set(object "${client_output_dir}/${group}/${name}.c.o")
    set(sidecar "${object}.json")
    set(depfile "${object}.d")
    set(plan "${client_output_dir}/${group}-${name}-plan.json")
    execute_process(COMMAND "${NEXT_RUBY}" "${client_validator}" --root "${client_build_root}"
      --path "${plan}" --path "${object}" --path "${sidecar}" --path "${depfile}"
      RESULT_VARIABLE path_status ERROR_VARIABLE path_errors)
    if(NOT path_status EQUAL 0)
      message(FATAL_ERROR "Invalid NetInfo client object output: ${path_errors}")
    endif()
    file(GENERATE OUTPUT "${plan}" CONTENT "{\"ruby\":\"${NEXT_RUBY}\",\"checker\":\"${client_checker}\",\"manifest\":\"${client_manifest}\",\"source_root\":\"${NEXT_SOURCE_ROOT_CLIENT_REAL}\",\"kernel_root\":\"${NEXT_LIBC_MACH_KERNEL_ROOT_CLIENT_REAL}\",\"sdk_root\":\"${NEXT_SYSROOT_CLIENT_REAL}\",\"generated_root\":\"${NEXT_NETINFO_GENERATED_DIR_CLIENT_REAL}\",\"stage_root\":\"${client_stage}\",\"generation_receipt\":\"${client_generation_receipt}\",\"compiler\":\"${NEXT_CLANG}\",\"target\":\"m68k-next-nextstep\",\"profile\":\"${NEXT_OPTIMIZATION_LEVEL}\",\"source\":\"${source}\",\"object\":\"${object}\",\"sidecar\":\"${sidecar}\",\"depfile\":\"${depfile}\",\"include_dirs\":[\"${includes_json}\"],\"flags\":[\"${client_compat_flag}\",\"$<JOIN:$<TARGET_PROPERTY:next_original_common_policy,INTERFACE_COMPILE_OPTIONS>,\",\">\",\"$<JOIN:$<TARGET_PROPERTY:next_original_soft_float_policy,INTERFACE_COMPILE_OPTIONS>,\",\">\",\"$<JOIN:$<TARGET_PROPERTY:next_original_legacy_diagnostics_policy,INTERFACE_COMPILE_OPTIONS>,\",\">\"]}\n")
    add_custom_command(OUTPUT "${object}" "${sidecar}" BYPRODUCTS "${depfile}"
      COMMAND "${NEXT_RUBY}" "${client_compile}" "${plan}"
      DEPENDS nextstep-original-netinfo-client-invalidate-receipt "${source}" "${plan}" "${client_compile}" "${client_checker}" "${client_manifest}" "${NEXT_CLANG}" "${client_clang_real}" "${client_ruby_real}" "${NEXT_RUBY}" ${client_inputs}
      DEPFILE "${depfile}" VERBATIM)
    list(APPEND client_objects "${object}")
    list(APPEND client_object_paths "${object}")
    list(APPEND client_plan_pairs "\"${object}\":\"${plan}\"")
    list(APPEND client_output_checks --path "${plan}" --path "${object}" --path "${sidecar}" --path "${depfile}")
  endforeach()
  add_custom_target(next_client_${id}_compile DEPENDS ${client_objects})
  set(archive "${client_archive_dir}/${CMAKE_STATIC_LIBRARY_PREFIX}next-original-netinfo-client${CMAKE_STATIC_LIBRARY_SUFFIX}")
  add_custom_command(OUTPUT "${archive}" "${archive}.json"
    COMMAND "${CMAKE_COMMAND}" -E make_directory "${client_archive_dir}"
    COMMAND "${NEXT_RUBY}" "${client_archiver}" "${client_ar}" "${archive}" "${archive}.json" ${client_objects}
    DEPENDS nextstep-original-netinfo-client-invalidate-receipt next_client_${id}_compile
      ${client_objects} "${client_archiver}" "${client_ar}" "${client_ar_real}" "${client_ruby_real}" "${NEXT_RUBY}" VERBATIM)
  add_custom_target(next_client_${id} DEPENDS "${archive}" "${archive}.json")
  list(APPEND client_archive_pairs "\"${group}\":\"${archive}\"")
  list(APPEND client_output_checks --path "${archive}" --path "${archive}.json")
endforeach()
string(JOIN "\",\"" object_json ${client_object_paths})
string(JOIN "," plans_json ${client_plan_pairs})
string(JOIN "," archives_json ${client_archive_pairs})
file(GENERATE OUTPUT "${client_objects_json}" CONTENT "{\"object_paths\":[\"${object_json}\"],\"plans\":{${plans_json}},\"archives\":{${archives_json}}}\n")
add_custom_target(nextstep-original-netinfo-client-output-identity
  COMMAND "${NEXT_RUBY}" "${client_validator}" --root "${client_build_root}"
    --objects-json "${client_objects_json}" --directory "${client_archive_dir}" ${client_output_checks}
  DEPENDS "${client_objects_json}" "${client_validator}" VERBATIM)
add_dependencies(nextstep-original-netinfo-client-output-identity nextstep-original-netinfo-client-invalidate-receipt)
foreach(id netinfo)
  add_dependencies(next_client_${id}_compile nextstep-original-netinfo-client-input-identity nextstep-original-netinfo-client-output-identity)
  add_dependencies(next_client_${id} nextstep-original-netinfo-client-output-identity nextstep-original-netinfo-client-invalidate-receipt)
endforeach()
add_custom_target(nextstep-original-netinfo-client
  COMMAND "${NEXT_RUBY}" "${client_validator}" --root "${client_build_root}" --objects-json "${client_objects_json}" --path "${client_receipt}"
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${client_receipt}"
  COMMAND "${NEXT_RUBY}" ${client_check} --objects-json "${client_objects_json}" --nm "${client_nm}" --ar "${client_ar}" --clang "${NEXT_CLANG}" --receipt "${client_receipt}"
  DEPENDS next_client_netinfo "${client_objects_json}" "${client_checker}" "${client_nm}" "${client_nm_real}" "${client_ar}" "${client_ar_real}" "${client_ruby_real}" "${NEXT_RUBY}" ${client_inputs} VERBATIM)
add_custom_target(nextstep-test-original-netinfo-client-inputs
  COMMAND "${NEXT_RUBY}" "${client_test}" "${client_checker}" "${client_manifest}" ${client_check_args}
  DEPENDS "${client_test}" "${client_checker}" "${client_manifest}" VERBATIM)
message(STATUS "Configuring six genuine original NetInfo client members; no runtime claim")
add_custom_target(nextstep-test-original-netinfo-client-object-identity
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-netinfo-client-object-identity.rb"
    "${client_checker}" "${client_objects_json}" --manifest "${client_manifest}" ${client_check_args}
    --nm "${client_nm}" --ar "${client_ar}" --clang "${NEXT_CLANG}"
  DEPENDS nextstep-original-netinfo-client "${CMAKE_CURRENT_LIST_DIR}/test-netinfo-client-object-identity.rb" VERBATIM)
add_custom_target(nextstep-test-original-netinfo-client-provenance
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-netinfo-client-provenance.rb"
    "${client_output_dir}/netinfo-ni_glue-plan.json" "${client_manifest}" "${client_ar}" "${client_nm}" "${client_compile}" "${client_archiver}"
  DEPENDS nextstep-original-netinfo-client "${CMAKE_CURRENT_LIST_DIR}/test-netinfo-client-provenance.rb" VERBATIM)
add_custom_target(nextstep-test-original-netinfo-client-archive-evidence
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-netinfo-client-archive-evidence.rb"
    "${client_manifest}" "${client_objects_json}" "${client_checker}" "${client_ar}" "${client_archiver}"
    --manifest "${client_manifest}" ${client_check_args} --nm "${client_nm}" --clang "${NEXT_CLANG}"
  DEPENDS nextstep-original-netinfo-client "${CMAKE_CURRENT_LIST_DIR}/test-netinfo-client-archive-evidence.rb" VERBATIM)
add_custom_target(nextstep-test-original-netinfo-client-receipt-invalidation
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-netinfo-client-receipt-invalidation.rb"
    "${CMAKE_CURRENT_LIST_FILE}" "${client_manifest}" "${NEXT_SOURCE_ROOT_CLIENT_REAL}"
    "${NEXT_LIBC_MACH_KERNEL_ROOT_CLIENT_REAL}" "${NEXT_SYSROOT_CLIENT_REAL}" "${NEXT_TOOLCHAIN_CLIENT_REAL}"
    "${client_build_root}" "${NEXT_NETINFO_GENERATED_DIR_CLIENT_REAL}" "${client_generation_receipt}"
  DEPENDS "${CMAKE_CURRENT_LIST_DIR}/test-netinfo-client-receipt-invalidation.rb" "${client_manifest}" "${client_checker}" "${client_compile}" VERBATIM)
