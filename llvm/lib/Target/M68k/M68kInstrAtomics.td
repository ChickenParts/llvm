//===-- M68kInstrAtomics.td - Atomics Instructions ---------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

foreach size = [8, 16, 32] in {
  def : Pat<(!cast<SDPatternOperator>("atomic_load_"#size) MxCP_ARI:$ptr),
            (!cast<MxInst>("MOV"#size#"dj") !cast<MxMemOp>("MxARI"#size):$ptr)>;

  def : Pat<(!cast<SDPatternOperator>("atomic_load_"#size) MxCP_ARII:$ptr),
            (!cast<MxInst>("MOV"#size#"df") !cast<MxMemOp>("MxARII"#size):$ptr)>;

  def : Pat<(!cast<SDPatternOperator>("atomic_load_"#size) MxCP_ARID:$ptr),
            (!cast<MxInst>("MOV"#size#"dp") !cast<MxMemOp>("MxARID"#size):$ptr)>;

  def : Pat<(!cast<SDPatternOperator>("atomic_load_"#size) MxCP_PCD:$ptr),
            (!cast<MxInst>("MOV"#size#"dq") !cast<MxMemOp>("MxPCD"#size):$ptr)>;

  def : Pat<(!cast<SDPatternOperator>("atomic_load_"#size) MxCP_PCI:$ptr),
            (!cast<MxInst>("MOV"#size#"dk") !cast<MxMemOp>("MxPCI"#size):$ptr)>;

  def : Pat<(!cast<SDPatternOperator>("atomic_store_"#size) !cast<MxRegOp>("MxDRD"#size):$val, MxCP_ARI:$ptr),
            (!cast<MxInst>("MOV"#size#"jd") !cast<MxMemOp>("MxARI"#size):$ptr,
                                            !cast<MxRegOp>("MxDRD"#size):$val)>;

  def : Pat<(!cast<SDPatternOperator>("atomic_store_"#size) !cast<MxRegOp>("MxDRD"#size):$val, MxCP_ARII:$ptr),
            (!cast<MxInst>("MOV"#size#"fd") !cast<MxMemOp>("MxARII"#size):$ptr,
                                            !cast<MxRegOp>("MxDRD"#size):$val)>;

  def : Pat<(!cast<SDPatternOperator>("atomic_store_"#size) !cast<MxRegOp>("MxDRD"#size):$val, MxCP_ARID:$ptr),
            (!cast<MxInst>("MOV"#size#"pd") !cast<MxMemOp>("MxARID"#size):$ptr,
                                            !cast<MxRegOp>("MxDRD"#size):$val)>;

  // No atomic_store patterns for the PC-relative modes (d16,PC)/(d8,PC,Xn).
  // A MOVE destination must be a memory ALTERABLE effective address and the PC
  // is not a writable base, so MOV<n>qd / MOV<n>kd cannot exist -- GNU as
  // rejects `move.l %d0, (sym,%pc)` with "operands mismatch".  The atomic_load
  // patterns above keep both modes, which is correct: PC-relative is a fine
  // source.  requiresAlterableAddress() in M68kISelDAGToDAG.cpp stops ISel
  // folding a store address PC-relative, so these still select -- through an
  // address register.
}

// TAS is a byte-sized read-modify-write operation available on the original
// 68000. Its memory operand is restricted to data-alterable EAs: address
// register indirect, postincrement, predecrement, displacement, indexed, and
// absolute. In particular, PC-relative and immediate operands are not legal.
class MxTASReg
    : MxInst<(outs MxType8d.ROp:$dst), (ins MxType8d.ROp:$src),
             "tas\t$dst", []> {
  let Constraints = "$dst = $src";
  let Defs = [CCR];
  let Inst = (ascend
                (descend 0b0100101011, MxEncAddrMode_d<"dst">.EA));
}

class MxTASMem<MxOperand MEM, MxEncMemOp ENC>
    : MxInst<(outs), (ins MEM:$mem), "tas\t$mem", []> {
  let Defs = [CCR];
  let mayLoad = 1;
  let mayStore = 1;
  let Inst = (ascend (descend 0b0100101011, ENC.EA), ENC.Supplement);
}

// Explicit absolute widths use the same address match classes as long DIV.L
// sources, which distinguish :w and :l without making the two parser matches
// ambiguous.
def MxTASAS8 : MxMemOp<(ops OtherVT), MxSize8, "B",
                       "printDivPairAbsWMem", MxDivPairAbsWClass>;
def MxTASAL8 : MxMemOp<(ops OtherVT), MxSize8, "b",
                       "printDivPairAbsLMem", MxDivPairAbsLClass>;

def TAS8d  : MxTASReg;
def TAS8j  : MxTASMem<MxARI8,   MxEncAddrMode_j<"mem">>;
def TAS8o  : MxTASMem<MxARIPI8, MxEncAddrMode_o<"mem">>;
def TAS8e  : MxTASMem<MxARIPD8, MxEncAddrMode_e<"mem">>;
def TAS8p  : MxTASMem<MxARID8,  MxEncAddrMode_p<"mem">>;
def TAS8f  : MxTASMem<MxARII8,  MxEncAddrMode_f<"mem">>;
def TAS8AS : MxTASMem<MxTASAS8, MxEncAddrMode_abs<"mem">>;
def TAS8AL : MxTASMem<MxTASAL8, MxEncAddrMode_abs<"mem", true>>;

let Predicates = [AtLeastM68020] in {
class MxCASARIOp<bits<2> size_encoding, MxType type>
    : MxInst<(outs type.ROp:$out),
             (ins type.ROp:$dc, type.ROp:$du, !cast<MxMemOp>("MxARI"#type.Size):$mem),
             "cas."#type.Prefix#" $dc, $du, $mem"> {
  let Inst = (ascend
                (descend 0b00001, size_encoding, 0b011, MxEncAddrMode_j<"mem">.EA),
                (descend 0b0000000, (operand "$du", 3), 0b000, (operand "$dc", 3))
              );
  let Constraints = "$out = $dc";
  let mayLoad = 1;
  let mayStore = 1;
}

def CASARI8  : MxCASARIOp<0x1, MxType8d>;
def CASARI16 : MxCASARIOp<0x2, MxType16d>;
def CASARI32 : MxCASARIOp<0x3, MxType32d>;

class MxCASARIDOp<bits<2> size_encoding, MxType type>
    : MxInst<(outs type.ROp:$out),
             (ins type.ROp:$dc, type.ROp:$du, !cast<MxMemOp>("MxARID"#type.Size):$mem),
             "cas."#type.Prefix#" $dc, $du, $mem"> {
  let Inst = (ascend
                (descend 0b00001, size_encoding, 0b011, MxEncAddrMode_p<"mem">.EA),
                (descend 0b0000000, (operand "$du", 3), 0b000, (operand "$dc", 3)),
                MxEncAddrMode_p<"mem">.Supplement
              );
  let Constraints = "$out = $dc";
  let mayLoad = 1;
  let mayStore = 1;
}

def CASARID8  : MxCASARIDOp<0x1, MxType8d>;
def CASARID16 : MxCASARIDOp<0x2, MxType16d>;
def CASARID32 : MxCASARIDOp<0x3, MxType32d>;

class MxCASARIIOp<bits<2> size_encoding, MxType type>
    : MxInst<(outs type.ROp:$out),
             (ins type.ROp:$dc, type.ROp:$du, !cast<MxMemOp>("MxARII"#type.Size):$mem),
             "cas."#type.Prefix#" $dc, $du, $mem"> {
  let Inst = (ascend
                (descend 0b00001, size_encoding, 0b011, MxEncAddrMode_f<"mem">.EA),
                (descend 0b0000000, (operand "$du", 3), 0b000, (operand "$dc", 3)),
                MxEncAddrMode_f<"mem">.Supplement
              );
  let Constraints = "$out = $dc";
  let mayLoad = 1;
  let mayStore = 1;
}

def CASARII8  : MxCASARIIOp<0x1, MxType8d>;
def CASARII16 : MxCASARIIOp<0x2, MxType16d>;
def CASARII32 : MxCASARIIOp<0x3, MxType32d>;

class MxCASALOp<bits<2> size_encoding, MxType type>
    : MxInst<(outs type.ROp:$out),
             (ins type.ROp:$dc, type.ROp:$du, !cast<MxMemOp>("MxAL"#type.Size):$mem),
             "cas."#type.Prefix#" $dc, $du, $mem"> {
  let Inst = (ascend
                (descend 0b00001, size_encoding, 0b011, MxEncAddrMode_abs<"mem", true>.EA),
                (descend 0b0000000, (operand "$du", 3), 0b000, (operand "$dc", 3)),
                MxEncAddrMode_abs<"mem", true>.Supplement
              );
  let Constraints = "$out = $dc";
  let mayLoad = 1;
  let mayStore = 1;
}

def CASAL8  : MxCASALOp<0x1, MxType8d>;
def CASAL16 : MxCASALOp<0x2, MxType16d>;
def CASAL32 : MxCASALOp<0x3, MxType32d>;

foreach mode = ["ARI", "ARII", "ARID", "AL"] in {
foreach size = [8, 16, 32] in {
  def : Pat<(!cast<SDPatternOperator>("atomic_cmp_swap_i"#size) !cast<ComplexPattern>("MxCP_"#mode):$ptr,
                                                                !cast<MxRegOp>("MxDRD"#size):$cmp,
                                                                !cast<MxRegOp>("MxDRD"#size):$new),
            (!cast<MxInst>("CAS"#mode#size) !cast<MxRegOp>("MxDRD"#size):$cmp,
                                       !cast<MxRegOp>("MxDRD"#size):$new,
                                       !cast<MxMemOp>("Mx"#mode#size):$ptr)>;
} // size
} // addr mode
} // let Predicates = [AtLeastM68020]
