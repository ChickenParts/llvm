// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
extern void __stack_chk_fail(void) __attribute__((noreturn));
int main(void) { __stack_chk_fail(); }
