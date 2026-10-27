# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Compile the original next/csu recipe directly; do not translate its assembly.
set(NEXT_CSU_MC "${NEXT_TOOLCHAIN}/bin/llvm-mc" CACHE FILEPATH
  "Native assembler for original CSU sources")
if(NOT EXISTS "${NEXT_CSU_MC}" OR IS_DIRECTORY "${NEXT_CSU_MC}")
  message(FATAL_ERROR "NEXT_CSU_MC must name an existing llvm-mc")
endif()
file(REAL_PATH "${NEXT_CSU_MC}" next_csu_mc_real)
cmake_path(IS_PREFIX next_output "${next_csu_mc_real}" NORMALIZE
  next_output_contains_csu_mc)
if(next_output_contains_csu_mc)
  message(FATAL_ERROR "CSU build directory must not overlap NEXT_CSU_MC")
endif()
set(next_csu_source "${NEXT_SOURCE_ROOT}/libc-34.1/libc/next/csu")
set(NEXT_LIBC_CSU_OUTPUT_DIR "${CMAKE_BINARY_DIR}/libc-34.1-native-csu")
file(MAKE_DIRECTORY "${NEXT_LIBC_CSU_OUTPUT_DIR}")
set(NEXT_LIBC_CSU_RAW_OBJECT "${NEXT_LIBC_CSU_OUTPUT_DIR}/crt0.raw.o")
set(next_csu_preprocessed "${NEXT_LIBC_CSU_OUTPUT_DIR}/crt0.pp.s")
set(next_csu_asm_object "${NEXT_LIBC_CSU_OUTPUT_DIR}/crt0.asm.o")
add_custom_command(OUTPUT "${next_csu_preprocessed}"
  COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep -mcpu=M68040
    "--sysroot=${NEXT_SYSROOT}" -E -x assembler-with-cpp -DCRT0 -DASSEMBLER
    -MD -MF "${next_csu_preprocessed}.d"
    "${next_csu_source}/crt0.s" -o "${next_csu_preprocessed}"
  DEPENDS "${next_csu_source}/crt0.s" "${NEXT_CLANG}"
  DEPFILE "${next_csu_preprocessed}.d"
  VERBATIM)
add_custom_command(OUTPUT "${next_csu_asm_object}"
  COMMAND "${NEXT_CSU_MC}" -triple=m68k-next-nextstep -mcpu=M68040
    -m68k-register-prefix-optional -filetype=obj
    "${next_csu_preprocessed}" -o "${next_csu_asm_object}"
  DEPENDS "${next_csu_preprocessed}" "${NEXT_CSU_MC}"
  VERBATIM)
add_library(next_original_libc_init_shlibs OBJECT EXCLUDE_FROM_ALL
  "${next_csu_source}/init_shlibs.c")
target_link_libraries(next_original_libc_init_shlibs PRIVATE next_original_policy)
add_custom_target(nextstep-original-libc-csu-objects
  DEPENDS "${next_csu_asm_object}" next_original_libc_init_shlibs)
# The original recipe combines the two objects with ld -r. LLD creates the
# FVMLIB initialization boundary symbols natively. This is the raw pre-indr
# object, not an installed/indirected CSU or a complete runtime package.
add_custom_command(OUTPUT "${NEXT_LIBC_CSU_RAW_OBJECT}"
  COMMAND "${NEXT_LINKER}" -arch m68k -r -o "${NEXT_LIBC_CSU_RAW_OBJECT}"
    "${next_csu_asm_object}" $<TARGET_OBJECTS:next_original_libc_init_shlibs>
  DEPENDS "${next_csu_asm_object}" next_original_libc_init_shlibs
    "${NEXT_LINKER}"
  COMMAND_EXPAND_LISTS VERBATIM)
add_custom_target(nextstep-original-libc-csu-relocatable
  DEPENDS "${NEXT_LIBC_CSU_RAW_OBJECT}")

# The original pscrt0.o recipe uses the same source and init_shlibs object,
# with POSTSCRIPT suppressing the Objective-C startup call. Keep it opt-in.
set(NEXT_LIBC_POSTSCRIPT_CSU_RAW_OBJECT "${NEXT_LIBC_CSU_OUTPUT_DIR}/pscrt0.raw.o")
set(next_ps_csu_preprocessed "${NEXT_LIBC_CSU_OUTPUT_DIR}/pscrt0.pp.s")
set(next_ps_csu_asm_object "${NEXT_LIBC_CSU_OUTPUT_DIR}/pscrt0.asm.o")
add_custom_command(OUTPUT "${next_ps_csu_preprocessed}"
  COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep -mcpu=M68040
    "--sysroot=${NEXT_SYSROOT}" -E -x assembler-with-cpp
    -DCRT0 -DPOSTSCRIPT -DASSEMBLER -MD -MF "${next_ps_csu_preprocessed}.d"
    "${next_csu_source}/crt0.s" -o "${next_ps_csu_preprocessed}"
  DEPENDS "${next_csu_source}/crt0.s" "${NEXT_CLANG}"
  DEPFILE "${next_ps_csu_preprocessed}.d"
  VERBATIM)
add_custom_command(OUTPUT "${next_ps_csu_asm_object}"
  COMMAND "${NEXT_CSU_MC}" -triple=m68k-next-nextstep -mcpu=M68040
    -m68k-register-prefix-optional -filetype=obj
    "${next_ps_csu_preprocessed}" -o "${next_ps_csu_asm_object}"
  DEPENDS "${next_ps_csu_preprocessed}" "${NEXT_CSU_MC}"
  VERBATIM)
add_custom_command(OUTPUT "${NEXT_LIBC_POSTSCRIPT_CSU_RAW_OBJECT}"
  COMMAND "${NEXT_LINKER}" -arch m68k -r
    -o "${NEXT_LIBC_POSTSCRIPT_CSU_RAW_OBJECT}"
    "${next_ps_csu_asm_object}" $<TARGET_OBJECTS:next_original_libc_init_shlibs>
  DEPENDS "${next_ps_csu_asm_object}" next_original_libc_init_shlibs
    $<TARGET_OBJECTS:next_original_libc_init_shlibs>
    "${NEXT_LINKER}"
  COMMAND_EXPAND_LISTS VERBATIM)
add_custom_target(nextstep-original-libc-postscript-csu-relocatable
  DEPENDS "${NEXT_LIBC_POSTSCRIPT_CSU_RAW_OBJECT}")

add_custom_target(nextstep-test-original-libc-postscript-csu
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-libc-postscript-csu.rb"
    "${CMAKE_BINARY_DIR}" "${NEXT_TOOLCHAIN}"
  DEPENDS "${NEXT_LIBC_POSTSCRIPT_CSU_RAW_OBJECT}" "${NEXT_LIBC_CSU_RAW_OBJECT}"
    "${CMAKE_CURRENT_LIST_DIR}/test-libc-postscript-csu.rb"
  VERBATIM)
