# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Reconstruct the historical combined libc-34.1 STD archive.
set(NEXT_LIBC_STATIC_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libc-static-archive-manifest.txt")
set(NEXT_LIBC_STATIC_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/build-libc-static.rb")
set(NEXT_LIBC_STATIC_CSU_INDR_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/translate-libc-csu-indr.rb")
set(NEXT_LIBC_STATIC_OPTIONAL_INPUT_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/LibcOptionalInputs.cmake")
include("${NEXT_LIBC_STATIC_OPTIONAL_INPUT_HELPER}")
set(NEXT_LIBC_STATIC_SOURCE_DIR "${NEXT_LIBC_ROOT}/libc")
set(NEXT_LIBC_STATIC_OUTPUT_DIR "${CMAKE_BINARY_DIR}/libc-34.1-static-libc")
set(NEXT_LIBC_STATIC_ARCHIVE
  "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}/libc_static.a")
set(NEXT_LIBC_STATIC_RECEIPT "${NEXT_LIBC_STATIC_OUTPUT_DIR}/receipt.json")
set(NEXT_LIBC_STATIC_CRT0
  "${NEXT_LIBC_STATIC_OUTPUT_DIR}/crt0.indr-n.macho")
set(NEXT_LIBC_STATIC_CRT0_RECEIPT
  "${NEXT_LIBC_STATIC_OUTPUT_DIR}/crt0.indr-n.receipt.json")
set(NEXT_LIBC_STATIC_CSU_MAKEFILE
  "${NEXT_LIBC_ROOT}/libc/next/csu/Makefile")
set(NEXT_LIBC_STATIC_INDR_LIST "${NEXT_LIBC_STATIC_SOURCE_DIR}/IND_LIST")
set(NEXT_LIBC_STATIC_INDR_SOURCE
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/indr.c")
set(NEXT_LIBC_STATIC_VERSION_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-static-version.rb")
set(NEXT_LIBC_STATIC_VERSION_SCRIPT
  "${NEXT_SOURCE_ROOT}/sgcmds-18/usr.bin/vers_string/vers_string.csh")
set(NEXT_LIBC_STATIC_VERSION_DIR "${CMAKE_BINARY_DIR}/libc-34.1-static-version")
set(NEXT_LIBC_STATIC_VERSION_SOURCE "${NEXT_LIBC_STATIC_VERSION_DIR}/libc_vers.c")
set(NEXT_LIBC_STATIC_VERSION_RECEIPT "${NEXT_LIBC_STATIC_VERSION_DIR}/receipt.json")
set(NEXT_LIBC_STATIC_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm")
set(NEXT_LIBC_STATIC_AR "${NEXT_TOOLCHAIN}/bin/llvm-ar")
set(NEXT_LIBC_STATIC_RANLIB "${NEXT_TOOLCHAIN}/bin/llvm-ranlib")
set(NEXT_LIBC_STATIC_MC "${NEXT_TOOLCHAIN}/bin/llvm-mc")
set(NEXT_LIBC_STATIC_READOBJ "${NEXT_TOOLCHAIN}/bin/llvm-readobj")
next_libc_static_optional_libcsave("${NEXT_LIBC_STATIC_SOURCE_DIR}"
  NEXT_LIBC_STATIC_OPTIONAL_LIBCSAVE)

foreach(input NEXT_LIBC_STATIC_SOURCE_DIR NEXT_LIBC_PUBLIC_INCLUDE_DIR
    NEXT_LIBC_COMPILER_INCLUDE_DIR NEXT_LIBC_STATIC_MANIFEST
    NEXT_LIBC_STATIC_HELPER NEXT_LIBC_STATIC_CSU_INDR_HELPER
    NEXT_LIBC_STATIC_CSU_MAKEFILE NEXT_LIBC_STATIC_INDR_LIST
    NEXT_LIBC_STATIC_INDR_SOURCE
    NEXT_CLANG NEXT_LINKER NEXT_RUBY
    NEXT_LIBC_STATIC_NM NEXT_LIBC_STATIC_AR NEXT_LIBC_STATIC_RANLIB
    NEXT_LIBC_STATIC_MC NEXT_LIBC_STATIC_READOBJ
    NEXT_LIBC_STATIC_OPTIONAL_INPUT_HELPER)
  if(NOT EXISTS "${${input}}")
    message(FATAL_ERROR "Missing original static libc input ${input}: ${${input}}")
  endif()
endforeach()
foreach(tool NEXT_CLANG NEXT_LINKER NEXT_RUBY NEXT_LIBC_STATIC_NM
    NEXT_LIBC_STATIC_AR NEXT_LIBC_STATIC_RANLIB NEXT_LIBC_STATIC_MC
    NEXT_LIBC_STATIC_READOBJ)
  if(IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR "Original static libc tool is a directory: ${tool}")
  endif()
endforeach()
foreach(input nextstep-original-libc-csu-relocatable
    next_original_libc_threads next_original_libc_mach_traps)
  if(NOT TARGET ${input})
    message(FATAL_ERROR
      "LibcArchiveTargets.cmake must be included after libc, CSU, threads, and Mach-traps targets")
  endif()
endforeach()
if(NOT DEFINED NEXT_THREADS_ARCHIVE OR
   NOT IS_ABSOLUTE "${NEXT_THREADS_ARCHIVE}")
  message(FATAL_ERROR "Missing original libc/threads STD archive")
endif()
if(NOT DEFINED NEXT_MACH_TRAPS_ARCHIVE)
  set(NEXT_MACH_TRAPS_ARCHIVE
    "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}/libnext-original-libc-mach-traps.a")
endif()
if(NOT IS_ABSOLUTE "${NEXT_MACH_TRAPS_ARCHIVE}")
  message(FATAL_ERROR "Missing original libc Mach-traps archive")
endif()

set(NEXT_LIBC_STATIC_GROUP_ARCHIVES)
set(NEXT_LIBC_STATIC_GROUP_INPUT_ARCHIVES)
set(NEXT_LIBC_STATIC_COMPONENT_TARGETS)
function(next_libc_static_group_archive group kind archive target)
  list(APPEND NEXT_LIBC_STATIC_GROUP_ARCHIVES
    --group-archive "${group}|${kind}|${archive}")
  set(NEXT_LIBC_STATIC_GROUP_ARCHIVES
    "${NEXT_LIBC_STATIC_GROUP_ARCHIVES}" PARENT_SCOPE)
  list(APPEND NEXT_LIBC_STATIC_GROUP_INPUT_ARCHIVES "${archive}")
  set(NEXT_LIBC_STATIC_GROUP_INPUT_ARCHIVES
    "${NEXT_LIBC_STATIC_GROUP_INPUT_ARCHIVES}" PARENT_SCOPE)
  if(NOT target STREQUAL "")
    list(APPEND NEXT_LIBC_STATIC_COMPONENT_TARGETS "${target}")
    set(NEXT_LIBC_STATIC_COMPONENT_TARGETS
      "${NEXT_LIBC_STATIC_COMPONENT_TARGETS}" PARENT_SCOPE)
  endif()
endfunction()

next_libc_static_group_archive(ansi c "$<TARGET_FILE:next_libc_ansi>" next_libc_ansi)
next_libc_static_group_archive(des c "$<TARGET_FILE:next_libc_des>" next_libc_des)
next_libc_static_group_archive(gen c "$<TARGET_FILE:next_libc_gen>" next_libc_gen)
next_libc_static_group_archive(inet c "$<TARGET_FILE:next_libc_inet>" next_libc_inet)
next_libc_static_group_archive(net c "$<TARGET_FILE:next_libc_net>" next_libc_net)
next_libc_static_group_archive(ns c "$<TARGET_FILE:next_libc_ns>" next_libc_ns)
next_libc_static_group_archive(stdio c "$<TARGET_FILE:next_libc_stdio>" next_libc_stdio)
next_libc_static_group_archive(next/gen c "$<TARGET_FILE:next_libc_next_gen>" next_libc_next_gen)
next_libc_static_group_archive(next/gen s
  "${NEXT_LIBC_EXTRA_ASM_OUTPUT_DIR}/profiles/STD/libc-next-gen-asm.a"
  next_libc_next_gen_asm)
next_libc_static_group_archive(next/compat-4.1 s
  "${NEXT_LIBC_EXTRA_ASM_OUTPUT_DIR}/profiles/STD/libc-next-compat-4.1-asm.a"
  next_libc_next_compat-4.1_asm)
next_libc_static_group_archive(next/net s
  "${NEXT_LIBC_EXTRA_ASM_OUTPUT_DIR}/profiles/STD/libc-next-net-asm.a"
  next_libc_next_net_asm)
next_libc_static_group_archive(next/stdio c
  "$<TARGET_FILE:next_libc_next_stdio>" next_libc_next_stdio)
next_libc_static_group_archive(next/sys c
  "$<TARGET_FILE:next_libc_next_sys>" next_libc_next_sys)
next_libc_static_group_archive(next/sys s
  "${NEXT_LIBC_NEXT_SYS_ASM_STD_ARCHIVE}"
  nextstep-original-libc-next-sys-asm-check)
next_libc_static_group_archive(next/ansi c
  "$<TARGET_FILE:next_libc_next_ansi>" next_libc_next_ansi)
next_libc_static_group_archive(next/ansi s
  "${NEXT_LIBC_EXTRA_ASM_OUTPUT_DIR}/profiles/STD/libc-next-ansi-asm.a"
  next_libc_next_ansi_asm)
next_libc_static_group_archive(compat-4.1 c
  "$<TARGET_FILE:next_libc_compat_41>" next_libc_compat_41)
next_libc_static_group_archive(compat-sys5 c
  "$<TARGET_FILE:next_libc_compat_sys5>" next_libc_compat_sys5)
next_libc_static_group_archive(gnu c "$<TARGET_FILE:next_libc_gnu>" next_libc_gnu)
next_libc_static_group_archive(rpc c "$<TARGET_FILE:next_libc_rpc>" next_libc_rpc)
next_libc_static_group_archive(yp c "$<TARGET_FILE:next_libc_yp>" next_libc_yp)
next_libc_static_group_archive(netinfo c
  "$<TARGET_FILE:next_libc_netinfo>" next_libc_netinfo)
next_libc_static_group_archive(mach c "$<TARGET_FILE:next_libc_mach>" next_libc_mach)
next_libc_static_group_archive(mach s "${NEXT_MACH_TRAPS_ARCHIVE}"
  next_original_libc_mach_traps)
next_libc_static_group_archive(threads mixed "${NEXT_THREADS_ARCHIVE}"
  next_original_libc_threads)
next_libc_static_group_archive(internat c
  "$<TARGET_FILE:next_libc_internat>" next_libc_internat)

set(NEXT_LIBC_STATIC_GROUPS
  ansi des gen inet net ns stdio next/gen next/compat-4.1 next/net
  next/stdio next/sys next/ansi compat-4.1 compat-sys5 gnu rpc yp
  netinfo mach threads internat)
set(NEXT_LIBC_STATIC_MAKEFILES "${NEXT_LIBC_ROOT}/libc/Makefile")
foreach(group IN LISTS NEXT_LIBC_STATIC_GROUPS)
  list(APPEND NEXT_LIBC_STATIC_MAKEFILES
    "${NEXT_LIBC_ROOT}/libc/${group}/Makefile")
endforeach()
set(NEXT_LIBC_STATIC_RECIPE_TOOL_INPUTS
  "${NEXT_SOURCE_ROOT}/sgcmds-18/usr.bin/lorder/lorder.sh"
  "${NEXT_SOURCE_ROOT}/sgcmds-18/usr.bin/tsort/tsort.c"
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/indr.c"
  "${NEXT_LIBC_STATIC_VERSION_SCRIPT}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_LIBC_STATIC_MAKEFILES}
  ${NEXT_LIBC_STATIC_RECIPE_TOOL_INPUTS}
  "${NEXT_LIBC_STATIC_MANIFEST}" "${NEXT_LIBC_STATIC_HELPER}"
  "${NEXT_LIBC_STATIC_CSU_INDR_HELPER}"
  "${NEXT_LIBC_STATIC_INDR_LIST}"
  "${NEXT_LIBC_STATIC_VERSION_HELPER}"
  "${NEXT_LIBC_STATIC_OPTIONAL_INPUT_HELPER}")

add_custom_command(OUTPUT "${NEXT_LIBC_STATIC_VERSION_SOURCE}"
    "${NEXT_LIBC_STATIC_VERSION_RECEIPT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_STATIC_VERSION_HELPER}"
    --libc-root "${NEXT_LIBC_STATIC_SOURCE_DIR}"
    --version-script "${NEXT_LIBC_STATIC_VERSION_SCRIPT}"
    --output-dir "${NEXT_LIBC_STATIC_VERSION_DIR}"
  DEPENDS "${NEXT_LIBC_STATIC_VERSION_HELPER}"
    "${NEXT_LIBC_STATIC_VERSION_SCRIPT}"
    ${NEXT_LIBC_STATIC_COMPONENT_TARGETS}
    ${NEXT_LIBC_STATIC_GROUP_INPUT_ARCHIVES}
  COMMENT "Generating the original libc_vers.c version member"
  VERBATIM)
add_custom_target(nextstep-original-libc-static-version-source
  DEPENDS "${NEXT_LIBC_STATIC_VERSION_SOURCE}"
    "${NEXT_LIBC_STATIC_VERSION_RECEIPT}")
add_library(next_original_libc_vers OBJECT EXCLUDE_FROM_ALL
  "${NEXT_LIBC_STATIC_VERSION_SOURCE}")
target_compile_options(next_original_libc_vers PRIVATE -fkeep-static-consts)
target_link_libraries(next_original_libc_vers PRIVATE next_original_policy)
add_dependencies(next_original_libc_vers
  nextstep-original-libc-static-version-source)

# ANSI_TEST must retain declaration-check references at both O0 and O1.
add_library(next_original_libc_ansi_test OBJECT EXCLUDE_FROM_ALL
  "${NEXT_LIBC_STATIC_ADAPTER_DIR}/ANSI_TEST.c")
target_compile_options(next_original_libc_ansi_test PRIVATE
  -mcpu=M68040 -std=gnu89 -fcommon -fwritable-strings -fno-builtin
  -femit-all-decls
  -fno-stack-protector -fno-pic -fno-unwind-tables
  -fno-asynchronous-unwind-tables -msoft-float -O0)
if(NEXT_RUNTIME_RESOURCE_DIR_FLAG)
  target_compile_options(next_original_libc_ansi_test PRIVATE
    "${NEXT_RUNTIME_RESOURCE_DIR_FLAG}")
endif()
target_compile_definitions(next_original_libc_ansi_test PRIVATE
  NeXT_MOD)
target_link_libraries(next_original_libc_ansi_test PRIVATE
  next_original_legacy_diagnostics_policy)
target_include_directories(next_original_libc_ansi_test BEFORE PRIVATE
  "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}"
  "${NEXT_LIBC_COMPILER_INCLUDE_DIR}"
  "${NEXT_SYSROOT}/usr/include")

set(NEXT_LIBC_STATIC_GROUP_DEPENDENCIES
  nextstep-original-libc-csu-relocatable
  nextstep-original-libc-next-sys-asm-check
  next_original_libc_threads next_original_libc_mach_traps
  ${NEXT_LIBC_STATIC_COMPONENT_TARGETS})
if(NEXT_LIBC_STATIC_OPTIONAL_LIBCSAVE)
  list(APPEND NEXT_LIBC_STATIC_GROUP_DEPENDENCIES
    ${NEXT_LIBC_STATIC_OPTIONAL_LIBCSAVE})
endif()
set(NEXT_LIBC_STATIC_ARCHIVE_ARGUMENTS
  --source-root "${NEXT_SOURCE_ROOT}"
  --libc-root "${NEXT_LIBC_STATIC_SOURCE_DIR}"
  --manifest "${NEXT_LIBC_STATIC_MANIFEST}"
  --output-dir "${NEXT_LIBC_STATIC_OUTPUT_DIR}"
  --archive-path "${NEXT_LIBC_STATIC_ARCHIVE}"
  --optimization-level "${NEXT_OPTIMIZATION_LEVEL}"
  --version-object "$<TARGET_OBJECTS:next_original_libc_vers>"
  --version-receipt "${NEXT_LIBC_STATIC_VERSION_RECEIPT}"
  --ansi-object "$<TARGET_OBJECTS:next_original_libc_ansi_test>"
  --crt0-object "${NEXT_LIBC_CSU_COMBINE_ATTEMPT}"
  --ar "${NEXT_LIBC_STATIC_AR}"
  --ranlib "${NEXT_LIBC_STATIC_RANLIB}"
  --nm "${NEXT_LIBC_STATIC_NM}"
  --mc "${NEXT_LIBC_STATIC_MC}"
  --linker "${NEXT_LINKER}"
  --compiler "${NEXT_CLANG}"
  ${NEXT_LIBC_STATIC_GROUP_ARCHIVES})
add_custom_command(OUTPUT "${NEXT_LIBC_STATIC_ARCHIVE}"
    "${NEXT_LIBC_STATIC_RECEIPT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_STATIC_HELPER}"
    ${NEXT_LIBC_STATIC_ARCHIVE_ARGUMENTS}
  DEPENDS ${NEXT_LIBC_STATIC_GROUP_DEPENDENCIES}
    ${NEXT_LIBC_STATIC_GROUP_INPUT_ARCHIVES}
    nextstep-original-libc-static-version-source
    next_original_libc_vers
    next_original_libc_ansi_test
    "${NEXT_LIBC_STATIC_MANIFEST}" "${NEXT_LIBC_STATIC_HELPER}"
    "${NEXT_LIBC_STATIC_OPTIONAL_INPUT_HELPER}"
    "${NEXT_LIBC_STATIC_VERSION_HELPER}"
    "${NEXT_LIBC_STATIC_VERSION_RECEIPT}"
    ${NEXT_LIBC_STATIC_MAKEFILES}
    ${NEXT_LIBC_STATIC_RECIPE_TOOL_INPUTS}
    "${NEXT_LIBC_STATIC_INDR_LIST}"
    "${NEXT_LIBC_CSU_COMBINE_ATTEMPT}"
    "${NEXT_LIBC_STATIC_AR}" "${NEXT_LIBC_STATIC_RANLIB}"
    "${NEXT_LIBC_STATIC_NM}" "${NEXT_LIBC_STATIC_MC}"
    "${NEXT_LINKER}" "${NEXT_CLANG}"
  BYPRODUCTS
    "${NEXT_LIBC_STATIC_OUTPUT_DIR}/lorder-input.txt"
    "${NEXT_LIBC_STATIC_OUTPUT_DIR}/lorder-order.txt"
  COMMENT "Rebuilding the ordered original NeXT libc_static.a"
  VERBATIM)
add_custom_target(nextstep-original-libc-static-archive
  DEPENDS "${NEXT_LIBC_STATIC_ARCHIVE}" "${NEXT_LIBC_STATIC_RECEIPT}")
add_custom_target(nextstep-original-libc-static
  DEPENDS nextstep-original-libc-static-archive)

# The archived next/csu install recipe applies `indr -n $(INDRFILE)` to each
# startup object after raw crt0.o has been combined. Preserve that raw object as
# libc's IND_LIST input, then expose the translated startup to native consumers.
add_custom_command(OUTPUT "${NEXT_LIBC_STATIC_CRT0}"
    "${NEXT_LIBC_STATIC_CRT0_RECEIPT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_STATIC_CSU_INDR_HELPER}"
    --raw-object "${NEXT_LIBC_CSU_COMBINE_ATTEMPT}"
    --ind-list-receipt "${NEXT_LIBC_STATIC_RECEIPT}"
    --csu-makefile "${NEXT_LIBC_STATIC_CSU_MAKEFILE}"
    --indr-source "${NEXT_LIBC_STATIC_INDR_SOURCE}"
    --output "${NEXT_LIBC_STATIC_CRT0}"
    --receipt "${NEXT_LIBC_STATIC_CRT0_RECEIPT}"
  DEPENDS nextstep-original-libc-static-archive
    nextstep-original-libc-csu-relocatable
    "${NEXT_LIBC_STATIC_CSU_INDR_HELPER}"
    "${NEXT_LIBC_STATIC_HELPER}"
    "${NEXT_LIBC_STATIC_RECEIPT}"
    "${NEXT_LIBC_STATIC_ARCHIVE}"
    "${NEXT_LIBC_CSU_COMBINE_ATTEMPT}"
    "${NEXT_LIBC_STATIC_CSU_MAKEFILE}"
    "${NEXT_LIBC_STATIC_INDR_SOURCE}"
    "${NEXT_RUBY}"
  COMMENT "Applying original CSU indr -n translation to the combined crt0 object"
  VERBATIM)
add_custom_target(nextstep-original-libc-csu-indirected
  DEPENDS "${NEXT_LIBC_STATIC_CRT0}"
    "${NEXT_LIBC_STATIC_CRT0_RECEIPT}")

add_library(next_original_libc_static STATIC IMPORTED GLOBAL)
set_target_properties(next_original_libc_static PROPERTIES
  IMPORTED_LOCATION "${NEXT_LIBC_STATIC_ARCHIVE}")
add_dependencies(next_original_libc_static
  nextstep-original-libc-static-archive)

add_custom_target(nextstep-test-original-libc-static-rebuild
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_STATIC_HELPER}" --self-test
    --readobj "${NEXT_LIBC_STATIC_READOBJ}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_STATIC_CSU_INDR_HELPER}" --self-test
  COMMAND "${NEXT_RUBY}"
    "${CMAKE_CURRENT_LIST_DIR}/test-libc-csu-indr.rb"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_STATIC_VERSION_HELPER}" --self-test
  COMMAND "${NEXT_RUBY}"
    "${CMAKE_CURRENT_LIST_DIR}/test-libc-static-optional-input.rb"
    --cmake "${CMAKE_COMMAND}" --ninja "${CMAKE_MAKE_PROGRAM}"
    --helper "${NEXT_LIBC_STATIC_OPTIONAL_INPUT_HELPER}"
    --work-root "${CMAKE_BINARY_DIR}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_STATIC_HELPER}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --libc-root "${NEXT_LIBC_STATIC_SOURCE_DIR}"
    --manifest "${NEXT_LIBC_STATIC_MANIFEST}" --verify-manifest
  DEPENDS "${NEXT_LIBC_STATIC_HELPER}" "${NEXT_LIBC_STATIC_CSU_INDR_HELPER}"
    "${NEXT_LIBC_STATIC_VERSION_HELPER}"
    "${NEXT_LIBC_STATIC_OPTIONAL_INPUT_HELPER}"
    "${NEXT_LIBC_STATIC_READOBJ}"
    "${CMAKE_CURRENT_LIST_DIR}/test-libc-static-optional-input.rb"
    "${CMAKE_CURRENT_LIST_DIR}/test-libc-csu-indr.rb"
    "${NEXT_LIBC_STATIC_MANIFEST}"
    ${NEXT_LIBC_STATIC_MAKEFILES} ${NEXT_LIBC_STATIC_RECIPE_TOOL_INPUTS}
  COMMENT "Testing the historical libc lorder and tsort rules"
  VERBATIM)
