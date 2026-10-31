# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Selected original Makefile groups, all using the same historical headers.
option(NEXT_ENABLE_ORIGINAL_APPKIT_OBJECTS "Build original AppKit source groups" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_APPKIT_OBJECTS)
  return()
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
add_custom_target(nextstep-original-appkit-historical-headers
  COMMAND "${NEXT_RUBY}" "${historical_helper}" "${NEXT_SOURCE_ROOT}" "${NEXT_APPKIT_DPS_ROOT}" "${CMAKE_BINARY_DIR}" "${historical_manifest}" VERBATIM)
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
    string(JSON qualifier GET "${historical_json}" groups "${group}" "${name}" qualifier_compat)
    set(extra)
    if(qualifier)
      list(APPEND extra -fnext-pointer-target-qualifier-compat)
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
      DEPENDS "${source}" "${NEXT_CLANG}" "${historical_compile}" "${historical_receipts}" nextstep-original-appkit-historical-headers ${historical_mig_dependency}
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
