# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Output-only maintained build for the original sgcmds-18 Bourne shell.
set(NEXT_SHELL_SOURCE_DIR "${NEXT_SOURCE_ROOT}/sgcmds-18/bin/sh")
set(NEXT_SHELL_WAIT_HEADER "${NEXT_SYSROOT}/usr/include/bsd/sys/wait.h")
set(NEXT_SHELL_TIME_HEADER "${NEXT_SYSROOT}/usr/include/bsd/sys/time.h")
set(NEXT_SHELL_RESOURCE_HEADER "${NEXT_SYSROOT}/usr/include/bsd/sys/resource.h")
set(NEXT_SHELL_STAGE_DIR "${CMAKE_BINARY_DIR}/sgcmds-18-shell-stage")
set(NEXT_SHELL_ADAPTER_HELPER "${CMAKE_CURRENT_LIST_DIR}/prepare-shell.rb")
set(NEXT_SHELL_ADAPTER_TEST "${CMAKE_CURRENT_LIST_DIR}/test-shell-adapter.rb")

# Exact ordered CFILES/HFILES assignments from sgcmds-18/bin/sh/Makefile.
set(NEXT_SHELL_CFILES
  setbrk.c blok.c stak.c cmd.c fault.c main.c word.c string.c name.c args.c
  xec.c service.c error.c io.c print.c macro.c expand.c ctype.c msg.c test.c
  defs.c hash.c hashserv.c pwd.c func.c jobs.c homedir.c echo.c ulimit.c
  malloc.c calloc.c)
set(NEXT_SHELL_HFILES
  brkincr.h defs.h mac.h name.h sym.h ctype.h hash.h mode.h stak.h timeout.h)

if(NOT IS_DIRECTORY "${NEXT_SHELL_SOURCE_DIR}")
  message(FATAL_ERROR "Missing original shell source directory: ${NEXT_SHELL_SOURCE_DIR}")
endif()
foreach(input NEXT_SHELL_ADAPTER_HELPER NEXT_SHELL_ADAPTER_TEST NEXT_CLANG NEXT_RUBY)
  if(NOT EXISTS "${${input}}" OR IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "Missing original shell input ${input}: ${${input}}")
  endif()
endforeach()
foreach(input NEXT_SHELL_WAIT_HEADER NEXT_SHELL_TIME_HEADER NEXT_SHELL_RESOURCE_HEADER)
  if(NOT EXISTS "${${input}}" OR IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "Missing NeXT SDK header input ${input}: ${${input}}")
  endif()
endforeach()
foreach(input Makefile ${NEXT_SHELL_CFILES} ${NEXT_SHELL_HFILES})
  if(NOT EXISTS "${NEXT_SHELL_SOURCE_DIR}/${input}" OR
     IS_DIRECTORY "${NEXT_SHELL_SOURCE_DIR}/${input}")
    message(FATAL_ERROR "Missing archived shell recipe input: ${NEXT_SHELL_SOURCE_DIR}/${input}")
  endif()
endforeach()

execute_process(
  COMMAND git -C "${CMAKE_SOURCE_DIR}" rev-parse HEAD
  OUTPUT_VARIABLE NEXT_SHELL_OVERLAY_GIT_HASH
  OUTPUT_STRIP_TRAILING_WHITESPACE
  RESULT_VARIABLE NEXT_SHELL_GIT_RESULT)
string(LENGTH "${NEXT_SHELL_OVERLAY_GIT_HASH}" NEXT_SHELL_GIT_HASH_LENGTH)
if(NOT NEXT_SHELL_GIT_RESULT EQUAL 0 OR
   NOT NEXT_SHELL_GIT_HASH_LENGTH EQUAL 40 OR
   NOT NEXT_SHELL_OVERLAY_GIT_HASH MATCHES "^[0-9a-f]+$")
  message(FATAL_ERROR "Could not identify the maintained LLVM overlay Git revision")
endif()

set(NEXT_SHELL_GENERATED_FILES)
foreach(source IN LISTS NEXT_SHELL_CFILES NEXT_SHELL_HFILES)
  list(APPEND NEXT_SHELL_GENERATED_FILES "${NEXT_SHELL_STAGE_DIR}/${source}")
endforeach()
list(APPEND NEXT_SHELL_GENERATED_FILES
  "${NEXT_SHELL_STAGE_DIR}/vers.c"
  "${NEXT_SHELL_STAGE_DIR}/inputs.json"
  "${NEXT_SHELL_STAGE_DIR}/.prepare-shell-fingerprint")
set(NEXT_SHELL_CONFIGURE_INPUTS
  "${NEXT_SHELL_SOURCE_DIR}/Makefile"
  "${NEXT_SHELL_WAIT_HEADER}"
  "${NEXT_SHELL_TIME_HEADER}"
  "${NEXT_SHELL_RESOURCE_HEADER}"
  "${NEXT_SHELL_ADAPTER_HELPER}"
  "${NEXT_SHELL_ADAPTER_TEST}")
foreach(input IN LISTS NEXT_SHELL_CFILES NEXT_SHELL_HFILES)
  list(APPEND NEXT_SHELL_CONFIGURE_INPUTS "${NEXT_SHELL_SOURCE_DIR}/${input}")
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_SHELL_CONFIGURE_INPUTS})

execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_SHELL_ADAPTER_HELPER}"
    --source-dir "${NEXT_SHELL_SOURCE_DIR}"
    --output-dir "${NEXT_SHELL_STAGE_DIR}"
    --cmake-file "${CMAKE_CURRENT_LIST_FILE}"
    --overlay-git-hash "${NEXT_SHELL_OVERLAY_GIT_HASH}"
    --wait-header "${NEXT_SHELL_WAIT_HEADER}"
    --time-header "${NEXT_SHELL_TIME_HEADER}"
    --resource-header "${NEXT_SHELL_RESOURCE_HEADER}"
    --compiler "${NEXT_CLANG}"
    --optimization-level "${NEXT_OPTIMIZATION_LEVEL}"
  RESULT_VARIABLE NEXT_SHELL_ADAPTER_RESULT)
if(NOT NEXT_SHELL_ADAPTER_RESULT EQUAL 0)
  message(FATAL_ERROR "Could not stage the pinned original shell recipe")
endif()

set_source_files_properties(${NEXT_SHELL_GENERATED_FILES} PROPERTIES GENERATED TRUE)
set(NEXT_SHELL_OBJECT_SOURCES)
foreach(source IN LISTS NEXT_SHELL_CFILES)
  list(APPEND NEXT_SHELL_OBJECT_SOURCES "${NEXT_SHELL_STAGE_DIR}/${source}")
endforeach()
list(APPEND NEXT_SHELL_OBJECT_SOURCES "${NEXT_SHELL_STAGE_DIR}/vers.c")

add_custom_target(nextstep-original-shell-stage
  DEPENDS ${NEXT_SHELL_GENERATED_FILES})
add_library(next_shell_objects OBJECT EXCLUDE_FROM_ALL ${NEXT_SHELL_OBJECT_SOURCES})
add_dependencies(next_shell_objects nextstep-original-shell-stage)
target_include_directories(next_shell_objects BEFORE PRIVATE
  "${NEXT_SHELL_STAGE_DIR}" "${NEXT_SHELL_SOURCE_DIR}")
target_compile_definitions(next_shell_objects PRIVATE
  NeXT_MOD __STRICT_BSD__ NICE NICEVAL=4 JOBS BERKELEY BRL TILDE_SUB MACH)
target_compile_options(next_shell_objects PRIVATE -g -fwritable-strings)
target_link_libraries(next_shell_objects PRIVATE next_original_policy)
add_custom_target(nextstep-original-shell-object-check
  DEPENDS next_shell_objects nextstep-original-shell-stage)

add_custom_target(nextstep-test-original-shell-adapter
  COMMAND "${NEXT_RUBY}" "${NEXT_SHELL_ADAPTER_TEST}"
    --helper "${NEXT_SHELL_ADAPTER_HELPER}"
    --source-dir "${NEXT_SHELL_SOURCE_DIR}"
    --cmake-file "${CMAKE_CURRENT_LIST_FILE}"
    --overlay-git-hash "${NEXT_SHELL_OVERLAY_GIT_HASH}"
    --wait-header "${NEXT_SHELL_WAIT_HEADER}"
    --time-header "${NEXT_SHELL_TIME_HEADER}"
    --resource-header "${NEXT_SHELL_RESOURCE_HEADER}"
    --compiler "${NEXT_CLANG}"
    --optimization-level "${NEXT_OPTIMIZATION_LEVEL}"
  DEPENDS ${NEXT_SHELL_CONFIGURE_INPUTS}
  COMMENT "Checking original shell source staging, Makefile recipe and provenance"
  VERBATIM)

# The completed application uses the original combined crt0 object and the
# rebuilt full static libc archive. Never inherit the SDK dynamic runtime.
if(TARGET next_original_libc_static AND
   TARGET nextstep-original-libc-csu-relocatable AND
   DEFINED NEXT_LIBC_CSU_COMBINE_ATTEMPT)
  set_source_files_properties("${NEXT_LIBC_CSU_COMBINE_ATTEMPT}"
    PROPERTIES GENERATED TRUE EXTERNAL_OBJECT TRUE)
  add_executable(next_shell EXCLUDE_FROM_ALL
    "${NEXT_LIBC_CSU_COMBINE_ATTEMPT}" $<TARGET_OBJECTS:next_shell_objects>)
  set_target_properties(next_shell PROPERTIES OUTPUT_NAME sh)
  set_target_properties(next_shell PROPERTIES LINKER_LANGUAGE C)
  target_link_options(next_shell PRIVATE -nostdlib)
  target_link_libraries(next_shell PRIVATE next_original_policy next_original_libc_static)
  add_dependencies(next_shell nextstep-original-libc-csu-relocatable)
  add_custom_command(TARGET next_shell POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      "$<TARGET_FILE:next_shell>"
    VERBATIM)
  add_custom_target(nextstep-original-shell DEPENDS next_shell)
endif()
