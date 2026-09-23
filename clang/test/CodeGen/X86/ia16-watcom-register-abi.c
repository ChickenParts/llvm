// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -fwatcom-compat -S -O0 -fno-inline -fno-optimize-sibling-calls -mllvm -verify-machineinstrs -o - %s | FileCheck %s --check-prefixes=ASM,O0
// RUN: %clang --target=ia16-pc-msdos -fwatcom-compat -S -O1 -fno-inline -fno-optimize-sibling-calls -mllvm -verify-machineinstrs -o - %s | FileCheck %s --check-prefixes=ASM,OPT
// RUN: %clang --target=ia16-pc-msdos -fwatcom-compat -S -O2 -fno-inline -fno-optimize-sibling-calls -mllvm -verify-machineinstrs -o - %s | FileCheck %s --check-prefixes=ASM,OPT

// Check actual caller/callee register transfers; the IR convention name alone
// cannot distinguish these pragmas from generic AX/DX Watcall assignments.
#pragma aux bx_fn parm [bx]
unsigned short bx_fn(unsigned short);
#pragma aux bx_cx_fn parm [bx] [cx]
unsigned short bx_cx_fn(unsigned short, unsigned short);
#pragma aux dxret parm routine [] value [dx]
unsigned short dxret(void);

// ASM-LABEL: consume_dx_in_bx:
// ASM: callw dxret
// O0: movw %dx, [[RESULT:-[0-9]+\(%bp\)]]
// O0-NEXT: movw [[RESULT]], %bx
// OPT: movw %dx, %bx
// ASM-NEXT: callw bx_fn
unsigned short consume_dx_in_bx(void) {
  unsigned short result = dxret();
  return bx_fn(result);
}

// ASM-LABEL: bx_impl_:
// O0: movw %bx, [[ARG:-[0-9]+\(%bp\)]]
// O0-NEXT: movw [[ARG]], %ax
// OPT: movw %bx, %ax
// ASM-NEXT: addw $7, %ax
// ASM: retw{{$}}
#pragma aux bx_impl parm [bx]
unsigned short bx_impl(unsigned short a) { return a + 7; }

// Subtraction makes the parameter order observable in the callee too.
// ASM-LABEL: bx_cx_impl_:
// O0: movw %bx, [[FIRST:-[0-9]+\(%bp\)]]
// O0-NEXT: movw %cx, [[SECOND:-[0-9]+\(%bp\)]]
// O0-NEXT: movw [[FIRST]], %ax
// O0-NEXT: movw [[SECOND]], %cx
// OPT: movw %bx, %ax
// ASM-NEXT: subw %cx, %ax
// ASM: retw{{$}}
#pragma aux bx_cx_impl parm [bx] [cx]
unsigned short bx_cx_impl(unsigned short a, unsigned short b) { return a - b; }

// ASM-LABEL: dxret_impl:
// ASM: movw $1234, %dx
// ASM: retw{{$}}
#pragma aux dxret_impl parm routine [] value [dx]
unsigned short dxret_impl(void) { return 1234; }

// ASM-LABEL: caller_bx_cx:
// ASM: movw $11, %bx
// ASM-NEXT: movw $22, %cx
// ASM-NEXT: callw bx_cx_fn
unsigned short caller_bx_cx(void) { return bx_cx_fn(11, 22); }

// ASM-LABEL: caller_bx:
// ASM: movw $33, %bx
// ASM-NEXT: callw bx_fn
unsigned short caller_bx(void) { return bx_fn(33); }

// Ordinary callers must consume DX and return their own result in AX.
// ASM-LABEL: caller_dx:
// ASM: callw dxret
// ASM-NEXT: movw %dx, %ax
// ASM: retw{{$}}
unsigned short caller_dx(void) { return dxret(); }

// Retain cleanup checks alongside custom register lowering. An anchored plain
// retw must not accidentally accept the callee-pops spelling `retw $4`.
// ASM-LABEL: routine_impl:
// ASM: retw $4{{$}}
#pragma aux routine_impl parm routine []
unsigned short routine_impl(unsigned short a, unsigned short b) { return a + b; }

// ASM-LABEL: caller_impl:
// ASM: retw{{$}}
#pragma aux caller_impl parm caller []
unsigned short caller_impl(unsigned short a, unsigned short b) { return a + b; }
