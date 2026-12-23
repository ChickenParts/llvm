// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
__thread int b_tls = 19;
__thread int b_ie = 23;
static __thread int hidden = 5;
int b_value(void) { return b_tls + hidden; }
int *b_address(void) { return &b_tls; }
