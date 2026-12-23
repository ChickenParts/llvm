// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
extern __thread int b_tls __attribute__((tls_model("initial-exec")));
int a_b_ie(void) { return b_tls; }
