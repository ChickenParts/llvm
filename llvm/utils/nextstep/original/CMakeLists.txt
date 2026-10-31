# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
cmake_minimum_required(VERSION 3.20)

# This is a separate cross project, not part of the LLVM host build.
set(NEXT_TOOLCHAIN /mnt/build/llvm/metachicken-llvm CACHE PATH "LLVM toolchain")
set(NEXT_LINKER "${NEXT_TOOLCHAIN}/bin/ld64.lld" CACHE FILEPATH
  "ld64.lld executable (defaults to NEXT_TOOLCHAIN)")
set(NEXT_LIBC_ANSI_SYSTEM_ARCHIVE "${NEXT_SYSROOT}/usr/lib/libsys_s.a"
  CACHE FILEPATH "NeXTSTEP SDK libsys_s.a import archive for libc/ansi guest fixture")
if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "Use -G Ninja")
endif()
foreach(input NEXT_SOURCE_ROOT NEXT_SYSROOT NEXT_TOOLCHAIN)
  if(NOT IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "${input} must name an existing external input directory")
  endif()
  file(REAL_PATH "${${input}}" ${input})
endforeach()
if(NOT EXISTS "${NEXT_LINKER}" OR IS_DIRECTORY "${NEXT_LINKER}")
  message(FATAL_ERROR "NEXT_LINKER must name an existing ld64.lld: ${NEXT_LINKER}")
endif()
file(REAL_PATH "${NEXT_LINKER}" NEXT_LINKER_REAL)
file(REAL_PATH "${CMAKE_BINARY_DIR}" next_output)
file(REAL_PATH /mnt/build/llvm next_allowed)
cmake_path(IS_PREFIX next_allowed "${next_output}" NORMALIZE next_allowed_output)
if(NOT next_allowed_output OR next_output STREQUAL next_allowed)
  message(FATAL_ERROR "Use a dedicated build directory below /mnt/build/llvm")
endif()
cmake_path(IS_PREFIX next_output "${NEXT_LINKER_REAL}" NORMALIZE output_contains_linker)
cmake_path(IS_PREFIX NEXT_LINKER_REAL "${next_output}" NORMALIZE linker_contains_output)
if(output_contains_linker OR linker_contains_output)
  message(FATAL_ERROR "Build directory must not overlap NEXT_LINKER")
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

if(NEXT_LIBC_ANSI_SYSTEM_ARCHIVE)
  if(NOT EXISTS "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE}" OR
     IS_DIRECTORY "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE}")
    message(STATUS
      "SDK libsys_s.a is unavailable for guest fixture imports")
    set(NEXT_LIBC_ANSI_SYSTEM_ARCHIVE "")
  else()
    file(REAL_PATH "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE}"
      NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL)
    cmake_path(IS_PREFIX next_output "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}"
      NORMALIZE output_contains_ansi_system_archive)
    cmake_path(IS_PREFIX NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL "${next_output}"
      NORMALIZE ansi_system_archive_contains_output)
    if(output_contains_ansi_system_archive OR ansi_system_archive_contains_output)
      message(FATAL_ERROR
        "Build directory must not overlap NEXT_LIBC_ANSI_SYSTEM_ARCHIVE")
    endif()
  endif()
endif()

project(NeXTSTEPOriginalSources LANGUAGES C OBJC ASM)
if(NOT CMAKE_C_COMPILER_TARGET STREQUAL "m68k-next-nextstep")
  message(FATAL_ERROR "Use the maintained NeXTSTEPToolchain.cmake")
endif()
if(NEXT_ENABLE_HISTORICAL_SOURCE_ADAPTERS)
  message(FATAL_ERROR
    "Historical consumer source adapters are disabled: they rewrite archived C, headers, or assembly instead of compiling original inputs. Use byte-identical source staging and native compiler support.")
endif()
set(NEXT_CLANG "${NEXT_TOOLCHAIN}/bin/clang" CACHE FILEPATH
  "Clang executable (runtime tools remain from NEXT_TOOLCHAIN)")
if(NOT EXISTS "${NEXT_CLANG}" OR IS_DIRECTORY "${NEXT_CLANG}")
  message(FATAL_ERROR "NEXT_CLANG must name an existing Clang executable")
endif()
file(REAL_PATH "${NEXT_TOOLCHAIN}/bin/clang" NEXT_RUNTIME_CLANG)
file(REAL_PATH "${NEXT_CLANG}" NEXT_CLANG_REAL)
set(NEXT_RUNTIME_RESOURCE_DIR_FLAG "")
if(NOT NEXT_CLANG_REAL STREQUAL NEXT_RUNTIME_CLANG)
  execute_process(COMMAND "${NEXT_RUNTIME_CLANG}" -print-resource-dir
    OUTPUT_VARIABLE NEXT_RUNTIME_RESOURCE_DIR OUTPUT_STRIP_TRAILING_WHITESPACE
    COMMAND_ERROR_IS_FATAL ANY)
  if(NOT IS_DIRECTORY "${NEXT_RUNTIME_RESOURCE_DIR}")
    message(FATAL_ERROR "Could not query runtime Clang resource directory from ${NEXT_RUNTIME_CLANG}")
  endif()
  set(NEXT_RUNTIME_RESOURCE_DIR_FLAG "-resource-dir=${NEXT_RUNTIME_RESOURCE_DIR}")
endif()

execute_process(COMMAND "${NEXT_RUNTIME_CLANG}" --target=m68k-next-nextstep
  --rtlib=compiler-rt -print-libgcc-file-name
  OUTPUT_VARIABLE NEXT_BUILTINS_ARCHIVE OUTPUT_STRIP_TRAILING_WHITESPACE
  COMMAND_ERROR_IS_FATAL ANY)
if(NOT EXISTS "${NEXT_BUILTINS_ARCHIVE}")
  message(FATAL_ERROR "Build the toolchain's NeXTSTEP compiler-rt archive first")
endif()
if(NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL)
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}")
  set(NEXT_AR "${NEXT_TOOLCHAIN}/bin/llvm-ar")
  if(NOT EXISTS "${NEXT_AR}")
    message(FATAL_ERROR "Missing llvm-ar from NEXT_TOOLCHAIN")
  endif()
  execute_process(COMMAND "${NEXT_AR}" t "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}"
    OUTPUT_VARIABLE NEXT_LIBC_ANSI_SYSTEM_MEMBERS
    ERROR_VARIABLE NEXT_LIBC_ANSI_SYSTEM_ERROR
    RESULT_VARIABLE NEXT_LIBC_ANSI_SYSTEM_STATUS)
  set(NEXT_OBJDUMP "${NEXT_TOOLCHAIN}/bin/llvm-objdump")
  if(NOT EXISTS "${NEXT_OBJDUMP}")
    message(FATAL_ERROR "Missing llvm-objdump from NEXT_TOOLCHAIN")
  endif()
  execute_process(COMMAND "${NEXT_OBJDUMP}" --macho --private-headers
      "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}"
    OUTPUT_VARIABLE NEXT_LIBC_ANSI_SYSTEM_HEADERS
    ERROR_VARIABLE NEXT_LIBC_ANSI_OBJDUMP_ERROR
    RESULT_VARIABLE NEXT_LIBC_ANSI_OBJDUMP_STATUS)
  string(REPLACE "\r" "" NEXT_LIBC_ANSI_SYSTEM_MEMBERS
    "${NEXT_LIBC_ANSI_SYSTEM_MEMBERS}")
  if(NOT NEXT_LIBC_ANSI_SYSTEM_STATUS EQUAL 0)
    set(NEXT_LIBC_ANSI_SYSTEM_INPUT_ERROR
      "llvm-ar could not read ${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}: ${NEXT_LIBC_ANSI_SYSTEM_ERROR}")
  elseif(NOT NEXT_LIBC_ANSI_SYSTEM_MEMBERS MATCHES
      "(^|\n)__[.]FVMLIB(\n|$)")
    set(NEXT_LIBC_ANSI_SYSTEM_INPUT_ERROR
      "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL} has no exact __.FVMLIB member")
  elseif(NOT NEXT_LIBC_ANSI_OBJDUMP_STATUS EQUAL 0)
    set(NEXT_LIBC_ANSI_SYSTEM_INPUT_ERROR
      "llvm-objdump could not read __.FVMLIB: ${NEXT_LIBC_ANSI_OBJDUMP_ERROR}")
  endif()
  if(NEXT_LIBC_ANSI_SYSTEM_INPUT_ERROR)
    message(STATUS
      "Skipping invalid SDK import archive: ${NEXT_LIBC_ANSI_SYSTEM_INPUT_ERROR}")
    set(NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL "")
  else()
    set(NEXT_LIBC_ANSI_FVMLIB_MARKER
      "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}(__.FVMLIB):\n")
    string(FIND "${NEXT_LIBC_ANSI_SYSTEM_HEADERS}"
      "${NEXT_LIBC_ANSI_FVMLIB_MARKER}" NEXT_LIBC_ANSI_FVMLIB_OFFSET)
    if(NEXT_LIBC_ANSI_FVMLIB_OFFSET EQUAL -1)
      set(NEXT_LIBC_ANSI_FVMLIB_HEADER "")
    else()
      string(SUBSTRING "${NEXT_LIBC_ANSI_SYSTEM_HEADERS}"
        ${NEXT_LIBC_ANSI_FVMLIB_OFFSET} -1 NEXT_LIBC_ANSI_FVMLIB_REMAINDER)
      set(NEXT_LIBC_ANSI_FVMLIB_NEXT_MEMBER
        "\n${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}(")
      string(FIND "${NEXT_LIBC_ANSI_FVMLIB_REMAINDER}"
        "${NEXT_LIBC_ANSI_FVMLIB_NEXT_MEMBER}" NEXT_LIBC_ANSI_FVMLIB_END)
      if(NEXT_LIBC_ANSI_FVMLIB_END EQUAL -1)
        set(NEXT_LIBC_ANSI_FVMLIB_HEADER "${NEXT_LIBC_ANSI_FVMLIB_REMAINDER}")
      else()
        string(SUBSTRING "${NEXT_LIBC_ANSI_FVMLIB_REMAINDER}" 0
          ${NEXT_LIBC_ANSI_FVMLIB_END} NEXT_LIBC_ANSI_FVMLIB_HEADER)
      endif()
    endif()
    if(NOT NEXT_LIBC_ANSI_FVMLIB_HEADER MATCHES
         "MH_MAGIC[ \t]+6[ \t]+[0-9]+[ \t]+0x[0-9A-Fa-f]+[ \t]+OBJECT" OR
       NOT NEXT_LIBC_ANSI_FVMLIB_HEADER MATCHES "cmd LC_LOADFVMLIB" OR
       NOT NEXT_LIBC_ANSI_FVMLIB_HEADER MATCHES "vmaddr 0x05000000")
      message(STATUS
        "Skipping invalid SDK import archive: SDK libsys_s.a __.FVMLIB is not M68k LC_LOADFVMLIB metadata at 0x05000000 (${NEXT_LIBC_ANSI_OBJDUMP_ERROR})")
      set(NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL "")
    else()
      file(SHA256 "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}"
        NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_SHA256)
      message(STATUS "Using NeXT ANSI SDK import archive ${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL} (${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_SHA256})")
    endif()
  endif()
endif()
find_program(NEXT_RUBY ruby REQUIRED)
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin")
set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib")

add_library(next_original_policy INTERFACE)
add_library(next_original_common_policy INTERFACE)
add_library(next_original_soft_float_policy INTERFACE)
add_library(next_original_legacy_diagnostics_policy INTERFACE)
set(NEXT_OPTIMIZATION_LEVEL 0 CACHE STRING "Clang optimization level for original sources")
if(NOT NEXT_OPTIMIZATION_LEVEL MATCHES "^(0|1|2|3|s|z)$")
  message(FATAL_ERROR "NEXT_OPTIMIZATION_LEVEL must be 0, 1, 2, 3, s, or z")
endif()
option(NEXT_LIBM_NATIVE_FPU
  "Compile original libm with the opt-in native M68k FPU register class" OFF)
option(NEXT_LIBM_FPU_EMULATION
  "Allow M68040 libm opcodes that require an FPU emulation runtime" OFF)
if(NEXT_LIBM_FPU_EMULATION AND NOT NEXT_LIBM_NATIVE_FPU)
  message(FATAL_ERROR "NEXT_LIBM_FPU_EMULATION requires NEXT_LIBM_NATIVE_FPU")
endif()
# GNU89/common/writable strings reflect the archived compiler recipes.
target_compile_options(next_original_common_policy INTERFACE
  -mcpu=M68040 -std=gnu89 -fcommon -fwritable-strings -fno-builtin
  -fno-stack-protector -fno-pic -fno-unwind-tables
  -fno-asynchronous-unwind-tables "-O${NEXT_OPTIMIZATION_LEVEL}")
if(NEXT_RUNTIME_RESOURCE_DIR_FLAG)
  target_compile_options(next_original_common_policy INTERFACE
    "${NEXT_RUNTIME_RESOURCE_DIR_FLAG}")
  target_link_options(next_original_common_policy INTERFACE
    "${NEXT_RUNTIME_RESOURCE_DIR_FLAG}")
endif()
target_compile_options(next_original_soft_float_policy INTERFACE -msoft-float)
target_link_options(next_original_common_policy INTERFACE
  -mcpu=M68040 "-fuse-ld=${NEXT_LINKER}")
target_link_options(next_original_soft_float_policy INTERFACE -msoft-float)
target_link_libraries(next_original_policy INTERFACE
  next_original_common_policy next_original_soft_float_policy
  next_original_legacy_diagnostics_policy)

option(NEXT_LEGACY_DIAGNOSTICS
  "Demote historical GNU89 return/pointer diagnostics to visible warnings" OFF)
if(NEXT_LEGACY_DIAGNOSTICS)
  target_compile_options(next_original_legacy_diagnostics_policy INTERFACE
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

add_custom_target(nextstep-original-utilities-guest-bundle
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/prepare-utilities-guest.rb"
    --binary-dir "${CMAKE_BINARY_DIR}/bin"
    --output-dir "${CMAKE_BINARY_DIR}/utilities-guest"
  DEPENDS nextstep-original-utilities
    "${CMAKE_CURRENT_LIST_DIR}/prepare-utilities-guest.rb"
    "${CMAKE_CURRENT_LIST_DIR}/test-utilities-guest.sh"
  VERBATIM)

include(LibraryTargets.cmake)
include(LibmProviderTargets.cmake)
include(DirectCProviderTargets.cmake)
include(ServerSyscallProviderTargets.cmake)
include(ServerSyscallExtendedTargets.cmake)
include(RpcHostnameSyscallTargets.cmake)
include(RuntimeTailProviderTargets.cmake)
include(GroupProviderTargets.cmake)
include(NetInfoClientTargets.cmake)
include(RpcSupportTargets.cmake)
include(StreamsProviderTargets.cmake)
include(SoundProviderTargets.cmake)
include(RldProviderTargets.cmake)
include(MachoProviderTargets.cmake)
include(RldRuntimeProviderTargets.cmake)
include(M68kDivRemTargets.cmake)
include(FsckTargets.cmake)
include(MachCompatTargets.cmake)
include(CSUTargets.cmake)
include(CSUHookFixtureTargets.cmake)
include(MachMigInputs.cmake)
include(MachTargets.cmake)
include(AnsiGroupTargets.cmake)
include(AnsiProviderTargets.cmake)
include(DefaultsSyscallTargets.cmake)
include(GenDefaultsTargets.cmake)
include(StringDefaultsTargets.cmake)
include(ObjcHashTargets.cmake)
include(ResidualDefaultsTargets.cmake)
include(AtofTargets.cmake)
include(RpcgenTargets.cmake)
include(PasswdProviderTargets.cmake)
include(StdioTargets.cmake)
include(MachTrapTargets.cmake)
include(MemoryCoreTargets.cmake)
include(ThreadTargets.cmake)
include(AllocatorSubsetTargets.cmake)
include(SyscallProviderTargets.cmake)
include(StartupProviderTargets.cmake)
include(RuntimeArchivePrepareTargets.cmake)
include(RuntimeArchiveVersionTargets.cmake)
include(ExpandedRuntimePrepareTargets.cmake)
include(RuntimeArchiveImportTargets.cmake)
include(ArchiveToolsTargets.cmake)
add_custom_target(nextstep-original-source-identity
  DEPENDS next_libdb_source_identity_test)
message(STATUS
  "Configuring original utilities, libdb source identity, native CSU, and M68k div/rem fixture")

# Keep the archived MIG/RPCGEN/interface recipes and input pins verifiable
# without executing host or substitute generators. Historical adapter-output
# fingerprints are not accepted as source-faithful generated outputs. The actual
# generated consumer sources remain unavailable until the pinned original
# generator executables are provided.
set(NEXT_LIBC_GENERATED_RECIPE_CHECK
  "${CMAKE_CURRENT_SOURCE_DIR}/check-libc-generated-recipe.rb")
set(NEXT_LIBC_GENERATED_RECIPE_TEST
  "${CMAKE_CURRENT_SOURCE_DIR}/test-libc-generated-recipes.rb")
set(NEXT_LIBC_GENERATED_RECIPE_MANIFEST
  "${CMAKE_CURRENT_SOURCE_DIR}/libc-static-generated-recipes.txt")
set(NEXT_LIBC_GENERATED_INPUT_MANIFEST
  "${CMAKE_CURRENT_SOURCE_DIR}/libc-static-generated-inputs.txt")
set(NEXT_LIBC_GENERATED_RECIPE_ARGS
  --verify-original-generator-recipes
  --source-root "${NEXT_SOURCE_ROOT}"
  --sysroot "${NEXT_SYSROOT}"
  --recipe-manifest "${NEXT_LIBC_GENERATED_RECIPE_MANIFEST}"
  --input-manifest "${NEXT_LIBC_GENERATED_INPUT_MANIFEST}")
add_custom_target(nextstep-original-libc-generator-recipes
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_GENERATED_RECIPE_CHECK}"
    ${NEXT_LIBC_GENERATED_RECIPE_ARGS}
  DEPENDS "${NEXT_LIBC_GENERATED_RECIPE_CHECK}"
    "${NEXT_LIBC_GENERATED_RECIPE_MANIFEST}"
    "${NEXT_LIBC_GENERATED_INPUT_MANIFEST}"
  VERBATIM)
add_custom_target(nextstep-test-original-libc-generator-recipes
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_GENERATED_RECIPE_TEST}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --sysroot "${NEXT_SYSROOT}"
    --recipe-manifest "${NEXT_LIBC_GENERATED_RECIPE_MANIFEST}"
    --input-manifest "${NEXT_LIBC_GENERATED_INPUT_MANIFEST}"
  DEPENDS "${NEXT_LIBC_GENERATED_RECIPE_CHECK}"
    "${NEXT_LIBC_GENERATED_RECIPE_TEST}"
    "${NEXT_LIBC_GENERATED_RECIPE_MANIFEST}"
    "${NEXT_LIBC_GENERATED_INPUT_MANIFEST}"
  VERBATIM)
add_custom_target(nextstep-original-libc-generated
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_GENERATED_RECIPE_CHECK}"
    ${NEXT_LIBC_GENERATED_RECIPE_ARGS} --require-original-generators
  DEPENDS nextstep-original-libc-generator-recipes
  VERBATIM)

# Keep outputs sensitive to an in-place compiler update and exact recipe inputs.
set(NEXT_LIBDB_CONFIGURE_INPUTS
  db.c dbInit.c dbError.c dbCat.c defaults.c dbUnlink.c dbLock.c dbPrint.c
  dbData.c dbExists.c dbGlobals.c db.h defaults.h internal.h)
list(TRANSFORM NEXT_LIBDB_CONFIGURE_INPUTS
  PREPEND "${NEXT_SOURCE_ROOT}/libdb-25/")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_C_COMPILER}"
  "${CMAKE_CURRENT_SOURCE_DIR}/libdb-smoke.c"
  "${CMAKE_CURRENT_SOURCE_DIR}/test-libdb-source-identity.rb"
  "${CMAKE_CURRENT_SOURCE_DIR}/prepare-libdb.rb"
  ${NEXT_LIBDB_CONFIGURE_INPUTS})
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

set(NEXT_RECORD_INPUT_ARGS)
if(NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL)
  list(APPEND NEXT_RECORD_INPUT_ARGS
    --system-archive "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}")
endif()
list(APPEND NEXT_RECORD_INPUT_ARGS --clang "${NEXT_CLANG}"
  --linker "${NEXT_LINKER}" --builtins "${NEXT_BUILTINS_ARCHIVE}")
add_custom_target(nextstep-original-receipt
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/record-inputs.rb"
    --source-root "${NEXT_SOURCE_ROOT}" --sysroot "${NEXT_SYSROOT}"
    --work-dir "${CMAKE_BINARY_DIR}" --toolchain "${NEXT_TOOLCHAIN}"
    ${NEXT_RECORD_INPUT_ARGS}
  DEPENDS nextstep-original-utilities
  VERBATIM)

include(AppKitTargets.cmake)

include(AppKitGeneratorTargets.cmake)

include(AppKitHistoricalTargets.cmake)
