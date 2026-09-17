//===- VAXCallingConv.td - Calling Conventions VAX --------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
// GNU ELF VAX CALLS ABI: integer return in R0 (+R1 for 64-bit pieces),
// all stack arguments passed on the AP argument list. No register
// argument passing. i8/i16 promoted to i32.
//===----------------------------------------------------------------------===//

// VAX 32-bit C Calling convention: everything on the stack.
def CC_VAX32 : CallingConv<[
  CCIfType<[i8, i16], CCPromoteToType<i32>>,
  CCAssignToStack<4, 4>
]>;

// VAX 32-bit vararg convention: same as C (all on stack).
def CC_VAX32_VarArg : CallingConv<[
  CCIfType<[i8, i16], CCPromoteToType<i32>>,
  CCAssignToStack<4, 4>
]>;

// VAX 32-bit C return-value convention: R0, and R1 for the high half of i64.
def RetCC_VAX32 : CallingConv<[
  CCIfType<[i32], CCAssignToReg<[R0, R1]>>
]>;

// Callee-saved: R2-R11 (VAX procedure-preserved registers). R0/R1 are
// return/scratch, AP/FP/SP/PC are special.
def CSR : CalleeSavedRegs<(add R2, R3, R4, R5, R6, R7, R8, R9, R10, R11)>;
