# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Bounded original NeXT libc PROF startup and runtime objects. This does not
# synthesize the absent libsys_p.a or mcrt0/-p profile.

set(NEXT_LIBC_PROF_OUTPUT_DIR "${CMAKE_BINARY_DIR}/libc-34.1-prof")
set(NEXT_LIBC_PROF_CSU_DIR "${NEXT_LIBC_PROF_OUTPUT_DIR}/csu")
set(NEXT_LIBC_PROF_GCRT0_PREPROCESSED
  "${NEXT_LIBC_PROF_CSU_DIR}/gcrt0.preprocessed.s")
set(NEXT_LIBC_PROF_GCRT0_TRANSLATED
  "${NEXT_LIBC_PROF_CSU_DIR}/gcrt0.translated.s")
set(NEXT_LIBC_PROF_GCRT0_ADAPTER_RECEIPT
  "${NEXT_LIBC_PROF_CSU_DIR}/gcrt0-adapter-receipt.json")
set(NEXT_LIBC_PROF_GCRT0_ASM_OBJECT
  "${NEXT_LIBC_PROF_CSU_DIR}/gcrt0-assembly.o")
set(NEXT_LIBC_PROF_GCRT0_RAW_OBJECT
  "${NEXT_LIBC_PROF_CSU_DIR}/gcrt0.raw.macho")
set(NEXT_LIBC_PROF_GCRT0_OBJECT
  "${NEXT_LIBC_PROF_CSU_DIR}/gcrt0.indr-n.macho")
set(NEXT_LIBC_PROF_GCRT0_INDR_RECEIPT
  "${NEXT_LIBC_PROF_CSU_DIR}/gcrt0.indr-n.receipt.json")
set(NEXT_LIBC_PROF_GCRT0_VALIDATION
  "${NEXT_LIBC_PROF_CSU_DIR}/gcrt0-validated.json")

set(NEXT_LIBC_PROF_GMON_DIR "${NEXT_LIBC_PROF_OUTPUT_DIR}/gmon")
set(NEXT_LIBC_PROF_GMON_ASSEMBLY
  "${NEXT_LIBC_PROF_GMON_DIR}/gmon.prof.s")
set(NEXT_LIBC_PROF_GMON_ASSEMBLY_RECEIPT
  "${NEXT_LIBC_PROF_GMON_DIR}/gmon-prof-runtime-receipt.json")
set(NEXT_LIBC_PROF_GMON_DEPFILE
  "${NEXT_LIBC_PROF_GMON_DIR}/gmon.prof.d")
set(NEXT_LIBC_PROF_GMON_ASSEMBLED_OBJECT
  "${NEXT_LIBC_PROF_GMON_DIR}/gmon-assembled.o")
set(NEXT_LIBC_PROF_GMON_OBJECT
  "${NEXT_LIBC_PROF_GMON_DIR}/gmon.prof.o")
set(NEXT_LIBC_PROF_GMON_VALIDATION
  "${NEXT_LIBC_PROF_GMON_DIR}/gmon-prof-runtime-validated.json")

set(NEXT_LIBC_PROF_CALLER_DIR "${NEXT_LIBC_PROF_OUTPUT_DIR}/caller-probe")
set(NEXT_LIBC_PROF_CALLER_VALIDATION
  "${NEXT_LIBC_PROF_CALLER_DIR}/libc-prof-caller-validated.json")
set(NEXT_LIBC_PROF_CALLER_OBJECT
  "${NEXT_LIBC_PROF_CALLER_DIR}/libc-prof-caller-probe.o")
set(NEXT_LIBC_PROF_CALLER_DEPFILE
  "${NEXT_LIBC_PROF_CALLER_DIR}/libc-prof-caller-probe.d")
set(NEXT_LIBC_PROF_CALLER_TRACE
  "${NEXT_LIBC_PROF_CALLER_DIR}/libc-prof-caller-driver-trace.txt")
set(NEXT_LIBC_PROF_CALLER_RECEIPT
  "${NEXT_LIBC_PROF_CALLER_DIR}/libc-prof-caller-receipt.json")
set(NEXT_LIBC_PROF_RUNTIME_MAP
  "${NEXT_LIBC_PROF_OUTPUT_DIR}/libc-prof-runtime.map")
set(NEXT_LIBC_PROF_RUNTIME_VALIDATION
  "${NEXT_LIBC_PROF_OUTPUT_DIR}/libc-prof-runtime-validated.json")
set(NEXT_LIBC_PROF_GUEST_GMON_OUTPUT
  "${CMAKE_BINARY_DIR}/guest-results/gmon.out" CACHE FILEPATH
  "gmon.out copied from a NeXT guest run of the original profiling fixture")
set(NEXT_LIBC_PROF_GUEST_GMON_VALIDATION
  "${NEXT_LIBC_PROF_OUTPUT_DIR}/guest-gmon-out-validated.json")

set(NEXT_LIBC_PROF_ASM_ADAPTER
  "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-csu-asm.rb")
set(NEXT_LIBC_PROF_GMON_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-gmon-prof.rb")
set(NEXT_LIBC_PROF_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-prof-runtime.rb")
set(NEXT_LIBC_PROF_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-prof-runtime.rb")
set(NEXT_LIBC_PROF_PROBE_SOURCE
  "${CMAKE_CURRENT_LIST_DIR}/libc-prof-caller-probe.c")
set(NEXT_LIBC_PROF_GMON_OUTPUT_PROBE_SOURCE
  "${CMAKE_CURRENT_LIST_DIR}/libc-prof-gmon-output-probe.c")
set(NEXT_LIBC_PROF_GMON_OUTPUT_PROBE_MAP
  "${NEXT_LIBC_PROF_OUTPUT_DIR}/libc-prof-gmon-output-probe.map")
set(NEXT_LIBC_PROF_GMON_OUTPUT_PROBE_VALIDATION
  "${NEXT_LIBC_PROF_OUTPUT_DIR}/libc-prof-gmon-output-probe-validated.json")
set(NEXT_LIBC_PROF_GMON_SOURCE
  "${NEXT_LIBC_STATIC_ADAPTER_DIR}/next/gen/gmon.c")
set(NEXT_LIBC_PROF_GMON_ADAPTER_RECEIPT
  "${NEXT_LIBC_STATIC_ADAPTER_DIR}/inputs.json")
set(NEXT_LIBC_PROF_GMON_INCLUDE_DIR
  "${NEXT_LIBC_STATIC_ADAPTER_DIR}/next-gen-headers")
set(NEXT_LIBC_PROF_GMON_SOURCE_DIR
  "${NEXT_LIBC_ROOT}/libc/next/gen")
set(NEXT_LIBC_PROF_CSU_SOURCE_DIR
  "${NEXT_LIBC_ROOT}/libc/next/csu")
set(NEXT_LIBC_PROF_CSU_MAKEFILE
  "${NEXT_LIBC_PROF_CSU_SOURCE_DIR}/Makefile")
set(NEXT_LIBC_PROF_CRT0_SOURCE
  "${NEXT_LIBC_PROF_CSU_SOURCE_DIR}/crt0.s")
set(NEXT_LIBC_PROF_GMON_MAKEFILE
  "${NEXT_LIBC_PROF_GMON_SOURCE_DIR}/Makefile")
set(NEXT_LIBC_PROF_GMON_HEADER
  "${NEXT_LIBC_PROF_GMON_SOURCE_DIR}/gmon.h")
set(NEXT_LIBC_PROF_GMON_EX
  "${NEXT_LIBC_PROF_GMON_SOURCE_DIR}/gmon.ex")
set(NEXT_LIBC_PROF_INDR_SOURCE
  "${NEXT_SOURCE_ROOT}/cc-31.1/misc/indr.c")

set(NEXT_LIBC_PROF_NM "${NEXT_TOOLCHAIN}/bin/llvm-nm")
set(NEXT_LIBC_PROF_OBJDUMP "${NEXT_TOOLCHAIN}/bin/llvm-objdump")
set(NEXT_LIBC_PROF_MC "${NEXT_TOOLCHAIN}/bin/llvm-mc")
set(NEXT_LIBC_PROF_RESOURCE_DIR_ARGS)
if(NEXT_RUNTIME_RESOURCE_DIR_FLAG)
  list(APPEND NEXT_LIBC_PROF_RESOURCE_DIR_ARGS
    --resource-dir-flag "${NEXT_RUNTIME_RESOURCE_DIR_FLAG}")
endif()
set(NEXT_LIBC_PROF_CSU_INPUTS
  "${NEXT_LIBC_PROF_CSU_MAKEFILE}"
  "${NEXT_LIBC_PROF_CRT0_SOURCE}"
  "${NEXT_LIBC_PROF_CSU_SOURCE_DIR}/gmon.h")
set(NEXT_LIBC_PROF_GMON_INPUTS
  "${NEXT_LIBC_PROF_GMON_MAKEFILE}"
  "${NEXT_LIBC_PROF_GMON_SOURCE_DIR}/gmon.c"
  "${NEXT_LIBC_PROF_GMON_HEADER}"
  "${NEXT_LIBC_PROF_GMON_EX}"
  "${NEXT_LIBC_PROF_INDR_SOURCE}")
set(NEXT_LIBC_PROF_OVERLAY_INPUTS
  "${NEXT_LIBC_PROF_ASM_ADAPTER}"
  "${NEXT_LIBC_PROF_GMON_HELPER}"
  "${NEXT_LIBC_PROF_CHECKER}"
  "${NEXT_LIBC_PROF_TEST}"
  "${NEXT_LIBC_PROF_PROBE_SOURCE}"
  "${NEXT_LIBC_PROF_GMON_OUTPUT_PROBE_SOURCE}"
  "${NEXT_LIBC_STATIC_CSU_INDR_HELPER}")
foreach(input IN LISTS NEXT_LIBC_PROF_CSU_INPUTS NEXT_LIBC_PROF_GMON_INPUTS
    NEXT_LIBC_PROF_OVERLAY_INPUTS)
  if(NOT EXISTS "${input}")
    message(FATAL_ERROR "Missing original libc profiling input: ${input}")
  endif()
endforeach()
foreach(tool NEXT_CLANG NEXT_LINKER NEXT_RUBY NEXT_LIBC_PROF_NM
    NEXT_LIBC_PROF_OBJDUMP NEXT_LIBC_PROF_MC)
  if(NOT EXISTS "${${tool}}" OR IS_DIRECTORY "${${tool}}")
    message(FATAL_ERROR "Missing original libc profiling tool ${tool}: ${${tool}}")
  endif()
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_LIBC_PROF_CSU_INPUTS} ${NEXT_LIBC_PROF_GMON_INPUTS}
  ${NEXT_LIBC_PROF_OVERLAY_INPUTS}
  "${NEXT_LIBC_PROF_GMON_ADAPTER_RECEIPT}"
  "${NEXT_LIBC_PROF_GMON_SOURCE}")

add_custom_command(OUTPUT "${NEXT_LIBC_PROF_GCRT0_PREPROCESSED}"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${NEXT_LIBC_PROF_CSU_DIR}"
  COMMAND "${NEXT_CLANG}" --target=m68k-next-nextstep
    -Wno-extra-tokens -E -DGCRT0 -DASSEMBLER -x assembler-with-cpp
    "${NEXT_LIBC_PROF_CRT0_SOURCE}"
    -o "${NEXT_LIBC_PROF_GCRT0_PREPROCESSED}"
  DEPENDS "${NEXT_LIBC_PROF_CRT0_SOURCE}" "${NEXT_LIBC_PROF_CSU_SOURCE_DIR}/gmon.h"
    "${NEXT_CLANG}"
  COMMENT "Preprocessing original libc GCRT0 startup"
  VERBATIM)

add_custom_command(OUTPUT "${NEXT_LIBC_PROF_GCRT0_TRANSLATED}"
    "${NEXT_LIBC_PROF_GCRT0_ADAPTER_RECEIPT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_PROF_ASM_ADAPTER}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --preprocessed "${NEXT_LIBC_PROF_GCRT0_PREPROCESSED}"
    --translated "${NEXT_LIBC_PROF_GCRT0_TRANSLATED}"
    --receipt "${NEXT_LIBC_PROF_GCRT0_ADAPTER_RECEIPT}"
    --toolchain "${NEXT_TOOLCHAIN}" --profile gcrt0
  DEPENDS "${NEXT_LIBC_PROF_GCRT0_PREPROCESSED}"
    ${NEXT_LIBC_PROF_CSU_INPUTS} ${NEXT_LIBC_PROF_OVERLAY_INPUTS}
    "${NEXT_RUBY}" "${NEXT_TOOLCHAIN}/bin/clang"
  COMMENT "Staging the fingerprinted original GCRT0 assembly"
  VERBATIM)

add_custom_command(OUTPUT "${NEXT_LIBC_PROF_GCRT0_ASM_OBJECT}"
  COMMAND "${NEXT_LIBC_PROF_MC}" --triple=m68k-next-nextstep
    -mcpu=M68040 -filetype=obj "${NEXT_LIBC_PROF_GCRT0_TRANSLATED}"
    -o "${NEXT_LIBC_PROF_GCRT0_ASM_OBJECT}"
  DEPENDS "${NEXT_LIBC_PROF_GCRT0_TRANSLATED}" "${NEXT_LIBC_PROF_MC}"
  COMMENT "Assembling original GCRT0 startup code"
  VERBATIM)

add_custom_command(OUTPUT "${NEXT_LIBC_PROF_GCRT0_RAW_OBJECT}"
  COMMAND "${NEXT_LINKER}" -arch m68k -r -X -o
    "${NEXT_LIBC_PROF_GCRT0_RAW_OBJECT}"
    "${NEXT_LIBC_PROF_GCRT0_ASM_OBJECT}" "${NEXT_LIBC_CSU_INIT_OBJECT}"
  DEPENDS "${NEXT_LIBC_PROF_GCRT0_ASM_OBJECT}"
    "${NEXT_LIBC_CSU_INIT_OBJECT}"
    nextstep-original-libc-csu-objects "${NEXT_LINKER}"
  COMMENT "Combining the original GCRT0 and shared-library initializer"
  VERBATIM)

add_custom_command(OUTPUT "${NEXT_LIBC_PROF_GCRT0_OBJECT}"
    "${NEXT_LIBC_PROF_GCRT0_INDR_RECEIPT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_STATIC_CSU_INDR_HELPER}"
    --raw-object "${NEXT_LIBC_PROF_GCRT0_RAW_OBJECT}"
    --ind-list-source-object "${NEXT_LIBC_CSU_COMBINE_ATTEMPT}"
    --ind-list-receipt "${NEXT_LIBC_STATIC_RECEIPT}"
    --csu-makefile "${NEXT_LIBC_STATIC_CSU_MAKEFILE}"
    --indr-source "${NEXT_LIBC_STATIC_INDR_SOURCE}"
    --output "${NEXT_LIBC_PROF_GCRT0_OBJECT}"
    --receipt "${NEXT_LIBC_PROF_GCRT0_INDR_RECEIPT}"
  DEPENDS "${NEXT_LIBC_PROF_GCRT0_RAW_OBJECT}"
    nextstep-original-libc-static-archive
    nextstep-original-libc-csu-relocatable
    "${NEXT_LIBC_STATIC_CSU_INDR_HELPER}" "${NEXT_LIBC_STATIC_RECEIPT}"
    "${NEXT_LIBC_STATIC_ARCHIVE}" "${NEXT_LIBC_CSU_COMBINE_ATTEMPT}"
    "${NEXT_LIBC_STATIC_CSU_MAKEFILE}" "${NEXT_LIBC_STATIC_INDR_SOURCE}"
    "${NEXT_RUBY}"
  COMMENT "Applying the original shared IND_LIST to GCRT0 with indr -n semantics"
  VERBATIM)

add_custom_command(OUTPUT "${NEXT_LIBC_PROF_GCRT0_VALIDATION}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_PROF_CHECKER}"
    --mode gcrt0 --receipt "${NEXT_LIBC_PROF_GCRT0_ADAPTER_RECEIPT}"
    --asm-object "${NEXT_LIBC_PROF_GCRT0_ASM_OBJECT}"
    --combined-object "${NEXT_LIBC_PROF_GCRT0_RAW_OBJECT}"
    --translated-object "${NEXT_LIBC_PROF_GCRT0_OBJECT}"
    --translation-receipt "${NEXT_LIBC_PROF_GCRT0_INDR_RECEIPT}"
    --ind-list-source-object "${NEXT_LIBC_CSU_COMBINE_ATTEMPT}"
    --nm "${NEXT_LIBC_PROF_NM}" --objdump "${NEXT_LIBC_PROF_OBJDUMP}"
    --stamp "${NEXT_LIBC_PROF_GCRT0_VALIDATION}"
  DEPENDS "${NEXT_LIBC_PROF_GCRT0_ASM_OBJECT}"
    "${NEXT_LIBC_PROF_GCRT0_RAW_OBJECT}" "${NEXT_LIBC_PROF_GCRT0_OBJECT}"
    "${NEXT_LIBC_PROF_GCRT0_ADAPTER_RECEIPT}"
    "${NEXT_LIBC_PROF_GCRT0_INDR_RECEIPT}"
    "${NEXT_LIBC_PROF_CHECKER}" "${NEXT_LIBC_PROF_NM}"
    "${NEXT_LIBC_PROF_OBJDUMP}" "${NEXT_RUBY}"
  COMMENT "Checking original GCRT0 and post-IND_LIST startup contracts"
  VERBATIM)
add_custom_target(nextstep-original-libc-gcrt0-relocatable
  DEPENDS "${NEXT_LIBC_PROF_GCRT0_VALIDATION}")

add_custom_command(OUTPUT "${NEXT_LIBC_PROF_GMON_ASSEMBLY}"
    "${NEXT_LIBC_PROF_GMON_ASSEMBLY_RECEIPT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_PROF_GMON_HELPER}"
    --libc-root "${NEXT_LIBC_ROOT}"
    --adapter-dir "${NEXT_LIBC_STATIC_ADAPTER_DIR}"
    --adapter-receipt "${NEXT_LIBC_PROF_GMON_ADAPTER_RECEIPT}"
    --staged-source "${NEXT_LIBC_PROF_GMON_SOURCE}"
    --public-include-dir "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}"
    --compiler-include-dir "${NEXT_LIBC_COMPILER_INCLUDE_DIR}"
    --sysroot "${NEXT_SYSROOT}" --clang "${NEXT_CLANG}"
    --output-dir "${NEXT_LIBC_PROF_GMON_DIR}"
    ${NEXT_LIBC_PROF_RESOURCE_DIR_ARGS}
  DEPENDS "${NEXT_LIBC_PROF_GMON_ADAPTER_RECEIPT}"
    "${NEXT_LIBC_PROF_GMON_MAKEFILE}"
    "${NEXT_LIBC_PROF_GMON_HEADER}"
    "${NEXT_LIBC_PROF_GMON_EX}"
    ${NEXT_LIBC_PROF_OVERLAY_INPUTS}
    "${NEXT_CLANG}" "${NEXT_RUBY}"
  DEPFILE "${NEXT_LIBC_PROF_GMON_DEPFILE}"
  BYPRODUCTS "${NEXT_LIBC_PROF_GMON_DEPFILE}"
    "${NEXT_LIBC_PROF_GMON_DIR}/gmon.generated.s"
  COMMENT "Compiling the original uninstrumented PROF gmon runtime"
  VERBATIM)

add_custom_command(OUTPUT "${NEXT_LIBC_PROF_GMON_ASSEMBLED_OBJECT}"
  COMMAND "${NEXT_LIBC_PROF_MC}" --triple=m68k-next-nextstep
    -mcpu=M68040 -filetype=obj "${NEXT_LIBC_PROF_GMON_ASSEMBLY}"
    -o "${NEXT_LIBC_PROF_GMON_ASSEMBLED_OBJECT}"
  DEPENDS "${NEXT_LIBC_PROF_GMON_ASSEMBLY}" "${NEXT_LIBC_PROF_MC}"
  COMMENT "Assembling original PROF gmon code"
  VERBATIM)

add_custom_command(OUTPUT "${NEXT_LIBC_PROF_GMON_OBJECT}"
  COMMAND "${NEXT_LINKER}" -arch m68k -r -X -o
    "${NEXT_LIBC_PROF_GMON_OBJECT}" "${NEXT_LIBC_PROF_GMON_ASSEMBLED_OBJECT}"
  DEPENDS "${NEXT_LIBC_PROF_GMON_ASSEMBLED_OBJECT}" "${NEXT_LINKER}"
  COMMENT "Combining the original gmon profiler object with ld -X -r semantics"
  VERBATIM)

add_custom_command(OUTPUT "${NEXT_LIBC_PROF_GMON_VALIDATION}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_PROF_CHECKER}"
    --mode gmon --receipt "${NEXT_LIBC_PROF_GMON_ASSEMBLY_RECEIPT}"
    --assembly "${NEXT_LIBC_PROF_GMON_ASSEMBLY}"
    --object "${NEXT_LIBC_PROF_GMON_OBJECT}"
    --nm "${NEXT_LIBC_PROF_NM}" --objdump "${NEXT_LIBC_PROF_OBJDUMP}"
    --stamp "${NEXT_LIBC_PROF_GMON_VALIDATION}"
  DEPENDS "${NEXT_LIBC_PROF_GMON_OBJECT}"
    "${NEXT_LIBC_PROF_GMON_ASSEMBLY}"
    "${NEXT_LIBC_PROF_GMON_ASSEMBLY_RECEIPT}"
    "${NEXT_LIBC_PROF_CHECKER}" "${NEXT_LIBC_PROF_NM}"
    "${NEXT_LIBC_PROF_OBJDUMP}" "${NEXT_RUBY}"
  COMMENT "Checking gmon symbols and its historical A6 frame contract"
  VERBATIM)
add_custom_target(nextstep-original-libc-gmon-prof-runtime
  DEPENDS "${NEXT_LIBC_PROF_GMON_VALIDATION}")

add_custom_target(nextstep-original-libc-prof-runtime
  DEPENDS nextstep-original-libc-gcrt0-relocatable
    nextstep-original-libc-gmon-prof-runtime)

add_custom_command(OUTPUT "${NEXT_LIBC_PROF_CALLER_VALIDATION}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_PROF_CHECKER}"
    --mode caller --source "${NEXT_LIBC_PROF_PROBE_SOURCE}"
    --clang "${NEXT_CLANG}" --sysroot "${NEXT_SYSROOT}"
    --optimization-level "${NEXT_OPTIMIZATION_LEVEL}"
    ${NEXT_LIBC_PROF_RESOURCE_DIR_ARGS}
    --nm "${NEXT_LIBC_PROF_NM}" --objdump "${NEXT_LIBC_PROF_OBJDUMP}"
    --output-dir "${NEXT_LIBC_PROF_CALLER_DIR}"
  DEPENDS "${NEXT_LIBC_PROF_PROBE_SOURCE}" "${NEXT_LIBC_PROF_CHECKER}"
    "${NEXT_CLANG}" "${NEXT_LIBC_PROF_NM}" "${NEXT_LIBC_PROF_OBJDUMP}"
    "${NEXT_RUBY}"
  DEPFILE "${NEXT_LIBC_PROF_CALLER_DEPFILE}"
  BYPRODUCTS "${NEXT_LIBC_PROF_CALLER_OBJECT}"
    "${NEXT_LIBC_PROF_CALLER_DEPFILE}" "${NEXT_LIBC_PROF_CALLER_TRACE}"
    "${NEXT_LIBC_PROF_CALLER_RECEIPT}"
  COMMENT "Checking that NeXTSTEP -pg emits the original bare mcount calls"
  VERBATIM)
add_custom_target(nextstep-test-original-libc-pg-codegen
  DEPENDS "${NEXT_LIBC_PROF_CALLER_VALIDATION}")

# This bounded executable uses the original translated GCRT0, original
# uninstrumented PROF gmon runtime, a caller compiled with -pg, the complete
# rebuilt STD libc_static.a, and only compiler-queried builtins. It does not
# model the driver's separate -lsys_p package, which is not in the SDK.
if(TARGET next_original_libc_static AND
   TARGET nextstep-original-libc-gcrt0-relocatable AND
   TARGET nextstep-original-libc-gmon-prof-runtime AND
   DEFINED NEXT_BUILTINS_ARCHIVE)
  foreach(profile_object NEXT_LIBC_PROF_GCRT0_OBJECT
      NEXT_LIBC_PROF_GMON_OBJECT NEXT_LIBC_PROF_CALLER_OBJECT)
    set_source_files_properties("${${profile_object}}"
      PROPERTIES GENERATED TRUE EXTERNAL_OBJECT TRUE)
  endforeach()
  add_executable(next_libc_prof_runtime EXCLUDE_FROM_ALL
    "${NEXT_LIBC_PROF_GCRT0_OBJECT}"
    "${NEXT_LIBC_PROF_GMON_OBJECT}"
    "${NEXT_LIBC_PROF_CALLER_OBJECT}")
  set_target_properties(next_libc_prof_runtime PROPERTIES
    OUTPUT_NAME libc-prof-runtime LINKER_LANGUAGE C)
  target_link_options(next_libc_prof_runtime PRIVATE
    -nostdlib "-Wl,-e,start" "-Wl,-map,${NEXT_LIBC_PROF_RUNTIME_MAP}")
  target_link_libraries(next_libc_prof_runtime PRIVATE next_original_policy
    next_original_libc_static "${NEXT_BUILTINS_ARCHIVE}")
  add_dependencies(next_libc_prof_runtime
    nextstep-original-libc-gcrt0-relocatable
    nextstep-original-libc-gmon-prof-runtime
    nextstep-test-original-libc-pg-codegen)
  set_property(TARGET next_libc_prof_runtime APPEND PROPERTY LINK_DEPENDS
    "${NEXT_LIBC_STATIC_ARCHIVE}" "${NEXT_BUILTINS_ARCHIVE}"
    "${NEXT_LIBC_PROF_CHECKER}"
    "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb")
  add_custom_command(TARGET next_libc_prof_runtime POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      "$<TARGET_FILE:next_libc_prof_runtime>"
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_PROF_CHECKER}"
      --mode executable --binary "$<TARGET_FILE:next_libc_prof_runtime>"
      --nm "${NEXT_LIBC_PROF_NM}" --map "${NEXT_LIBC_PROF_RUNTIME_MAP}"
      --startup "${NEXT_LIBC_PROF_GCRT0_OBJECT}"
      --gmon-object "${NEXT_LIBC_PROF_GMON_OBJECT}"
      --caller-object "${NEXT_LIBC_PROF_CALLER_OBJECT}"
      --archive "${NEXT_LIBC_STATIC_ARCHIVE}"
      --builtins "${NEXT_BUILTINS_ARCHIVE}"
      --stamp "${NEXT_LIBC_PROF_RUNTIME_VALIDATION}"
    VERBATIM)
  add_custom_target(nextstep-original-libc-prof-runtime-executable
    DEPENDS next_libc_prof_runtime)
else()
  message(FATAL_ERROR
    "Original libc profiling executable requires the static archive, GCRT0, and gmon targets")
endif()

# The guest runs this companion after the PROF fixture. It uses normal
# translated CRT0 so its exit does not start profiling again and overwrite the
# gmon.out being inspected.
if(TARGET next_original_libc_static AND
   TARGET nextstep-original-libc-csu-indirected AND
   DEFINED NEXT_LIBC_STATIC_CRT0 AND
   DEFINED NEXT_BUILTINS_ARCHIVE)
  set_source_files_properties("${NEXT_LIBC_STATIC_CRT0}"
    PROPERTIES GENERATED TRUE EXTERNAL_OBJECT TRUE)
  add_executable(next_libc_prof_gmon_output_probe EXCLUDE_FROM_ALL
    "${NEXT_LIBC_STATIC_CRT0}" "${NEXT_LIBC_PROF_GMON_OUTPUT_PROBE_SOURCE}")
  set_target_properties(next_libc_prof_gmon_output_probe PROPERTIES
    OUTPUT_NAME libc-prof-gmon-output-probe LINKER_LANGUAGE C)
  target_link_options(next_libc_prof_gmon_output_probe PRIVATE
    -nostdlib "-Wl,-e,start"
    "-Wl,-map,${NEXT_LIBC_PROF_GMON_OUTPUT_PROBE_MAP}")
  target_link_libraries(next_libc_prof_gmon_output_probe PRIVATE
    next_original_policy next_original_libc_static "${NEXT_BUILTINS_ARCHIVE}")
  add_dependencies(next_libc_prof_gmon_output_probe
    nextstep-original-libc-csu-indirected)
  set_property(TARGET next_libc_prof_gmon_output_probe APPEND PROPERTY LINK_DEPENDS
    "${NEXT_LIBC_STATIC_CRT0}" "${NEXT_LIBC_STATIC_ARCHIVE}"
    "${NEXT_BUILTINS_ARCHIVE}" "${NEXT_LIBC_PROF_CHECKER}")
  add_custom_command(TARGET next_libc_prof_gmon_output_probe POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      "$<TARGET_FILE:next_libc_prof_gmon_output_probe>"
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_PROF_CHECKER}"
      --mode output-probe-executable
      --binary "$<TARGET_FILE:next_libc_prof_gmon_output_probe>"
      --nm "${NEXT_LIBC_PROF_NM}"
      --map "${NEXT_LIBC_PROF_GMON_OUTPUT_PROBE_MAP}"
      --startup "${NEXT_LIBC_STATIC_CRT0}"
      --archive "${NEXT_LIBC_STATIC_ARCHIVE}"
      --builtins "${NEXT_BUILTINS_ARCHIVE}"
      --source "${NEXT_LIBC_PROF_GMON_OUTPUT_PROBE_SOURCE}"
      --stamp "${NEXT_LIBC_PROF_GMON_OUTPUT_PROBE_VALIDATION}"
    VERBATIM)
  add_custom_target(nextstep-original-libc-prof-gmon-output-probe
    DEPENDS next_libc_prof_gmon_output_probe)
else()
  message(FATAL_ERROR
    "Original libc gmon.out verifier requires normal translated CRT0 and the static archive")
endif()

# The guest copies its result into this path. This explicit target parses the
# original 32-bit NeXT gmon header and requires at least one in-range call arc.
add_custom_target(nextstep-test-original-libc-prof-gmon-output
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_PROF_CHECKER}"
    --mode gmon-output --output "${NEXT_LIBC_PROF_GUEST_GMON_OUTPUT}"
    --stamp "${NEXT_LIBC_PROF_GUEST_GMON_VALIDATION}"
  DEPENDS "${NEXT_LIBC_PROF_CHECKER}"
  COMMENT "Validating gmon.out produced by the NeXT guest profiling fixture"
  VERBATIM)

add_custom_target(nextstep-test-original-libc-prof-adapters
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_PROF_TEST}"
  COMMAND "${NEXT_RUBY}"
    "${CMAKE_CURRENT_LIST_DIR}/test-libc-csu-asm.rb"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_STATIC_CSU_INDR_HELPER}" --self-test
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-libc-csu-indr.rb"
  DEPENDS ${NEXT_LIBC_PROF_OVERLAY_INPUTS}
    "${CMAKE_CURRENT_LIST_DIR}/test-libc-csu-asm.rb"
    "${CMAKE_CURRENT_LIST_DIR}/test-libc-csu-indr.rb"
  COMMENT "Testing original libc PROF staging and validation contracts"
  VERBATIM)
