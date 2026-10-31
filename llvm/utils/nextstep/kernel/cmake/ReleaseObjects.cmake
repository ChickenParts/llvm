# Compile verified RELEASE C inputs without importing a different SDK's Mach ABI.
set(NEXT_KERNEL_RELEASE_DIR "" CACHE PATH "Original config-generated RELEASE directory")
set(NEXT_KERNEL_RELEASE_RECEIPT "" CACHE FILEPATH "Receipt for original RELEASE generation")
set(NEXT_KERNEL_C_FLAGS "" CACHE STRING "Explicit additional compiler flags for kernel C")
set(NEXT_KERNEL_ASM_FLAGS "" CACHE STRING "Explicit additional compiler flags for kernel assembly")
option(NEXT_KERNEL_SPL_OPERAND_FIX
  "Narrow the original SPLU_MACRO status-register input to 16 bits (#272)" OFF)
set(kernel_spl_helper "${CMAKE_CURRENT_LIST_DIR}/../spl-operand-fix.rb")
add_custom_target(kernel-spl-operand-fix-test
  COMMAND "${RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../spl-operand-fix-test.rb"
    "${NEXT_MACH_ROOT}/next/spl.h" "${clang}"
  VERBATIM)
option(NEXT_KERNEL_LOOKUPD_PORT_FIX
  "Restore the NeXTSTEP 3.1 lookupd-port Mach trap 35 ABI (#275)" OFF)
set(kernel_lookupd_test "${CMAKE_CURRENT_LIST_DIR}/../lookupd-port-fix-test.rb")
set(kernel_lookupd_helper "${CMAKE_CURRENT_LIST_DIR}/../lookupd-port-fix.rb")
add_custom_target(kernel-lookupd-port-fix-test
  COMMAND "${RUBY}" "${kernel_lookupd_test}"
    "${NEXT_MACH_ROOT}/kern/syscall_sw.c"
  DEPENDS "${kernel_lookupd_test}" "${kernel_lookupd_helper}"
    "${NEXT_MACH_ROOT}/kern/syscall_sw.c"
  VERBATIM)
option(NEXT_KERNEL_PRIVEXEC_FIX
  "Restore NeXTSTEP 3.1 setprivexec and task-security semantics (#278)" OFF)
set(kernel_privexec_helper "${CMAKE_CURRENT_LIST_DIR}/../privexec-fix.rb")
set(kernel_privexec_test "${CMAKE_CURRENT_LIST_DIR}/../privexec-fix-test.rb")
add_custom_target(kernel-privexec-fix-test
  COMMAND "${RUBY}" "${kernel_privexec_test}" "${NEXT_MACH_ROOT}"
  DEPENDS "${kernel_privexec_test}" "${kernel_privexec_helper}"
  VERBATIM)
if(NOT NEXT_KERNEL_RELEASE_DIR)
  return()
endif()
if(NOT EXISTS "${NEXT_KERNEL_RELEASE_RECEIPT}")
  message(FATAL_ERROR "NEXT_KERNEL_RELEASE_RECEIPT is required")
endif()
file(REAL_PATH "${NEXT_KERNEL_RELEASE_DIR}" NEXT_KERNEL_RELEASE_DIR)
cmake_path(IS_PREFIX NEXT_KERNEL_RELEASE_DIR "${output_root}" NORMALIZE release_contains_output)
cmake_path(IS_PREFIX output_root "${NEXT_KERNEL_RELEASE_DIR}" NORMALIZE output_contains_release)
if(release_contains_output OR output_contains_release)
  message(FATAL_ERROR "Build output overlaps read-only RELEASE inputs")
endif()
set(release_manifest_helper "${CMAKE_CURRENT_SOURCE_DIR}/release-manifest.rb")
set(release_manifest "${CMAKE_BINARY_DIR}/release-manifest.json")
execute_process(COMMAND "${RUBY}" "${release_manifest_helper}" "${NEXT_MACH_ROOT}"
  "${NEXT_KERNEL_RELEASE_DIR}" "${NEXT_KERNEL_RELEASE_RECEIPT}" "${release_manifest}"
  RESULT_VARIABLE release_status)
if(NOT release_status EQUAL 0)
  message(FATAL_ERROR "RELEASE provenance verification failed")
endif()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${release_manifest_helper}" "${NEXT_KERNEL_RELEASE_RECEIPT}"
  "${NEXT_KERNEL_RELEASE_DIR}/Makefile")
add_custom_target(kernel-release-identity
  COMMAND "${RUBY}" "${release_manifest_helper}" "${NEXT_MACH_ROOT}"
    "${NEXT_KERNEL_RELEASE_DIR}" "${NEXT_KERNEL_RELEASE_RECEIPT}" "${release_manifest}"
  VERBATIM)
include("${CMAKE_CURRENT_LIST_DIR}/Mig.cmake")
execute_process(COMMAND "${clang}" -print-resource-dir
  OUTPUT_VARIABLE resource_dir OUTPUT_STRIP_TRAILING_WHITESPACE RESULT_VARIABLE resource_status)
if(NOT resource_status EQUAL 0 OR NOT IS_DIRECTORY "${resource_dir}/include")
  message(FATAL_ERROR "Compiler resource headers unavailable")
endif()
file(READ "${release_manifest}" release_json)
string(JSON define_count LENGTH "${release_json}" defines)
math(EXPR define_last "${define_count} - 1")
set(release_defines)
foreach(index RANGE 0 ${define_last})
  string(JSON definition GET "${release_json}" defines ${index})
  list(APPEND release_defines "${definition}")
endforeach()
separate_arguments(kernel_extra_flags NATIVE_COMMAND "${NEXT_KERNEL_C_FLAGS}")
separate_arguments(kernel_asm_flags NATIVE_COMMAND "${NEXT_KERNEL_ASM_FLAGS}")
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/kernel")
# Original -I. refers to a RELEASE directory immediately below the source root;
# <../rpc/...> relies on that layout. Preserve it with directory links to the
# actual archive, without creating or rewriting any header.
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/layout/RELEASE")
file(GLOB original_children LIST_DIRECTORIES TRUE "${NEXT_MACH_ROOT}/*")
foreach(child IN LISTS original_children)
  if(IS_DIRECTORY "${child}")
    get_filename_component(name "${child}" NAME)
    if(NOT EXISTS "${CMAKE_BINARY_DIR}/layout/${name}")
      file(CREATE_LINK "${child}" "${CMAKE_BINARY_DIR}/layout/${name}" SYMBOLIC)
    else()
      file(REAL_PATH "${child}" expected_child)
      file(REAL_PATH "${CMAKE_BINARY_DIR}/layout/${name}" actual_child)
      if(NOT actual_child STREQUAL expected_child)
        message(FATAL_ERROR "Unexpected existing archive layout entry: ${name}")
      endif()
    endif()
  endif()
endforeach()
string(JSON entry_count LENGTH "${release_json}" entries)
math(EXPR entry_last "${entry_count} - 1")
set(kernel_objects)
set(kernel_spl_includes)
if(NEXT_KERNEL_SPL_OPERAND_FIX)
  set(kernel_spl_header "${CMAKE_BINARY_DIR}/source-fixes/include/next/spl.h")
  set(kernel_spl_receipt "${kernel_spl_header}.receipt.json")
  set(kernel_spl_includes "-I${CMAKE_BINARY_DIR}/source-fixes/include")
  add_custom_command(OUTPUT "${kernel_spl_header}" "${kernel_spl_receipt}"
    COMMAND "${RUBY}" "${kernel_spl_helper}"
      "${NEXT_MACH_ROOT}/next/spl.h" "${kernel_spl_header}"
    DEPENDS "${NEXT_MACH_ROOT}/next/spl.h" "${kernel_spl_helper}"
    VERBATIM)
endif()
set(kernel_privexec_includes)
if(NEXT_KERNEL_PRIVEXEC_FIX)
  set(kernel_privexec_dir "${CMAKE_BINARY_DIR}/source-fixes/privexec")
  set(kernel_privexec_paths sys/proc.h bsd/init_main.c bsd/kern_fork.c
    bsd/kern_prot.c bsd/init_sysent.c kern/ipc_tt.c vm/vm_unix.c)
  foreach(path IN LISTS kernel_privexec_paths)
    list(APPEND kernel_privexec_originals "${NEXT_MACH_ROOT}/${path}")
    list(APPEND kernel_privexec_outputs "${kernel_privexec_dir}/${path}")
  endforeach()
  set(kernel_privexec_receipt "${kernel_privexec_dir}/receipt.json")
  list(APPEND kernel_privexec_outputs "${kernel_privexec_receipt}")
  set(kernel_privexec_includes "-I${kernel_privexec_dir}")
  add_custom_command(OUTPUT ${kernel_privexec_outputs}
    COMMAND "${RUBY}" "${kernel_privexec_helper}" "${NEXT_MACH_ROOT}" "${kernel_privexec_dir}"
    DEPENDS ${kernel_privexec_originals} "${kernel_privexec_helper}"
    VERBATIM)
  add_custom_target(kernel-privexec-identity
    COMMAND "${RUBY}" "${kernel_privexec_helper}" "${NEXT_MACH_ROOT}" "${kernel_privexec_dir}" --verify
    DEPENDS ${kernel_privexec_outputs} "${kernel_privexec_helper}"
    VERBATIM)
endif()
add_custom_target(kernel-privexec-lookup-test
  COMMAND "${RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../privexec-lookup-test.rb"
    "${NEXT_MACH_ROOT}" "${clang}"
  DEPENDS "${CMAKE_CURRENT_LIST_DIR}/../privexec-lookup-test.rb" "${kernel_privexec_helper}"
  VERBATIM)
add_custom_target(kernel-privexec-suser-test
  COMMAND "${RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../privexec-suser-test.rb"
    "${NEXT_MACH_ROOT}" "${clang}"
  DEPENDS "${CMAKE_CURRENT_LIST_DIR}/../privexec-suser-test.rb" "${kernel_privexec_helper}"
  VERBATIM)
set(kernel_privexec_layout_source "${CMAKE_CURRENT_LIST_DIR}/../privexec-layout-test.c")
set(kernel_privexec_layout_flags --target=m68k-next-nextstep -mcpu=M68040 -std=gnu89
  -nostdinc "-isystem${resource_dir}/include" "-I${NEXT_KERNEL_RELEASE_DIR}"
  "-I${NEXT_MACH_ROOT}" "-I${CMAKE_BINARY_DIR}/layout/RELEASE"
  -DKERNEL ${release_defines} ${kernel_extra_flags} -fsyntax-only)
if(NEXT_KERNEL_PRIVEXEC_FIX)
  add_custom_target(kernel-privexec-layout-test
    COMMAND "${clang}" ${kernel_privexec_layout_flags} "${kernel_privexec_layout_source}"
    COMMAND "${clang}" ${kernel_privexec_includes} -DPRIVEXEC_ENABLED
      ${kernel_privexec_layout_flags} "${kernel_privexec_layout_source}"
    DEPENDS "${kernel_privexec_layout_source}" ${kernel_privexec_outputs}
    VERBATIM)
else()
  add_custom_target(kernel-privexec-layout-test
    COMMAND "${clang}" ${kernel_privexec_layout_flags} "${kernel_privexec_layout_source}"
    DEPENDS "${kernel_privexec_layout_source}"
    VERBATIM)
endif()
function(next_release_c_object source object)
  add_custom_command(OUTPUT "kernel/${object}"
    COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040 -std=gnu89 -O0
      -fcommon -fwritable-strings -fno-builtin -fno-stack-protector
      -fno-pic -fno-unwind-tables -fno-asynchronous-unwind-tables -msoft-float
      -nostdinc "-isystem${resource_dir}/include" ${kernel_privexec_includes} ${kernel_spl_includes}
      "-I${NEXT_KERNEL_RELEASE_DIR}"
      "-I${NEXT_MACH_ROOT}" "-I${CMAKE_BINARY_DIR}/layout/RELEASE"
      ${kernel_mig_includes}
      -DKERNEL ${release_defines} ${kernel_extra_flags}
      -MD -MF "kernel/${object}.d" -c "${source}" -o "kernel/${object}"
    DEPENDS "${source}" "${clang}" "${NEXT_KERNEL_RELEASE_RECEIPT}" ${kernel_mig_dependencies}
      ${kernel_spl_header} ${kernel_spl_receipt} ${kernel_privexec_outputs}
    DEPFILE "kernel/${object}.d" VERBATIM)
endfunction()
set(kernel_asm_objects)
option(NEXT_KERNEL_KMSG_RETURN_FIX "Apply Bryce-approved one-line allocator return correction (#212)" OFF)
if(NEXT_KERNEL_KMSG_RETURN_FIX)
  set(kernel_kmsg_source "${CMAKE_BINARY_DIR}/source-fixes/ipc_basics.c")
  set(kernel_kmsg_receipt "${kernel_kmsg_source}.receipt.json")
  add_custom_command(OUTPUT "${kernel_kmsg_source}" "${kernel_kmsg_receipt}"
    COMMAND "${RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../kmsg-return-fix.rb"
      "${NEXT_MACH_ROOT}/kern/ipc_basics.c" "${kernel_kmsg_source}"
    DEPENDS "${NEXT_MACH_ROOT}/kern/ipc_basics.c"
      "${CMAKE_CURRENT_LIST_DIR}/../kmsg-return-fix.rb"
    VERBATIM)
endif()
if(NEXT_KERNEL_LOOKUPD_PORT_FIX)
  set(kernel_lookupd_source "${CMAKE_BINARY_DIR}/source-fixes/syscall_sw.c")
  set(kernel_lookupd_receipt "${kernel_lookupd_source}.receipt.json")
  add_custom_command(OUTPUT "${kernel_lookupd_source}" "${kernel_lookupd_receipt}"
    COMMAND "${RUBY}" "${kernel_lookupd_helper}"
      "${NEXT_MACH_ROOT}/kern/syscall_sw.c" "${kernel_lookupd_source}"
    DEPENDS "${NEXT_MACH_ROOT}/kern/syscall_sw.c" "${kernel_lookupd_helper}"
    VERBATIM)
endif()
foreach(index RANGE 0 ${entry_last})
  string(JSON language GET "${release_json}" entries ${index} language)
  string(JSON present GET "${release_json}" entries ${index} present)
  if(NOT present)
    continue()
  endif()
  string(JSON source GET "${release_json}" entries ${index} source)
  string(JSON object GET "${release_json}" entries ${index} object)
  if(language STREQUAL "c")
    if(NEXT_KERNEL_KMSG_RETURN_FIX AND object STREQUAL "ipc_basics.o")
      set(source "${kernel_kmsg_source}")
    endif()
    if(NEXT_KERNEL_LOOKUPD_PORT_FIX AND object STREQUAL "syscall_sw.o")
      set(source "${kernel_lookupd_source}")
    endif()
if(NEXT_KERNEL_PRIVEXEC_FIX)
  if(object STREQUAL "init_main.o")
    set(source "${kernel_privexec_dir}/bsd/init_main.c")
  elseif(object STREQUAL "kern_fork.o")
    set(source "${kernel_privexec_dir}/bsd/kern_fork.c")
  elseif(object STREQUAL "kern_prot.o")
    set(source "${kernel_privexec_dir}/bsd/kern_prot.c")
  elseif(object STREQUAL "init_sysent.o")
    set(source "${kernel_privexec_dir}/bsd/init_sysent.c")
  elseif(object STREQUAL "ipc_tt.o")
    set(source "${kernel_privexec_dir}/kern/ipc_tt.c")
  elseif(object STREQUAL "vm_unix.o")
    set(source "${kernel_privexec_dir}/vm/vm_unix.c")
  endif()
endif()
    next_release_c_object("${source}" "${object}")
    list(APPEND kernel_objects "kernel/${object}")
  else()
    add_custom_command(OUTPUT "kernel/${object}"
      COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040
        -x assembler-with-cpp -nostdinc "-isystem${resource_dir}/include"
        "-I${NEXT_KERNEL_RELEASE_DIR}" "-I${NEXT_MACH_ROOT}"
        "-I${CMAKE_BINARY_DIR}/layout/RELEASE" -DKERNEL -DASSEMBLER ${release_defines}
        ${kernel_asm_flags}
        -MD -MF "kernel/${object}.d" -c "${source}" -o "kernel/${object}"
      DEPENDS "${source}" "${clang}" "${NEXT_KERNEL_RELEASE_RECEIPT}"
      DEPFILE "kernel/${object}.d" VERBATIM)
    list(APPEND kernel_asm_objects "kernel/${object}")
  endif()
endforeach()
add_custom_target(kernel-release-c-objects DEPENDS ${kernel_objects})
add_dependencies(kernel-release-c-objects kernel-source-identity kernel-release-identity)
if(NEXT_KERNEL_PRIVEXEC_FIX)
  add_dependencies(kernel-release-c-objects kernel-privexec-identity)
endif()
if(NEXT_KERNEL_PRIVEXEC_FIX)
  set(kernel_privexec_dependency_mode on)
else()
  set(kernel_privexec_dependency_mode off)
endif()
add_custom_target(kernel-privexec-dependencies-test
  COMMAND "${RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../privexec-dependencies-test.rb"
    "${CMAKE_BINARY_DIR}" "${NEXT_MACH_ROOT}" "${kernel_privexec_dependency_mode}"
  DEPENDS kernel-release-c-objects
  VERBATIM)
add_custom_target(kernel-release-asm-objects DEPENDS ${kernel_asm_objects})
add_dependencies(kernel-release-asm-objects kernel-source-identity kernel-release-identity)
next_release_c_object("${NEXT_KERNEL_RELEASE_DIR}/ioconf.c" ioconf.o)
add_custom_target(kernel-release-ioconf-object DEPENDS kernel/ioconf.o)
add_dependencies(kernel-release-ioconf-object kernel-source-identity kernel-release-identity)
