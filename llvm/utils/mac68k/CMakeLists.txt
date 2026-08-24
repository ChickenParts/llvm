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
  mac68k.ld
  mac68k_common.py
  mac68k_elf.py
  mac68k_formats.py
  mac68k_applesingle.py
  mac68k_resources.py
  llvm_mac68k_pack.py
  mac68k_verify.py
  mac68k_link.py
  DRIVER.md
  FORMATS.md
  INSTALL.md
  README.md
  )

set(mac68k_programs
  mac68k-clang
  llvm-mac68k-pack
  llvm-mac68k-verify
  )

install(
  FILES ${mac68k_runtime_files}
  DESTINATION "${mac68k_runtime_install_dir}"
  COMPONENT mac68k-toolchain)

install(
  DIRECTORY include/
  DESTINATION "${mac68k_runtime_install_dir}/include"
  COMPONENT mac68k-toolchain
  FILES_MATCHING PATTERN "*.h")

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

set(MAC68K_TOOL_MODULE "llvm_mac68k_pack")
set(MAC68K_TOOL_NAME "llvm-mac68k-pack")
configure_file(
  mac68k-tool-launcher.py.in
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-pack"
  @ONLY)

set(MAC68K_TOOL_MODULE "mac68k_verify")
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

set(mac68k_generated_programs
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-pack"
  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-verify"
  "${CMAKE_CURRENT_BINARY_DIR}/mac68k-link"
  )

add_custom_target(mac68k-toolchain
  DEPENDS ${mac68k_generated_programs}
  SOURCES
    ${mac68k_runtime_files}
    ${mac68k_programs}
    mac68k-tool-launcher.py.in)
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
