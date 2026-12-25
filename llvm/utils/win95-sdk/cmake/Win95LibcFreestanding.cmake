# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

include("${CMAKE_CURRENT_LIST_DIR}/Win95LibcOverlay.cmake")
set(LIBC_CONFIG_PATH "${CMAKE_CURRENT_LIST_DIR}/../libc-freestanding-config"
  CACHE PATH "Win95 freestanding libc entrypoints" FORCE)
