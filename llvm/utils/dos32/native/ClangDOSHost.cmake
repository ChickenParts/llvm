# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

include("${CMAKE_CURRENT_LIST_DIR}/ClangDOS32.cmake")

set(CMAKE_EXECUTABLE_SUFFIX .exe)
foreach(language C CXX ASM)
  set(CMAKE_${language}_COMPILER_TARGET i386-pc-msdos)
endforeach()
