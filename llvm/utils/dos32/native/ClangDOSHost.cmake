# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

include("${CMAKE_CURRENT_LIST_DIR}/ClangDOS32.cmake")

set(CMAKE_SYSTEM_NAME MSDOS)
list(PREPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_LIST_DIR}/cmake")
foreach(language C CXX ASM)
  set(CMAKE_${language}_COMPILER_TARGET i386-pc-msdos)
endforeach()
