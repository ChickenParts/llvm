// REQUIRES: m68k-registered-target
// RUN: %clang -target m68k-apple-nextstep3.3 -O1 -fkeep-static-functions -c %s -o %t
// RUN: llvm-nm %t | FileCheck %s --check-prefix=SYMS

extern void original_asm_handler(void);
static void asm_only_helper(void) { __asm__("nop"); }
static void asm_label_carrier(void) {
  __asm__(".globl _original_asm_handler");
  __asm__("_original_asm_handler:");
  __asm__("jsr _asm_only_helper");
  __asm__("rte");
}
void (*handler_address(void))(void) { return original_asm_handler; }

// SYMS-DAG: T _handler_address
// SYMS-DAG: t _asm_label_carrier
// SYMS-DAG: t _asm_only_helper
// SYMS-DAG: T _original_asm_handler
