# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
cmake_minimum_required(VERSION 3.20)

# This is a separate cross project, not part of the LLVM host build.
set(NEXT_TOOLCHAIN /mnt/build/llvm/metachicken-llvm CACHE PATH "LLVM toolchain")
if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "Use -G Ninja")
endif()
foreach(input NEXT_SOURCE_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN)
  if(NOT IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "${input} must name an existing external input directory")
  endif()
  file(REAL_PATH "${${input}}" ${input})
endforeach()
file(REAL_PATH "${CMAKE_BINARY_DIR}" next_output)
file(REAL_PATH /mnt/build/llvm next_allowed)
cmake_path(IS_PREFIX next_allowed "${next_output}" NORMALIZE next_allowed_output)
if(NOT next_allowed_output OR next_output STREQUAL next_allowed)
  message(FATAL_ERROR "Use a dedicated build directory below /mnt/build/llvm")
endif()
set(NEXT_SHARED_SOURCE /mnt/build/llvm/metachicken-source)
foreach(input NEXT_SOURCE_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN NEXT_SHARED_SOURCE)
  if(NOT IS_DIRECTORY "${${input}}")
    continue()
  endif()
  file(REAL_PATH "${${input}}" ${input})
  cmake_path(IS_PREFIX ${input} "${next_output}" NORMALIZE input_contains_output)
  cmake_path(IS_PREFIX next_output "${${input}}" NORMALIZE output_contains_input)
  if(input_contains_output OR output_contains_input)
    message(FATAL_ERROR "Build directory overlaps read-only ${input}")
  endif()
endforeach()

project(NeXTSTEPOriginalSources LANGUAGES C OBJC ASM)
if(NOT CMAKE_C_COMPILER_TARGET STREQUAL "m68k-next-nextstep")
  message(FATAL_ERROR "Use the maintained NeXTSTEPToolchain.cmake")
endif()
find_program(NEXT_RUBY ruby REQUIRED)
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin")
set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib")

add_library(next_original_policy INTERFACE)
set(NEXT_OPTIMIZATION_LEVEL 0 CACHE STRING "Clang optimization level for original sources")
if(NOT NEXT_OPTIMIZATION_LEVEL MATCHES "^(0|1|2|3|s|z)$")
  message(FATAL_ERROR "NEXT_OPTIMIZATION_LEVEL must be 0, 1, 2, 3, s, or z")
endif()
# GNU89/common/writable strings reflect the archived compiler recipes.
target_compile_options(next_original_policy INTERFACE
  -mcpu=M68040 -msoft-float -std=gnu89 -fcommon -fwritable-strings -fno-builtin
  -fno-stack-protector -fno-pic -fno-unwind-tables
  -fno-asynchronous-unwind-tables "-O${NEXT_OPTIMIZATION_LEVEL}")
target_link_options(next_original_policy INTERFACE -mcpu=M68040 -msoft-float -fuse-ld=lld)

option(NEXT_LEGACY_DIAGNOSTICS
  "Demote historical GNU89 return/pointer diagnostics to visible warnings" OFF)
if(NEXT_LEGACY_DIAGNOSTICS)
  target_compile_options(next_original_policy INTERFACE
    -Wno-error=return-mismatch -Wno-error=int-conversion
    -Wno-error=incompatible-function-pointer-types)
endif()

function(next_command name directory)
  set(sources ${ARGN})
  list(TRANSFORM sources PREPEND "${NEXT_SOURCE_ROOT}/${directory}/")
  add_executable(next_${name} ${sources})
  set_target_properties(next_${name} PROPERTIES OUTPUT_NAME ${name})
  target_link_libraries(next_${name} PRIVATE next_original_policy)
  add_custom_command(TARGET next_${name} POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/../check-static.rb"
      --allow-fvmlib "$<TARGET_FILE:next_${name}>"
    VERBATIM)
endfunction()

next_command(echo cmds-42/bin/echo echo.c)
next_command(wc cmds-42/usr.ucb/wc wc.c)
next_command(diff cmds-42/bin/diff diff.c diffdir.c diffreg.c diff_vers.c)
# This source predates the header's move from sys/ to mach-o/. Expose the
# unchanged original SDK header under its old name in an output-only overlay.
configure_file("${NEXT_SYSROOT}/usr/include/mach-o/loader.h"
  "${CMAKE_BINARY_DIR}/archival-include/sys/loader.h" COPYONLY)
target_include_directories(next_diff PRIVATE "${CMAKE_BINARY_DIR}/archival-include")
target_compile_definitions(next_diff PRIVATE
  DIFF="/bin/diff" DIFFH="/usr/lib/diffh" PR="/bin/pr")
next_command(diffh cmds-42/bin/diff diffh.c diffh_vers.c)
next_command(tbl cmds-42/usr.bin/tbl
  t0.c t1.c t2.c t3.c t4.c t5.c t6.c t7.c t8.c t9.c
  tb.c tc.c te.c tf.c tg.c ti.c tm.c ts.c tt.c tu.c tv.c)
target_compile_definitions(next_tbl PRIVATE NeXT_MOD __STRICT_BSD__)
next_command(dc cmds-42/usr.bin/dc dc.c)
target_compile_definitions(next_dc PRIVATE NeXT_MOD __STRICT_BSD__)
# The allocator intentionally overlays struct blk and struct wblk, an aliasing
# extension supported by its historical compiler. Preserve those accesses.
target_compile_options(next_dc PRIVATE -fno-strict-aliasing)
next_command(compress cmds-42/usr.ucb/compress compress.c)
next_command(sort sgcmds-18/usr.bin/sort sort.c)
target_compile_definitions(next_sort PRIVATE NeXT_MOD __STRICT_BSD__)
next_command(cat sgcmds-18/bin/cat cat.c)
target_compile_definitions(next_cat PRIVATE NeXT_MOD __STRICT_BSD__)
# cat's NeXT_MOD source includes <mach.h>, which the original SDK keeps in mach/.
target_include_directories(next_cat PRIVATE "${NEXT_SYSROOT}/usr/include/mach")
next_command(head cmds-42/usr.ucb/head head.c)
target_compile_definitions(next_head PRIVATE NeXT_MOD __STRICT_BSD__)
next_command(tee cmds-42/bin/tee tee.c)
next_command(uniq sgcmds-18/usr.bin/uniq uniq.c)
target_compile_definitions(next_uniq PRIVATE NeXT_MOD __STRICT_BSD__)

add_custom_target(nextstep-original-utilities
  DEPENDS next_echo next_wc next_diff next_diffh next_tbl next_dc next_compress
    next_sort next_cat next_head next_tee next_uniq)

include(LibraryTargets.cmake)
include(LibcTargets.cmake)

# The shared compiler is updated in place. Track its executable explicitly:
# unchanged command paths must not leave objects built by an older compiler.
# Track the maintained libdb overlay inputs so patch/fixture/helper edits
# re-stage. Archived recipe sources and headers are configure dependencies so
# content changes re-run the fingerprinted staging helper.
set(NEXT_LIBDB_CONFIGURE_INPUTS
  db.c dbInit.c dbError.c dbCat.c defaults.c dbUnlink.c dbLock.c dbPrint.c
  dbData.c dbExists.c dbGlobals.c db.h defaults.h internal.h)
list(TRANSFORM NEXT_LIBDB_CONFIGURE_INPUTS
  PREPEND "${NEXT_SOURCE_ROOT}/libdb-25/")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_C_COMPILER}"
  "${CMAKE_CURRENT_SOURCE_DIR}/libdb-compat.patch"
  "${CMAKE_CURRENT_SOURCE_DIR}/libdb-smoke.c"
  "${CMAKE_CURRENT_SOURCE_DIR}/prepare-libdb.rb"
  ${NEXT_LIBDB_CONFIGURE_INPUTS})
find_program(NEXT_LINKER ld64.lld HINTS "${NEXT_TOOLCHAIN}/bin"
  NO_DEFAULT_PATH REQUIRED)
execute_process(COMMAND "${CMAKE_C_COMPILER}" --target=m68k-next-nextstep
  --rtlib=compiler-rt -print-libgcc-file-name
  OUTPUT_VARIABLE NEXT_BUILTINS_ARCHIVE OUTPUT_STRIP_TRAILING_WHITESPACE
  COMMAND_ERROR_IS_FATAL ANY)
if(NOT EXISTS "${NEXT_BUILTINS_ARCHIVE}")
  message(FATAL_ERROR "Build the toolchain's NeXTSTEP compiler-rt archive first")
endif()
get_property(next_targets DIRECTORY PROPERTY BUILDSYSTEM_TARGETS)
foreach(target IN LISTS next_targets)
  get_target_property(next_sources ${target} SOURCES)
  if(next_sources)
    set_property(SOURCE ${next_sources} APPEND PROPERTY OBJECT_DEPENDS
      "${CMAKE_C_COMPILER}")
  endif()
  get_target_property(next_kind ${target} TYPE)
  if(next_kind STREQUAL "EXECUTABLE")
    set_property(TARGET ${target} APPEND PROPERTY LINK_DEPENDS
      "${CMAKE_C_COMPILER}" "${NEXT_LINKER}" "${NEXT_BUILTINS_ARCHIVE}"
      "${NEXT_SYSROOT}/usr/lib/crt0.o" "${NEXT_SYSROOT}/usr/lib/libsys_s.a")
  endif()
endforeach()

add_custom_target(nextstep-original-receipt
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/record-inputs.rb"
    --source-root "${NEXT_SOURCE_ROOT}" --sysroot "${NEXT_SYSROOT}"
    --work-dir "${CMAKE_BINARY_DIR}" --toolchain "${NEXT_TOOLCHAIN}"
  DEPENDS nextstep-original-utilities
  VERBATIM)
