# Build the archive's NeXT-flavoured generator, preserving its shipped parser.
set(NEXT_MIG_SOURCE_ROOT "" CACHE PATH "Read-only original sgcmds MIG sources")
if(NOT NEXT_MIG_SOURCE_ROOT)
  return()
endif()
file(REAL_PATH "${NEXT_MIG_SOURCE_ROOT}" NEXT_MIG_SOURCE_ROOT)
cmake_path(IS_PREFIX NEXT_MIG_SOURCE_ROOT "${output_root}" NORMALIZE migtool_contains_output)
cmake_path(IS_PREFIX output_root "${NEXT_MIG_SOURCE_ROOT}" NORMALIZE output_contains_migtool)
if(migtool_contains_output OR output_contains_migtool)
  message(FATAL_ERROR "Build output overlaps original MIG source")
endif()
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/mig-tool")
set(NEXT_MIG_LIBC_HEADERS "" CACHE PATH "Original libc headers matching the MIG archive")
if(NOT IS_DIRECTORY "${NEXT_MIG_LIBC_HEADERS}" OR NOT NEXT_KERNEL_RELEASE_DIR)
  message(FATAL_ERROR "Original MIG libc headers and verified RELEASE configuration are required")
endif()
file(REAL_PATH "${NEXT_MIG_LIBC_HEADERS}" NEXT_MIG_LIBC_HEADERS)
cmake_path(IS_PREFIX NEXT_MIG_LIBC_HEADERS "${output_root}" NORMALIZE mig_headers_contain_output)
cmake_path(IS_PREFIX output_root "${NEXT_MIG_LIBC_HEADERS}" NORMALIZE output_contains_mig_headers)
if(mig_headers_contain_output OR output_contains_mig_headers)
  message(FATAL_ERROR "Build output overlaps original MIG libc headers")
endif()
set(mig_tool_inventory "${CMAKE_CURRENT_LIST_DIR}/../mig-tool-inventory.rb")
set(mig_tool_receipt "${CMAKE_BINARY_DIR}/mig-tool/source-inventory.json")
execute_process(COMMAND "${RUBY}" "${mig_tool_inventory}" "${mig_tool_receipt}"
  "${NEXT_MIG_SOURCE_ROOT}" "${NEXT_MIG_LIBC_HEADERS}" RESULT_VARIABLE mig_tool_inventory_status)
if(NOT mig_tool_inventory_status EQUAL 0)
  message(FATAL_ERROR "Original MIG source identity failed")
endif()
add_custom_target(kernel-migcom-source-identity
  COMMAND "${RUBY}" "${mig_tool_inventory}" "${mig_tool_receipt}"
    "${NEXT_MIG_SOURCE_ROOT}" "${NEXT_MIG_LIBC_HEADERS}" VERBATIM)
add_dependencies(kernel-migcom-source-identity kernel-source-identity kernel-release-identity)
set(mig_header_flags "-I${NEXT_MIG_LIBC_HEADERS}" "-I${NEXT_MACH_ROOT}"
  "-I${NEXT_KERNEL_RELEASE_DIR}")
set(mig_tool_objects)
# cc-31.1/gcc.c supplied __GNU__; the original lexer uses it to select ANSI
# stringification instead of traditional substitution inside string literals.
foreach(name parser lexxer mig error string type routine statement global header user server utils)
  add_custom_command(OUTPUT "mig-tool/${name}.o"
    COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040
      "--sysroot=${NEXT_SYSROOT}" -std=gnu89 -O0 -fcommon -fno-builtin
      -DNeXT -DNeXT_MOD -D__GNU__ -D__STRICT_BSD__ "-I${NEXT_MIG_SOURCE_ROOT}"
      ${mig_header_flags}
      "-isystem${NEXT_SYSROOT}/usr/include/ansi" "-isystem${NEXT_SYSROOT}/usr/include/bsd"
      -MD -MF "mig-tool/${name}.d" -c "${NEXT_MIG_SOURCE_ROOT}/${name}.c"
      -o "mig-tool/${name}.o"
    DEPENDS "${NEXT_MIG_SOURCE_ROOT}/${name}.c" "${clang}" kernel-migcom-source-identity
    DEPFILE "mig-tool/${name}.d" VERBATIM)
  list(APPEND mig_tool_objects "mig-tool/${name}.o")
endforeach()
add_custom_target(kernel-migcom-target-objects DEPENDS ${mig_tool_objects})
if(NEXT_CONFIG_LEX_ARCHIVE)
  add_custom_command(OUTPUT mig-tool/migcom.m68k
    COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040
      "--sysroot=${NEXT_SYSROOT}" "-fuse-ld=${NEXT_TOOLCHAIN_ROOT}/bin/ld64.lld"
      ${mig_tool_objects} "${NEXT_CONFIG_LEX_ARCHIVE}" -o mig-tool/migcom.m68k
    DEPENDS ${mig_tool_objects} "${NEXT_CONFIG_LEX_ARCHIVE}" "${clang}"
      "${NEXT_TOOLCHAIN_ROOT}/bin/ld64.lld"
      "${NEXT_SYSROOT}/usr/lib/crt0.o" "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
    VERBATIM)
  add_custom_target(kernel-migcom-target DEPENDS mig-tool/migcom.m68k)
endif()
