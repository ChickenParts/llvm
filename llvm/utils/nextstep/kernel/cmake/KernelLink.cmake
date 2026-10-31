# Original RELEASE version, swap, and MH_PRELOAD image stages.
if(RUBY AND NEXT_TOOLCHAIN_ROOT AND EXISTS "${NEXT_TOOLCHAIN_ROOT}/bin/llvm-nm")
  add_custom_target(kernel-image-validation-test
    COMMAND "${RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../kernel-image-test.rb"
      --nm "${NEXT_TOOLCHAIN_ROOT}/bin/llvm-nm"
    DEPENDS "${CMAKE_CURRENT_LIST_DIR}/../kernel-image-test.rb"
      "${CMAKE_CURRENT_LIST_DIR}/../kernel-image.rb"
    COMMENT "Testing MH_PRELOAD structure validation with synthetic images"
    VERBATIM)
endif()

if(NOT NEXT_KERNEL_RELEASE_DIR)
  return()
endif()

set(kernel_link_required_targets
  kernel-release-c-objects kernel-release-asm-objects
  kernel-release-ioconf-object kernel-release-identity
  kernel-mig-identity kernel-assym-identity kernel-locore-object
  kernel-fpsp-identity kernel-fpsp-relocatable)
foreach(required_target IN LISTS kernel_link_required_targets)
  if(NOT TARGET ${required_target})
    message(STATUS
      "Kernel image target is unavailable: ${required_target} has no verified inputs")
    return()
  endif()
endforeach()
if(NOT NEXT_KERNEL_MIG_DIR OR NOT NEXT_KERNEL_ASSYM_DIR OR NOT NEXT_KERNEL_FPSP_DIR)
  message(STATUS "Kernel image target requires verified MIG, assym, and FPSP receipts")
  return()
endif()
if(NOT COMMAND next_release_c_object)
  message(FATAL_ERROR "RELEASE object compile rule is unavailable")
endif()

string(JSON kernel_release_entry_count LENGTH "${release_json}" entries)
if(NOT kernel_release_entry_count EQUAL 253)
  message(FATAL_ERROR
    "Original RELEASE link plan requires 253 selected C/assembly objects; found ${kernel_release_entry_count}")
endif()
math(EXPR kernel_release_entry_last "${kernel_release_entry_count} - 1")
set(kernel_release_c_count 0)
set(kernel_release_asm_count 0)
foreach(index RANGE 0 ${kernel_release_entry_last})
  string(JSON language GET "${release_json}" entries ${index} language)
  string(JSON present GET "${release_json}" entries ${index} present)
  string(JSON object GET "${release_json}" entries ${index} object)
  if(NOT present)
    message(FATAL_ERROR "Selected RELEASE object source is absent: ${object}")
  endif()
  if(language STREQUAL "c")
    math(EXPR kernel_release_c_count "${kernel_release_c_count} + 1")
  elseif(language STREQUAL "asm")
    math(EXPR kernel_release_asm_count "${kernel_release_asm_count} + 1")
  else()
    message(FATAL_ERROR "Unexpected language in RELEASE manifest: ${language}")
  endif()
endforeach()
if(NOT kernel_release_c_count EQUAL 250 OR NOT kernel_release_asm_count EQUAL 3)
  message(FATAL_ERROR
    "RELEASE link plan requires 250 C and 3 assembly objects; found ${kernel_release_c_count} C and ${kernel_release_asm_count} assembly")
endif()

string(JSON kernel_release_special_count LENGTH "${release_json}" special_objects)
if(NOT kernel_release_special_count EQUAL 1)
  message(FATAL_ERROR "RELEASE link plan must have one special FPSP object")
endif()
string(JSON kernel_release_special GET "${release_json}" special_objects 0)
if(NOT kernel_release_special STREQUAL "../fpsp/fpsp.o")
  message(FATAL_ERROR "Unexpected RELEASE special object: ${kernel_release_special}")
endif()
string(JSON kernel_release_order_count LENGTH "${release_json}" object_order)
if(NOT kernel_release_order_count EQUAL 254)
  message(FATAL_ERROR "Literal RELEASE OBJS assignment has ${kernel_release_order_count} entries, expected 254")
endif()
math(EXPR kernel_release_order_last "${kernel_release_order_count} - 1")
string(JSON kernel_release_order_final GET "${release_json}" object_order ${kernel_release_order_last})
if(NOT kernel_release_order_final STREQUAL "../fpsp/fpsp.o")
  message(FATAL_ERROR "FPSP must remain the final member of the RELEASE OBJS assignment")
endif()

set(kernel_link_objects assym/locore.o)
foreach(index RANGE 0 ${kernel_release_order_last})
  string(JSON object GET "${release_json}" object_order ${index})
  if(object STREQUAL "../fpsp/fpsp.o")
    list(APPEND kernel_link_objects fpsp/fpsp.o)
  else()
    if(NOT object MATCHES "^[A-Za-z0-9_.-]+\\.o$")
      message(FATAL_ERROR "Unexpected object path in RELEASE OBJS assignment: ${object}")
    endif()
    list(APPEND kernel_link_objects "kernel/${object}")
  endif()
endforeach()
list(APPEND kernel_link_objects
  kernel/ioconf.o kernel/RELEASE/vers.o kernel/RELEASE/mach.swap)
if(NOT EXISTS "${NEXT_MACH_ROOT}/next/swapgeneric.c")
  message(FATAL_ERROR "Original swapgeneric source is missing")
endif()

# Capture the maintained source checkout revision for this generated version.
get_filename_component(kernel_repo_root "${CMAKE_CURRENT_SOURCE_DIR}/../../../../" REALPATH)
execute_process(COMMAND git -C "${kernel_repo_root}" rev-parse HEAD
  OUTPUT_VARIABLE kernel_git_revision OUTPUT_STRIP_TRAILING_WHITESPACE
  RESULT_VARIABLE kernel_git_status)
string(LENGTH "${kernel_git_revision}" kernel_git_revision_length)
if(NOT kernel_git_status EQUAL 0 OR
   NOT kernel_git_revision_length EQUAL 40 OR
   NOT kernel_git_revision MATCHES "^[0-9a-f]+$")
  message(FATAL_ERROR "Could not resolve a full maintained-overlay Git revision")
endif()
execute_process(COMMAND git -C "${kernel_repo_root}" rev-parse --git-path HEAD
  OUTPUT_VARIABLE kernel_git_head_path OUTPUT_STRIP_TRAILING_WHITESPACE
  RESULT_VARIABLE kernel_git_head_status)
if(kernel_git_head_status EQUAL 0)
  if(NOT IS_ABSOLUTE "${kernel_git_head_path}")
    set(kernel_git_head_path "${kernel_repo_root}/${kernel_git_head_path}")
  endif()
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${kernel_git_head_path}")
endif()
execute_process(COMMAND git -C "${kernel_repo_root}" symbolic-ref -q HEAD
  OUTPUT_VARIABLE kernel_git_ref OUTPUT_STRIP_TRAILING_WHITESPACE
  RESULT_VARIABLE kernel_git_ref_status)
if(kernel_git_ref_status EQUAL 0)
  execute_process(COMMAND git -C "${kernel_repo_root}" rev-parse --git-path "${kernel_git_ref}"
    OUTPUT_VARIABLE kernel_git_ref_path OUTPUT_STRIP_TRAILING_WHITESPACE
    RESULT_VARIABLE kernel_git_ref_path_status)
  if(kernel_git_ref_path_status EQUAL 0)
    if(NOT IS_ABSOLUTE "${kernel_git_ref_path}")
      set(kernel_git_ref_path "${kernel_repo_root}/${kernel_git_ref_path}")
    endif()
    if(EXISTS "${kernel_git_ref_path}")
      set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${kernel_git_ref_path}")
    endif()
  endif()
endif()
set(kernel_git_revision_file "${CMAKE_BINARY_DIR}/kernel/overlay-revision.txt")
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/kernel/RELEASE")
set(kernel_existing_git_revision "")
if(EXISTS "${kernel_git_revision_file}")
  file(READ "${kernel_git_revision_file}" kernel_existing_git_revision)
endif()
if(NOT kernel_existing_git_revision STREQUAL "${kernel_git_revision}\n")
  file(WRITE "${kernel_git_revision_file}" "${kernel_git_revision}\n")
endif()

find_program(KERNEL_LINK_NM NAMES llvm-nm
  PATHS "${NEXT_TOOLCHAIN_ROOT}/bin" NO_DEFAULT_PATH REQUIRED)
set(kernel_image_helper "${CMAKE_CURRENT_LIST_DIR}/../kernel-image.rb")
set(kernel_version_helper "${CMAKE_CURRENT_LIST_DIR}/../kernel-version.rb")
set(kernel_version_script "${NEXT_MACH_ROOT}/conf/newvers.sh")
set(kernel_version_inputs
  "${NEXT_MACH_ROOT}/conf/version.edit"
  "${NEXT_MACH_ROOT}/conf/version.major"
  "${NEXT_MACH_ROOT}/conf/version.minor"
  "${NEXT_MACH_ROOT}/conf/version.variant")
add_custom_command(OUTPUT kernel/RELEASE/vers.c
  BYPRODUCTS kernel/RELEASE/vers.suffix
  COMMAND "${RUBY}" "${kernel_version_helper}" "${CMAKE_BINARY_DIR}"
    "kernel/RELEASE" "${kernel_version_script}" ${kernel_version_inputs}
    "${kernel_git_revision}"
  DEPENDS "${kernel_version_helper}" "${kernel_version_script}"
    ${kernel_version_inputs} "${kernel_git_revision_file}"
    kernel-source-identity kernel-release-identity
  VERBATIM)
add_custom_target(kernel-release-version DEPENDS kernel/RELEASE/vers.c)
add_dependencies(kernel-release-version kernel-source-identity kernel-release-identity)

add_custom_command(OUTPUT kernel/RELEASE/vers.o
  COMMAND "${clang}" --target=m68k-next-nextstep -mcpu=M68040
    -std=gnu89 -O0 -fcommon -fwritable-strings -fno-builtin
    -fno-stack-protector -fno-pic -fno-unwind-tables
    -fno-asynchronous-unwind-tables -msoft-float -nostdinc
    "-isystem${resource_dir}/include" "-I${NEXT_KERNEL_RELEASE_DIR}"
    "-I${NEXT_MACH_ROOT}" "-I${CMAKE_BINARY_DIR}/layout/RELEASE"
    -DKERNEL ${release_defines} ${kernel_extra_flags}
    -c kernel/RELEASE/vers.c -o kernel/RELEASE/vers.o
  DEPENDS kernel/RELEASE/vers.c "${clang}"
  VERBATIM)
add_custom_target(kernel-release-version-object DEPENDS kernel/RELEASE/vers.o)
add_dependencies(kernel-release-version-object kernel-release-version)

next_release_c_object("${NEXT_MACH_ROOT}/next/swapgeneric.c" swapgeneric.o)
add_custom_target(kernel-release-swapgeneric-object DEPENDS kernel/swapgeneric.o)
add_dependencies(kernel-release-swapgeneric-object
  kernel-source-identity kernel-release-identity kernel-mig-identity)
add_custom_command(OUTPUT kernel/RELEASE/mach.swap
  COMMAND "${CMAKE_COMMAND}" -E copy kernel/swapgeneric.o kernel/RELEASE/mach.swap
  DEPENDS kernel/swapgeneric.o kernel-release-swapgeneric-object
  COMMENT "Copying swapgeneric.o byte-for-byte to original mach.swap input"
  VERBATIM)
add_custom_target(kernel-release-mach-swap DEPENDS kernel/RELEASE/mach.swap)
add_dependencies(kernel-release-mach-swap kernel-release-swapgeneric-object)

set(kernel_image "${CMAKE_BINARY_DIR}/kernel/RELEASE/mach.sys")
set(kernel_image_receipt "${CMAKE_BINARY_DIR}/kernel/RELEASE/mach.sys.receipt.json")
set(kernel_release_receipt "${NEXT_KERNEL_RELEASE_RECEIPT}")
set(kernel_fpsp_result "${NEXT_KERNEL_FPSP_DIR}/RESULT.json")
set(kernel_image_identities
  --identity "source-inventory=${receipt}"
  --identity "release-receipt=${kernel_release_receipt}"
  --identity "release-makefile=${NEXT_KERNEL_RELEASE_DIR}/Makefile"
  --identity "release-ioconf=${NEXT_KERNEL_RELEASE_DIR}/ioconf.c"
  --identity "release-manifest=${release_manifest}"
  --identity "mig-receipt=${NEXT_KERNEL_MIG_DIR}/receipt.json"
  --identity "assym-receipt=${NEXT_KERNEL_ASSYM_DIR}/receipt.json"
  --identity "fpsp-result=${kernel_fpsp_result}"
  --identity "fpsp-manifest=${fpsp_manifest}"
  --identity "newvers-script=${kernel_version_script}"
  --identity "version-edit=${NEXT_MACH_ROOT}/conf/version.edit"
  --identity "version-major=${NEXT_MACH_ROOT}/conf/version.major"
  --identity "version-minor=${NEXT_MACH_ROOT}/conf/version.minor"
  --identity "version-variant=${NEXT_MACH_ROOT}/conf/version.variant"
  --identity "version-source=${CMAKE_BINARY_DIR}/kernel/RELEASE/vers.c"
  --identity "swapgeneric-source=${NEXT_MACH_ROOT}/next/swapgeneric.c"
  --identity "swapgeneric-object=${CMAKE_BINARY_DIR}/kernel/swapgeneric.o")
if(NEXT_CONFIG_GENERATED_DIR)
  list(APPEND kernel_image_identities
    --identity "configuration-output-receipt=${NEXT_CONFIG_GENERATED_DIR}/receipt.json")
endif()
if(NEXT_KERNEL_KMSG_RETURN_FIX)
  list(APPEND kernel_image_identities
    --identity "approved-kmsg-source=${kernel_kmsg_source}"
    --identity "approved-kmsg-source-receipt=${kernel_kmsg_receipt}")
endif()
if(NEXT_KERNEL_LOOKUPD_PORT_FIX)
  list(APPEND kernel_image_identities
    --identity "approved-lookupd-source=${kernel_lookupd_source}"
    --identity "approved-lookupd-source-receipt=${kernel_lookupd_receipt}")
endif()
if(NEXT_KERNEL_PRIVEXEC_FIX)
  foreach(path IN LISTS kernel_privexec_paths)
    string(REPLACE "/" "-" privexec_label "${path}")
    string(REPLACE "." "-" privexec_label "${privexec_label}")
    list(APPEND kernel_image_identities
      --identity "privexec-${privexec_label}=${kernel_privexec_dir}/${path}")
  endforeach()
  list(APPEND kernel_image_identities
    --identity "privexec-receipt=${kernel_privexec_receipt}"
    --identity "privexec-helper=${kernel_privexec_helper}")
endif()
set(kernel_link_flags
  -arch m68k -static -preload -e _start -segaddr __TEXT 0x04000000 -segalign 4)
set(kernel_image_helper_objects)
foreach(object IN LISTS kernel_link_objects)
  list(APPEND kernel_image_helper_objects --object "${object}")
endforeach()
set(kernel_link_invocation_args)
foreach(argument IN LISTS kernel_link_flags kernel_link_objects)
  list(APPEND kernel_link_invocation_args "--linker-arg=${argument}")
endforeach()
if(NEXT_KERNEL_SPL_OPERAND_FIX)
  list(APPEND kernel_image_identities
    --identity "approved-spl-header=${kernel_spl_header}"
    --identity "approved-spl-header-receipt=${kernel_spl_receipt}")
endif()
list(APPEND kernel_link_invocation_args
  --linker-arg=-o --linker-arg=kernel/RELEASE/mach.sys)
add_custom_command(OUTPUT "${kernel_image}" "${kernel_image_receipt}"
  COMMAND "${RUBY}" "${kernel_image_helper}" --link
    --build-root "${CMAKE_BINARY_DIR}"
    --image kernel/RELEASE/mach.sys
    --receipt "${kernel_image_receipt}"
    --manifest "${release_manifest}"
    --linker "${NEXT_TOOLCHAIN_ROOT}/bin/ld64.lld"
    --nm "${KERNEL_LINK_NM}"
    --revision "${kernel_git_revision}"
    ${kernel_image_identities}
    ${kernel_image_helper_objects}
    ${kernel_link_invocation_args}
  DEPENDS ${kernel_link_objects} ${kernel_kmsg_receipt} ${kernel_lookupd_receipt}
    ${kernel_spl_header} ${kernel_spl_receipt} ${kernel_privexec_outputs}
    kernel/RELEASE/vers.c kernel/swapgeneric.o
    kernel/RELEASE/mach.swap "${release_manifest}" "${kernel_git_revision_file}"
    "${kernel_image_helper}" "${NEXT_TOOLCHAIN_ROOT}/bin/ld64.lld"
    "${KERNEL_LINK_NM}" kernel-source-identity kernel-release-identity
    kernel-mig-identity kernel-assym-identity kernel-fpsp-identity
    kernel-locore-object kernel-release-ioconf-object
    kernel-release-c-objects kernel-release-asm-objects
    kernel-release-version-object kernel-release-mach-swap
    kernel-fpsp-relocatable
  WORKING_DIRECTORY "${CMAKE_BINARY_DIR}"
  COMMENT "Linking original RELEASE objects into an M68040 MH_PRELOAD kernel"
  VERBATIM)
add_custom_target(kernel-release-image
  DEPENDS "${kernel_image}" "${kernel_image_receipt}")
add_dependencies(kernel-release-image
  kernel-source-identity kernel-release-identity kernel-mig-identity
  kernel-assym-identity kernel-fpsp-identity kernel-locore-object
  kernel-release-c-objects kernel-release-asm-objects
  kernel-release-ioconf-object kernel-release-version-object
  kernel-release-swapgeneric-object kernel-release-mach-swap
  kernel-fpsp-relocatable)
if(NEXT_KERNEL_PRIVEXEC_FIX)
  add_dependencies(kernel-release-image kernel-privexec-identity)
endif()
message(STATUS "Original RELEASE MH_PRELOAD target enabled: kernel-release-image")

