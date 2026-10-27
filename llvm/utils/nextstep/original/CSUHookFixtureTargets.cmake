# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Opt-in test objects for linking with independently prepared CSU objects.
foreach(expected IN ITEMS 0 1)
  add_library(next_csu_hook_expect_${expected} OBJECT EXCLUDE_FROM_ALL
    "${CMAKE_CURRENT_LIST_DIR}/libc-csu-hook-smoke.c")
  target_compile_definitions(next_csu_hook_expect_${expected} PRIVATE
    EXPECTED_OBJC_INIT_COUNT=${expected})
  target_link_libraries(next_csu_hook_expect_${expected} PRIVATE
    next_original_policy)
endforeach()
add_custom_target(nextstep-original-csu-hook-fixtures
  DEPENDS next_csu_hook_expect_0 next_csu_hook_expect_1)
