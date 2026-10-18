//===-- M68kInstrBits.td - Bit Manipulation Instrs ---------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// This file describes the bit manipulation instructions in the M68k
/// architecture. Here is the current status of the file:
///
///  Machine:
///
///    BCHG    [~]   BCLR    [~]   BSET     [~]   BTST     [~]
///
///  Map:
///
///   [ ] - was not touched at all
///   [!] - requires extarnal stuff implemented
///   [~] - in progress but usable
///   [x] - done
///
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
// BTST
//===----------------------------------------------------------------------===//

/// ------------+---------+---------+---------+---------
///  F  E  D  C | B  A  9 | 8  7  6 | 5  4  3 | 2  1  0
/// ------------+---------+---------+---------+---------
///  0  0  0  0 |   REG   | OP MODE |   MODE  |   REG
/// ------------+---------+---------+---------+---------
class MxBITEnc_R<bits<3> opmode, MxEncMemOp dst_enc, string bitno_name> {
  dag Value = (ascend
    (descend 0b0000,
      (operand "$"#bitno_name, 3),
      opmode, dst_enc.EA
    ),
    dst_enc.Supplement
  );
}

/// ---------------------+---------+---------+---------
///  F  E  D  C  B  A  9 | 8  7  6 | 5  4  3 | 2  1  0
/// ---------------------+---------+---------+---------
///  0  0  0  0  1  0  0 | OP MODE |   MODE  |   REG
/// ---------------------+--+------+---------+---------
///  0  0  0  0  0  0  0  0 |        BIT NUMBER
/// ------------------------+--------------------------
class MxBITEnc_I<bits<3> opmode, MxEncMemOp dst_enc, string bitno_name> {
  dag Value = (ascend
    (descend 0b0000100, opmode, dst_enc.EA),
    (descend 0b00000000, (operand "$"#bitno_name, 8)),
    dst_enc.Supplement
  );
}

let Defs = [CCR] in {
class MxBIT_RR<string MN, bits<3> OPMODE, MxType TYPE>
    : MxInst<(outs), (ins TYPE.ROp:$dst, TYPE.ROp:$bitno),
             MN#"\t$bitno, $dst"> {
  let Inst = MxBITEnc_R<OPMODE, MxEncAddrMode_r<"dst">, "bitno">.Value;
}

class MxBIT_RI<string MN, bits<3> OPMODE, MxType TYPE>
    : MxInst<(outs), (ins TYPE.ROp:$dst, TYPE.IOp:$bitno),
             MN#"\t$bitno, $dst"> {
  let Inst = MxBITEnc_I<OPMODE, MxEncAddrMode_r<"dst">, "bitno">.Value;
}

class MxBIT_MR<string MN, bits<3> OPMODE, MxType TYPE,
                MxOperand MEMOpd, MxEncMemOp DST_ENC>
    : MxInst<(outs), (ins MEMOpd:$dst, TYPE.ROp:$bitno),
             MN#"\t$bitno, $dst"> {
  let Inst = MxBITEnc_R<OPMODE, DST_ENC, "bitno">.Value;
}

class MxBIT_MI<string MN, bits<3> OPMODE, MxType TYPE,
                MxOperand MEMOpd, MxEncMemOp DST_ENC>
    : MxInst<(outs), (ins MEMOpd:$dst, TYPE.IOp:$bitno),
             MN#"\t$bitno, $dst"> {
  let Inst = MxBITEnc_I<OPMODE, DST_ENC, "bitno">.Value;
}
} // Defs = [CCR]

def BTST8qd : MxBIT_MR<"btst", 0b100, MxType8d, MxType8.QOp,
                        MxEncAddrMode_q<"dst">>;
def BTST8kd : MxBIT_MR<"btst", 0b100, MxType8d, MxType8.KOp,
                        MxEncAddrMode_k<"dst">>;
def BTST8qi : MxBIT_MI<"btst", 0b000, MxType8d, MxType8.QOp,
                        MxEncAddrMode_q<"dst">>;
def BTST8ki : MxBIT_MI<"btst", 0b000, MxType8d, MxType8.KOp,
                        MxEncAddrMode_k<"dst">>;

multiclass MxBIT<string MN, bits<3> OP, bits<3> OPI> {
  // Register Bit manipulation limited to 32 bits only
  def NAME#32dd : MxBIT_RR<MN, OP, MxType32d>;
  def NAME#32di : MxBIT_RI<MN, OPI, MxType32d>;

  // Memory Bit manipulation limited to 8 bits only
  def NAME#8jd : MxBIT_MR<MN, OP, MxType8d,
                          MxType8.JOp, MxEncAddrMode_j<"dst">>;
  def NAME#8od : MxBIT_MR<MN, OP, MxType8d,
                          MxType8.OOp, MxEncAddrMode_o<"dst">>;
  def NAME#8ed : MxBIT_MR<MN, OP, MxType8d,
                          MxType8.EOp, MxEncAddrMode_e<"dst">>;
  def NAME#8pd : MxBIT_MR<MN, OP, MxType8d,
                          MxType8.POp, MxEncAddrMode_p<"dst">>;
  def NAME#8fd : MxBIT_MR<MN, OP, MxType8d,
                          MxType8.FOp, MxEncAddrMode_f<"dst">>;

  def NAME#8ji : MxBIT_MI<MN, OPI, MxType8d,
                          MxType8.JOp, MxEncAddrMode_j<"dst">>;
  def NAME#8oi : MxBIT_MI<MN, OPI, MxType8d,
                          MxType8.OOp, MxEncAddrMode_o<"dst">>;
  def NAME#8ei : MxBIT_MI<MN, OPI, MxType8d,
                          MxType8.EOp, MxEncAddrMode_e<"dst">>;
  def NAME#8pi : MxBIT_MI<MN, OPI, MxType8d,
                          MxType8.POp, MxEncAddrMode_p<"dst">>;
  def NAME#8fi : MxBIT_MI<MN, OPI, MxType8d,
                          MxType8.FOp, MxEncAddrMode_f<"dst">>;
}

defm BCHG : MxBIT<"bchg", 0b101, 0b001>;
defm BCLR : MxBIT<"bclr", 0b110, 0b010>;
defm BSET : MxBIT<"bset", 0b111, 0b011>;
defm BTST : MxBIT<"btst", 0b100, 0b000>;

// Address-register indirect bit-field forms use a six-bit effective address.
class MxEncBFMem<string BFOpd> : MxEncMemOp {
  let EA = (descend 0b010, (operand "$"#BFOpd#".base", 3));
}

class MxEncBFMixedMem<string BFOpd> : MxEncMemOp {
  let EA = (descend 0b010, (operand "$"#BFOpd#".base", 3));
}

class MxEncBFStaticIndirectMem<string BFOpd> : MxEncMemOp {
  let EA = (descend 0b010, (operand "$"#BFOpd#".reg", 3));
}

class MxBFINS<MxBitfieldMemOperand BFMemOpd, MxEncMemOp EA_ENC>
    : MxInst<(outs),
             (ins MxType32d.ROp:$src, BFMemOpd:$bf),
             "bfins\t$src, $bf", []>,
      Requires<[AtLeastM68020]> {
  let Uses = [CCR];
  let Defs = [CCR];
  let mayLoad = 1;
  let mayStore = 1;
  let Inst = (ascend
    (descend 0b1110111111, EA_ENC.EA),
    (descend 0b0, (operand "$src", 3), 0b1, 0b00,
             (operand "$bf.offset", 3), 0b1, 0b00,
             (operand "$bf.width", 3)),
    EA_ENC.Supplement
  );
}

class MxBFEXTU<MxBitfieldMemOperand BFMemOpd, MxEncMemOp EA_ENC>
    : MxInst<(outs MxType32d.ROp:$dst),
             (ins BFMemOpd:$bf),
             "bfextu\t$bf, $dst", []>,
      Requires<[AtLeastM68020]> {
  let Uses = [CCR];
  let Defs = [CCR];
  let mayLoad = 1;
  let Inst = (ascend
    (descend 0b1110100111, EA_ENC.EA),
    (descend 0b0, (operand "$dst", 3), 0b1, 0b00,
             (operand "$bf.offset", 3), 0b1, 0b00,
             (operand "$bf.width", 3)),
    EA_ENC.Supplement
  );
}

class MxBFMemModify<string MN, bits<10> OPCODE,
                    MxBitfieldMixedMemOperand BFMemOpd,
                    MxEncMemOp EA_ENC>
    : MxInst<(outs), (ins BFMemOpd:$bf), MN#"\t$bf", []>,
      Requires<[AtLeastM68020]> {
  let Uses = [CCR];
  let Defs = [CCR];
  let mayLoad = 1;
  let mayStore = 1;
  let Inst = (ascend
    (descend OPCODE, EA_ENC.EA),
    (descend 0b0, 0b000, 0b1, 0b00, (operand "$bf.offset", 3),
             0b0, (operand "$bf.width", 5)),
    EA_ENC.Supplement
  );
}

// The static memory form stores a five-bit offset and width directly in the
// extension word. A zero width field represents 32.
class MxBFEXTStatic<string MN, bits<10> OPCODE,
                    MxBitfieldStaticMemOperand BFMemOpd,
                    MxEncMemOp EA_ENC>
    : MxInst<(outs MxType32d.ROp:$dst),
             (ins BFMemOpd:$bf),
             MN#"\t$bf, $dst", []>,
      Requires<[AtLeastM68020]> {
  let Uses = [CCR];
  let Defs = [CCR];
  let mayLoad = 1;
  let Inst = (ascend
    (descend OPCODE, EA_ENC.EA),
    (descend 0b0, (operand "$dst", 3), 0b0,
             (operand "$bf.offset", 5), 0b0,
             (operand "$bf.width", 5)),
    EA_ENC.Supplement
  );
}

class MxBFEXTUStaticIndirect<
    MxBitfieldStaticIndirectMemOperand BFMemOpd, MxEncMemOp EA_ENC>
    : MxInst<(outs MxType32d.ROp:$dst),
             (ins BFMemOpd:$bf),
             "bfextu\t$bf, $dst", []>,
      Requires<[AtLeastM68020]> {
  let Uses = [CCR];
  let Defs = [CCR];
  let mayLoad = 1;
  let Inst = (ascend
    (descend 0b1110100111, EA_ENC.EA),
    (descend 0b0, (operand "$dst", 3), 0b0,
             (operand "$bf.offset", 5), 0b0,
             (operand "$bf.width", 5)),
    EA_ENC.Supplement
  );
}

class MxBFEXTUMixedReg<MxBitfieldMixedRegOperand BFRegOpd>
    : MxInst<(outs MxType32d.ROp:$dst),
             (ins BFRegOpd:$bf),
             "bfextu\t$bf, $dst", []>,
      Requires<[AtLeastM68020]> {
  let Uses = [CCR];
  let Defs = [CCR];
  let mayLoad = 1;
  let Inst = (ascend
    (descend 0b1110100111, 0b000, (operand "$bf.reg", 3)),
    (descend 0b0, (operand "$dst", 3), 0b1, 0b00,
             (operand "$bf.offset", 3), 0b0,
             (operand "$bf.width", 5))
  );
}

class MxBFStaticMemModify<string MN, bits<10> OPCODE,
                          MxBitfieldStaticMemOperand BFMemOpd,
                          MxEncMemOp EA_ENC>
    : MxInst<(outs), (ins BFMemOpd:$bf), MN#"\t$bf", []>,
      Requires<[AtLeastM68020]> {
  let Uses = [CCR];
  let Defs = [CCR];
  let mayLoad = 1;
  let mayStore = 1;
  let Inst = (ascend
    (descend OPCODE, EA_ENC.EA),
    (descend 0b0, 0b000, 0b0, (operand "$bf.offset", 5), 0b0,
             (operand "$bf.width", 5)),
    EA_ENC.Supplement
  );
}

class MxBFINSStatic<MxBitfieldStaticMemOperand BFMemOpd,
                    MxEncMemOp EA_ENC>
    : MxInst<(outs),
             (ins MxType32d.ROp:$src, BFMemOpd:$bf),
             "bfins\t$src, $bf", []>,
      Requires<[AtLeastM68020]> {
  let Uses = [CCR];
  let Defs = [CCR];
  let mayLoad = 1;
  let mayStore = 1;
  let Inst = (ascend
    (descend 0b1110111111, EA_ENC.EA),
    (descend 0b0, (operand "$src", 3), 0b0,
             (operand "$bf.offset", 5), 0b0,
             (operand "$bf.width", 5)),
    EA_ENC.Supplement
  );
}

class MxBFINSStaticReg<MxBitfieldStaticRegOperand BFRegOpd>
    : MxInst<(outs),
             (ins MxType32d.ROp:$src, BFRegOpd:$bf),
             "bfins\t$src, $bf", []>,
      Requires<[AtLeastM68020]> {
  let Uses = [CCR];
  let Defs = [CCR];
  let mayLoad = 1;
  let mayStore = 1;
  let Inst = (ascend
    (descend 0b1110111111, 0b000, (operand "$bf.reg", 3)),
    (descend 0b0, (operand "$src", 3), 0b0,
             (operand "$bf.offset", 5), 0b0,
             (operand "$bf.width", 5))
  );
}

def BFINS32jdd : MxBFINS<MxBitfieldMem, MxEncBFMem<"bf">>;
def BFEXTU32jdd : MxBFEXTU<MxBitfieldMem, MxEncBFMem<"bf">>;
def BFCLR32j : MxBFMemModify<"bfclr", 0b1110110011,
                              MxBitfieldMixedMem, MxEncBFMixedMem<"bf">>;
def BFSET32j : MxBFMemModify<"bfset", 0b1110111011,
                              MxBitfieldMixedMem, MxEncBFMixedMem<"bf">>;
def BFEXTU32p : MxBFEXTStatic<"bfextu", 0b1110100111,
                               MxBitfieldStaticMem,
                               MxEncAddrMode_p<"bf">>;
def BFEXTU32StaticIndirect : MxBFEXTUStaticIndirect<
    MxBitfieldStaticIndirectMem, MxEncBFStaticIndirectMem<"bf">>;
def BFEXTU32MixedReg : MxBFEXTUMixedReg<MxBitfieldMixedReg>;
def BFEXTS32p : MxBFEXTStatic<"bfexts", 0b1110101111,
                               MxBitfieldStaticMem,
                               MxEncAddrMode_p<"bf">>;
def BFINS32pStatic : MxBFINSStatic<MxBitfieldStaticMem,
                                    MxEncAddrMode_p<"bf">>;
def BFCLR32pStatic : MxBFStaticMemModify<"bfclr", 0b1110110011,
                                          MxBitfieldStaticMem,
                                          MxEncAddrMode_p<"bf">>;
def BFFFO32pStatic : MxBFEXTStatic<"bfffo", 0b1110110111,
                                    MxBitfieldStaticMem,
                                    MxEncAddrMode_p<"bf">>;
def BFINS32StaticReg : MxBFINSStaticReg<MxBitfieldStaticReg>;

class MxBFFFOStaticAbs<MxBitfieldAbsMemOperand BFMemOpd,
                       MxEncMemOp EA_ENC>
    : MxInst<(outs MxType32d.ROp:$dst),
             (ins BFMemOpd:$bf),
             "bfffo\t$bf, $dst", []>,
      Requires<[AtLeastM68020]> {
  let Uses = [CCR];
  let Defs = [CCR];
  let mayLoad = 1;
  let Inst = (ascend
    (descend 0b1110110111, EA_ENC.EA),
    (descend 0b0, (operand "$dst", 3), 0b0,
             (operand "$bf.offset", 5), 0b0,
             (operand "$bf.width", 5)),
    EA_ENC.Supplement
  );
}

def BFFFO32Abs : MxBFFFOStaticAbs<MxBitfieldAbsMem,
                                  MxEncAddrMode_abs<"bf.addr", true>>;

// Static selectors applied directly to Dn use mode 000 in the first word and
// store offset and width in the ordinary static bit-field extension layout.
class MxBFStaticRegOut<string MN, bits<10> OPCODE,
                       MxBitfieldStaticRegOperand BFRegOpd>
    : MxInst<(outs MxType32d.ROp:$dst),
             (ins BFRegOpd:$bf),
             MN#"\t$bf, $dst", []>,
      Requires<[AtLeastM68020]> {
  let Uses = [CCR];
  let Defs = [CCR];
  let Inst = (ascend
    (descend OPCODE, 0b000, (operand "$bf.reg", 3)),
    (descend 0b0, (operand "$dst", 3), 0b0,
             (operand "$bf.offset", 5), 0b0,
             (operand "$bf.width", 5))
  );
}

def BFEXTU32StaticReg : MxBFStaticRegOut<"bfextu", 0b1110100111,
                                          MxBitfieldStaticReg>;
def BFEXTS32StaticReg : MxBFStaticRegOut<"bfexts", 0b1110101111,
                                          MxBitfieldStaticReg>;
def BFFFO32StaticReg : MxBFStaticRegOut<"bfffo", 0b1110110111,
                                         MxBitfieldStaticReg>;

// Codegen patterns

multiclass MxBITPatR<MxInst INSTd, MxInst INSTi, SDNode NODE> {
def : Pat<(NODE MxType32d.VT:$dst, MxType32d.VT:$bitno),
          (INSTd MxType32d.ROp:$dst, MxType32d.ROp:$bitno)>;
def : Pat<(NODE MxType32d.VT:$dst, MxType32d.IPat:$bitno),
          (INSTi MxType32d.ROp:$dst, imm:$bitno)>;
}

defm : MxBITPatR<BTST32dd, BTST32di, MxBtst>;

multiclass MxBITPatM<MxInst INSTd, MxInst INSTi, SDNode NODE, MxType TYPE,
                     MxOperand MEMOpd, ComplexPattern MEMPat> {
def : Pat<(NODE (TYPE.Load MEMPat:$dst), TYPE.VT:$bitno),
          (INSTd MEMOpd:$dst, TYPE.ROp:$bitno)>;
def : Pat<(NODE (TYPE.Load MEMPat:$dst), TYPE.IPat:$bitno),
          (INSTi MEMOpd:$dst, imm:$bitno)>;
}

defm : MxBITPatM<BTST8qd, BTST8qi, MxBtst,
                 MxType8d, MxType8.QOp, MxType8.QPat>;
defm : MxBITPatM<BTST8kd, BTST8ki, MxBtst,
                 MxType8d, MxType8.KOp, MxType8.KPat>;
defm : MxBITPatM<BTST8jd, BTST8ji, MxBtst,
                 MxType8d, MxType8.JOp, MxType8.JPat>;
defm : MxBITPatM<BTST8od, BTST8oi, MxBtst,
                 MxType8d, MxType8.OOp, MxType8.OPat>;
defm : MxBITPatM<BTST8ed, BTST8ei, MxBtst,
                 MxType8d, MxType8.EOp, MxType8.EPat>;
defm : MxBITPatM<BTST8pd, BTST8pi, MxBtst,
                 MxType8d, MxType8.POp, MxType8.PPat>;
defm : MxBITPatM<BTST8fd, BTST8fi, MxBtst,
                 MxType8d, MxType8.FOp, MxType8.FPat>;
