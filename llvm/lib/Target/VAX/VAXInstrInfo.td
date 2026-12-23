//===- VAXInstrInfo.td - Target Description for VAX Target ---*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
// Real VAX integer ISA (integer subset of the VAX Architecture Reference).
// Encodings below were validated byte-for-byte against GNU as/objdump
// (behavior/encoding oracle only; no GPL source copied).
//
// Conventions:
//  - `$dst, $src` style Intel-order assembly matches binutils VAX syntax.
//  - `%rN`, `%ap`, `%fp`, `%sp`, `%pc` register names.
//  - `$imm` = VAX literal/immediate operand, `D(B)` = displacement(base),
//    operand specifiers are emitted by the MC layer.
//  - Conditional branches are 1-byte opcode + signed byte displacement.
//  - CALLS = 0xFB (nargs byte + PC-relative callee), RET = 0x04.
//  - Procedure entry mask is a separate `.word` emitted by the AsmPrinter.
//===----------------------------------------------------------------------===//

include "VAXInstrFormats.td"

//===----------------------------------------------------------------------===//
// Calling-convention SD nodes
//===----------------------------------------------------------------------===//

def SDT_VAXCallSeqStart : SDCallSeqStart<[SDTCisVT<0, i32>, SDTCisVT<1, i32>]>;
def SDT_VAXCallSeqEnd   : SDCallSeqEnd<[SDTCisVT<0, i32>, SDTCisVT<1, i32>]>;
def SDT_VAXCall         : SDTypeProfile<0, -1, [SDTCisVT<0, i32>]>;
def SDT_VAXWrapper      : SDTypeProfile<1, 1, [SDTCisSameAs<0, 1>,
                                               SDTCisPtrTy<0>]>;
def SDT_VAXSetFlag      : SDTypeProfile<0, 2, [SDTCisSameAs<0, 1>]>;
def SDT_VAXBrCC         : SDTypeProfile<0, 2, [SDTCisVT<0, OtherVT>,
                                               SDTCisVT<1, i32>]>;

def Call         : SDNode<"VAXISD::CALL", SDT_VAXCall,
                          [SDNPHasChain, SDNPOptInGlue, SDNPOutGlue,
                           SDNPVariadic]>;
def VAXWrapper   : SDNode<"VAXISD::WRAPPER", SDT_VAXWrapper>;
def RetGlue      : SDNode<"VAXISD::RET_GLUE", SDTNone,
                          [SDNPHasChain, SDNPOptInGlue, SDNPVariadic]>;
def CallSeqStart : SDNode<"ISD::CALLSEQ_START", SDT_VAXCallSeqStart,
                          [SDNPHasChain, SDNPOutGlue]>;
def CallSeqEnd   : SDNode<"ISD::CALLSEQ_END", SDT_VAXCallSeqEnd,
                          [SDNPHasChain, SDNPOptInGlue, SDNPOutGlue]>;
def VAXSetFlag   : SDNode<"VAXISD::SET_FLAG", SDT_VAXSetFlag, [SDNPOutGlue]>;
def VAXBrCC      : SDNode<"VAXISD::BR_CC", SDT_VAXBrCC,
                          [SDNPHasChain, SDNPInGlue]>;

//===----------------------------------------------------------------------===//
// Operand types
//===----------------------------------------------------------------------===//

// General VAX operand (register, literal, displacement, absolute, etc.).
// Parsed/emitted as a unit by the AsmParser/InstPrinter. The matcher calls
// isVAXOp()/isVAXAddr()/isBrTarget()/isCallTarget() plus addXxxOperands() in
// VAXAsmParser.cpp; the Imm match class drives i32imm operands via isImm().
def VAXOpAsmOperand : AsmOperandClass {
  let Name = "VAXOp";
  let PredicateMethod = "isVAXOp";
  let RenderMethod = "addVAXOpOperands";
}
def VAXAddrAsmOperand : AsmOperandClass {
  let Name = "VAXAddr";
  let PredicateMethod = "isVAXAddr";
  let RenderMethod = "addVAXAddrOperands";
}
def VAXImmediateAsmOperand : AsmOperandClass {
  let Name = "VAXImmediate";
  let PredicateMethod = "isVAXImmediate";
  let RenderMethod = "addImmOperands";
}
def VAXImmediate : Operand<i32> {
  let ParserMatchClass = VAXImmediateAsmOperand;
  let PrintMethod = "printVAXOp";
}
def VAXMemAsmOperand : AsmOperandClass {
  let Name = "VAXMem";
  let PredicateMethod = "isVAXMem";
  let RenderMethod = "addVAXMemOperands";
}
def vaxop : Operand<i32> {
  let ParserMatchClass = VAXOpAsmOperand;
  let PrintMethod = "printVAXOp";
  let OperandType = "OPERAND_UNKNOWN";
}
def VAXMemOp : Operand<iPTR> {
  let ParserMatchClass = VAXMemAsmOperand;
  let PrintMethod = "printVAXOp";
  let OperandType = "OPERAND_MEMORY";
}
// Keep direct-register destinations on their normal register operand class.
def VAXMemoryOnlyAsmOperand : AsmOperandClass {
  let Name = "VAXMemoryOnly";
  let PredicateMethod = "isVAXMemoryOnly";
  let RenderMethod = "addVAXMemOperands";
}
def VAXMemoryOnly : Operand<iPTR> {
  let ParserMatchClass = VAXMemoryOnlyAsmOperand;
  let PrintMethod = "printVAXOp";
  let OperandType = "OPERAND_MEMORY";
}
def VAXAddr : ComplexPattern<iPTR, 2, "SelectVAXAddr", [], [], 1>;
// Code generation selects a base and displacement; MC packs one operand.

// Branch target (symbol or `.` label). PC-relative byte displacement.
def BrTargetAsmOperand : AsmOperandClass {
  let Name = "BrTarget";
  let PredicateMethod = "isBrTarget";
  let RenderMethod = "addBrTargetOperands";
}
def BrTarget : Operand<OtherVT> {
  let ParserMatchClass = BrTargetAsmOperand;
  let PrintMethod = "printVAXOp";
  let OperandType = "OPERAND_PCREL";
}

// Control-transfer target (symbol, register, or VAX address expression).
def CallTargetAsmOperand : AsmOperandClass {
  let Name = "CallTarget";
  let PredicateMethod = "isCallTarget";
  let RenderMethod = "addVAXReadOperands";
}
def CallTarget : Operand<i32> {
  let ParserMatchClass = CallTargetAsmOperand;
  let PrintMethod = "printVAXOp";
  let OperandType = "OPERAND_UNKNOWN";
}

def VAXReadAsmOperand : AsmOperandClass {
  let Name = "VAXRead";
  let PredicateMethod = "isVAXOp";
  let RenderMethod = "addVAXReadOperands";
}
def VAXReadOp : Operand<i32> {
  let ParserMatchClass = VAXReadAsmOperand;
  let PrintMethod = "printVAXOp";
}

// Address expressions are packed into assembler operands during MC lowering.

//===----------------------------------------------------------------------===//
// Moves (MOVL/MOVW/MOVB/MOVZBL/MOVZWL/CVTBL/CVTWL)
//===----------------------------------------------------------------------===//

// Copy between registers is emitted by copyPhysReg and must stay
// pattern-free: the `(set GPR:$dst, GPR:$src)` pattern aliases CopyToReg
// uses and produces self-copies (`movl %vreg, %vreg`) that fail SSA checks.
let SchedRW = [WriteALU], Defs = [PSL] in {
def MOVLrr : VAXOp<(outs GPR:$dst), (ins GPR:$src), "movl\t$src, $dst",
                   [], 0xD0>;
def MOVLri : VAXOp<(outs GPR:$dst), (ins VAXImmediate:$src), "movl\t$src, $dst",
                   [(set GPR:$dst, imm:$src)], 0xD0>;
let isAsmParserOnly = 1 in
def MOVLriSP : VAXOp<(outs SPOnly:$dst), (ins VAXImmediate:$src),
                     "movl\t$src, $dst", [], 0xD0>;
def MOVLrm : VAXOp<(outs GPR:$dst), (ins VAXMemOp:$src), "movl\t$src, $dst",
                   [], 0xD0>;
def MOVLmr : VAXOp<(outs), (ins GPR:$src, VAXMemOp:$dst), "movl\t$src, $dst",
                   [], 0xD0>;
def MOVLmi : VAXOp<(outs), (ins VAXImmediate:$src, VAXMemOp:$dst),
                   "movl\t$src, $dst", [], 0xD0>;
def MOVWrr : VAXOp<(outs GPR:$dst), (ins GPR:$src), "movw\t$src, $dst", [], 0xB0>;
def MOVBrr : VAXOp<(outs GPR:$dst), (ins GPR:$src), "movb\t$src, $dst", [], 0x90>;
def MOVWri : VAXOp<(outs GPR:$dst), (ins VAXImmediate:$src),
                   "movw\t$src, $dst", [], 0xB0>;
def MOVBri : VAXOp<(outs GPR:$dst), (ins VAXImmediate:$src),
                   "movb\t$src, $dst", [], 0x90>;
def MOVWmr : VAXOp<(outs), (ins GPR:$src, VAXMemOp:$dst),
                   "movw\t$src, $dst", [], 0xB0>;
def MOVBmr : VAXOp<(outs), (ins GPR:$src, VAXMemOp:$dst),
                   "movb\t$src, $dst", [], 0x90>;
def MOVBmi : VAXOp<(outs), (ins VAXImmediate:$src, VAXMemOp:$dst),
                   "movb\t$src, $dst", [], 0x90>;
def MOVZBL : VAXOp<(outs GPR:$dst), (ins VAXMemOp:$src), "movzbl\t$src, $dst",
                   [], 0x9A>;
def MOVZWL : VAXOp<(outs GPR:$dst), (ins VAXMemOp:$src), "movzwl\t$src, $dst",
                   [], 0x3C>;
def CVTBL  : VAXOp<(outs GPR:$dst), (ins VAXMemOp:$src), "cvtbl\t$src, $dst",
                   [], 0x98>;
def CVTWL  : VAXOp<(outs GPR:$dst), (ins VAXMemOp:$src), "cvtwl\t$src, $dst",
                   [], 0x32>;
def CLRL   : VAXOp<(outs GPR:$dst), (ins), "clrl\t$dst", [], 0xD4>;
def CLRLm  : VAXOp<(outs), (ins VAXMemOp:$dst), "clrl\t$dst", [], 0xD4>;
def CLRBm  : VAXOp<(outs), (ins VAXMemOp:$dst), "clrb\t$dst", [], 0x94>;
}

//===----------------------------------------------------------------------===//
// Integer arithmetic: ADDL2/ADDL3, SUBL2/SUBL3, MULL2/MULL3, DIVL3,
// BISL (or), BICL (and-not), XORL, ASHL, MNEGL/MNEGW/MNEGB, INCL/DECL,
// ADWC/SUBB2/SUBB3, MOVQ (for i64 halves).
//===----------------------------------------------------------------------===//

let SchedRW = [WriteALU], Defs = [PSL] in {
// add
def ADDL2rr : VAXOp<(outs GPR:$dst), (ins GPR:$src0, GPR:$src),
                    "addl2\t$src, $dst",
                    [], 0xC0> {
  let Constraints = "$src0 = $dst";
}
def ADDL2ri : VAXOp<(outs GPR:$dst), (ins GPR:$src0, i32imm:$src),
                    "addl2\t$src, $dst",
                    [], 0xC0> {
  let Constraints = "$src0 = $dst";
}
let isAsmParserOnly = 1 in
def ADDL2riSP : VAXOp<(outs SPOnly:$dst), (ins SPOnly:$src0, i32imm:$src),
                      "addl2\t$src, $dst", [], 0xC0> {
  let Constraints = "$src0 = $dst";
}
def ADDL3   : VAXOp<(outs GPR:$dst), (ins GPR:$a, GPR:$b),
                    "addl3\t$a, $b, $dst",
                    [(set GPR:$dst, (add GPR:$a, GPR:$b))], 0xC1>;
// sub
def SUBL2rr : VAXOp<(outs GPR:$dst), (ins GPR:$src0, GPR:$src),
                    "subl2\t$src, $dst",
                    [], 0xC2> {
  let Constraints = "$src0 = $dst";
}
def SUBL2ri : VAXOp<(outs GPR:$dst), (ins GPR:$src0, i32imm:$src),
                    "subl2\t$src, $dst",
                    [], 0xC2> {
  let Constraints = "$src0 = $dst";
}
let isAsmParserOnly = 1 in
def SUBL2riSP : VAXOp<(outs SPOnly:$dst), (ins SPOnly:$src0, i32imm:$src),
                      "subl2\t$src, $dst", [], 0xC2> {
  let Constraints = "$src0 = $dst";
}
def SUBL3   : VAXOp<(outs GPR:$dst), (ins GPR:$a, GPR:$b),
                    "subl3\t$a, $b, $dst",
                    [(set GPR:$dst, (sub GPR:$b, GPR:$a))], 0xC3>;
// mul (2-operand lowered to libcall via Custom; 3-operand selected here)
def MULL2 : VAXOp<(outs GPR:$dst), (ins GPR:$src0, i32imm:$src),
                  "mull2\t$src, $dst",
                  [], 0xC4> {
  let Constraints = "$src0 = $dst";
}
def MULL3 : VAXOp<(outs GPR:$dst), (ins GPR:$a, GPR:$b),
                  "mull3\t$a, $b, $dst",
                  [(set GPR:$dst, (mul GPR:$a, GPR:$b))], 0xC5>;
// DIVL3 computes signed quotient: divisor, dividend, quotient.
def DIVL3 : VAXOp<(outs GPR:$dst), (ins vaxop:$a, vaxop:$b),
                  "divl3\t$a, $b, $dst", [], 0xC7>;
// bitwise: VAX has BIS (or), BIC (and-not), XOR
def BISL3 : VAXOp<(outs GPR:$dst), (ins GPR:$a, GPR:$b),
                  "bisl3\t$a, $b, $dst",
                  [(set GPR:$dst, (or GPR:$a, GPR:$b))], 0xC9>;
def BICL3 : VAXOp<(outs GPR:$dst), (ins vaxop:$a, vaxop:$b),
                  "bicl3\t$a, $b, $dst", [], 0xCB>;
def XORL3 : VAXOp<(outs GPR:$dst), (ins GPR:$a, GPR:$b),
                  "xorl3\t$a, $b, $dst",
                  [(set GPR:$dst, (xor GPR:$a, GPR:$b))], 0xCD>;
def MCOML : VAXOp<(outs GPR:$dst), (ins GPR:$src),
                  "mcoml\t$src, $dst",
                  [], 0xD2>;
// shifts
def ASHL  : VAXOp<(outs GPR:$dst), (ins GPR:$cnt, GPR:$src),
                  "ashl\t$cnt, $src, $dst",
                  [(set GPR:$dst, (shl GPR:$src, GPR:$cnt))], 0x78>;
let isAsmParserOnly = 1 in
def ASHLri : VAXOp<(outs GPR:$dst), (ins VAXImmediate:$cnt, GPR:$src),
                   "ashl\t$cnt, $src, $dst", [], 0x78>;
// EXTZV extracts an unsigned field from a register.
def EXTZV : VAXOp<(outs GPR:$dst),
                   (ins vaxop:$pos, vaxop:$size, GPR:$src),
                   "extzv\t$pos, $size, $src, $dst", [], 0xEF>;
// negate / inc / dec
def MNEGL : VAXOp<(outs GPR:$dst), (ins GPR:$src),
                  "mnegl\t$src, $dst",
                  [], 0xCE>;
let isAsmParserOnly = 1 in
def MNEGLri : VAXOp<(outs GPR:$dst), (ins VAXImmediate:$src),
                    "mnegl\t$src, $dst", [], 0xCE>;
def MNEGB : VAXOp<(outs GPR:$dst), (ins vaxop:$src),
                  "mnegb\t$src, $dst", [], 0x8E>;
def INCL  : VAXOp<(outs GPR:$dst), (ins GPR:$src0), "incl\t$dst",
                  [], 0xD6> {
  let Constraints = "$src0 = $dst";
}
def DECL  : VAXOp<(outs GPR:$dst), (ins GPR:$src0), "decl\t$dst",
                  [], 0xD7> {
  let Constraints = "$src0 = $dst";
}
// add-with-carry / sub-with-borrow (i64 lowering)
def ADWC : VAXOp<(outs GPR:$dst), (ins GPR:$src0, vaxop:$src),
                 "adwc\t$src, $dst", [], 0xD8> {
  let Constraints = "$src0 = $dst";
}
def SUBB3 : VAXOp<(outs GPR:$dst), (ins vaxop:$a, vaxop:$b),
                  "subb3\t$a, $b, $dst", [], 0x83>;
// 64-bit move (i64 halves)
def MOVQ : VAXOp<(outs GPR:$dstlo), (ins vaxop:$src),
                 "movq\t$src, $dstlo", [], 0x7D>;
}

// AND lowering is handled in C++ (LowerOperation/DAG combine); no
// TableGen and-with-not helper pattern.
def : Pat<(sdiv GPR:$dividend, GPR:$divisor),
          (DIVL3 GPR:$divisor, GPR:$dividend)>;

//===----------------------------------------------------------------------===//
// Compare / test: CMPL, TSTL (sets PSL implicitly)
//===----------------------------------------------------------------------===//

let SchedRW = [WriteALU], Defs = [PSL] in {
def CMPL : VAXOp<(outs), (ins GPR:$a, GPR:$b), "cmpl\t$a, $b",
                 [], 0xD1>;
let isAsmParserOnly = 1 in
def CMPLri : VAXOp<(outs), (ins GPR:$a, VAXImmediate:$b), "cmpl\t$a, $b",
                   [], 0xD1>;
def TSTL : VAXOp<(outs), (ins GPR:$a), "tstl\t$a",
                 [], 0xD5>;
def TSTLm : VAXOp<(outs), (ins VAXMemOp:$a), "tstl\t$a",
                  [], 0xD5>;
}

//===----------------------------------------------------------------------===//
// Branches: BEQL/BNEQ/BGTR/BGEQ/BLEQ/BLSS/BLSSU(BCSS alias)/BCC(BGEQU alias)/
// BVC/BVS/BRB/BRW (unconditional). Opcode + signed byte displacement.
// Unsigned compare mapping: A<B <=> carry clear (BCC), A>=B <=> carry set
// (BCS/BLSSU alias family). Provide both alias spellings.
//===----------------------------------------------------------------------===//

let SchedRW = [WriteBR], Itinerary = IIC_BR, Uses = [PSL], isTerminator = 1 in {
def BEQL  : VAXBranch<(outs), (ins BrTarget:$dst), "beql\t$dst",
                      [], 0x13>;
def BNEQ  : VAXBranch<(outs), (ins BrTarget:$dst), "bneq\t$dst",
                      [], 0x12>;
def BGTR  : VAXBranch<(outs), (ins BrTarget:$dst), "bgtr\t$dst",
                      [], 0x14>;
def BGEQ  : VAXBranch<(outs), (ins BrTarget:$dst), "bgeq\t$dst",
                      [], 0x18>;
def BLEQ  : VAXBranch<(outs), (ins BrTarget:$dst), "bleq\t$dst",
                      [], 0x15>;
def BLSS  : VAXBranch<(outs), (ins BrTarget:$dst), "blss\t$dst",
                      [], 0x19>;
// Unsigned: BLSSU == BCS (carry set means A<B unsigned... note VAX sets
// carry on borrow; branch mnemonics validated against GNU objdump).
def BLSSU : VAXBranch<(outs), (ins BrTarget:$dst), "blssu\t$dst",
                      [], 0x1F>;
def BGEQU : VAXBranch<(outs), (ins BrTarget:$dst), "bgequ\t$dst",
                      [], 0x1E>;
def BCC   : VAXBranch<(outs), (ins BrTarget:$dst), "bcc\t$dst",
                      [], 0x1E>;
def BCS   : VAXBranch<(outs), (ins BrTarget:$dst), "bcs\t$dst",
                      [], 0x1F>;
def BVC   : VAXBranch<(outs), (ins BrTarget:$dst), "bvc\t$dst",
                      [], 0x1C>;
def BVS   : VAXBranch<(outs), (ins BrTarget:$dst), "bvs\t$dst",
                      [], 0x1D>;
def BRB   : VAXBranch<(outs), (ins BrTarget:$dst), "brb\t$dst",
                      [(br bb:$dst)], 0x11> { let isBarrier = 1; let Uses = []; }
}
// Patterns tying the compare+branch glue nodes to real instructions are
// handled by custom C++ lowering (LowerBR_CC emits CMPL + branch); no
// TableGen patterns reference the glue nodes directly.


// BRW is opcode 0x31 + signed word displacement; model as branch with
// word displacement operand.
def BRW : VAXInst<(outs), (ins BrTarget:$dst), "brw\t$dst", []> {
  field bits<8> Op = 0x31;
  let Size = 3;
  let CodeSize = 3;
  let isBranch = 1;
  let isBarrier = 1;
  let isTerminator = 1;
  let SchedRW = [WriteBR];
  let Itinerary = IIC_BR;
}

// SOBGTR decrements a register and branches backward while it remains > 0.
// It encodes the register specifier before its signed byte displacement.
def SOBGTR : VAXBranch<(outs), (ins GPR:$reg, BrTarget:$dst),
                       "sobgtr\t$reg, $dst", [], 0xF5> {
  let Size = 3;
  let CodeSize = 3;
}

// JMP/JSB (absolute/indirect): used for jump tables and indirect calls.
let SchedRW = [WriteBR], Itinerary = IIC_BR, isBranch = 1,
    isIndirectBranch = 1, isBarrier = 1, isTerminator = 1 in {
def JMP : VAXOp<(outs), (ins CallTarget:$dst), "jmp\t$dst", [], 0x17>;
def JSB : VAXOp<(outs), (ins CallTarget:$dst), "jsb\t$dst", [], 0x16>;
}

//===----------------------------------------------------------------------===//
// Calls / return: CALLS (0xFB: nargs + PC32 callee), RET (0x04)
//===----------------------------------------------------------------------===//

let SchedRW = [WriteCALL], Itinerary = IIC_CALL, isCall = 1,
    Defs = [R0, R1, R2, R3, R4, R5, SP, PSL], Uses = [SP] in {
def CALLS : VAXOp<(outs), (ins i32imm:$nargs, CallTarget:$dst, variable_ops),
                  "calls\t$nargs, $dst", [], 0xFB>;
}
let SchedRW = [WriteALU], isReturn = 1, isTerminator = 1, isBarrier = 1 in {
def RET : VAX1Op<(outs), (ins variable_ops), "ret", [(RetGlue)], 0x04>;
}

// CALLG kept for firmware use (asm/disasm only, not selected by ISel).
def CALLG : VAXOp<(outs), (ins vaxop:$arglist, CallTarget:$dst),
                  "callg\t$arglist, $dst", [], 0xFA>;

// PUSHR (0xBB mask) / POPR, PUSHL/PUSHAB (used for call arg pushing).
let SchedRW = [WriteST] in {
def PUSHR  : VAXOp<(outs), (ins i32imm:$mask), "pushr\t$mask", [], 0xBB>;
def POPR   : VAXOp<(outs), (ins i32imm:$mask), "popr\t$mask", [], 0xBA>;
def PUSHL  : VAXOp<(outs), (ins vaxop:$src), "pushl\t$src", [], 0xDD>;
def PUSHAB : VAXOp<(outs), (ins vaxop:$src), "pushab\t$src", [], 0x9F>;
}

// Procedure entry mask pseudo: emitted as `.word mask` by AsmPrinter.
def ENTRY_MASK : VAXPseudo<(outs), (ins i32imm:$mask), ".word\t$mask", []>;

// A JSB/RSB runtime helper preserves every register except R0 and the
// condition codes. Keep the invocation and use of R0 together until MC
// emission so register allocation sees the exact clobbers.
let isCodeGenOnly = 1, Defs = [R0, PSL], Uses = [SP], hasSideEffects = 1, mayLoad = 1,
    SchedRW = [WriteCALL] in
def TLS_ADDR : VAXPseudo<(outs GPR:$dst), (ins VAXImmediate:$offset), "", []>;

// CALLS consumes the outgoing area on return; frame lowering allocates it
// at CALLSEQ_START and erases CALLSEQ_END without a second adjustment.
let Defs = [SP], Uses = [SP] in {
def ADJCALLSTACKDOWN : VAXPseudo<(outs), (ins i32imm:$amt1, i32imm:$amt2),
                                 "#ADJCALLSTACKDOWN $amt1 $amt2", [(CallSeqStart timm:$amt1, timm:$amt2)]>;
def ADJCALLSTACKUP : VAXPseudo<(outs), (ins i32imm:$amt1, i32imm:$amt2),
                               "#ADJCALLSTACKUP $amt1 $amt2", [(CallSeqEnd timm:$amt1, timm:$amt2)]>;
}

// VAX has no single-instruction setcc/select: SETCC/SELECT_CC are
// expanded in C++ lowering (LowerSETCC/LowerSELECT_CC) via branches.


// Privileged / misc: MTPR/MFPR (asm/disasm; g/=g inline asm via Clang),
// HALT/NOP.
def MTPR : VAXOp<(outs), (ins vaxop:$src, vaxop:$pr), "mtpr\t$src, $pr", [], 0xDA>;
def MFPR : VAXOp<(outs GPR:$dst), (ins vaxop:$pr), "mfpr\t$pr, $dst", [], 0xDB>;
// Preserve MFPR's register definition while accepting memory output in asm.
let isAsmParserOnly = 1 in
def MFPRm : VAXOp<(outs), (ins vaxop:$pr, VAXMemoryOnly:$dst),
                  "mfpr\t$pr, $dst", [], 0xDB>;
def HALT : VAX1Op<(outs), (ins), "halt", [], 0x00>;
def NOP  : VAX1Op<(outs), (ins), "nop", [], 0x01>;

// Address-of: MOVAB (0x9E) / PUSHAB already above.
def MOVAB : VAXOp<(outs GPR:$dst), (ins vaxop:$src), "movab\t$src, $dst", [], 0x9E>;

//===----------------------------------------------------------------------===//
// i64 / libcall helpers are lowered to calls (__adddi3 etc.); no patterns
// here. Floating point intentionally has NO patterns: the lowering emits
// a clear diagnostic (see VAXISelLowering).
//===----------------------------------------------------------------------===//

// Machine memory operands retain base+displacement until MC lowering. The
// assembler's single-expression operands deliberately remain unchanged.
def memaddr : Operand<iPTR> {
  let MIOperandInfo = (ops ADDR, i32imm);
}
let isCodeGenOnly = 1, hasSideEffects = 0, Defs = [PSL] in {
  def LOAD32 : VAXPseudo<(outs GPR:$dst), (ins memaddr:$addr), "",
                         [(set GPR:$dst, (load VAXAddr:$addr))]>;
  def STORE32 : VAXPseudo<(outs), (ins GPR:$src, memaddr:$addr), "",
                          [(store GPR:$src, VAXAddr:$addr)]>;
  def LOAD8S : VAXPseudo<(outs GPR:$dst), (ins memaddr:$addr), "",
                         [(set GPR:$dst, (sextloadi8 VAXAddr:$addr))]>;
  def LOAD8Z : VAXPseudo<(outs GPR:$dst), (ins memaddr:$addr), "",
                         [(set GPR:$dst, (zextloadi8 VAXAddr:$addr))]>;
  def LOAD16S : VAXPseudo<(outs GPR:$dst), (ins memaddr:$addr), "",
                          [(set GPR:$dst, (sextloadi16 VAXAddr:$addr))]>;
  def LOAD16Z : VAXPseudo<(outs GPR:$dst), (ins memaddr:$addr), "",
                          [(set GPR:$dst, (zextloadi16 VAXAddr:$addr))]>;
  def STORE8 : VAXPseudo<(outs), (ins GPR:$src, memaddr:$addr), "",
                         [(truncstorei8 GPR:$src, VAXAddr:$addr)]>;
  def STORE16 : VAXPseudo<(outs), (ins GPR:$src, memaddr:$addr), "",
                          [(truncstorei16 GPR:$src, VAXAddr:$addr)]>;
  def LEA32 : VAXPseudo<(outs GPR:$dst), (ins memaddr:$addr), "", []>;
  let Defs = [SP, PSL], Uses = [SP] in
  def ALLOCSTACK : VAXPseudo<(outs), (ins i32imm:$size), "", []>;
}
// Materialize a global address value with MOVAB. Loads and stores unwrap the
// target address through VAXAddr so they can keep using direct memory operands.
def : Pat<(i32 (VAXWrapper VAXAddr:$addr)), (LEA32 VAXAddr:$addr)>;
def : Pat<(extloadi8 VAXAddr:$addr), (LOAD8Z VAXAddr:$addr)>;
def : Pat<(extloadi16 VAXAddr:$addr), (LOAD16Z VAXAddr:$addr)>;
def : Pat<(i32 (atomic_load_azext_8 VAXAddr:$addr)),
          (LOAD8Z VAXAddr:$addr)>;
def : Pat<(i32 (atomic_load_asext_8 VAXAddr:$addr)),
          (LOAD8S VAXAddr:$addr)>;
def : Pat<(i32 (atomic_load_azext_16 VAXAddr:$addr)),
          (LOAD16Z VAXAddr:$addr)>;
def : Pat<(i32 (atomic_load_asext_16 VAXAddr:$addr)),
          (LOAD16S VAXAddr:$addr)>;
def : Pat<(i32 (atomic_load_nonext_32 VAXAddr:$addr)),
          (LOAD32 VAXAddr:$addr)>;
def SDT_VAXSelectCC : SDTypeProfile<1, 5, [SDTCisVT<0, i32>,
    SDTCisSameAs<0, 1>, SDTCisSameAs<0, 2>, SDTCisSameAs<0, 3>,
    SDTCisSameAs<0, 4>, SDTCisVT<5, i32>]>;
def VAXSelectCC : SDNode<"VAXISD::SELECT_CC", SDT_VAXSelectCC>;
let usesCustomInserter = 1, isCodeGenOnly = 1, hasSideEffects = 0 in
 def SELECT_CC : VAXPseudo<(outs GPR:$dst),
    (ins GPR:$lhs, GPR:$rhs, GPR:$tv, GPR:$fv, i32imm:$cc), "",
    [(set GPR:$dst, (VAXSelectCC GPR:$lhs, GPR:$rhs, GPR:$tv,
                                             GPR:$fv, timm:$cc))]>;

// An out-of-range IR shift produces poison and may be speculated. Restrict
// the position to 0..31 so neither it nor the width can fault in EXTZV.
def : Pat<(srl GPR:$src, GPR:$count),
          (EXTZV (BICL3 -32, GPR:$count),
                 (SUBL3 (BICL3 -32, GPR:$count), (MOVLri 32)), GPR:$src)>;

// Register-only bitwise and arithmetic right-shift selections.
def : Pat<(and GPR:$a, GPR:$b),
          (BICL3 (MCOML GPR:$a), GPR:$b)>;
def : Pat<(sra GPR:$src, GPR:$count),
          (ASHL (MNEGL GPR:$count), GPR:$src)>;

// INSV does not modify condition codes. Code generation uses only the full
// 32-bit field, so the previous register destination is not a live input.
let SchedRW = [WriteALU], hasSideEffects = 0 in {
def INSVrr : VAXOp<(outs ADDR:$dst),
  (ins vaxop:$src, vaxop:$pos, vaxop:$size),
  "insv\t$src, $pos, $size, $dst", [], 0xF0>;
def INSVmr : VAXOp<(outs),
  (ins GPR:$src, vaxop:$pos, vaxop:$size, VAXMemOp:$dst),
  "insv\t$src, $pos, $size, $dst", [], 0xF0>;
}
// Register allocation may insert these while a comparison's flags are live.
let isCodeGenOnly = 1, hasSideEffects = 0 in {
  let mayLoad = 1 in
  def RELOAD32 : VAXPseudo<(outs GPR:$dst), (ins memaddr:$addr), "", []>;
  let mayStore = 1 in
  def SPILL32 : VAXPseudo<(outs), (ins GPR:$src, memaddr:$addr), "", []>;
}

// Assembler and disassembler coverage. No instruction selection patterns.
class VAXAsmOnly<dag ins, string asmstr>
    : VAXInst<(outs), ins, asmstr, []> {
  let hasSideEffects = 1;
}

// Assembly operands use independent read and write modes. The code generator
// retains its register-specialized instructions and tied definitions above.
class VAXAsmModify<string mnemonic>
    : VAXAsmOnly<(ins VAXReadOp:$src, VAXMemOp:$dst),
                 mnemonic # "\t$src, $dst">;

class VAXAsmBinary<string mnemonic>
    : VAXAsmOnly<(ins VAXReadOp:$lhs, VAXReadOp:$rhs, VAXMemOp:$dst),
                 mnemonic # "\t$lhs, $rhs, $dst">;

def ADDL2asm : VAXAsmModify<"addl2">;
def SUBL2asm : VAXAsmModify<"subl2">;
def MULL2asm : VAXAsmModify<"mull2">;
def BICL2 : VAXAsmModify<"bicl2">;
def ADDL3asm : VAXAsmBinary<"addl3">;
def SUBL3asm : VAXAsmBinary<"subl3">;
def MULL3asm : VAXAsmBinary<"mull3">;
def CMPLasm : VAXAsmOnly<(ins VAXReadOp:$lhs, VAXReadOp:$rhs),
                        "cmpl\t$lhs, $rhs">;

def REI : VAXAsmOnly<(ins), "rei">;
def BPT : VAXAsmOnly<(ins), "bpt">;
def RSB : VAXAsmOnly<(ins), "rsb">;
def LDPCTX : VAXAsmOnly<(ins), "ldpctx">;
def SVPCTX : VAXAsmOnly<(ins), "svpctx">;
def INDEX : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXReadOp:$op1, VAXReadOp:$op2, VAXReadOp:$op3,
         VAXReadOp:$op4, VAXMemOp:$op5),
    "index\t$op0, $op1, $op2, $op3, $op4, $op5">;
def CRC : VAXAsmOnly<
    (ins VAXMemoryOnly:$op0, VAXReadOp:$op1, VAXReadOp:$op2, VAXMemoryOnly:$op3),
    "crc\t$op0, $op1, $op2, $op3">;
def PROBER : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXReadOp:$op1, VAXMemoryOnly:$op2),
    "prober\t$op0, $op1, $op2">;
def PROBEW : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXReadOp:$op1, VAXMemoryOnly:$op2),
    "probew\t$op0, $op1, $op2">;
def INSQUE : VAXAsmOnly<
    (ins VAXMemoryOnly:$op0, VAXMemoryOnly:$op1),
    "insque\t$op0, $op1">;
def REMQUE : VAXAsmOnly<
    (ins VAXMemoryOnly:$op0, VAXMemOp:$op1),
    "remque\t$op0, $op1">;
def MOVC3 : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXMemoryOnly:$op1, VAXMemoryOnly:$op2),
    "movc3\t$op0, $op1, $op2">;
def CMPC3 : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXMemoryOnly:$op1, VAXMemoryOnly:$op2),
    "cmpc3\t$op0, $op1, $op2">;
def MOVC5 : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXMemoryOnly:$op1, VAXReadOp:$op2, VAXReadOp:$op3,
         VAXMemoryOnly:$op4),
    "movc5\t$op0, $op1, $op2, $op3, $op4">;
def MOVTUC : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXMemoryOnly:$op1, VAXReadOp:$op2, VAXMemoryOnly:$op3,
         VAXReadOp:$op4, VAXMemoryOnly:$op5),
    "movtuc\t$op0, $op1, $op2, $op3, $op4, $op5">;
def LOCC : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXReadOp:$op1, VAXMemoryOnly:$op2),
    "locc\t$op0, $op1, $op2">;
def ADAWI : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXMemOp:$op1),
    "adawi\t$op0, $op1">;
def INSQHI : VAXAsmOnly<
    (ins VAXMemoryOnly:$op0, VAXMemoryOnly:$op1),
    "insqhi\t$op0, $op1">;
def INSQTI : VAXAsmOnly<
    (ins VAXMemoryOnly:$op0, VAXMemoryOnly:$op1),
    "insqti\t$op0, $op1">;
def REMQHI : VAXAsmOnly<
    (ins VAXMemoryOnly:$op0, VAXMemOp:$op1),
    "remqhi\t$op0, $op1">;
def REMQTI : VAXAsmOnly<
    (ins VAXMemoryOnly:$op0, VAXMemOp:$op1),
    "remqti\t$op0, $op1">;
def ASHQ : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXReadOp:$op1, VAXMemOp:$op2),
    "ashq\t$op0, $op1, $op2">;
def EMUL : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXReadOp:$op1, VAXReadOp:$op2, VAXMemOp:$op3),
    "emul\t$op0, $op1, $op2, $op3">;
def EDIV : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXReadOp:$op1, VAXMemOp:$op2, VAXMemOp:$op3),
    "ediv\t$op0, $op1, $op2, $op3">;
def BISPSW : VAXAsmOnly<
    (ins VAXReadOp:$op0),
    "bispsw\t$op0">;
def BICPSW : VAXAsmOnly<
    (ins VAXReadOp:$op0),
    "bicpsw\t$op0">;
def CHMK : VAXAsmOnly<
    (ins VAXReadOp:$op0),
    "chmk\t$op0">;
def CHME : VAXAsmOnly<
    (ins VAXReadOp:$op0),
    "chme\t$op0">;
def CHMS : VAXAsmOnly<
    (ins VAXReadOp:$op0),
    "chms\t$op0">;
def CHMU : VAXAsmOnly<
    (ins VAXReadOp:$op0),
    "chmu\t$op0">;
def CASEL : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXReadOp:$op1, VAXReadOp:$op2),
    "casel\t$op0, $op1, $op2">;
def MOVPSL : VAXAsmOnly<
    (ins VAXMemOp:$op0),
    "movpsl\t$op0">;
let isBranch = 1 in
def BBS : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXMemOp:$op1, BrTarget:$op2),
    "bbs\t$op0, $op1, $op2">;
let isBranch = 1 in
def BBC : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXMemOp:$op1, BrTarget:$op2),
    "bbc\t$op0, $op1, $op2">;
let isBranch = 1 in
def BBSSI : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXMemOp:$op1, BrTarget:$op2),
    "bbssi\t$op0, $op1, $op2">;
let isBranch = 1 in
def BBCCI : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXMemOp:$op1, BrTarget:$op2),
    "bbcci\t$op0, $op1, $op2">;
def FFS : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXReadOp:$op1, VAXMemOp:$op2, VAXMemOp:$op3),
    "ffs\t$op0, $op1, $op2, $op3">;
let isBranch = 1 in
def AOBLSS : VAXAsmOnly<
    (ins VAXReadOp:$op0, VAXMemOp:$op1, BrTarget:$op2),
    "aoblss\t$op0, $op1, $op2">;
let isBranch = 1 in
def SOBGEQ : VAXAsmOnly<
    (ins VAXMemOp:$op0, BrTarget:$op1),
    "sobgeq\t$op0, $op1">;
def XFC : VAXAsmOnly<(ins), "xfc">;
