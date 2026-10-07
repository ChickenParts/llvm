# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

# The original next/csu crt0.o recipe is bounded here to its uncombined input
# objects plus an explicit ld64.lld -r capability gate. The actual inputs
# trigger an unsupported-option warning and unresolved main/exit errors; a
# separate dependency-free link probe shows that -r can produce MH_EXECUTE.
# No original source or SDK file is modified by these targets.
set(NEXT_LIBC_CSU_SOURCE_DIR "${NEXT_LIBC_ROOT}/libc/next/csu")
set(NEXT_LIBC_CSU_OUTPUT_DIR
  "${CMAKE_BINARY_DIR}/libc-34.1-next-csu-startup")
set(NEXT_LIBC_CSU_PREPROCESSOR
  "${NEXT_LIBC_CSU_OUTPUT_DIR}/crt0.preprocessed.s")
set(NEXT_LIBC_CSU_TRANSLATED
  "${NEXT_LIBC_CSU_OUTPUT_DIR}/crt0.translated.s")
set(NEXT_LIBC_CSU_ASM_OBJECT
  "${NEXT_LIBC_CSU_OUTPUT_DIR}/crt0-assembly.o")
set(NEXT_LIBC_CSU_INIT_OBJECT
  "${NEXT_LIBC_CSU_OUTPUT_DIR}/init_shlibs.o")
set(NEXT_LIBC_CSU_RECEIPT
  "${NEXT_LIBC_CSU_OUTPUT_DIR}/crt0-adapter-receipt.json")
set(NEXT_LIBC_CSU_OBJECTS_STAMP
  "${NEXT_LIBC_CSU_OUTPUT_DIR}/objects-validated.json")
set(NEXT_LIBC_CSU_COMBINE_ATTEMPT
  "${NEXT_LIBC_CSU_OUTPUT_DIR}/ld64-r-attempt.macho")
set(NEXT_LIBC_CSU_COMBINE_STAMP
  "${NEXT_LIBC_CSU_OUTPUT_DIR}/combined-object-validated.json")
set(NEXT_LIBC_CSU_ASM_ADAPTER
  "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-csu-asm.rb")
set(NEXT_LIBC_CSU_OBJECT_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-csu-startup.rb")
set(NEXT_LIBC_CSU_ASM_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-csu-asm.rb")
set(NEXT_LIBC_CSU_STARTUP_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-csu-startup.rb")
set(NEXT_LIBC_CSU_MC "${NEXT_TOOLCHAIN}/bin/llvm-mc" CACHE FILEPATH
  "llvm-mc used for the original libc/next/csu startup")
set(NEXT_LIBC_CSU_OBJDUMP "${NEXT_TOOLCHAIN}/bin/llvm-objdump" CACHE FILEPATH
  "llvm-objdump used for the original libc/next/csu startup")
set(NEXT_LIBC_CSU_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm")

if(NOT IS_DIRECTORY "${NEXT_LIBC_CSU_SOURCE_DIR}")
  message(STATUS
    "Skipping original libc/next/csu targets; source directory is absent: ${NEXT_LIBC_CSU_SOURCE_DIR}")
  return()
endif()
set(NEXT_LIBC_CSU_MISSING_SOURCES)
foreach(source Makefile crt0.s init_shlibs.c)
  if(NOT EXISTS "${NEXT_LIBC_CSU_SOURCE_DIR}/${source}")
    list(APPEND NEXT_LIBC_CSU_MISSING_SOURCES "${source}")
  endif()
endforeach()
if(NEXT_LIBC_CSU_MISSING_SOURCES)
  message(STATUS
    "Skipping original libc/next/csu targets; missing archived inputs: ${NEXT_LIBC_CSU_MISSING_SOURCES}")
  return()
endif()
foreach(input NEXT_LIBC_CSU_ASM_ADAPTER NEXT_LIBC_CSU_OBJECT_CHECKER
              NEXT_LIBC_CSU_ASM_TEST NEXT_LIBC_CSU_STARTUP_TEST NEXT_CLANG
              NEXT_LIBC_CSU_MC NEXT_LIBC_CSU_OBJDUMP NEXT_LIBC_CSU_NM
              NEXT_LINKER NEXT_RUBY)
  if(NOT EXISTS "${${input}}" OR IS_DIRECTORY "${${input}}")
    message(FATAL_ERROR "Missing libc/next/csu input ${input}: ${${input}}")
  endif()
endforeach()
set(NEXT_LIBC_CSU_INPUTS
  "${NEXT_LIBC_CSU_SOURCE_DIR}/Makefile"
  "${NEXT_LIBC_CSU_SOURCE_DIR}/crt0.s"
  "${NEXT_LIBC_CSU_SOURCE_DIR}/init_shlibs.c"
  "${NEXT_LIBC_CSU_ASM_ADAPTER}"
  "${NEXT_LIBC_CSU_OBJECT_CHECKER}"
  "${NEXT_LIBC_CSU_ASM_TEST}"
  "${NEXT_LIBC_CSU_STARTUP_TEST}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_LIBC_CSU_INPUTS})

add_custom_command(OUTPUT "${NEXT_LIBC_CSU_PREPROCESSOR}"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${NEXT_LIBC_CSU_OUTPUT_DIR}"
  COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep -Wno-extra-tokens
    -E -DCRT0 -DASSEMBLER -x assembler-with-cpp
    "${NEXT_LIBC_CSU_SOURCE_DIR}/crt0.s"
    -o "${NEXT_LIBC_CSU_PREPROCESSOR}"
  DEPENDS "${NEXT_LIBC_CSU_SOURCE_DIR}/crt0.s" "${NEXT_CLANG}"
  COMMENT "Preprocessing original libc/next/csu crt0.s with CRT0 and ASSEMBLER"
  VERBATIM)

add_custom_command(OUTPUT "${NEXT_LIBC_CSU_TRANSLATED}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_CSU_ASM_ADAPTER}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --preprocessed "${NEXT_LIBC_CSU_PREPROCESSOR}"
    --translated "${NEXT_LIBC_CSU_TRANSLATED}"
    --receipt "${NEXT_LIBC_CSU_RECEIPT}"
    --toolchain "${NEXT_TOOLCHAIN}"
  DEPENDS "${NEXT_LIBC_CSU_PREPROCESSOR}" ${NEXT_LIBC_CSU_INPUTS}
    "${NEXT_RUBY}" "${NEXT_TOOLCHAIN}/bin/clang"
  BYPRODUCTS "${NEXT_LIBC_CSU_RECEIPT}"
  COMMENT "Staging the pinned original crt0.s for LLVM MC"
  VERBATIM)

add_custom_command(OUTPUT "${NEXT_LIBC_CSU_ASM_OBJECT}"
  COMMAND "${NEXT_LIBC_CSU_MC}" --triple=m68k-next-nextstep
    -mcpu=M68040 -filetype=obj "${NEXT_LIBC_CSU_TRANSLATED}"
    -o "${NEXT_LIBC_CSU_ASM_OBJECT}"
  DEPENDS "${NEXT_LIBC_CSU_TRANSLATED}" "${NEXT_LIBC_CSU_MC}"
  COMMENT "Assembling original libc/next/csu crt0 startup code"
  VERBATIM)

add_custom_command(OUTPUT "${NEXT_LIBC_CSU_INIT_OBJECT}"
  COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep
    ${NEXT_RUNTIME_RESOURCE_DIR_FLAG}
    -mcpu=M68040 -std=gnu89 -fcommon -fwritable-strings -fno-builtin
    -fno-stack-protector -fno-pic -fno-unwind-tables
    -fno-asynchronous-unwind-tables -msoft-float
    "-O${NEXT_OPTIMIZATION_LEVEL}"
    "-I${NEXT_LIBC_PUBLIC_INCLUDE_DIR}" -c
    "${NEXT_LIBC_CSU_SOURCE_DIR}/init_shlibs.c"
    -o "${NEXT_LIBC_CSU_INIT_OBJECT}"
  DEPENDS "${NEXT_LIBC_CSU_SOURCE_DIR}/init_shlibs.c"
    "${NEXT_CLANG}"
  COMMENT "Compiling original libc/next/csu init_shlibs.c"
  VERBATIM)

add_custom_command(OUTPUT "${NEXT_LIBC_CSU_OBJECTS_STAMP}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_CSU_OBJECT_CHECKER}"
    --mode objects
    --objdump "${NEXT_LIBC_CSU_OBJDUMP}"
    --nm "${NEXT_LIBC_CSU_NM}"
    --mc "${NEXT_LIBC_CSU_MC}"
    --asm-object "${NEXT_LIBC_CSU_ASM_OBJECT}"
    --init-object "${NEXT_LIBC_CSU_INIT_OBJECT}"
    --receipt "${NEXT_LIBC_CSU_RECEIPT}"
    --stamp "${NEXT_LIBC_CSU_OBJECTS_STAMP}"
  DEPENDS "${NEXT_LIBC_CSU_ASM_OBJECT}" "${NEXT_LIBC_CSU_INIT_OBJECT}"
    "${NEXT_LIBC_CSU_RECEIPT}" "${NEXT_LIBC_CSU_OBJECT_CHECKER}"
    "${NEXT_LIBC_CSU_MC}" "${NEXT_LIBC_CSU_OBJDUMP}"
    "${NEXT_LIBC_CSU_NM}" "${NEXT_RUBY}"
  COMMENT "Checking original crt0 sections, symbols, and stripped debug records"
  VERBATIM)

add_custom_target(nextstep-original-libc-csu-objects
  DEPENDS "${NEXT_LIBC_CSU_OBJECTS_STAMP}")

# The actual startup inputs fail ld64.lld -r with an unsupported-option
# warning and unresolved main/exit errors; a dependency-free probe shows that
# -r can emit MH_EXECUTE. The checker preserves any attempt and requires
# MH_OBJECT before accepting a combined startup object.
add_custom_command(OUTPUT "${NEXT_LIBC_CSU_COMBINE_STAMP}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_CSU_OBJECT_CHECKER}"
    --mode combine
    --objdump "${NEXT_LIBC_CSU_OBJDUMP}"
    --nm "${NEXT_LIBC_CSU_NM}"
    --linker "${NEXT_LINKER}"
    --asm-object "${NEXT_LIBC_CSU_ASM_OBJECT}"
    --init-object "${NEXT_LIBC_CSU_INIT_OBJECT}"
    --attempt-output "${NEXT_LIBC_CSU_COMBINE_ATTEMPT}"
    --stamp "${NEXT_LIBC_CSU_COMBINE_STAMP}"
  DEPENDS "${NEXT_LIBC_CSU_OBJECTS_STAMP}" ${NEXT_LIBC_CSU_INPUTS}
    "${NEXT_LINKER}" "${NEXT_LIBC_CSU_OBJECT_CHECKER}"
    "${NEXT_LIBC_CSU_OBJDUMP}" "${NEXT_LIBC_CSU_NM}" "${NEXT_RUBY}"
  BYPRODUCTS "${NEXT_LIBC_CSU_COMBINE_ATTEMPT}"
  COMMENT "Probing ld64.lld for the original crt0 relocatable combine"
  VERBATIM)
add_custom_target(nextstep-original-libc-csu-relocatable
  DEPENDS "${NEXT_LIBC_CSU_COMBINE_STAMP}")
add_custom_target(nextstep-original-libc-csu
  DEPENDS nextstep-original-libc-csu-relocatable)

add_custom_target(nextstep-test-original-libc-csu-adapter
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_CSU_ASM_TEST}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_CSU_STARTUP_TEST}"
  DEPENDS ${NEXT_LIBC_CSU_ASM_TEST} ${NEXT_LIBC_CSU_STARTUP_TEST}
    "${NEXT_LIBC_CSU_ASM_ADAPTER}" "${NEXT_LIBC_CSU_OBJECT_CHECKER}"
  COMMENT "Testing original libc/next/csu staging and object gates"
  VERBATIM)
