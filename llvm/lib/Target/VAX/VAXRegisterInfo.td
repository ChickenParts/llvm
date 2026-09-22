//===- VAXRegisterInfo.td - VAX Register defs ---------------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//  Declarations that describe the VAX register file.
//  VAX has 16 32-bit general registers: R0-R11, AP(R12), FP(R13),
//  SP(R14), PC(R15). See VAX Architecture Reference Manual.
//===----------------------------------------------------------------------===//

class VAXReg<bits<4> num, string n, list<string> altNames = []>
    : Register<n, altNames> {
  field bits<4> Num;
  let Num = num;
  let Namespace = "VAX";
}

let Namespace = "VAX" in {
  def R0  : VAXReg<0,  "r0">,  DwarfRegNum<[0]>;
  def R1  : VAXReg<1,  "r1">,  DwarfRegNum<[1]>;
  def R2  : VAXReg<2,  "r2">,  DwarfRegNum<[2]>;
  def R3  : VAXReg<3,  "r3">,  DwarfRegNum<[3]>;
  def R4  : VAXReg<4,  "r4">,  DwarfRegNum<[4]>;
  def R5  : VAXReg<5,  "r5">,  DwarfRegNum<[5]>;
  def R6  : VAXReg<6,  "r6">,  DwarfRegNum<[6]>;
  def R7  : VAXReg<7,  "r7">,  DwarfRegNum<[7]>;
  def R8  : VAXReg<8,  "r8">,  DwarfRegNum<[8]>;
  def R9  : VAXReg<9,  "r9">,  DwarfRegNum<[9]>;
  def R10 : VAXReg<10, "r10">, DwarfRegNum<[10]>;
  def R11 : VAXReg<11, "r11">, DwarfRegNum<[11]>;
  def AP  : VAXReg<12, "ap", ["r12"]>, DwarfRegNum<[12]>;
  def FP  : VAXReg<13, "fp", ["r13"]>, DwarfRegNum<[13]>;
  def SP  : VAXReg<14, "sp", ["r14"]>, DwarfRegNum<[14]>;
  def PC  : VAXReg<15, "pc", ["r15"]>, DwarfRegNum<[15]>;
}

// VAX general registers usable by the allocator. AP/FP/SP/PC are reserved.
def GPR : RegisterClass<"VAX", [i32], 32,
    (add R0, R1, R2, R3, R4, R5, R6, R7, R8, R9, R10, R11)>;

// Condition codes live in the PSL; model as an unallocatable token register.
def PSL : Register<"psl"> {
  let Namespace = "VAX";
}
def CCR : RegisterClass<"VAX", [i32], 32, (add PSL)> {
  let CopyCost = -1;
  let isAllocatable = 0;
}

// Address bases include ABI registers, which remain reserved by RegisterInfo.
def ADDR : RegisterClass<"VAX", [i32], 32, (add GPR, AP, FP, SP)>;
def SPOnly : RegisterClass<"VAX", [i32], 32, (add SP)> {
  let isAllocatable = 0;
}
