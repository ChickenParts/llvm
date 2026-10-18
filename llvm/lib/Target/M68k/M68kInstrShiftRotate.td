//===-- M68kInstrShiftRotate.td - Logical Instrs -----------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// This file describes the logical instructions in the M68k architecture.
/// Here is the current status of the file:
///
///  Machine:
///
///    SHL     [~]   ASR     [~]   LSR      [~]   SWAP     [ ]
///    ROL     [~]   ROR     [~]   ROXL     [ ]   ROXR     [ ]
///
///  Map:
///
///   [ ] - was not touched at all
///   [!] - requires extarnal stuff implemented
///   [~] - in progress but usable
///   [x] - done
///
//===----------------------------------------------------------------------===//

defvar MxROKind_R = true;
defvar MxROKind_I = false;

defvar MxRODI_R = false;
defvar MxRODI_L = true;

defvar MxROOP_AS  = 0b00;
defvar MxROOP_LS  = 0b01;
defvar MxROOP_ROX = 0b10;
defvar MxROOP_RO  = 0b11;

def MxShiftCountClass : AsmOperandClass {
  let Name = "MxShiftCount";
  let PredicateMethod = "isShiftCount";
  let RenderMethod = "addImmOperands";
  let ParserMethod = "parseImm";
  let SuperClasses = [MxImm];
}

def MxShiftCountImmediate : Operand<i8> {
  let OperandType = "OPERAND_IMMEDIATE";
  let PrintMethod = "printImmediate";
  let ParserMatchClass = MxShiftCountClass;
  let MCOperandPredicate = [{
    int64_t Imm;
    if (!MCOp.evaluateAsConstantImm(Imm))
      return false;
    return Imm >= 1 && Imm <= 8;
  }];
}

/// ------------+---------+---+------+---+------+---------
///  F  E  D  C | B  A  9 | 8 | 7  6 | 5 | 4  3 | 2  1  0
/// ------------+---------+---+------+---+------+---------
///  1  1  1  0 | REG/IMM | D | SIZE |R/I|  OP  |   REG
/// ------------+---------+---+------+---+------+---------
class MxSREncoding<bit kind, string src_opnd, string dst_opnd,
                   bit direction, bits<2> ro_op, MxEncSize size> {
  dag Value = (descend 0b1110,
    // REG/IMM
    // A zero count field is eight only in the immediate form. In the
    // register-count form, the same field selects D0.
    !if(kind,
      (operand "$"#src_opnd, 3),
      (operand "$"#src_opnd, 3, (decoder "DecodeShiftCount"))),
    direction, size.Value, kind, ro_op,
    // REG
    (operand "$"#dst_opnd, 3)
  );
}

// $reg <- $reg op $reg
class MxSR_DD<string MN, MxType TYPE, SDNode NODE, bit RODI, bits<2> ROOP>
    : MxInst<(outs TYPE.ROp:$dst), (ins TYPE.ROp:$src, TYPE.ROp:$opd),
             MN#"."#TYPE.Prefix#"\t$opd, $dst",
             [(set TYPE.VT:$dst, (NODE TYPE.VT:$src, TYPE.VT:$opd))]> {
  let Inst = MxSREncoding<MxROKind_R, "opd", "dst", RODI, ROOP,
                          !cast<MxEncSize>("MxEncSize"#TYPE.Size)>.Value;
}

// $reg <- $reg op $imm
class MxSR_DI<string MN, MxType TYPE, SDNode NODE, bit RODI, bits<2> ROOP>
    : MxInst<(outs TYPE.ROp:$dst),
             (ins TYPE.ROp:$src, !cast<Operand>("Mxi"#TYPE.Size#"imm"):$opd),
             MN#"."#TYPE.Prefix#"\t$opd, $dst",
             [(set TYPE.VT:$dst,
                   (NODE TYPE.VT:$src,
                         !cast<ImmLeaf>("Mximm"#TYPE.Size#"_1to8"):$opd))]> {
  let Inst = MxSREncoding<MxROKind_I, "opd", "dst", RODI, ROOP,
                          !cast<MxEncSize>("MxEncSize"#TYPE.Size)>.Value;
}

// ASL has a distinct operation field from LSL because it updates V when the
// sign bit changes during the shift. Keep it out of the generic SHL pattern
// while still accepting its immediate MC form.
class MxASL_DI<MxType TYPE>
    : MxInst<(outs TYPE.ROp:$dst),
             (ins MxShiftCountImmediate:$count, TYPE.ROp:$src),
             "asl."#TYPE.Prefix#"\t$count, $dst", []> {
  let Constraints = "$src = $dst";
  let Defs = [CCR];
  let Inst = MxSREncoding<MxROKind_I, "count", "dst", MxRODI_L,
                          MxROOP_AS,
                          !cast<MxEncSize>("MxEncSize"#TYPE.Size)>.Value;
}

// Register-count ASL has the same register ordering as the other shifts, but
// uses the arithmetic-shift operation field and must remain distinct from LSL.
class MxASL_DD<MxType TYPE>
    : MxInst<(outs TYPE.ROp:$dst), (ins TYPE.ROp:$src, TYPE.ROp:$opd),
             "asl."#TYPE.Prefix#"\t$opd, $dst", []> {
  let Constraints = "$src = $dst";
  let Defs = [CCR];
  let Inst = MxSREncoding<MxROKind_R, "opd", "dst", MxRODI_L,
                          MxROOP_AS,
                          !cast<MxEncSize>("MxEncSize"#TYPE.Size)>.Value;
}

multiclass MxSROp<string MN, SDNode NODE, bit RODI, bits<2> ROOP> {

  let Defs = [CCR] in {
  let Constraints = "$src = $dst" in {

  def NAME#"8dd"  : MxSR_DD<MN, MxType8d,  NODE, RODI, ROOP>;
  def NAME#"16dd" : MxSR_DD<MN, MxType16d, NODE, RODI, ROOP>;
  def NAME#"32dd" : MxSR_DD<MN, MxType32d, NODE, RODI, ROOP>;

  def NAME#"8di"  : MxSR_DI<MN, MxType8d,  NODE, RODI, ROOP>;
  def NAME#"16di" : MxSR_DI<MN, MxType16d, NODE, RODI, ROOP>;
  def NAME#"32di" : MxSR_DI<MN, MxType32d, NODE, RODI, ROOP>;

  } // $src = $dst
  } // Defs = [CCR]

} // MxBiArOp_RF

defm SHL : MxSROp<"lsl", shl, MxRODI_L, MxROOP_LS>;
defm LSR : MxSROp<"lsr", srl, MxRODI_R, MxROOP_LS>;
defm ASR : MxSROp<"asr", sra, MxRODI_R, MxROOP_AS>;

foreach SZ = [8, 16, 32] in
  def ASL#SZ#dd : MxASL_DD<!cast<MxType>("MxType"#SZ#"d")>;

foreach SZ = [8, 16, 32] in
  def ASL#SZ#di : MxASL_DI<!cast<MxType>("MxType"#SZ#"d")>;

defm ROL : MxSROp<"rol", rotl, MxRODI_L, MxROOP_RO>;
defm ROR : MxSROp<"ror", rotr, MxRODI_R, MxROOP_RO>;

class MxROX_DI<string MN, MxType TYPE, bit RODI>
    : MxInst<(outs TYPE.ROp:$dst),
             (ins MxShiftCountImmediate:$count, TYPE.ROp:$src),
             MN#"."#TYPE.Prefix#"\t$count, $dst", []> {
  let Constraints = "$src = $dst";
  let Defs = [CCR];
  let Uses = [CCR];
  let Inst = MxSREncoding<MxROKind_I, "count", "dst", RODI,
                          MxROOP_ROX,
                          !cast<MxEncSize>("MxEncSize"#TYPE.Size)>.Value;
}

foreach SZ = [8, 32] in {
  def ROXL#SZ#di : MxROX_DI<"roxl", !cast<MxType>("MxType"#SZ#"d"),
                              MxRODI_L>;
  def ROXR#SZ#di : MxROX_DI<"roxr", !cast<MxType>("MxType"#SZ#"d"),
                              MxRODI_R>;
}

// Memory ROXR always rotates one word by one bit. It consumes X and updates
// the condition codes, and is available throughout the M68000 family.
class MxROXR_Memory<MxOperand MEM, MxEncMemOp MEM_ENC>
    : MxInst<(outs), (ins MEM:$mem), "roxr.w\t$mem", []> {
  let Uses = [CCR];
  let Defs = [CCR];
  let mayLoad = 1;
  let mayStore = 1;
  let Inst = (ascend
    (descend 0b1110010011, MEM_ENC.EA),
    MEM_ENC.Supplement
  );
}

def ROXR16p : MxROXR_Memory<MxARID16, MxEncAddrMode_p<"mem">>;


/// ---------------------------------------+---------
///  F  E  D  C  B  A  9  8  7  6  5  4  3 | 2  1  0
/// ---------------------------------------+---------
///  0  1  0  0  1  0  0  0  0  1  0  0  0 |   REG
/// ---------------------------------------+---------

let isAsCheapAsAMove = 1, Defs = [CCR] in {
let Constraints = "$src = $dst" in {
def SWAP
      : MxInst<(outs MxDRD32:$dst), (ins MxDRD32:$src), "swap\t$src",
        []> {
    let Inst = (descend 0b0100, 0b1000, 0b0100, 0b0, (operand "$src", 3));
  }
} // Constraints
} // Defs = [CCR]

def : Pat<(rotl i32:$src, (i32 16)), (SWAP MxDRD32:$src)>;
def : Pat<(rotr i32:$src, (i32 16)), (SWAP MxDRD32:$src)>;

// bswap i32 (0x00112233 -> 0x33221100)
// lowers to: rol.w #8,dn -> swap dn -> rol.w #8,dn
// LLVM's intrinsic expansion of bswap uses a shifting/masking algorithm that
// strictly operates on the i32. But we can do much better by operating
// in-place on the 16-bit subregister and casting back to the 32-bit register.
def : Pat<(bswap i32:$src),
  (SUBREG_TO_REG (ROL16di (EXTRACT_SUBREG (SWAP (SUBREG_TO_REG (ROL16di
  (EXTRACT_SUBREG $src, MxSubRegIndex16Lo), 8), MxSubRegIndex16Lo)),
  MxSubRegIndex16Lo), 8), MxSubRegIndex16Lo)>;
