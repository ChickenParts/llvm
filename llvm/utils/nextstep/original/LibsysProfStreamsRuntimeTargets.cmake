# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Link and map-check a bounded original memory-stream PROF guest fixture.
foreach(next_required NEXT_TOOLCHAIN NEXT_CLANG NEXT_RUBY NEXT_BUILTINS_ARCHIVE
    NEXT_OPTIMIZATION_LEVEL)
  if(NOT DEFINED ${next_required} OR "${${next_required}}" STREQUAL "")
    message(FATAL_ERROR
      "LibsysProfStreamsRuntimeTargets.cmake requires ${next_required}")
  endif()
endforeach()
if(NOT TARGET next_original_policy)
  message(FATAL_ERROR
    "LibsysProfStreamsRuntimeTargets.cmake requires next_original_policy")
endif()
if(NOT TARGET nextstep-original-libsys-prof-install)
  message(FATAL_ERROR
    "LibsysProfStreamsRuntimeTargets.cmake requires nextstep-original-libsys-prof-install")
endif()
if(NOT EXISTS "${NEXT_BUILTINS_ARCHIVE}" OR IS_DIRECTORY "${NEXT_BUILTINS_ARCHIVE}")
  message(FATAL_ERROR "Invalid compiler-rt builtins archive: ${NEXT_BUILTINS_ARCHIVE}")
endif()
foreach(next_tool llvm-nm llvm-objdump)
  if(NOT EXISTS "${NEXT_TOOLCHAIN}/bin/${next_tool}" OR
     IS_DIRECTORY "${NEXT_TOOLCHAIN}/bin/${next_tool}")
    message(FATAL_ERROR "Streams runtime target requires ${NEXT_TOOLCHAIN}/bin/${next_tool}")
  endif()
endforeach()

set(NEXT_LIBSYS_PROF_STREAMS_RUNTIME_INPUT_SYSROOT "" CACHE PATH
  "Accepted original libsys PROF staged sysroot used by the streams runtime fixture")
if(NEXT_LIBSYS_PROF_STREAMS_RUNTIME_INPUT_SYSROOT)
  if(NOT IS_DIRECTORY "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_INPUT_SYSROOT}")
    message(FATAL_ERROR
      "NEXT_LIBSYS_PROF_STREAMS_RUNTIME_INPUT_SYSROOT must be an existing staged sysroot")
  endif()
  file(REAL_PATH "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_INPUT_SYSROOT}"
    NEXT_LIBSYS_PROF_STREAMS_RUNTIME_SYSROOT)
elseif(DEFINED NEXT_LIBSYS_PROF_INSTALL_SYSROOT AND
       NOT "${NEXT_LIBSYS_PROF_INSTALL_SYSROOT}" STREQUAL "")
  set(NEXT_LIBSYS_PROF_STREAMS_RUNTIME_SYSROOT
    "${NEXT_LIBSYS_PROF_INSTALL_SYSROOT}")
else()
  message(FATAL_ERROR
    "Set NEXT_LIBSYS_PROF_STREAMS_RUNTIME_INPUT_SYSROOT or include LibsysProfInstallTargets.cmake first")
endif()

set(NEXT_LIBSYS_PROF_STREAMS_RUNTIME_RECEIPT
  "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_SYSROOT}/install-receipt.json")
set(NEXT_LIBSYS_PROF_STREAMS_RUNTIME_ARCHIVE
  "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_SYSROOT}/usr/lib/libsys_p.a")
set(NEXT_LIBSYS_PROF_STREAMS_RUNTIME_GCRT0
  "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_SYSROOT}/usr/lib/gcrt0.o")
if(NEXT_LIBSYS_PROF_STREAMS_RUNTIME_INPUT_SYSROOT)
  foreach(next_input NEXT_LIBSYS_PROF_STREAMS_RUNTIME_RECEIPT
      NEXT_LIBSYS_PROF_STREAMS_RUNTIME_ARCHIVE NEXT_LIBSYS_PROF_STREAMS_RUNTIME_GCRT0)
    if(NOT EXISTS "${${next_input}}" OR IS_DIRECTORY "${${next_input}}")
      message(FATAL_ERROR "Missing accepted PROF install input ${${next_input}}")
    endif()
  endforeach()
endif()

set(NEXT_LIBSYS_PROF_STREAMS_RUNTIME_SOURCE
  "${CMAKE_CURRENT_LIST_DIR}/streams-original-runtime-smoke.c")
set(NEXT_LIBSYS_PROF_STREAMS_RUNTIME_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libsys-prof-streams-runtime.rb")
set(NEXT_LIBSYS_PROF_STREAMS_RUNTIME_LINK_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libsys-prof-install.rb")
set(NEXT_LIBSYS_PROF_STREAMS_RUNTIME_STATIC_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb")
foreach(next_input NEXT_LIBSYS_PROF_STREAMS_RUNTIME_SOURCE
    NEXT_LIBSYS_PROF_STREAMS_RUNTIME_CHECKER
    NEXT_LIBSYS_PROF_STREAMS_RUNTIME_LINK_CHECKER
    NEXT_LIBSYS_PROF_STREAMS_RUNTIME_STATIC_CHECKER)
  if(NOT EXISTS "${${next_input}}" OR IS_DIRECTORY "${${next_input}}")
    message(FATAL_ERROR "Missing streams runtime input ${${next_input}}")
  endif()
endforeach()

set(NEXT_LIBSYS_PROF_STREAMS_RUNTIME_MAP
  "${CMAKE_BINARY_DIR}/libsys-prof-streams-runtime.map")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_SOURCE}"
  "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_CHECKER}"
  "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_LINK_CHECKER}"
  "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_STATIC_CHECKER}")

add_executable(next_libsys_prof_streams_runtime_smoke EXCLUDE_FROM_ALL
  "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_SOURCE}")
target_include_directories(next_libsys_prof_streams_runtime_smoke BEFORE PRIVATE
  "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_SYSROOT}/usr/include")
target_compile_options(next_libsys_prof_streams_runtime_smoke PRIVATE
  -pg "--sysroot=${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_SYSROOT}")
target_link_options(next_libsys_prof_streams_runtime_smoke PRIVATE
  -pg "--sysroot=${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_SYSROOT}"
  "-Wl,-map,${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_MAP}")
target_link_libraries(next_libsys_prof_streams_runtime_smoke PRIVATE
  next_original_policy)
set_property(TARGET next_libsys_prof_streams_runtime_smoke APPEND PROPERTY LINK_DEPENDS
  "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_RECEIPT}"
  "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_ARCHIVE}"
  "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_GCRT0}"
  "${NEXT_BUILTINS_ARCHIVE}"
  "${NEXT_TOOLCHAIN}/bin/llvm-nm"
  "${NEXT_TOOLCHAIN}/bin/llvm-objdump"
  "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_CHECKER}"
  "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_LINK_CHECKER}"
  "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_STATIC_CHECKER}")
add_dependencies(next_libsys_prof_streams_runtime_smoke
  nextstep-original-libsys-prof-install)
add_custom_command(TARGET next_libsys_prof_streams_runtime_smoke POST_BUILD
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_STATIC_CHECKER}"
    "$<TARGET_FILE:next_libsys_prof_streams_runtime_smoke>"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_CHECKER}"
    --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
    --objdump "${NEXT_TOOLCHAIN}/bin/llvm-objdump"
    --binary "$<TARGET_FILE:next_libsys_prof_streams_runtime_smoke>"
    --map "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_MAP}"
    --archive "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_ARCHIVE}"
    --stage-root "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_SYSROOT}"
    --gcrt0 "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_GCRT0}"
    --builtins "${NEXT_BUILTINS_ARCHIVE}"
  VERBATIM)

add_custom_target(nextstep-original-libsys-prof-streams-runtime
  DEPENDS next_libsys_prof_streams_runtime_smoke)
add_dependencies(nextstep-original-libsys-prof-streams-runtime
  nextstep-original-libsys-prof-install)

add_custom_target(nextstep-test-original-libsys-prof-streams-runtime
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_CHECKER}"
    --self-test
  DEPENDS "${NEXT_LIBSYS_PROF_STREAMS_RUNTIME_CHECKER}"
  COMMENT "Checking original libsys PROF streams map provenance"
  VERBATIM)
