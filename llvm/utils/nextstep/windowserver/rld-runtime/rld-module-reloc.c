/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */

extern int rld_fixture_helper(void);

int rld_fixture_value(void) { return rld_fixture_helper() + 41; }
