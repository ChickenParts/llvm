# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Selected unchanged group objects; not a complete AppKit library.
option(NEXT_ENABLE_ORIGINAL_APPKIT_OBJECTS "Build selected original AppKit objects" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_APPKIT_OBJECTS)
  return()
endif()
if(NOT NEXT_OPTIMIZATION_LEVEL STREQUAL "0")
  message(FATAL_ERROR "The initial AppKit object profile uses O0")
endif()
set(appkit_source "${NEXT_SOURCE_ROOT}/appkit-105.2")
set(appkit_dir "${CMAKE_BINARY_DIR}/appkit-objects")
set(appkit_compile "${CMAKE_CURRENT_LIST_DIR}/compile-libm-provider.rb")
set(appkit_check "${CMAKE_CURRENT_LIST_DIR}/check-appkit-inputs.rb")
set(appkit_receipts "${CMAKE_CURRENT_LIST_DIR}/check-appkit-receipts.rb")
add_custom_target(nextstep-original-appkit-inputs
  COMMAND "${NEXT_RUBY}" "${appkit_check}" "${appkit_source}"
  VERBATIM)
foreach(name NXFaxPaperBox NXLazyBrowserCell QueryCell epsUtil tiffCompress tiffDir)
  set(object "${appkit_dir}/${name}.o")
  add_custom_command(OUTPUT "${object}" "${object}.provenance.json" "${object}.provenance.json.sha256"
    COMMAND "${CMAKE_COMMAND}" -E make_directory "${appkit_dir}"
    COMMAND "${CMAKE_COMMAND}" -E rm -f "${object}" "${object}.provenance.json" "${object}.provenance.json.sha256"
    COMMAND "${NEXT_RUBY}" "${appkit_compile}" "${object}.provenance.json" "${object}" "${NEXT_CLANG}"
      --target=m68k-next-nextstep "--sysroot=${NEXT_SYSROOT}"
      "-I${appkit_source}" $<TARGET_PROPERTY:next_original_common_policy,INTERFACE_COMPILE_OPTIONS>
      -MD -MF "${object}.d" -c "${appkit_source}/${name}.m" -o "${object}"
    COMMAND "${NEXT_RUBY}" "${appkit_receipts}" --seal "${object}"
    DEPENDS "${appkit_source}/${name}.m" "${appkit_source}/Makefile" "${NEXT_CLANG}" "${appkit_compile}" "${appkit_receipts}" nextstep-original-appkit-inputs
    DEPFILE "${object}.d" COMMAND_EXPAND_LISTS VERBATIM)
  if(name MATCHES "^(epsUtil|tiffCompress|tiffDir)$")
    list(APPEND appkit_other_objects "${object}")
  else()
    list(APPEND appkit_private_objects "${object}")
  endif()
endforeach()
add_custom_target(nextstep-original-appkit-private-objects
  COMMAND "${NEXT_RUBY}" "${appkit_receipts}" --check ${appkit_private_objects}
  DEPENDS ${appkit_private_objects} VERBATIM)
add_custom_target(nextstep-original-appkit-other-objects
  COMMAND "${NEXT_RUBY}" "${appkit_receipts}" --check ${appkit_other_objects}
  DEPENDS ${appkit_other_objects} VERBATIM)
