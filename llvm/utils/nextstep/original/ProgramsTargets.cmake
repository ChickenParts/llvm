# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# AWK's archived program recipe has host-side parser-table generators and
# separate target-side object compilation. This module does not link or claim
# guest acceptance for the executable.

set(NEXT_AWK_SOURCE_DIR "${NEXT_SOURCE_ROOT}/sgcmds-18/bin/awk")
set(NEXT_AWK_ADAPTER_HELPER "${CMAKE_CURRENT_LIST_DIR}/prepare-awk.rb")
set(NEXT_AWK_ADAPTER_TEST "${CMAKE_CURRENT_LIST_DIR}/test-awk-adapter.rb")
set(NEXT_AWK_GENERATED_DIR "${CMAKE_BINARY_DIR}/awk-host-stages-v3")

# Exact `CFILES` assignment in sgcmds-18/bin/awk/Makefile.
set(NEXT_AWK_CFILES
  b.c lib.c main.c parse.c freeze.c run.c token.c tran.c)

foreach(tool_var NEXT_AWK_HOST_CC NEXT_AWK_HOST_BISON NEXT_AWK_HOST_FLEX
                 NEXT_AWK_HOST_EX)
  if(NOT DEFINED ${tool_var} OR "${${tool_var}}" STREQUAL "")
    if(tool_var STREQUAL "NEXT_AWK_HOST_CC")
      find_program(NEXT_AWK_HOST_CC NAMES cc REQUIRED)
    elseif(tool_var STREQUAL "NEXT_AWK_HOST_BISON")
      find_program(NEXT_AWK_HOST_BISON NAMES bison REQUIRED)
    elseif(tool_var STREQUAL "NEXT_AWK_HOST_FLEX")
      find_program(NEXT_AWK_HOST_FLEX NAMES flex REQUIRED)
    else()
      find_program(NEXT_AWK_HOST_EX NAMES ex REQUIRED)
    endif()
  endif()
endforeach()

set(NEXT_AWK_GENERATED_OUTPUTS
  "${NEXT_AWK_GENERATED_DIR}/awk.def"
  "${NEXT_AWK_GENERATED_DIR}/awk.h"
  "${NEXT_AWK_GENERATED_DIR}/awk.lx.c"
  "${NEXT_AWK_GENERATED_DIR}/b.c"
  "${NEXT_AWK_GENERATED_DIR}/lib.c"
  "${NEXT_AWK_GENERATED_DIR}/main.c"
  "${NEXT_AWK_GENERATED_DIR}/parse.c"
  "${NEXT_AWK_GENERATED_DIR}/freeze.c"
  "${NEXT_AWK_GENERATED_DIR}/run.c"
  "${NEXT_AWK_GENERATED_DIR}/tran.c"
  "${NEXT_AWK_GENERATED_DIR}/proctab.c"
  "${NEXT_AWK_GENERATED_DIR}/token.c"
  "${NEXT_AWK_GENERATED_DIR}/y.tab.c"
  "${NEXT_AWK_GENERATED_DIR}/y.tab.h"
  "${NEXT_AWK_GENERATED_DIR}/inputs.json"
  "${NEXT_AWK_GENERATED_DIR}/.prepare-awk-fingerprint")
set(NEXT_AWK_GENERATOR_INPUTS
  "${NEXT_AWK_SOURCE_DIR}/Makefile"
  "${NEXT_AWK_SOURCE_DIR}/awk.g.y"
  "${NEXT_AWK_SOURCE_DIR}/awk.lx.l"
  "${NEXT_AWK_SOURCE_DIR}/awk.def"
  "${NEXT_AWK_SOURCE_DIR}/proc.c"
  "${NEXT_AWK_SOURCE_DIR}/token.c"
  "${NEXT_AWK_SOURCE_DIR}/tokenscript"
  "${NEXT_AWK_ADAPTER_HELPER}")
foreach(source IN LISTS NEXT_AWK_CFILES)
  list(APPEND NEXT_AWK_GENERATOR_INPUTS "${NEXT_AWK_SOURCE_DIR}/${source}")
endforeach()
foreach(input IN LISTS NEXT_AWK_GENERATOR_INPUTS)
  if(NOT EXISTS "${input}" OR IS_DIRECTORY "${input}")
    message(FATAL_ERROR "Missing original AWK recipe input: ${input}")
  endif()
endforeach()

add_custom_command(OUTPUT ${NEXT_AWK_GENERATED_OUTPUTS}
  COMMAND "${NEXT_RUBY}" "${NEXT_AWK_ADAPTER_HELPER}"
    --source-dir "${NEXT_AWK_SOURCE_DIR}"
    --work-dir "${NEXT_AWK_GENERATED_DIR}"
    --cc "${NEXT_AWK_HOST_CC}"
    --bison "${NEXT_AWK_HOST_BISON}"
    --flex "${NEXT_AWK_HOST_FLEX}"
    --ex "${NEXT_AWK_HOST_EX}"
  DEPENDS ${NEXT_AWK_GENERATOR_INPUTS}
  COMMENT "Generate original AWK parser and host proctab inputs"
  VERBATIM)
add_custom_target(nextstep-original-awk-host-stage
  DEPENDS ${NEXT_AWK_GENERATED_OUTPUTS})

set_source_files_properties(
  "${NEXT_AWK_GENERATED_DIR}/awk.lx.c"
  "${NEXT_AWK_GENERATED_DIR}/b.c"
  "${NEXT_AWK_GENERATED_DIR}/lib.c"
  "${NEXT_AWK_GENERATED_DIR}/main.c"
  "${NEXT_AWK_GENERATED_DIR}/parse.c"
  "${NEXT_AWK_GENERATED_DIR}/freeze.c"
  "${NEXT_AWK_GENERATED_DIR}/run.c"
  "${NEXT_AWK_GENERATED_DIR}/tran.c"
  "${NEXT_AWK_GENERATED_DIR}/proctab.c"
  "${NEXT_AWK_GENERATED_DIR}/token.c"
  "${NEXT_AWK_GENERATED_DIR}/y.tab.c"
  PROPERTIES GENERATED TRUE)

set(NEXT_AWK_OBJECT_SOURCES)
foreach(source IN LISTS NEXT_AWK_CFILES)
  list(APPEND NEXT_AWK_OBJECT_SOURCES "${NEXT_AWK_GENERATED_DIR}/${source}")
endforeach()
list(APPEND NEXT_AWK_OBJECT_SOURCES
  "${NEXT_AWK_GENERATED_DIR}/awk.lx.c"
  "${NEXT_AWK_GENERATED_DIR}/proctab.c"
  "${NEXT_AWK_GENERATED_DIR}/y.tab.c")

add_library(next_awk_objects OBJECT EXCLUDE_FROM_ALL ${NEXT_AWK_OBJECT_SOURCES})
add_dependencies(next_awk_objects nextstep-original-awk-host-stage)
target_include_directories(next_awk_objects BEFORE PRIVATE
  "${NEXT_AWK_GENERATED_DIR}"
  "${NEXT_AWK_SOURCE_DIR}")
target_compile_definitions(next_awk_objects PRIVATE NeXT_MOD __STRICT_BSD__)
target_compile_options(next_awk_objects PRIVATE -std=gnu89 -g -fwritable-strings)
target_link_libraries(next_awk_objects PRIVATE next_original_policy)
add_custom_target(nextstep-original-awk-object-check
  DEPENDS next_awk_objects nextstep-original-awk-host-stage)

if(NEXT_LINKER AND NEXT_BUILTINS_ARCHIVE)
  add_executable(next_awk EXCLUDE_FROM_ALL $<TARGET_OBJECTS:next_awk_objects>)
  set_target_properties(next_awk PROPERTIES OUTPUT_NAME awk)
  # This SDK exposes exp/log/sqrt through libsys_s rather than a separate
  # libm import archive. Keep the normal driver's original SDK runtime link.
  target_link_libraries(next_awk PRIVATE next_original_policy)
  add_custom_command(TARGET next_awk POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      --allow-fvmlib "$<TARGET_FILE:next_awk>"
    VERBATIM)
  add_custom_target(nextstep-original-awk DEPENDS next_awk)
endif()

add_custom_target(nextstep-test-original-awk-adapter
  COMMAND "${NEXT_RUBY}" "${NEXT_AWK_ADAPTER_TEST}"
    --source-dir "${NEXT_AWK_SOURCE_DIR}"
    --work-dir "${CMAKE_BINARY_DIR}/awk-adapter-test"
    --cc "${NEXT_AWK_HOST_CC}"
    --bison "${NEXT_AWK_HOST_BISON}"
    --flex "${NEXT_AWK_HOST_FLEX}"
    --ex "${NEXT_AWK_HOST_EX}"
    --helper "${NEXT_AWK_ADAPTER_HELPER}"
  DEPENDS "${NEXT_AWK_ADAPTER_HELPER}" "${NEXT_AWK_ADAPTER_TEST}"
  VERBATIM)
