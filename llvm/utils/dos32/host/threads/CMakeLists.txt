# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

add_executable(dos32-threadpool-guest EXCLUDE_FROM_ALL threadpool.cpp)
target_link_libraries(dos32-threadpool-guest PRIVATE LLVMSupport)
set_target_properties(dos32-threadpool-guest PROPERTIES OUTPUT_NAME TPPOOL)
