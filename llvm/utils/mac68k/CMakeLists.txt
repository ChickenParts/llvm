# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

set(mac68k_runtime_install_dir "${CMAKE_INSTALL_LIBDIR}/llvm/mac68k")

set(mac68k_runtime_files
  crt0.s
  runtime.s
  cxxabi.c
  mac68k.ld
  mac68k_common.py
  mac68k_elf.py
  mac68k_formats.py
  mac68k_applesingle.py
  llvm_mac68k_pack.py
  mac68k_verify.py
  mac68k_link.py
  DRIVER.md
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

# These entry points also remain in the runtime directory so the installed
# native Clang driver can invoke the linker frontend without PATH assumptions.
install(
  PROGRAMS ${mac68k_programs}
  DESTINATION "${mac68k_runtime_install_dir}"
  COMPONENT mac68k-toolchain)

# mac68k-clang can discover the adjacent installed runtime when invoked from
# this directory. The two llvm-mac68k-* launchers are installed here primarily
# for SDK tooling; their relocatable bin-directory launchers are added below.

set(MAC68K_RUNTIME_INSTALL_DIR "${mac68k_runtime_install_dir}")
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

install(
  PROGRAMS
    "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-pack"
    "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-verify"
    "${CMAKE_CURRENT_BINARY_DIR}/mac68k-link"
  DESTINATION "${CMAKE_INSTALL_BINDIR}"
  COMPONENT mac68k-toolchain)

# The compatibility compiler wrapper is useful outside the native driver too.
# It discovers lib/llvm/mac68k relative to the installed bin directory.
install(
  PROGRAMS mac68k-clang
  DESTINATION "${CMAKE_INSTALL_BINDIR}"
  COMPONENT mac68k-toolchain)
