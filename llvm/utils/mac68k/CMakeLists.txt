# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

# Put the SDK beside Clang's built-in headers. This follows CLANG_RESOURCE_DIR,
# works with lib, lib64, versioned layouts, and relocatable staged installs, and
# matches the native driver's ResourceDir/mac68k fallback exactly.
get_clang_resource_dir(mac68k_runtime_install_dir SUBDIR mac68k)

set(mac68k_runtime_files
  crt0.s
  runtime.s
  cxxabi.c
  int64.c
  bitops.c
  fpconv.c
  fpcompare.c
  softfloat.c
  softdouble.c
  overflow.c
  mac68k.ld
  mac68k-segment.ld
  mac68k_common.py
  mac68k_elf.py
  mac68k_formats.py
  mac68k_applesingle.py
  mac68k_appledouble.py
  mac68k_binhex.py
  mac68k_api.py
  mac68k_dc42.py
  mac68k_image.py
  mac68k_libc.py
  mac68k_import.py
  mac68k_sdk.py
  mac68k_resources.py
  mac68k_rez.py
  llvm_mac68k_pack.py
  mac68k_verify.py
  mac68k_verify_dispatch.py
  mac68k_link.py
  mac68k_link_core.py
  mac68k_segments.py
  mac68k_segment_manifest.py
  mac68k_segment_elf.py
  mac68k_segment_code.py
  mac68k_segment_container.py
  API_REFERENCE.md
  DRIVER.md
  FORMATS.md
  IMAGES.md
  INSTALL.md
  LIBC.md
  PASCAL_ABI.md
  README.md
  RESOURCES.md
  SEGMENTS.md
  )

set(mac68k_programs
  mac68k-clang
  llvm-mac68k-api
  llvm-mac68k-image
  llvm-mac68k-libc
  llvm-mac68k-import
  llvm-mac68k-sdk
  llvm-mac68k-pack
  llvm-mac68k-rez
  llvm-mac68k-verify
  llvm-mac68k-segment
  )

# Build the target runtime once with this Clang rather than recompiling it at
# every application link. Source files remain installed for auditing, rebuilds,
# and source-tree fallback use.
set(mac68k_runtime_object_dir "${CMAKE_CURRENT_BINARY_DIR}/runtime")
set(mac68k_common_compile_flags
  --target=m68k-unknown-elf
  -mcpu=M68000
  -mcmodel=small
  -ffreestanding
  -fno-builtin
  -ffunction-sections
  -fdata-sections
  -ffixed-a4
  -ffixed-a5
  -fno-pic
  -fvisibility=hidden
  -fno-asynchronous-unwind-tables
  -fno-unwind-tables
  -fno-exceptions
  -nostdlibinc
  -isystem "${CMAKE_CURRENT_SOURCE_DIR}/include"
  )

set(mac68k_runtime_objects
  "${mac68k_runtime_object_dir}/crt0.o"
  "${mac68k_runtime_object_dir}/runtime.o"
  "${mac68k_runtime_object_dir}/cxxabi.o"
  "${mac68k_runtime_object_dir}/softfloat.o"
  "${mac68k_runtime_object_dir}/softdouble.o"
  )

add_custom_command(
  OUTPUT "${mac68k_runtime_object_dir}/crt0.o"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${mac68k_runtime_object_dir}"
  COMMAND $<TARGET_FILE:clang>
          ${mac68k_common_compile_flags}
          -c "${CMAKE_CURRENT_SOURCE_DIR}/crt0.s"
          -o "${mac68k_runtime_object_dir}/crt0.o"
  DEPENDS clang crt0.s
  COMMENT "Building classic Macintosh crt0.o"
  COMMAND_EXPAND_LISTS
  VERBATIM)

add_custom_command(
  OUTPUT "${mac68k_runtime_object_dir}/runtime.o"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${mac68k_runtime_object_dir}"
  COMMAND $<TARGET_FILE:clang>
          ${mac68k_common_compile_flags}
          -c "${CMAKE_CURRENT_SOURCE_DIR}/runtime.s"
          -o "${mac68k_runtime_object_dir}/runtime.o"
  DEPENDS clang runtime.s
  COMMENT "Building classic Macintosh runtime.o"
  COMMAND_EXPAND_LISTS
  VERBATIM)

add_custom_command(
  OUTPUT "${mac68k_runtime_object_dir}/cxxabi.o"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${mac68k_runtime_object_dir}"
  COMMAND $<TARGET_FILE:clang>
          ${mac68k_common_compile_flags}
          -std=c11
          -Wno-unused-command-line-argument
          -c "${CMAKE_CURRENT_SOURCE_DIR}/cxxabi.c"
          -o "${mac68k_runtime_object_dir}/cxxabi.o"
  DEPENDS clang cxxabi.c int64.c bitops.c fpconv.c fpcompare.c overflow.c
  COMMENT "Building classic Macintosh C/C++ language runtime"
  COMMAND_EXPAND_LISTS
  VERBATIM)

add_custom_command(
  OUTPUT "${mac68k_runtime_object_dir}/softfloat.o"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${mac68k_runtime_object_dir}"
  COMMAND $<TARGET_FILE:clang>
          ${mac68k_common_compile_flags}
          -std=c11
          -Wno-unused-command-line-argument
          -c "${CMAKE_CURRENT_SOURCE_DIR}/softfloat.c"
          -o "${mac68k_runtime_object_dir}/softfloat.o"
  DEPENDS clang softfloat.c
  COMMENT "Building classic Macintosh binary32 soft-float arithmetic"
  COMMAND_EXPAND_LISTS
  VERBATIM)

add_custom_command(
  OUTPUT "${mac68k_runtime_object_dir}/softdouble.o"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${mac68k_runtime_object_dir}"
  COMMAND $<TARGET_FILE:clang>
          ${mac68k_common_compile_flags}
          -std=c11
          -Wno-unused-command-line-argument
          -c "${CMAKE_CURRENT_SOURCE_DIR}/softdouble.c"
          -o "${mac68k_runtime_object_dir}/softdouble.o"
  DEPENDS clang softdouble.c
  COMMENT "Building classic Macintosh binary64 soft-float arithmetic"
  COMMAND_EXPAND_LISTS
  VERBATIM)

add_custom_target(mac68k-runtime-objects
  DEPENDS ${mac68k_runtime_objects})
set_target_properties(mac68k-runtime-objects
  PROPERTIES FOLDER "Clang/Resources")

install(
  FILES ${mac68k_runtime_files}
  DESTINATION "${mac68k_runtime_install_dir}"
  COMPONENT mac68k-toolchain)

install(
  FILES ${mac68k_runtime_objects}
  DESTINATION "${mac68k_runtime_install_dir}"
  COMPONENT mac68k-toolchain)

install(
  DIRECTORY include/
  DESTINATION "${mac68k_runtime_install_dir}/include"
  COMPONENT mac68k-toolchain
  FILES_MATCHING PATTERN "*.h")

install(
  DIRECTORY api/
  DESTINATION "${mac68k_runtime_install_dir}/api"
  COMPONENT mac68k-toolchain)

install(
  DIRECTORY third_party/
  DESTINATION "${mac68k_runtime_install_dir}/third_party"
  COMPONENT mac68k-toolchain)

# Keep the source-tree entry points with the runtime payload. The native Clang
# driver invokes mac68k_link.py directly and therefore has no PATH dependency.
install(
  PROGRAMS ${mac68k_programs}
  DESTINATION "${mac68k_runtime_install_dir}"
  COMPONENT mac68k-toolchain)

# Also expose relocatable command-line entry points in the installation's bin
# directory. They locate the runtime through the installed Clang resource path
# rather than baking CMAKE_INSTALL_PREFIX into the scripts.
set(MAC68K_RUNTIME_INSTALL_DIR "${mac68k_runtime_install_dir}")

set(MAC68K_TOOL_MODULE "mac68k_api")
set(MAC68K_TOOL_NAME "llvm-mac68k-api")
configure_file(
  mac68k-tool-launcher.py.in
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-api"
  @ONLY)

set(MAC68K_TOOL_MODULE "mac68k_import")
set(MAC68K_TOOL_NAME "llvm-mac68k-import")
configure_file(
  mac68k-tool-launcher.py.in
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-import"
  @ONLY)

set(MAC68K_TOOL_MODULE "mac68k_sdk")
set(MAC68K_TOOL_NAME "llvm-mac68k-sdk")
configure_file(
  mac68k-tool-launcher.py.in
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-sdk"
  @ONLY)

set(MAC68K_TOOL_MODULE "mac68k_image")
set(MAC68K_TOOL_NAME "llvm-mac68k-image")
configure_file(
  mac68k-tool-launcher.py.in
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-image"
  @ONLY)

set(MAC68K_TOOL_MODULE "mac68k_libc")
set(MAC68K_TOOL_NAME "llvm-mac68k-libc")
configure_file(
  mac68k-tool-launcher.py.in
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-libc"
  @ONLY)

set(MAC68K_TOOL_MODULE "llvm_mac68k_pack")
set(MAC68K_TOOL_NAME "llvm-mac68k-pack")
configure_file(
  mac68k-tool-launcher.py.in
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-pack"
  @ONLY)

set(MAC68K_TOOL_MODULE "mac68k_rez")
set(MAC68K_TOOL_NAME "llvm-mac68k-rez")
configure_file(
  mac68k-tool-launcher.py.in
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-rez"
  @ONLY)

set(MAC68K_TOOL_MODULE "mac68k_verify_dispatch")
set(MAC68K_TOOL_NAME "llvm-mac68k-verify")
configure_file(
  mac68k-tool-launcher.py.in
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-verify"
  @ONLY)

set(MAC68K_TOOL_MODULE "mac68k_link")
set(MAC68K_TOOL_NAME "mac68k-link")
configure_file(
  mac68k-tool-launcher.py.in
  "${CMAKE_CURRENT_BINARY_DIR}/mac68k-link"
  @ONLY)

set(MAC68K_TOOL_MODULE "mac68k_segments")
set(MAC68K_TOOL_NAME "llvm-mac68k-segment")
configure_file(
  mac68k-tool-launcher.py.in
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-segment"
  @ONLY)

set(mac68k_generated_programs
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-api"
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-import"
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-sdk"
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-image"
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-libc"
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-pack"
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-rez"
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-verify"
  "${CMAKE_CURRENT_BINARY_DIR}/mac68k-link"
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-segment"
  )

add_custom_target(mac68k-toolchain ALL
  DEPENDS ${mac68k_generated_programs}
  SOURCES
    ${mac68k_runtime_files}
    ${mac68k_programs}
    mac68k-tool-launcher.py.in)
add_dependencies(mac68k-toolchain mac68k-runtime-objects)
set_target_properties(mac68k-toolchain PROPERTIES FOLDER "Clang/Resources")

install(
  PROGRAMS ${mac68k_generated_programs}
  DESTINATION "${CMAKE_INSTALL_BINDIR}"
  COMPONENT mac68k-toolchain)

if(NOT LLVM_ENABLE_IDE)
  add_llvm_install_targets(install-mac68k-toolchain
    DEPENDS mac68k-toolchain
    COMPONENT mac68k-toolchain)
endif()
