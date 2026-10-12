# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Build the archived cc-31.1/ld RLD PROF object pool.  The historical
# profile_ofiles recipe produces objects only; this target intentionally does
# not claim to reconstruct librld_p.a.

foreach(next_required NEXT_SOURCE_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN NEXT_CLANG NEXT_RUBY)
  if(NOT DEFINED ${next_required} OR NOT EXISTS "${${next_required}}")
    message(FATAL_ERROR "LibsysRldProfTargets.cmake requires ${next_required}")
  endif()
endforeach()
if(NOT TARGET next_original_policy)
  message(FATAL_ERROR "LibsysRldProfTargets.cmake requires next_original_policy")
endif()
if(NOT EXISTS "${NEXT_TOOLCHAIN}/bin/llvm-nm" OR
   NOT EXISTS "${NEXT_TOOLCHAIN}/bin/llvm-objdump")
  message(FATAL_ERROR "LibsysRldProfTargets.cmake requires llvm-nm and llvm-objdump")
endif()

set(NEXT_LIBSYS_RLD_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libsys-rld-prof-manifest.txt")
set(NEXT_LIBSYS_RLD_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libsys-rld-prof.rb")
set(NEXT_LIBSYS_RLD_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/build-libsys-rld-prof.rb")
set(NEXT_LIBSYS_RLD_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libsys-rld-prof.rb")
set(NEXT_LIBSYS_RLD_SOURCE_ROOT "${NEXT_SOURCE_ROOT}/cc-31.1/ld")
set(NEXT_LIBSYS_RLD_STAGE_DIR "${CMAKE_BINARY_DIR}/libsys-rld-prof/source")
set(NEXT_LIBSYS_RLD_POOL_DIR "${CMAKE_BINARY_DIR}/libsys-rld-prof/profile_obj")
set(NEXT_LIBSYS_RLD_STAGE_RECEIPT
  "${NEXT_LIBSYS_RLD_STAGE_DIR}/source-stage-receipt.json")
set(NEXT_LIBSYS_RLD_POOL_RECEIPT
  "${NEXT_LIBSYS_RLD_POOL_DIR}/profile-pool-receipt.json")
set(NEXT_LIBSYS_RLD_COMPAT_HEADERS
  mach.h mach_error.h libc.h nlist.h sys/machine.h vm/vm_prot.h
  machine/thread_status.h)

foreach(next_input NEXT_LIBSYS_RLD_MANIFEST NEXT_LIBSYS_RLD_CHECKER
    NEXT_LIBSYS_RLD_HELPER NEXT_LIBSYS_RLD_TEST NEXT_LIBSYS_RLD_SOURCE_ROOT)
  if(NOT EXISTS "${${next_input}}")
    message(FATAL_ERROR "Missing RLD PROF input ${next_input}: ${${next_input}}")
  endif()
  if(NOT next_input STREQUAL "NEXT_LIBSYS_RLD_SOURCE_ROOT" AND
     IS_DIRECTORY "${${next_input}}")
    message(FATAL_ERROR "RLD PROF input must be a file: ${${next_input}}")
  endif()
endforeach()

# Let the pinned manifest and checker provide the configure dependency list so
# adding or removing a reviewed source cannot silently leave a stale target.
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_RLD_HELPER}"
    --manifest "${NEXT_LIBSYS_RLD_MANIFEST}"
    --source-root "${NEXT_SOURCE_ROOT}" --sysroot "${NEXT_SYSROOT}" --list-inputs
  RESULT_VARIABLE NEXT_LIBSYS_RLD_INPUT_STATUS
  OUTPUT_VARIABLE NEXT_LIBSYS_RLD_INPUT_OUTPUT
  ERROR_VARIABLE NEXT_LIBSYS_RLD_INPUT_ERROR)
if(NOT NEXT_LIBSYS_RLD_INPUT_STATUS EQUAL 0)
  message(FATAL_ERROR
    "Could not validate pinned RLD PROF inputs: ${NEXT_LIBSYS_RLD_INPUT_ERROR}")
endif()
string(REPLACE "\r" "" NEXT_LIBSYS_RLD_INPUT_OUTPUT
  "${NEXT_LIBSYS_RLD_INPUT_OUTPUT}")
string(REPLACE "\n" ";" NEXT_LIBSYS_RLD_INPUTS
  "${NEXT_LIBSYS_RLD_INPUT_OUTPUT}")
list(FILTER NEXT_LIBSYS_RLD_INPUTS EXCLUDE REGEX "^$")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_LIBSYS_RLD_INPUTS} "${NEXT_LIBSYS_RLD_MANIFEST}"
  "${NEXT_LIBSYS_RLD_CHECKER}" "${NEXT_LIBSYS_RLD_HELPER}"
  "${NEXT_LIBSYS_RLD_TEST}")

set(NEXT_LIBSYS_RLD_C_SOURCES
  ld.c pass1.c objects.c sections.c cstring_literals.c symbols.c
  fvmlibs.c layout.c specs.c pass2.c generic_reloc.c rld.c sets.c
  4byte_literals.c 8byte_literals.c literal_pointers.c)
set(NEXT_LIBSYS_RLD_LOCAL_HEADERS
  ld.h pass1.h objects.h sections.h cstring_literals.h symbols.h
  fvmlibs.h layout.h specs.h pass2.h generic_reloc.h hash_string.h
  sets.h 4byte_literals.h 8byte_literals.h literal_pointers.h)
set(NEXT_LIBSYS_RLD_INCLUDE_HEADERS reloc.h rld.h)
set(NEXT_LIBSYS_RLD_STAGE_OUTPUTS "${NEXT_LIBSYS_RLD_STAGE_RECEIPT}")
set(NEXT_LIBSYS_RLD_STAGED_SOURCES)
foreach(source IN LISTS NEXT_LIBSYS_RLD_C_SOURCES)
  list(APPEND NEXT_LIBSYS_RLD_STAGED_SOURCES "${NEXT_LIBSYS_RLD_STAGE_DIR}/${source}")
  list(APPEND NEXT_LIBSYS_RLD_STAGE_OUTPUTS "${NEXT_LIBSYS_RLD_STAGE_DIR}/${source}")
endforeach()
list(APPEND NEXT_LIBSYS_RLD_STAGED_SOURCES "${NEXT_LIBSYS_RLD_STAGE_DIR}/ld_vers.c")
list(APPEND NEXT_LIBSYS_RLD_STAGE_OUTPUTS "${NEXT_LIBSYS_RLD_STAGE_DIR}/ld_vers.c")
foreach(header IN LISTS NEXT_LIBSYS_RLD_LOCAL_HEADERS)
  list(APPEND NEXT_LIBSYS_RLD_STAGE_OUTPUTS "${NEXT_LIBSYS_RLD_STAGE_DIR}/${header}")
endforeach()
foreach(header IN LISTS NEXT_LIBSYS_RLD_INCLUDE_HEADERS)
  list(APPEND NEXT_LIBSYS_RLD_STAGE_OUTPUTS "${NEXT_LIBSYS_RLD_STAGE_DIR}/include/${header}")
endforeach()
foreach(header IN LISTS NEXT_LIBSYS_RLD_COMPAT_HEADERS)
  list(APPEND NEXT_LIBSYS_RLD_STAGE_OUTPUTS
    "${NEXT_LIBSYS_RLD_STAGE_DIR}/compat/${header}")
endforeach()
list(REMOVE_ITEM NEXT_LIBSYS_RLD_STAGE_OUTPUTS "${NEXT_LIBSYS_RLD_STAGE_RECEIPT}")

add_custom_command(OUTPUT "${NEXT_LIBSYS_RLD_STAGE_RECEIPT}"
  BYPRODUCTS ${NEXT_LIBSYS_RLD_STAGE_OUTPUTS}
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_RLD_HELPER}"
    --manifest "${NEXT_LIBSYS_RLD_MANIFEST}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --sysroot "${NEXT_SYSROOT}"
    --build-root "${CMAKE_BINARY_DIR}"
    --stage-dir "${NEXT_LIBSYS_RLD_STAGE_DIR}" --stage
  DEPENDS ${NEXT_LIBSYS_RLD_INPUTS} "${NEXT_LIBSYS_RLD_MANIFEST}"
    "${NEXT_LIBSYS_RLD_CHECKER}" "${NEXT_LIBSYS_RLD_HELPER}"
  COMMENT "Staging the pinned original RLD PROF sources"
  VERBATIM)
add_custom_target(nextstep-stage-original-libsys-rld-prof
  DEPENDS "${NEXT_LIBSYS_RLD_STAGE_RECEIPT}")

add_library(next_original_libsys_rld_prof_objects OBJECT EXCLUDE_FROM_ALL
  ${NEXT_LIBSYS_RLD_STAGED_SOURCES})
set_source_files_properties(${NEXT_LIBSYS_RLD_STAGED_SOURCES}
  PROPERTIES GENERATED TRUE)
add_dependencies(next_original_libsys_rld_prof_objects
  nextstep-stage-original-libsys-rld-prof)
target_link_libraries(next_original_libsys_rld_prof_objects PRIVATE next_original_policy)
target_include_directories(next_original_libsys_rld_prof_objects BEFORE PRIVATE
  "${NEXT_LIBSYS_RLD_STAGE_DIR}/compat" "${NEXT_LIBSYS_RLD_STAGE_DIR}"
  "${NEXT_LIBSYS_RLD_STAGE_DIR}/include"
  "${NEXT_SOURCE_ROOT}/cc-31.1/include"
  "${NEXT_SYSROOT}/usr/include" "${NEXT_SYSROOT}/usr/include/ansi"
  "${NEXT_SYSROOT}/usr/include/bsd" "${NEXT_SYSROOT}/usr/include/defaults")
target_compile_options(next_original_libsys_rld_prof_objects PRIVATE
  -DRLD -pg -g -O -Wall -DTARGET_PAGESIZE=8192)
set_source_files_properties("${NEXT_LIBSYS_RLD_STAGE_DIR}/ld_vers.c"
  PROPERTIES COMPILE_OPTIONS "-fkeep-static-consts")

file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/libsys-prof-object-lists")
set(NEXT_LIBSYS_RLD_OBJECT_LIST
  "${CMAKE_BINARY_DIR}/libsys-prof-object-lists/rld.txt")
file(GENERATE OUTPUT "${NEXT_LIBSYS_RLD_OBJECT_LIST}"
  CONTENT "$<JOIN:$<TARGET_OBJECTS:next_original_libsys_rld_prof_objects>,\n>\n")

set(NEXT_LIBSYS_RLD_POOL_BYPRODUCTS)
foreach(source IN LISTS NEXT_LIBSYS_RLD_C_SOURCES)
  string(REGEX REPLACE "\\.c$" ".o" object "${source}")
  list(APPEND NEXT_LIBSYS_RLD_POOL_BYPRODUCTS
    "${NEXT_LIBSYS_RLD_POOL_DIR}/${object}")
endforeach()
list(APPEND NEXT_LIBSYS_RLD_POOL_BYPRODUCTS
  "${NEXT_LIBSYS_RLD_POOL_DIR}/ld_vers.o")

add_custom_command(OUTPUT "${NEXT_LIBSYS_RLD_POOL_RECEIPT}"
  BYPRODUCTS ${NEXT_LIBSYS_RLD_POOL_BYPRODUCTS}
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_RLD_HELPER}"
    --manifest "${NEXT_LIBSYS_RLD_MANIFEST}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --build-root "${CMAKE_BINARY_DIR}"
    --stage-dir "${NEXT_LIBSYS_RLD_STAGE_DIR}"
    --output-dir "${NEXT_LIBSYS_RLD_POOL_DIR}"
    --object-list "${NEXT_LIBSYS_RLD_OBJECT_LIST}"
    --compiler "${NEXT_CLANG}"
    --compiler-target "${CMAKE_C_COMPILER_TARGET}"
    --sysroot "${NEXT_SYSROOT}"
    --llvm-nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
    --llvm-objdump "${NEXT_TOOLCHAIN}/bin/llvm-objdump"
    --optimization-level "${NEXT_OPTIMIZATION_LEVEL}" --collect
  DEPENDS next_original_libsys_rld_prof_objects
    "${NEXT_LIBSYS_RLD_OBJECT_LIST}" "${NEXT_LIBSYS_RLD_STAGE_RECEIPT}"
    "${NEXT_LIBSYS_RLD_MANIFEST}" "${NEXT_LIBSYS_RLD_CHECKER}"
    "${NEXT_LIBSYS_RLD_HELPER}" "${NEXT_CLANG}"
    "${NEXT_TOOLCHAIN}/bin/llvm-nm" "${NEXT_TOOLCHAIN}/bin/llvm-objdump"
  COMMENT "Collecting the original RLD PROF profile_obj pool"
  VERBATIM)
add_custom_target(nextstep-original-libsys-rld-prof-pool
  DEPENDS "${NEXT_LIBSYS_RLD_POOL_RECEIPT}")

add_custom_target(nextstep-test-original-libsys-rld-prof
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_RLD_CHECKER}" --self-test
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_RLD_HELPER}" --self-test
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBSYS_RLD_TEST}"
  DEPENDS "${NEXT_LIBSYS_RLD_CHECKER}" "${NEXT_LIBSYS_RLD_HELPER}"
    "${NEXT_LIBSYS_RLD_TEST}" "${NEXT_LIBSYS_RLD_MANIFEST}"
  COMMENT "Checking the original RLD PROF recipe and source manifest"
  VERBATIM)
