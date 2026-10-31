# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
option(NEXT_ENABLE_APPKIT_HISTORICAL_RECT "Build original AppKit rect with historical headers" OFF)
if(NOT NEXT_ENABLE_APPKIT_HISTORICAL_RECT)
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
set(historical_source "${NEXT_SOURCE_ROOT}/appkit-105.2/rect.m")
set(historical_object "${CMAKE_BINARY_DIR}/appkit-historical/rect.o")
set(historical_helper "${CMAKE_CURRENT_LIST_DIR}/stage-appkit-historical-headers.rb")
set(historical_manifest "${CMAKE_CURRENT_LIST_DIR}/appkit-historical-header-manifest.json")
set(historical_compile "${CMAKE_CURRENT_LIST_DIR}/compile-libm-provider.rb")
set(historical_receipts "${CMAKE_CURRENT_LIST_DIR}/check-appkit-receipts.rb")
add_custom_target(nextstep-original-appkit-historical-headers
  COMMAND "${NEXT_RUBY}" "${historical_helper}" "${NEXT_SOURCE_ROOT}" "${NEXT_APPKIT_DPS_ROOT}" "${CMAKE_BINARY_DIR}" "${historical_manifest}" VERBATIM)
add_custom_command(OUTPUT "${historical_object}" "${historical_object}.provenance.json" "${historical_object}.provenance.json.sha256"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${CMAKE_BINARY_DIR}/appkit-historical"
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${historical_object}" "${historical_object}.provenance.json" "${historical_object}.provenance.json.sha256"
  COMMAND "${NEXT_RUBY}" "${historical_compile}" "${historical_object}.provenance.json" "${historical_object}" "${NEXT_CLANG}"
    --target=m68k-next-nextstep "--sysroot=${NEXT_SYSROOT}" "-I${NEXT_SOURCE_ROOT}/appkit-105.2"
    "-I${historical_stage}" "-I${NEXT_SOURCE_ROOT}/libc-34.1/usr.include" "-I${NEXT_APPKIT_KERNEL_ROOT}"
    -fnext-pointer-target-qualifier-compat $<TARGET_PROPERTY:next_original_common_policy,INTERFACE_COMPILE_OPTIONS>
    -MD -MF "${historical_object}.d" -c "${historical_source}" -o "${historical_object}"
  COMMAND "${NEXT_RUBY}" "${historical_receipts}" --seal "${historical_object}"
  DEPENDS "${historical_source}" "${NEXT_CLANG}" "${historical_compile}" "${historical_receipts}" nextstep-original-appkit-historical-headers
  DEPFILE "${historical_object}.d" COMMAND_EXPAND_LISTS VERBATIM)
add_custom_target(nextstep-original-appkit-historical-rect
  COMMAND "${NEXT_RUBY}" "${historical_receipts}" --check "${historical_object}"
  DEPENDS "${historical_object}" VERBATIM)
