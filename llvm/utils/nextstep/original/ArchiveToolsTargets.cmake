# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
option(NEXT_ENABLE_ORIGINAL_LIBC_ARCHIVE_TOOLS
  "Expose opt-in original NeXT archive/order tool and ANSI declaration targets" OFF)
if(NOT NEXT_ENABLE_ORIGINAL_LIBC_ARCHIVE_TOOLS)
  return()
endif()

set(NEXT_ARCHIVE_TOOLS_INPUT_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libc-archive-tools-inputs.txt")
set(NEXT_ARCHIVE_TOOLS_INPUT_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-archive-tools-inputs.rb")
set(NEXT_ARCHIVE_TOOLS_INPUT_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-archive-tools-inputs.rb")
set(NEXT_ARCHIVE_TOOLS_GRAPH_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-archive-tools-graph.rb")
set(NEXT_ARCHIVE_ANSI_REFERENCE_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-ansi-test-references.rb")
set(NEXT_ARCHIVE_ANSI_REFERENCE_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-ansi-test-references.rb")
set(NEXT_ARCHIVE_TOOLS_SOURCES
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/ar.c"
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/ranlib.c"
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/indr.c"
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/nm.c"
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/mlist.c"
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/getobjcseg.c"
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/mlist.h"
  "${NEXT_SOURCE_ROOT}/sgcmds-18/usr.bin/tsort/tsort.c"
  "${NEXT_SOURCE_ROOT}/libc-34.1/libc/ANSI_TEST.c"
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/Makefile"
  "${NEXT_SOURCE_ROOT}/sgcmds-18/usr.bin/tsort/Makefile"
  "${NEXT_SOURCE_ROOT}/libc-34.1/libc/Makefile"
  "${NEXT_SOURCE_ROOT}/libc-34.1/libc/ansi/Makefile"
  "${NEXT_SOURCE_ROOT}/sgcmds-18/usr.bin/lorder/Makefile"
  "${NEXT_SOURCE_ROOT}/sgcmds-18/usr.bin/vers_string/Makefile"
  "${NEXT_SOURCE_ROOT}/sgcmds-18/usr.bin/lorder/lorder.sh"
  "${NEXT_SOURCE_ROOT}/sgcmds-18/usr.bin/vers_string/vers_string.csh")
foreach(input IN LISTS NEXT_ARCHIVE_TOOLS_SOURCES)
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing original archive-tools input: ${input}")
  endif()
endforeach()
foreach(input IN ITEMS
    "${NEXT_ARCHIVE_TOOLS_INPUT_MANIFEST}"
    "${NEXT_ARCHIVE_TOOLS_INPUT_CHECKER}"
    "${NEXT_ARCHIVE_TOOLS_INPUT_TEST}"
    "${NEXT_ARCHIVE_TOOLS_GRAPH_TEST}"
    "${NEXT_ARCHIVE_ANSI_REFERENCE_CHECKER}"
    "${NEXT_ARCHIVE_ANSI_REFERENCE_TEST}")
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing maintained archive-tools policy input: ${input}")
  endif()
endforeach()
if(NOT DEFINED NEXT_LIBC_MACH_KERNEL_ROOT OR
   NOT IS_DIRECTORY "${NEXT_LIBC_MACH_KERNEL_ROOT}/kern")
  message(FATAL_ERROR
    "Original archive tools require the matching mk-108 kern headers via NEXT_LIBC_MACH_KERNEL_ROOT")
endif()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_ARCHIVE_TOOLS_SOURCES}
  "${NEXT_ARCHIVE_TOOLS_INPUT_MANIFEST}"
  "${NEXT_ARCHIVE_TOOLS_INPUT_CHECKER}"
  "${NEXT_ARCHIVE_TOOLS_INPUT_TEST}"
  "${NEXT_ARCHIVE_TOOLS_GRAPH_TEST}"
  "${NEXT_ARCHIVE_ANSI_REFERENCE_CHECKER}"
  "${NEXT_ARCHIVE_ANSI_REFERENCE_TEST}")

add_custom_target(nextstep-original-libc-archive-tools-source-identity
  COMMAND "${NEXT_RUBY}" "${NEXT_ARCHIVE_TOOLS_INPUT_CHECKER}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --manifest "${NEXT_ARCHIVE_TOOLS_INPUT_MANIFEST}"
  DEPENDS "${NEXT_ARCHIVE_TOOLS_INPUT_CHECKER}"
    "${NEXT_ARCHIVE_TOOLS_INPUT_MANIFEST}" ${NEXT_ARCHIVE_TOOLS_SOURCES}
  COMMENT "Checking original archive/order tool source and recipe identity"
  VERBATIM)

set(NEXT_ARCHIVE_TOOLS_INCLUDE_DIRS
  "${NEXT_SOURCE_ROOT}/cc-31.1/include"
  "${NEXT_SOURCE_ROOT}/libc-34.1/usr.include"
  "${NEXT_LIBC_MACH_KERNEL_ROOT}"
  "${NEXT_LIBC_MACH_KERNEL_ROOT}/kern")
foreach(include_dir IN LISTS NEXT_ARCHIVE_TOOLS_INCLUDE_DIRS)
  if(NOT IS_DIRECTORY "${include_dir}")
    message(FATAL_ERROR "Missing original archive-tools include directory: ${include_dir}")
  endif()
endforeach()

function(next_archive_tool target output)
  add_executable(${target} EXCLUDE_FROM_ALL ${ARGN})
  set_target_properties(${target} PROPERTIES OUTPUT_NAME "${output}")
  target_link_libraries(${target} PRIVATE next_original_policy)
  target_include_directories(${target} BEFORE PRIVATE
    ${NEXT_ARCHIVE_TOOLS_INCLUDE_DIRS})
  target_compile_definitions(${target} PRIVATE EXPORT_BOOLEAN)
  add_dependencies(${target}
    nextstep-original-libc-archive-tools-source-identity)
  add_custom_command(TARGET ${target} POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      --allow-fvmlib "$<TARGET_FILE:${target}>"
    VERBATIM)
endfunction()

next_archive_tool(next_original_archive_ar ar
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/ar.c")
next_archive_tool(next_original_archive_ranlib ranlib
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/ranlib.c")
target_compile_options(next_original_archive_ranlib PRIVATE
  -fgnu-implicit-function-redeclarations)
next_archive_tool(next_original_archive_indr indr
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/indr.c")
# The original nm helpers are .c files but consume Objective-C runtime type
# declarations from objc-runtime.h, so compile those unchanged inputs as ObjC.
set_source_files_properties(
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/mlist.c"
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/getobjcseg.c"
  PROPERTIES LANGUAGE OBJC)
set_source_files_properties(
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/mlist.c"
  PROPERTIES COMPILE_OPTIONS -fnext-pointer-target-qualifier-compat)
next_archive_tool(next_original_archive_nm nm
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/nm.c"
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/mlist.c"
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/getobjcseg.c")
next_archive_tool(next_original_archive_tsort tsort
  "${NEXT_SOURCE_ROOT}/sgcmds-18/usr.bin/tsort/tsort.c")
target_compile_definitions(next_original_archive_tsort PRIVATE
  NeXT_MOD __STRICT_BSD__)
target_link_libraries(next_original_archive_tsort PRIVATE sys_s)

add_library(next_original_archive_ansi_test OBJECT EXCLUDE_FROM_ALL
  "${NEXT_SOURCE_ROOT}/libc-34.1/libc/ANSI_TEST.c")
target_compile_options(next_original_archive_ansi_test PRIVATE
  -femit-all-decls -fgnu-object-redecl-qualifiers)
target_compile_definitions(next_original_archive_ansi_test PRIVATE NeXT_MOD)
target_link_libraries(next_original_archive_ansi_test PRIVATE next_original_policy)
target_include_directories(next_original_archive_ansi_test BEFORE PRIVATE
  ${NEXT_ARCHIVE_TOOLS_INCLUDE_DIRS})
add_dependencies(next_original_archive_ansi_test
  nextstep-original-libc-archive-tools-source-identity)

add_custom_target(nextstep-original-libc-archive-tools
  DEPENDS next_original_archive_ar next_original_archive_ranlib
    next_original_archive_indr next_original_archive_nm next_original_archive_tsort)
# The approved qualifier mode is scoped to the original declaration checker;
# it is not needed by the five bootstrap tools.
add_custom_target(nextstep-original-libc-archive-ansi-test
  DEPENDS next_original_archive_ansi_test)
add_custom_target(nextstep-check-original-libc-archive-ansi-test
  COMMAND "${NEXT_RUBY}" "${NEXT_ARCHIVE_ANSI_REFERENCE_CHECKER}"
    --source "${NEXT_SOURCE_ROOT}/libc-34.1/libc/ANSI_TEST.c"
    --object "$<TARGET_OBJECTS:next_original_archive_ansi_test>"
    --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
  DEPENDS next_original_archive_ansi_test
    "${NEXT_ARCHIVE_ANSI_REFERENCE_CHECKER}"
    "${NEXT_SOURCE_ROOT}/libc-34.1/libc/ANSI_TEST.c"
    "${NEXT_TOOLCHAIN}/bin/llvm-nm"
  COMMENT "Checking original ANSI_TEST undefined declaration references"
  VERBATIM)
add_custom_target(nextstep-test-original-libc-archive-ansi-references
  COMMAND "${NEXT_RUBY}" "${NEXT_ARCHIVE_ANSI_REFERENCE_TEST}"
  DEPENDS "${NEXT_ARCHIVE_ANSI_REFERENCE_CHECKER}"
    "${NEXT_ARCHIVE_ANSI_REFERENCE_TEST}"
  COMMENT "Testing original ANSI_TEST reference checker fixtures"
  VERBATIM)
add_custom_target(nextstep-test-original-libc-archive-tools
  COMMAND "${NEXT_RUBY}" "${NEXT_ARCHIVE_TOOLS_INPUT_TEST}"
  DEPENDS nextstep-original-libc-archive-tools-source-identity
    "${NEXT_ARCHIVE_TOOLS_INPUT_TEST}"
  COMMENT "Testing archive-tools source identity rejection paths"
  VERBATIM)

