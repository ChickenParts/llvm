# Original MIG rules: native Clang preprocessing, original migcom execution.
if(NOT NEXT_KERNEL_RELEASE_DIR)
  return()
endif()
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/mig-inputs")
set(mig_preprocessed)
foreach(interface mach kern_server kern_server_reply)
  if(interface STREQUAL "mach")
    set(definition "${NEXT_MACH_ROOT}/kern/mach.defs")
    set(server_flag -DKERNEL_SERVER)
  else()
    set(definition "${NEXT_MACH_ROOT}/kernserv/${interface}.defs")
    set(server_flag)
  endif()
  add_custom_command(OUTPUT "mig-inputs/${interface}.i"
    COMMAND "${clang}" --target=m68k-next-nextstep -E -x c -nostdinc
      "-I${NEXT_KERNEL_RELEASE_DIR}" "-I${NEXT_MACH_ROOT}" "-I${NEXT_MACH_ROOT}/kern"
      -DNeXT -DKERNEL ${server_flag} -MD -MF "mig-inputs/${interface}.d"
      "${definition}" -o "mig-inputs/${interface}.i"
    DEPENDS "${definition}" "${clang}" "${NEXT_KERNEL_RELEASE_RECEIPT}"
    DEPFILE "mig-inputs/${interface}.d" VERBATIM)
  list(APPEND mig_preprocessed "mig-inputs/${interface}.i")
endforeach()
add_custom_target(kernel-mig-preprocess DEPENDS ${mig_preprocessed})
add_dependencies(kernel-mig-preprocess kernel-source-identity kernel-release-identity)

set(NEXT_KERNEL_MIG_DIR "" CACHE PATH "Verified original migcom C/header outputs")
if(NEXT_KERNEL_MIG_DIR)
  file(REAL_PATH "${NEXT_KERNEL_MIG_DIR}" NEXT_KERNEL_MIG_DIR)
  cmake_path(IS_PREFIX NEXT_KERNEL_MIG_DIR "${output_root}" NORMALIZE mig_contains_output)
  cmake_path(IS_PREFIX output_root "${NEXT_KERNEL_MIG_DIR}" NORMALIZE output_contains_mig)
  if(mig_contains_output OR output_contains_mig)
    message(FATAL_ERROR "Build output overlaps read-only MIG inputs")
  endif()
  if(NOT EXISTS "${NEXT_KERNEL_MIG_DIR}/receipt.json")
    message(FATAL_ERROR "Original MIG receipt.json is required")
  endif()
  add_custom_target(kernel-mig-identity
    COMMAND "${RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../generated-mig.rb"
      "${NEXT_MACH_ROOT}" "${NEXT_KERNEL_MIG_DIR}" "${CMAKE_BINARY_DIR}/mig-inputs"
      "${NEXT_KERNEL_RELEASE_RECEIPT}" "${clang}"
    VERBATIM)
  add_dependencies(kernel-mig-identity kernel-mig-preprocess)
  # Original archive headers keep precedence; only missing generated includes
  # are supplied from the qualified output root.
  set(kernel_mig_includes "-I${NEXT_KERNEL_MIG_DIR}")
  set(kernel_mig_dependencies kernel-mig-identity)
endif()
