# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Selected original Makefile groups, all using the same historical headers.
option(NEXT_ENABLE_ORIGINAL_APPKIT_OBJECTS "Build original AppKit source groups" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_APPKIT_OBJECTS)
  return()
endif()
set(historical_receipts "${CMAKE_CURRENT_LIST_DIR}/check-appkit-receipts.rb")
set(NEXT_APPKIT_MIG_RESULTS_DIR "" CACHE PATH "Guest AppKit MIG result files")
set(NEXT_APPKIT_MIG_RESULTS_TAR "" CACHE FILEPATH "Guest AppKit MIG result tar")
set(NEXT_APPKIT_MIG_RECEIPT "" CACHE FILEPATH "Guest AppKit MIG extraction receipt")
set(NEXT_APPKIT_MIG_INPUT_TAR "" CACHE FILEPATH "Guest AppKit MIG input tar")
set(NEXT_APPKIT_MIG_PREPROCESS_RECEIPT "" CACHE FILEPATH "AppKit MIG preprocessing receipt")
set(NEXT_APPKIT_MIG_TOOL "" CACHE FILEPATH "Qualified original libc migcom used by the guest")
set(NEXT_APPKIT_MIG_TOOL_RECEIPT "" CACHE FILEPATH "Original libc migcom qualification receipt")
if(NEXT_APPKIT_MIG_RESULTS_DIR AND NEXT_APPKIT_MIG_RESULTS_TAR AND NEXT_APPKIT_MIG_RECEIPT AND NEXT_APPKIT_MIG_INPUT_TAR AND NEXT_APPKIT_MIG_PREPROCESS_RECEIPT AND NEXT_APPKIT_MIG_TOOL AND NEXT_APPKIT_MIG_TOOL_RECEIPT)
  set(appkit_mig_stage "${CMAKE_BINARY_DIR}/appkit-mig")
  set(appkit_mig_manifest "${CMAKE_CURRENT_LIST_DIR}/appkit-mig-guest-inputs.json")
  set(appkit_mig_helper "${CMAKE_CURRENT_LIST_DIR}/stage-appkit-mig.rb")
  file(READ "${appkit_mig_manifest}" appkit_mig_json)
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${appkit_mig_manifest}")
  string(JSON appkit_mig_count LENGTH "${appkit_mig_json}" outputs)
  math(EXPR appkit_mig_last "${appkit_mig_count} - 1")
  foreach(index RANGE 0 ${appkit_mig_last})
    string(JSON name MEMBER "${appkit_mig_json}" outputs ${index})
    string(JSON mig_source GET "${appkit_mig_json}" outputs "${name}" source)
    list(APPEND appkit_mig_files "${appkit_mig_stage}/${name}")
    list(APPEND appkit_mig_inputs "${NEXT_APPKIT_MIG_RESULTS_DIR}/${name}" "${NEXT_SOURCE_ROOT}/appkit-105.2/${mig_source}")
  endforeach()
  add_custom_command(OUTPUT ${appkit_mig_files}
    COMMAND "${NEXT_RUBY}" "${appkit_mig_helper}" "${appkit_mig_stage}" "${NEXT_APPKIT_MIG_RESULTS_DIR}" "${NEXT_SOURCE_ROOT}/appkit-105.2"
      "${NEXT_APPKIT_MIG_TOOL}" "${NEXT_APPKIT_MIG_TOOL_RECEIPT}" "${NEXT_APPKIT_MIG_RESULTS_TAR}" "${NEXT_APPKIT_MIG_RECEIPT}"
      "${NEXT_APPKIT_MIG_INPUT_TAR}" "${NEXT_APPKIT_MIG_PREPROCESS_RECEIPT}" "${appkit_mig_manifest}"
    DEPENDS ${appkit_mig_inputs} "${NEXT_APPKIT_MIG_RESULTS_DIR}/status.log" "${NEXT_APPKIT_MIG_TOOL}"
      "${NEXT_APPKIT_MIG_RESULTS_TAR}" "${NEXT_APPKIT_MIG_RECEIPT}" "${NEXT_APPKIT_MIG_INPUT_TAR}"
      "${NEXT_APPKIT_MIG_PREPROCESS_RECEIPT}" "${NEXT_APPKIT_MIG_TOOL_RECEIPT}" "${appkit_mig_manifest}" "${appkit_mig_helper}" "${historical_receipts}" VERBATIM)
  add_custom_target(nextstep-original-appkit-mig
    COMMAND "${NEXT_RUBY}" "${historical_receipts}" --check ${appkit_mig_files} DEPENDS ${appkit_mig_files} VERBATIM)
endif()
set(NEXT_APPKIT_DPS_ROOT "${NEXT_SOURCE_ROOT}/../NeXTDPS" CACHE PATH "Original NeXTDPS archive")
set(NEXT_APPKIT_KERNEL_ROOT "${NEXT_SOURCE_ROOT}/../NeXTMach/mk-108.1" CACHE PATH "Original Mach headers")
foreach(root NEXT_APPKIT_DPS_ROOT NEXT_APPKIT_KERNEL_ROOT)
  if(NOT IS_DIRECTORY "${${root}}")
    message(FATAL_ERROR "Missing historical input root ${root}: ${${root}}")
  endif()
  file(REAL_PATH "${${root}}" input_root)
  file(REAL_PATH "${CMAKE_BINARY_DIR}" build_root)
  cmake_path(IS_PREFIX input_root "${build_root}" NORMALIZE input_contains_build)
  cmake_path(IS_PREFIX build_root "${input_root}" NORMALIZE build_contains_input)
  if(input_contains_build OR build_contains_input)
    message(FATAL_ERROR "Build directory overlaps ${root}")
  endif()
endforeach()
if(NOT NEXT_OPTIMIZATION_LEVEL STREQUAL "0")
  message(FATAL_ERROR "The initial historical AppKit profile uses O0")
endif()
set(historical_stage "${CMAKE_BINARY_DIR}/appkit-historical-headers")
set(historical_helper "${CMAKE_CURRENT_LIST_DIR}/stage-appkit-historical-headers.rb")
set(historical_manifest "${CMAKE_CURRENT_LIST_DIR}/appkit-historical-header-manifest.json")
set(historical_compile "${CMAKE_CURRENT_LIST_DIR}/compile-libm-provider.rb")
set(historical_receipts "${CMAKE_CURRENT_LIST_DIR}/check-appkit-receipts.rb")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${historical_manifest}")
file(READ "${historical_manifest}" historical_json)
string(JSON appkit_minor_version GET "${historical_json}" minor_version_string)
if(NOT appkit_minor_version MATCHES "^[0-9]+[.][0-9]+$")
  message(FATAL_ERROR "Invalid pinned original libNeXT minor version")
endif()
set(NEXT_APPKIT_WRAP_RESULTS_DIR "" CACHE PATH "Guest pswrap result files")
set(NEXT_APPKIT_WRAP_RESULTS_TAR "" CACHE FILEPATH "Guest pswrap result tar")
set(NEXT_APPKIT_WRAP_RECEIPT "" CACHE FILEPATH "Guest pswrap extraction receipt")
if(NEXT_APPKIT_WRAP_RESULTS_DIR AND NEXT_APPKIT_WRAP_RESULTS_TAR AND NEXT_APPKIT_WRAP_RECEIPT AND TARGET nextstep-original-appkit-pswrap)
  set(wrap_stage "${CMAKE_BINARY_DIR}/appkit-wraps")
  set(wrap_manifest "${CMAKE_CURRENT_LIST_DIR}/appkit-wrap-guest-inputs.json")
  set(wrap_helper "${CMAKE_CURRENT_LIST_DIR}/stage-appkit-wraps.rb")
  file(READ "${wrap_manifest}" wrap_json)
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${wrap_manifest}")
  string(JSON wrap_count LENGTH "${wrap_json}" outputs)
  math(EXPR wrap_last "${wrap_count} - 1")
  foreach(index RANGE 0 ${wrap_last})
    string(JSON name MEMBER "${wrap_json}" outputs ${index})
    string(JSON wrap_source GET "${wrap_json}" outputs "${name}" source)
    list(APPEND wrap_files "${wrap_stage}/${name}")
    list(APPEND wrap_inputs "${NEXT_APPKIT_WRAP_RESULTS_DIR}/${name}" "${NEXT_SOURCE_ROOT}/appkit-105.2/${wrap_source}")
  endforeach()
  add_custom_command(OUTPUT ${wrap_files}
    COMMAND "${NEXT_RUBY}" "${wrap_helper}" "${wrap_stage}" "${NEXT_APPKIT_WRAP_RESULTS_DIR}" "${NEXT_SOURCE_ROOT}/appkit-105.2"
      "${generator_dir}/pswrap" "${NEXT_APPKIT_WRAP_RESULTS_TAR}" "${NEXT_APPKIT_WRAP_RECEIPT}" "${wrap_manifest}"
    DEPENDS ${wrap_inputs} "${NEXT_APPKIT_WRAP_RESULTS_DIR}/status.log" "${generator_dir}/pswrap" "${NEXT_APPKIT_WRAP_RESULTS_TAR}"
      "${NEXT_APPKIT_WRAP_RECEIPT}" "${wrap_manifest}" "${wrap_helper}" "${historical_receipts}" nextstep-original-appkit-pswrap VERBATIM)
  add_custom_target(nextstep-original-appkit-wraps
    COMMAND "${NEXT_RUBY}" "${historical_receipts}" --check ${wrap_files} DEPENDS ${wrap_files} VERBATIM)
endif()
add_custom_target(nextstep-original-appkit-historical-headers
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/guard-appkit-output.rb" "${CMAKE_BINARY_DIR}/appkit-historical"
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/guard-appkit-output.rb" "${CMAKE_BINARY_DIR}/appkit-wrap-objects"
  COMMAND "${NEXT_RUBY}" "${historical_helper}" "${NEXT_SOURCE_ROOT}" "${NEXT_APPKIT_DPS_ROOT}" "${CMAKE_BINARY_DIR}" "${historical_manifest}" VERBATIM)
if(TARGET nextstep-original-appkit-wraps)
  foreach(name publicWraps.c textWraps.c graphicOps.m privateWraps.m image.m imageWraps.m packagesWraps.m wsMemoryWraps.m)
    set(source "${wrap_stage}/${name}")
    set(object "${CMAKE_BINARY_DIR}/appkit-wrap-objects/${name}.o")
    set(extra)
    if(name MATCHES "^(graphicOps|privateWraps|image|imageWraps|packagesWraps)\\.m$")
      list(APPEND extra -fnext-pointer-target-qualifier-compat)
    endif()
    add_custom_command(OUTPUT "${object}" "${object}.provenance.json" "${object}.provenance.json.sha256"
      COMMAND "${CMAKE_COMMAND}" -E make_directory "${CMAKE_BINARY_DIR}/appkit-wrap-objects"
      COMMAND "${CMAKE_COMMAND}" -E rm -f "${object}" "${object}.provenance.json" "${object}.provenance.json.sha256"
      COMMAND "${NEXT_RUBY}" "${historical_compile}" "${object}.provenance.json" "${object}" "${NEXT_CLANG}"
        --target=m68k-next-nextstep "--sysroot=${NEXT_SYSROOT}" "-I${NEXT_SOURCE_ROOT}/appkit-105.2"
        "-I${NEXT_SOURCE_ROOT}/libNeXT-52.2" "-I${historical_stage}" "-I${NEXT_SOURCE_ROOT}/libc-34.1/usr.include"
        "-I${NEXT_APPKIT_KERNEL_ROOT}" "-I${wrap_stage}" ${extra} $<TARGET_PROPERTY:next_original_common_policy,INTERFACE_COMPILE_OPTIONS>
        -MD -MF "${object}.d" -c "${source}" -o "${object}"
      COMMAND "${NEXT_RUBY}" "${historical_receipts}" --seal "${object}"
      DEPENDS "${source}" "${NEXT_CLANG}" "${historical_compile}" "${historical_receipts}"
        nextstep-original-appkit-wraps nextstep-original-appkit-historical-headers
      DEPFILE "${object}.d" COMMAND_EXPAND_LISTS VERBATIM)
    list(APPEND wrap_objects "${object}")
  endforeach()
  add_custom_target(nextstep-original-appkit-wrap-objects
    COMMAND "${NEXT_RUBY}" "${historical_receipts}" --check ${wrap_objects} DEPENDS ${wrap_objects} VERBATIM)
endif()
set(historical_mig_include)
set(historical_mig_dependency)
if(NEXT_LIBC_MACH_MIG_DIR)
  file(REAL_PATH "${NEXT_APPKIT_KERNEL_ROOT}" appkit_kernel_real)
  if(NOT appkit_kernel_real STREQUAL NEXT_LIBC_MACH_KERNEL_ROOT)
    message(FATAL_ERROR "AppKit and qualified libc MIG must use the same Mach headers")
  endif()
  set(historical_mig_include "-I${NEXT_LIBC_MACH_MIG_DIR}")
  set(historical_mig_dependency nextstep-original-libc-mach-mig-identity)
endif()
foreach(pair PUBLIC_CLASSES:public LOCAL_CLASSES:local PRIVATE_CLASSES:private OTHER_MFILES:other)
  string(REPLACE ":" ";" parts "${pair}")
  list(GET parts 0 group)
  list(GET parts 1 short)
  string(JSON count LENGTH "${historical_json}" groups "${group}")
  math(EXPR last "${count} - 1")
  set(group_objects)
  foreach(index RANGE 0 ${last})
    string(JSON name MEMBER "${historical_json}" groups "${group}" ${index})
    string(JSON needs_mig ERROR_VARIABLE missing_mig GET "${historical_json}" groups "${group}" "${name}" requires_mig)
    if(NOT missing_mig AND needs_mig AND NOT NEXT_LIBC_MACH_MIG_DIR)
      continue()
    endif()
    string(JSON needs_wraps ERROR_VARIABLE missing_wraps GET "${historical_json}" groups "${group}" "${name}" requires_wraps)
    if(NOT missing_wraps AND needs_wraps AND NOT TARGET nextstep-original-appkit-wraps)
      continue()
    endif()
    string(JSON needs_appkit_mig ERROR_VARIABLE missing_appkit_mig GET "${historical_json}" groups "${group}" "${name}" requires_appkit_mig)
    if(NOT missing_appkit_mig AND needs_appkit_mig AND NOT TARGET nextstep-original-appkit-mig)
      continue()
    endif()
    string(JSON qualifier GET "${historical_json}" groups "${group}" "${name}" qualifier_compat)
    set(extra)
    set(wrap_dependency)
    if(NOT missing_wraps AND needs_wraps)
      list(APPEND extra "-I${wrap_stage}")
      set(wrap_dependency nextstep-original-appkit-wraps)
    endif()
    if(NOT missing_appkit_mig AND needs_appkit_mig)
      list(APPEND extra "-I${appkit_mig_stage}")
      list(APPEND wrap_dependency nextstep-original-appkit-mig)
    endif()
    if(qualifier)
      list(APPEND extra -fnext-pointer-target-qualifier-compat)
    endif()
    # The parent libNeXT Makefile passes its directory-derived version to the
    # original AppKit CFLAGS. Keep that recipe input explicit and source-pinned.
    list(APPEND extra "-DMINOR_VERS_STRING=\"${appkit_minor_version}\"")
    string(JSON infer_related ERROR_VARIABLE missing_infer_related GET "${historical_json}" groups "${group}" "${name}" infer_related_result_type)
    if(NOT missing_infer_related AND NOT infer_related)
      # The current driver drops this existing frontend option. Forward it
      # explicitly until the driver regression is repaired.
      list(APPEND extra -Xclang -fno-objc-infer-related-result-type)
    endif()
    string(JSON lvalue ERROR_VARIABLE missing_lvalue GET "${historical_json}" groups "${group}" "${name}" lvalue_casts)
    if(NOT missing_lvalue AND lvalue)
      list(APPEND extra -fgnu-lvalue-casts)
    endif()
    set(source "${NEXT_SOURCE_ROOT}/appkit-105.2/${name}")
    set(object "${CMAKE_BINARY_DIR}/appkit-historical/${name}.o")
    add_custom_command(OUTPUT "${object}" "${object}.provenance.json" "${object}.provenance.json.sha256"
      COMMAND "${CMAKE_COMMAND}" -E make_directory "${CMAKE_BINARY_DIR}/appkit-historical"
      COMMAND "${CMAKE_COMMAND}" -E rm -f "${object}" "${object}.provenance.json" "${object}.provenance.json.sha256"
      COMMAND "${NEXT_RUBY}" "${historical_compile}" "${object}.provenance.json" "${object}" "${NEXT_CLANG}"
        --target=m68k-next-nextstep "--sysroot=${NEXT_SYSROOT}" "-I${NEXT_SOURCE_ROOT}/appkit-105.2"
        "-I${historical_stage}" "-I${NEXT_SOURCE_ROOT}/libc-34.1/usr.include" "-I${NEXT_APPKIT_KERNEL_ROOT}" ${historical_mig_include}
        ${extra} $<TARGET_PROPERTY:next_original_common_policy,INTERFACE_COMPILE_OPTIONS>
        -MD -MF "${object}.d" -c "${source}" -o "${object}"
      COMMAND "${NEXT_RUBY}" "${historical_receipts}" --seal "${object}"
      DEPENDS "${source}" "${NEXT_CLANG}" "${historical_compile}" "${historical_receipts}" nextstep-original-appkit-historical-headers ${historical_mig_dependency} ${wrap_dependency}
      DEPFILE "${object}.d" COMMAND_EXPAND_LISTS VERBATIM)
    list(APPEND group_objects "${object}")
  endforeach()
  add_custom_target(nextstep-original-appkit-${short}-objects
    COMMAND "${NEXT_RUBY}" "${historical_receipts}" --check ${group_objects}
    DEPENDS ${group_objects} VERBATIM)
endforeach()
add_custom_target(nextstep-original-appkit-objects
  COMMAND "${CMAKE_COMMAND}" -E echo "Incomplete: original wrap and MIG generated inputs, historical defaults and Mach interfaces, and remaining source/compiler diagnostics must be resolved before all 115 sources can compile."
  COMMAND "${CMAKE_COMMAND}" -E false
  DEPENDS nextstep-original-appkit-public-objects nextstep-original-appkit-local-objects nextstep-original-appkit-private-objects nextstep-original-appkit-other-objects VERBATIM)
