# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Reconstruct the archived libc PROF_OBJS extraction pool without claiming a
# combined libc_p.a, which the original top-level Makefile does not build.
set(NEXT_LIBC_PROF_POOL_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/build-libc-prof-pool.rb")
set(NEXT_LIBC_PROF_POOL_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-prof-pool.rb")
set(NEXT_LIBC_PROF_POOL_OUTPUT_DIR
  "${CMAKE_BINARY_DIR}/libc-34.1-prof/PROF_OBJS")
set(NEXT_LIBC_PROF_POOL_RECEIPT
  "${CMAKE_BINARY_DIR}/libc-34.1-prof/profile-pool-receipt.json")
set(NEXT_LIBC_PROF_POOL_PROFILE_LINK
  "${CMAKE_BINARY_DIR}/libc-34.1-prof/profile_obj")

set(NEXT_LIBC_PROF_POOL_COMPONENT_TARGETS
  nextstep-original-libc-prof-ansi
  nextstep-original-libc-prof-des
  nextstep-original-libc-prof-gen
  nextstep-original-libc-prof-inet
  nextstep-original-libc-prof-net
  nextstep-original-libc-prof-ns
  nextstep-original-libc-prof-stdio
  nextstep-original-libc-prof-next-gen
  nextstep-original-libc-prof-next-compat-4.1
  nextstep-original-libc-prof-next-net
  nextstep-original-libc-prof-next-stdio
  nextstep-original-libc-prof-next-sys
  nextstep-original-libc-prof-next-ansi
  nextstep-original-libc-prof-compat-4.1
  nextstep-original-libc-prof-compat-sys5
  nextstep-original-libc-prof-gnu
  nextstep-original-libc-prof-rpc
  nextstep-original-libc-prof-yp
  nextstep-original-libc-prof-netinfo
  nextstep-original-libc-prof-mach
  nextstep-original-libc-prof-threads
  nextstep-original-libc-prof-internat)

set(NEXT_LIBC_PROF_POOL_GROUP_ARCHIVES)
set(NEXT_LIBC_PROF_POOL_INPUT_ARCHIVES)
set(NEXT_LIBC_PROF_POOL_INPUT_RECEIPTS)
function(next_libc_prof_pool_archive group kind archive receipt)
  list(APPEND NEXT_LIBC_PROF_POOL_GROUP_ARCHIVES
    --group-archive "${group}|${kind}|${archive}|${receipt}")
  set(NEXT_LIBC_PROF_POOL_GROUP_ARCHIVES
    "${NEXT_LIBC_PROF_POOL_GROUP_ARCHIVES}" PARENT_SCOPE)
  list(APPEND NEXT_LIBC_PROF_POOL_INPUT_ARCHIVES "${archive}")
  set(NEXT_LIBC_PROF_POOL_INPUT_ARCHIVES
    "${NEXT_LIBC_PROF_POOL_INPUT_ARCHIVES}" PARENT_SCOPE)
  list(APPEND NEXT_LIBC_PROF_POOL_INPUT_RECEIPTS "${receipt}")
  set(NEXT_LIBC_PROF_POOL_INPUT_RECEIPTS
    "${NEXT_LIBC_PROF_POOL_INPUT_RECEIPTS}" PARENT_SCOPE)
endfunction()

next_libc_prof_pool_archive(ansi c "$<TARGET_FILE:next_libc_prof_ansi>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/ansi-receipt.json")
next_libc_prof_pool_archive(des c "$<TARGET_FILE:next_libc_prof_des>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/des-receipt.json")
next_libc_prof_pool_archive(gen c "$<TARGET_FILE:next_libc_prof_gen>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/gen-receipt.json")
next_libc_prof_pool_archive(inet c "$<TARGET_FILE:next_libc_prof_inet>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/inet-receipt.json")
next_libc_prof_pool_archive(net c "$<TARGET_FILE:next_libc_prof_net>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/net-receipt.json")
next_libc_prof_pool_archive(ns c "$<TARGET_FILE:next_libc_prof_ns>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/ns-receipt.json")
next_libc_prof_pool_archive(stdio c "$<TARGET_FILE:next_libc_prof_stdio>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/stdio-receipt.json")
next_libc_prof_pool_archive(next/gen c "$<TARGET_FILE:next_libc_prof_next_gen>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/next/gen-receipt.json")
next_libc_prof_pool_archive(next/gen s
  "${NEXT_LIBC_EXTRA_ASM_OUTPUT_DIR}/profiles/PROF/libc-next-gen-asm.a"
  "${NEXT_LIBC_EXTRA_ASM_RECEIPT}")
next_libc_prof_pool_archive(next/compat-4.1 s
  "${NEXT_LIBC_EXTRA_ASM_OUTPUT_DIR}/profiles/PROF/libc-next-compat-4.1-asm.a"
  "${NEXT_LIBC_EXTRA_ASM_RECEIPT}")
next_libc_prof_pool_archive(next/net s
  "${NEXT_LIBC_EXTRA_ASM_OUTPUT_DIR}/profiles/PROF/libc-next-net-asm.a"
  "${NEXT_LIBC_EXTRA_ASM_RECEIPT}")
next_libc_prof_pool_archive(next/stdio c "$<TARGET_FILE:next_libc_prof_next_stdio>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/next/stdio-receipt.json")
next_libc_prof_pool_archive(next/sys c "$<TARGET_FILE:next_libc_prof_next_sys>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/next/sys-receipt.json")
next_libc_prof_pool_archive(next/sys s
  "${NEXT_LIBC_NEXT_SYS_ASM_OUTPUT_DIR}/profiles/PROF/libc-next-sys-asm.a"
  "${NEXT_LIBC_NEXT_SYS_ASM_RECEIPT}")
next_libc_prof_pool_archive(next/ansi c "$<TARGET_FILE:next_libc_prof_next_ansi>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/next/ansi-receipt.json")
next_libc_prof_pool_archive(next/ansi s
  "${NEXT_LIBC_EXTRA_ASM_OUTPUT_DIR}/profiles/PROF/libc-next-ansi-asm.a"
  "${NEXT_LIBC_EXTRA_ASM_RECEIPT}")
next_libc_prof_pool_archive(compat-4.1 c "$<TARGET_FILE:next_libc_prof_compat_41>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/compat-4.1-receipt.json")
next_libc_prof_pool_archive(compat-sys5 c "$<TARGET_FILE:next_libc_prof_compat_sys5>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/compat-sys5-receipt.json")
next_libc_prof_pool_archive(gnu c "$<TARGET_FILE:next_libc_prof_gnu>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/gnu-receipt.json")
next_libc_prof_pool_archive(rpc c "$<TARGET_FILE:next_libc_prof_rpc>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/rpc-receipt.json")
next_libc_prof_pool_archive(yp c "$<TARGET_FILE:next_libc_prof_yp>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/yp-receipt.json")
next_libc_prof_pool_archive(netinfo c "$<TARGET_FILE:next_libc_prof_netinfo>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/netinfo-receipt.json")
next_libc_prof_pool_archive(mach c "$<TARGET_FILE:next_libc_prof_mach>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/mach-receipt.json")
next_libc_prof_pool_archive(mach s "${NEXT_MACH_TRAPS_PROF_ARCHIVE}"
  "${NEXT_MACH_TRAPS_PROF_BUILD_RECEIPT}")
next_libc_prof_pool_archive(threads mixed "${NEXT_THREADS_PROF_ARCHIVE}"
  "${NEXT_LIBC_PROF_THREADS_CHECK_RECEIPT}")
next_libc_prof_pool_archive(internat c "$<TARGET_FILE:next_libc_prof_internat>"
  "${NEXT_LIBC_PROF_GROUP_DIR}/internat-receipt.json")

set(NEXT_LIBC_PROF_POOL_MAKEFILES "${NEXT_LIBC_ROOT}/libc/Makefile")
foreach(group IN LISTS NEXT_LIBC_STATIC_GROUPS)
  list(APPEND NEXT_LIBC_PROF_POOL_MAKEFILES
    "${NEXT_LIBC_ROOT}/libc/${group}/Makefile")
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_LIBC_PROF_POOL_MAKEFILES}
  "${NEXT_LIBC_PROF_GROUP_MANIFEST}"
  "${NEXT_LIBC_PROF_POOL_HELPER}"
  "${NEXT_LIBC_PROF_POOL_TEST}"
  "${NEXT_LIBC_STATIC_HELPER}")

# Mark every staged object as a Ninja byproduct so removal forces regeneration.
file(STRINGS "${NEXT_LIBC_PROF_GROUP_MANIFEST}" NEXT_LIBC_PROF_POOL_ROWS)
set(NEXT_LIBC_PROF_POOL_BYPRODUCTS "${NEXT_LIBC_PROF_POOL_PROFILE_LINK}")
foreach(row IN LISTS NEXT_LIBC_PROF_POOL_ROWS)
  if(row MATCHES "^([A-Za-z0-9_./-]+)\\|[0-9a-f]+\\|([^|]*)\\|([^|]*)\\|$")
    set(group "${CMAKE_MATCH_1}")
    set(cfiles "${CMAKE_MATCH_2}")
    set(sfiles "${CMAKE_MATCH_3}")
    if(group IN_LIST NEXT_LIBC_STATIC_GROUPS)
      string(REPLACE " " ";" cfiles "${cfiles}")
      foreach(source IN LISTS cfiles)
        if(source)
          string(REGEX REPLACE "\\.c$" ".o" object "${source}")
          list(APPEND NEXT_LIBC_PROF_POOL_BYPRODUCTS
            "${NEXT_LIBC_PROF_POOL_OUTPUT_DIR}/${object}")
        endif()
      endforeach()
      string(REPLACE " " ";" sfiles "${sfiles}")
      foreach(source IN LISTS sfiles)
        if(source)
          string(REGEX REPLACE "\\.s$" ".o" object "${source}")
          list(APPEND NEXT_LIBC_PROF_POOL_BYPRODUCTS
            "${NEXT_LIBC_PROF_POOL_OUTPUT_DIR}/${object}")
        endif()
      endforeach()
    endif()
  endif()
endforeach()
list(APPEND NEXT_LIBC_PROF_POOL_BYPRODUCTS
  "${NEXT_LIBC_PROF_POOL_OUTPUT_DIR}/libc_vers.o")
list(REMOVE_DUPLICATES NEXT_LIBC_PROF_POOL_BYPRODUCTS)

add_custom_command(OUTPUT "${NEXT_LIBC_PROF_POOL_RECEIPT}"
  BYPRODUCTS ${NEXT_LIBC_PROF_POOL_BYPRODUCTS}
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_PROF_POOL_HELPER}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --libc-root "${NEXT_LIBC_ROOT}/libc"
    --manifest "${NEXT_LIBC_PROF_GROUP_MANIFEST}"
    --output-dir "${NEXT_LIBC_PROF_POOL_OUTPUT_DIR}"
    --receipt "${NEXT_LIBC_PROF_POOL_RECEIPT}"
    --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
    --gmon-object "${NEXT_LIBC_PROF_GMON_OBJECT}"
    --gmon-receipt "${NEXT_LIBC_PROF_GMON_VALIDATION}"
    --gmon-assembly-receipt "${NEXT_LIBC_PROF_GMON_ASSEMBLY_RECEIPT}"
    --version-object "$<TARGET_OBJECTS:next_original_libc_vers>"
    --version-receipt "${NEXT_LIBC_STATIC_VERSION_RECEIPT}"
    ${NEXT_LIBC_PROF_POOL_GROUP_ARCHIVES}
  DEPENDS ${NEXT_LIBC_PROF_POOL_COMPONENT_TARGETS}
    nextstep-original-libc-static-version-source
    next_original_libc_vers
    nextstep-original-libc-gmon-prof-runtime
    ${NEXT_LIBC_PROF_POOL_INPUT_ARCHIVES}
    ${NEXT_LIBC_PROF_POOL_INPUT_RECEIPTS}
    "${NEXT_LIBC_PROF_GROUP_MANIFEST}"
    "${NEXT_LIBC_PROF_POOL_HELPER}"
    "${NEXT_LIBC_STATIC_HELPER}"
    "${NEXT_LIBC_STATIC_VERSION_RECEIPT}"
    "${NEXT_LIBC_PROF_GMON_VALIDATION}"
    "${NEXT_LIBC_PROF_GMON_ASSEMBLY_RECEIPT}"
    ${NEXT_LIBC_PROF_POOL_MAKEFILES}
    "${NEXT_TOOLCHAIN}/bin/llvm-ar" "${NEXT_RUBY}"
  COMMENT "Reconstructing the original ordered libc PROF_OBJS pool"
  VERBATIM)
add_custom_target(nextstep-original-libc-prof-pool
  DEPENDS "${NEXT_LIBC_PROF_POOL_RECEIPT}")

add_custom_target(nextstep-test-original-libc-prof-pool
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_PROF_POOL_TEST}"
  DEPENDS "${NEXT_LIBC_PROF_POOL_TEST}" "${NEXT_LIBC_PROF_POOL_HELPER}"
    "${NEXT_LIBC_STATIC_HELPER}" "${NEXT_LIBC_PROF_GROUP_MANIFEST}"
  COMMENT "Testing original libc PROF pool ordering and archive member rules"
  VERBATIM)
if(TARGET nextstep-test-original-libc-prof-adapters)
  add_dependencies(nextstep-test-original-libc-prof-adapters
    nextstep-test-original-libc-prof-pool)
endif()
