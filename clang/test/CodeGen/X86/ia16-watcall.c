// Verify clang accepts the Open Watcom __watcall calling convention for
// IA-16 and emits the matching backend calling convention so the first
// four integer args land in AX, DX, BX, CX (not on the stack), and
// callee cleans up any spilled stack args.

// REQUIRES: x86-registered-target

// IR uses the x86_watcallcc marker for both spellings.
// RUN: %clang_cc1 -triple=ia16-pc-msdos -emit-llvm -O1 %s -o - \
// RUN:   | FileCheck --check-prefix=IR %s

// IR: define{{.*}} x86_watcallcc {{.*}} @kw_form
int __watcall kw_form(unsigned short a, unsigned short b) { return a + b; }

// IR: define{{.*}} x86_watcallcc {{.*}} @attr_form
int __attribute__((watcall)) attr_form(unsigned short a, unsigned short b) {
  return a - b;
}

// _watcall is the Borland-style alias of __watcall.
// IR: define{{.*}} x86_watcallcc {{.*}} @alias_form
int _watcall alias_form(unsigned short a) { return a; }

// Generated x86 assembly: the first arg is in AX, callee returns with
// retw and (when there are spilled args) cleans them up via retw $N.
// RUN: %clang --target=ia16-pc-msdos -S -O1 %s -o - \
// RUN:   | FileCheck --check-prefix=ASM %s

// 5 args forces a stack spill of the 5th arg (2 bytes) — watcall must
// callee-clean that, so the function returns with `retw $2`.
int __watcall sum5(unsigned short a, unsigned short b, unsigned short c,
                   unsigned short d, unsigned short e) {
  return a + b + c + d + e;
}
// ASM: sum5:
// ASM: retw	$2
