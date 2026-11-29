//===-- M68kInstrData.td - M68k Data Movement Instructions -*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// This file describes the Motorola 680x0 data movement instructions which are
/// the basic means of transferring and storing addresses and data. Here is the
/// current status of the file:
///
///  Machine:
///
///     EXG   [ ]     FMOVE [ ]     FSMOVE [ ]     FDMOVE [ ]     FMOVEM [ ]
///     LEA   [~]     PEA   [~]     MOVE   [~]     MOVE16 [ ]     MOVEA  [ ]
///     MOVEM [ ]     MOVEP [ ]     MOVEQ  [ ]     LINK   [~]     UNLK   [~]
///
///  Pseudo:
///
///     MOVI  [x]     MOVSX [x]     MOVZX [x]     MOVX   [x]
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
// EXG
//===----------------------------------------------------------------------===//

/// Exchange the contents of two data registers, two address registers, or a
/// data register and an address register. EXG leaves the condition codes
/// unchanged and is available on every supported M68k CPU.
class MxEXG<MxOperand REG1, MxOperand REG2, bits<5> MODE>
    : MxInst<(outs REG1:$dst1, REG2:$dst2),
             (ins REG1:$src1, REG2:$src2), "exg\t$src1, $src2", []> {
  let Constraints = "$dst1 = $src1, $dst2 = $src2";
  let Inst = (descend 0b1100, (operand "$src1", 3), 0b1, MODE,
                          (operand "$src2", 3));
}

def EXGdd : MxEXG<MxDRD32, MxDRD32, 0b01000>;
def EXGaa : MxEXG<MxARD32, MxARD32, 0b01001>;
def EXGda : MxEXG<MxDRD32, MxARD32, 0b10001>;

//===----------------------------------------------------------------------===//
// MOVE
//===----------------------------------------------------------------------===//

/// -----------------------------------------------------
///  F  E | D  C | B  A  9 | 8  7  6 | 5  4  3 | 2  1  0
/// -----------------------------------------------------
///       |      |    DESTINATION    |       SOURCE
///  0  0 | SIZE |   REG   |   MODE  |   MODE  |   REG
/// -----------------------------------------------------
///
/// NOTE Move requires EA X version for direct register destination(0)

// MOVE has a different size encoding.
class MxMoveSize<bits<2> value> {
  bits<2> Value = value;
}
def MxMoveSize8  : MxMoveSize<0b01>;
def MxMoveSize16 : MxMoveSize<0b11>;
def MxMoveSize32 : MxMoveSize<0b10>;

class MxMoveEncoding<MxMoveSize size, MxEncMemOp dst_enc, MxEncMemOp src_enc> {
  dag Value = (ascend
    (descend 0b00, size.Value,
             !cond(
               !eq(!getdagop(dst_enc.EA), descend): !setdagop(dst_enc.EA, ascend),
               !eq(!getdagop(dst_enc.EA), ascend): !setdagop(dst_enc.EA, descend)),
             src_enc.EA),
    // Source extension
    src_enc.Supplement,
    // Destination extension
    dst_enc.Supplement
  );
}

// Special encoding for Xn
class MxMoveEncAddrMode_r<string reg_opnd> : MxEncMemOp {
  let EA = (descend (descend 0b00, (slice "$"#reg_opnd, 3, 3)),
                    (operand "$"#reg_opnd, 3));
}

// TODO: Generalize and adopt this utility in other .td files as well.
multiclass MxMoveOperandEncodings<string opnd_name> {
  // Dn
  def MxMove#NAME#OpEnc_d : MxEncAddrMode_d<opnd_name>;
  // An
  def MxMove#NAME#OpEnc_a : MxEncAddrMode_a<opnd_name>;
  // Xn
  def MxMove#NAME#OpEnc_r : MxMoveEncAddrMode_r<opnd_name>;
  // (An)+
  def MxMove#NAME#OpEnc_o : MxEncAddrMode_o<opnd_name>;
  // -(An)
  def MxMove#NAME#OpEnc_e : MxEncAddrMode_e<opnd_name>;
  // (i,PC,Xn)
  def MxMove#NAME#OpEnc_k : MxEncAddrMode_k<opnd_name>;
  // (bd,PC,Xn.L*SCALE)
  def MxMove#NAME#OpEnc_l : MxEncAddrMode_l<opnd_name>;
  // (bd,PC,Xn.W*SCALE)
  def MxMove#NAME#OpEnc_L : MxEncAddrMode_L<opnd_name>;
  // (i,PC)
  def MxMove#NAME#OpEnc_q : MxEncAddrMode_q<opnd_name>;
  // (i,An,Xn)
  def MxMove#NAME#OpEnc_f : MxEncAddrMode_f<opnd_name>;
  // (i,An)
  def MxMove#NAME#OpEnc_p : MxEncAddrMode_p<opnd_name>;
  // (ABS).L
  def MxMove#NAME#OpEnc_b : MxEncAddrMode_abs<opnd_name, /*W/L=*/true>;
  // (An)
  def MxMove#NAME#OpEnc_j : MxEncAddrMode_j<opnd_name>;
}

defm Src : MxMoveOperandEncodings<"src">;
defm Dst : MxMoveOperandEncodings<"dst">;

// Sun indexed-PC forms with explicit base-displacement widths are assembled
// through the regular MOVE source field.
def MxMoveSrcOpEnc_lbdw : MxEncAddrMode_lbdw<"src">;
def MxMoveSrcOpEnc_Lbdw : MxEncAddrMode_Lbdw<"src">;
def MxMoveSrcOpEnc_lbdl : MxEncAddrMode_lbdl<"src">;
def MxMoveSrcOpEnc_Lbdl : MxEncAddrMode_Lbdl<"src">;

defvar MxMoveSrcAMs = ["o", "e", "k", "q", "f", "p", "b", "j"];
defvar MxMoveDstAMs = ["o", "e", "f", "p", "b", "j"];

let Defs = [CCR] in
class MxMove<string size, dag outs, dag ins, list<dag> pattern, MxMoveEncoding enc>
    : MxInst<outs, ins, "move."#size#"\t$src, $dst", pattern> {
  let Inst = enc.Value;
}

// R <- R
class MxMove_RR<MxType TYPE, string DST_REG, string SRC_REG,
                MxMoveEncoding ENC,
                MxOpBundle DST = !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#DST_REG),
                MxOpBundle SRC = !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#SRC_REG)>
    : MxMove<TYPE.Prefix,
             (outs DST.Op:$dst), (ins SRC.Op:$src),
             [(null_frag)], ENC>;

foreach DST_REG = ["r", "a"] in {
  foreach SRC_REG = ["r", "a"] in
  foreach TYPE = [MxType16, MxType32] in
  def MOV # TYPE.Size # DST_REG # SRC_REG # TYPE.Postfix
      : MxMove_RR<TYPE, DST_REG, SRC_REG,
                  MxMoveEncoding<!cast<MxMoveSize>("MxMoveSize"#TYPE.Size),
                                 !cast<MxEncMemOp>("MxMoveDstOpEnc_"#DST_REG),
                                 !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#SRC_REG)>>;
} // foreach DST_REG
foreach TYPE = [MxType8, MxType16, MxType32] in
def MOV # TYPE.Size # dd # TYPE.Postfix
    : MxMove_RR<TYPE, "d", "d",
                MxMoveEncoding<!cast<MxMoveSize>("MxMoveSize"#TYPE.Size),
                               MxMoveDstOpEnc_d, MxMoveSrcOpEnc_d>>;

// M <- R
let mayStore = 1 in {
class MxMove_MR<MxType TYPE, MxOpBundle DST, string SRC_REG, MxMoveEncoding ENC,
                MxOpBundle SRC = !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#SRC_REG)>
    : MxMove<TYPE.Prefix, (outs), (ins DST.Op:$dst, SRC.Op:$src),
             [(store TYPE.VT:$src, DST.Pat:$dst)], ENC>;

class MxMove_MI<MxType TYPE, MxOpBundle DST, MxMoveEncoding ENC,
                MxImmOpBundle SRC = !cast<MxImmOpBundle>("MxOp"#TYPE.Size#"AddrMode_i")>
    : MxMove<TYPE.Prefix, (outs), (ins DST.Op:$dst, SRC.Op:$src),
             [(store SRC.ImmPat:$src, DST.Pat:$dst)], ENC>;
} // let mayStore = 1

foreach REG = ["r", "a", "d"] in
foreach AM = MxMoveDstAMs in {
  foreach TYPE = !if(!eq(REG, "d"), [MxType8, MxType16, MxType32], [MxType16, MxType32]) in
  def MOV # TYPE.Size # AM # REG # TYPE.Postfix
      : MxMove_MR<TYPE, !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#AM), REG,
                  MxMoveEncoding<!cast<MxMoveSize>("MxMoveSize"#TYPE.Size),
                                 !cast<MxEncMemOp>("MxMoveDstOpEnc_"#AM),
                                 !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#REG)>>;
} // foreach AM

foreach AM = MxMoveDstAMs in {
  foreach TYPE = [MxType8, MxType16, MxType32] in
  def MOV # TYPE.Size # AM # i # TYPE.Postfix
      : MxMove_MI<TYPE, !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#AM),
                  MxMoveEncoding<!cast<MxMoveSize>("MxMoveSize"#TYPE.Size),
                                 !cast<MxEncMemOp>("MxMoveDstOpEnc_"#AM),
                                 MxEncAddrMode_i<"src", TYPE.Size>>>;
} // foreach AM

// R <- I
// No pattern, as all immediate -> register moves are matched to the MOVI pseudo
class MxMove_RI<MxType TYPE, string DST_REG, MxMoveEncoding ENC,
                MxImmOpBundle SRC = !cast<MxImmOpBundle>("MxOp"#TYPE.Size#"AddrMode_i"),
                MxOpBundle DST = !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#DST_REG)>
    : MxMove<TYPE.Prefix, (outs DST.Op:$dst), (ins SRC.Op:$src),
              [(null_frag)], ENC>;

foreach REG = ["r", "a", "d"] in {
  foreach TYPE = !if(!eq(REG, "d"), [MxType8, MxType16, MxType32], [MxType16, MxType32]) in
  def MOV # TYPE.Size # REG # i # TYPE.Postfix
      : MxMove_RI<TYPE, REG,
                  MxMoveEncoding<!cast<MxMoveSize>("MxMoveSize"#TYPE.Size),
                                 !cast<MxEncMemOp>("MxMoveDstOpEnc_"#REG),
                                 MxEncAddrMode_i<"src", TYPE.Size>>>;
} // foreach REG

// R <- M
let mayLoad = 1 in
class MxMove_RM<MxType TYPE, string DST_REG, MxOpBundle SRC, MxEncMemOp SRC_ENC,
                MxMoveSize SIZE_ENC = !cast<MxMoveSize>("MxMoveSize"#TYPE.Size),
                MxOpBundle DST = !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#DST_REG),
                MxEncMemOp DST_ENC = !cast<MxEncMemOp>("MxMoveDstOpEnc_"#DST_REG)>
    : MxMove<TYPE.Prefix, (outs DST.Op:$dst), (ins SRC.Op:$src),
             [(set TYPE.VT:$dst, (TYPE.Load SRC.Pat:$src))],
             MxMoveEncoding<SIZE_ENC, DST_ENC, SRC_ENC>>;

foreach REG = ["r", "a", "d"] in
foreach AM = MxMoveSrcAMs in {
  foreach TYPE = !if(!eq(REG, "d"), [MxType8, MxType16, MxType32], [MxType16, MxType32]) in
  def MOV # TYPE.Size # REG # AM # TYPE.Postfix
      : MxMove_RM<TYPE, REG, !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#AM),
                  !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#AM)>;
} // foreach AM

// A full-format PC source is needed for GNU's default-width @GOT on 68020+.
// Keep these records in MC; existing instruction selection is unchanged.
foreach REG = ["r", "a", "d"] in
foreach TYPE = !if(!eq(REG, "d"), [MxType8, MxType16, MxType32], [MxType16, MxType32]) in {
  def MOV#TYPE.Size#REG#PCFull
      : MxMove_RM<TYPE, REG, !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_GNUGOTPC"),
                  MxMoveSrcOpEnc_L> {
    let Pattern = [];
    let isAsmParserOnly = 1;
  }
}

// Explicit Sun indexed-PC base-width records are needed because :w and :l
// select a physical extension width and absolute fixup semantics. The long
// records are assembler-only aliases of existing canonical full-long forms.
multiclass MxMoveSunPCIBDReg<MxType TYPE, string REG> {
  def NAME#PCIBD32W
      : MxMove_RM<TYPE, REG,
                  !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_PCIBD32W"),
                  MxMoveSrcOpEnc_lbdw> {
    let Pattern = [];
  }
  def NAME#PCIBD16W
      : MxMove_RM<TYPE, REG,
                  !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_PCIBD16W"),
                  MxMoveSrcOpEnc_Lbdw> {
    let Pattern = [];
  }
  def NAME#PCIBD32L
      : MxMove_RM<TYPE, REG,
                  !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_PCIBD32L"),
                  MxMoveSrcOpEnc_lbdl> {
    let Pattern = [];
    let isAsmParserOnly = 1;
  }
  def NAME#PCIBD16L
      : MxMove_RM<TYPE, REG,
                  !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_PCIBD16L"),
                  MxMoveSrcOpEnc_Lbdl> {
    let Pattern = [];
    let isAsmParserOnly = 1;
  }
}

foreach REG = ["r", "a", "d"] in
foreach TYPE = !if(!eq(REG, "d"), [MxType8, MxType16, MxType32],
                                  [MxType16, MxType32]) in
defm MOV#TYPE.Size#REG : MxMoveSunPCIBDReg<TYPE, REG>;

// Tail call version
let Pattern = [(null_frag)] in {
  foreach REG = ["r", "a"] in
  foreach AM = MxMoveSrcAMs in {
    foreach TYPE = [MxType16, MxType32] in
    def MOV # TYPE.Size # REG # AM # _TC
        : MxMove_RM<TYPE, REG, !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#AM),
                    !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#AM)> {
      let isCodeGenOnly = true;
    }
  } // foreach AM
} // let Pattern

let mayLoad = 1, mayStore = 1 in
class MxMove_MM<MxType TYPE, MxOpBundle DST, MxOpBundle SRC,
                MxEncMemOp DST_ENC, MxEncMemOp SRC_ENC>
    : MxMove<TYPE.Prefix, (outs), (ins DST.Op:$dst, SRC.Op:$src),
             [(store (TYPE.Load SRC.Pat:$src), DST.Pat:$dst)],
             MxMoveEncoding<!cast<MxMoveSize>("MxMoveSize"#TYPE.Size),
                            DST_ENC, SRC_ENC>>;

// Use a store-load patfrag that can reject unsafe load chains (e.g. callseq).
let mayLoad = 1, mayStore = 1 in
class MxMove_MM_Safe<MxType TYPE, PatFrag StoreLoad,
                     MxOpBundle DST, MxOpBundle SRC,
                     MxEncMemOp DST_ENC, MxEncMemOp SRC_ENC>
    : MxMove<TYPE.Prefix, (outs), (ins DST.Op:$dst, SRC.Op:$src),
             [(StoreLoad DST.Pat:$dst, SRC.Pat:$src)],
             MxMoveEncoding<!cast<MxMoveSize>("MxMoveSize"#TYPE.Size),
                            DST_ENC, SRC_ENC>>;

multiclass MxMoveSunPCIBDMemory<MxType TYPE, string DST_AM> {
    def NAME#PCIBD32W
        : MxMove_MM_Safe<TYPE,
                         !cast<PatFrag>("Mxstoreloadi"#TYPE.Size#"_safe"),
                         !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#DST_AM),
                         !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_PCIBD32W"),
                         !cast<MxEncMemOp>("MxMoveDstOpEnc_"#DST_AM),
                         MxMoveSrcOpEnc_lbdw> {
      let Pattern = [];
    }
    def NAME#PCIBD16W
        : MxMove_MM_Safe<TYPE,
                         !cast<PatFrag>("Mxstoreloadi"#TYPE.Size#"_safe"),
                         !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#DST_AM),
                         !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_PCIBD16W"),
                         !cast<MxEncMemOp>("MxMoveDstOpEnc_"#DST_AM),
                         MxMoveSrcOpEnc_Lbdw> {
      let Pattern = [];
    }
    def NAME#PCIBD32L
        : MxMove_MM_Safe<TYPE,
                         !cast<PatFrag>("Mxstoreloadi"#TYPE.Size#"_safe"),
                         !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#DST_AM),
                         !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_PCIBD32L"),
                         !cast<MxEncMemOp>("MxMoveDstOpEnc_"#DST_AM),
                         MxMoveSrcOpEnc_lbdl> {
      let Pattern = [];
      let isAsmParserOnly = 1;
    }
    def NAME#PCIBD16L
        : MxMove_MM_Safe<TYPE,
                         !cast<PatFrag>("Mxstoreloadi"#TYPE.Size#"_safe"),
                         !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#DST_AM),
                         !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_PCIBD16L"),
                         !cast<MxEncMemOp>("MxMoveDstOpEnc_"#DST_AM),
                         MxMoveSrcOpEnc_Lbdl> {
      let Pattern = [];
      let isAsmParserOnly = 1;
    }
}

foreach DST_AM = MxMoveDstAMs in {
  defm MOV8#DST_AM : MxMoveSunPCIBDMemory<MxType8, DST_AM>;
  defm MOV16#DST_AM : MxMoveSunPCIBDMemory<MxType16, DST_AM>;
  defm MOV32#DST_AM : MxMoveSunPCIBDMemory<MxType32, DST_AM>;
}

foreach DST_AM = MxMoveDstAMs in
foreach SRC_AM = MxMoveSrcAMs in {
  def MOV8 # DST_AM # SRC_AM # !cast<MxType>("MxType8").Postfix
      : MxMove_MM_Safe<MxType8, Mxstoreloadi8_safe,
                       !cast<MxOpBundle>("MxOp8AddrMode_"#DST_AM),
                       !cast<MxOpBundle>("MxOp8AddrMode_"#SRC_AM),
                       !cast<MxEncMemOp>("MxMoveDstOpEnc_"#DST_AM),
                       !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#SRC_AM)>;

  def MOV16 # DST_AM # SRC_AM # !cast<MxType>("MxType16").Postfix
      : MxMove_MM_Safe<MxType16, Mxstoreloadi16_safe,
                       !cast<MxOpBundle>("MxOp16AddrMode_"#DST_AM),
                       !cast<MxOpBundle>("MxOp16AddrMode_"#SRC_AM),
                       !cast<MxEncMemOp>("MxMoveDstOpEnc_"#DST_AM),
                       !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#SRC_AM)>;

  def MOV32 # DST_AM # SRC_AM # !cast<MxType>("MxType32").Postfix
      : MxMove_MM_Safe<MxType32, Mxstoreloadi32_safe,
                       !cast<MxOpBundle>("MxOp32AddrMode_"#DST_AM),
                       !cast<MxOpBundle>("MxOp32AddrMode_"#SRC_AM),
                       !cast<MxEncMemOp>("MxMoveDstOpEnc_"#DST_AM),
                       !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#SRC_AM)>;
} // foreach SRC_AM

// Store ABS(basically pointer) as Immdiate to Mem
def : Pat<(store   MxType32.BPat :$src, MxType32.PPat :$dst),
          (MOV32pi MxType32.POp  :$dst, MxType32.IOp  :$src)>;

def : Pat<(store   MxType32.BPat :$src, MxType32.FPat :$dst),
          (MOV32fi MxType32.FOp  :$dst, MxType32.IOp  :$src)>;

def : Pat<(store   MxType32.BPat :$src, MxType32.BPat :$dst),
          (MOV32bi MxType32.BOp  :$dst, MxType32.IOp  :$src)>;

def : Pat<(store   MxType32.BPat :$src, MxType32.JPat :$dst),
          (MOV32ji MxType32.JOp  :$dst, MxType32.IOp  :$src)>;

// MOVEA shares MOVE's instruction encoding, but it has different register and
// CCR semantics. Keep these spellings parser-only so the existing MOVE
// code-generation and disassembly records stay unchanged.
class MxMoveA<string size, dag outs, dag ins, MxMoveEncoding enc>
    : MxInst<outs, ins, "movea."#size#"\t$src, $dst", []> {
  let Inst = enc.Value;
  let isAsmParserOnly = 1;
}

class MxMoveA_RR<MxType TYPE, MxMoveEncoding ENC,
                 MxOpBundle SRC = !cast<MxOpBundle>(
                     "MxOp"#TYPE.Size#"AddrMode_r")>
    : MxMoveA<TYPE.Prefix, (outs MxARD32:$dst), (ins SRC.Op:$src), ENC>;

class MxMoveA_RI<MxType TYPE, MxMoveEncoding ENC,
                 MxImmOpBundle SRC = !cast<MxImmOpBundle>(
                     "MxOp"#TYPE.Size#"AddrMode_i")>
    : MxMoveA<TYPE.Prefix, (outs MxARD32:$dst), (ins SRC.Op:$src), ENC>;

let mayLoad = 1 in
class MxMoveA_RM<MxType TYPE, MxMoveEncoding ENC, MxOpBundle SRC>
    : MxMoveA<TYPE.Prefix, (outs MxARD32:$dst), (ins SRC.Op:$src), ENC>;

foreach TYPE = [MxType16, MxType32] in {
  def MOVA # TYPE.Size # ar # TYPE.Postfix
      : MxMoveA_RR<TYPE,
                   MxMoveEncoding<!cast<MxMoveSize>("MxMoveSize"#TYPE.Size),
                                  MxMoveDstOpEnc_a, MxMoveSrcOpEnc_r>>;

  def MOVA # TYPE.Size # ai # TYPE.Postfix
      : MxMoveA_RI<TYPE,
                   MxMoveEncoding<!cast<MxMoveSize>("MxMoveSize"#TYPE.Size),
                                  MxMoveDstOpEnc_a,
                                  MxEncAddrMode_i<"src", TYPE.Size>>>;
}

foreach AM = MxMoveSrcAMs in
foreach TYPE = [MxType16, MxType32] in
def MOVA # TYPE.Size # a # AM # TYPE.Postfix
    : MxMoveA_RM<TYPE,
                 MxMoveEncoding<!cast<MxMoveSize>("MxMoveSize"#TYPE.Size),
                                MxMoveDstOpEnc_a,
                                !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#AM)>,
                 !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#AM)>;

// Preserve the Sun syntax's explicit full-format PC base-displacement widths.
foreach TYPE = [MxType16, MxType32] in {
  def MOVA # TYPE.Size # aPCIBD32W
      : MxMoveA_RM<TYPE,
                   MxMoveEncoding<!cast<MxMoveSize>("MxMoveSize"#TYPE.Size),
                                  MxMoveDstOpEnc_a,
                                  MxEncAddrMode_lbdw<"src">>,
                   !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_PCIBD32W")>;
  def MOVA # TYPE.Size # aPCIBD16W
      : MxMoveA_RM<TYPE,
                   MxMoveEncoding<!cast<MxMoveSize>("MxMoveSize"#TYPE.Size),
                                  MxMoveDstOpEnc_a,
                                  MxEncAddrMode_Lbdw<"src">>,
                   !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_PCIBD16W")>;
  def MOVA # TYPE.Size # aPCIBD32L
      : MxMoveA_RM<TYPE,
                   MxMoveEncoding<!cast<MxMoveSize>("MxMoveSize"#TYPE.Size),
                                  MxMoveDstOpEnc_a,
                                  MxEncAddrMode_lbdl<"src">>,
                   !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_PCIBD32L")> {
    let isAsmParserOnly = 1;
  }
  def MOVA # TYPE.Size # aPCIBD16L
      : MxMoveA_RM<TYPE,
                   MxMoveEncoding<!cast<MxMoveSize>("MxMoveSize"#TYPE.Size),
                                  MxMoveDstOpEnc_a,
                                  MxEncAddrMode_Lbdl<"src">>,
                   !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_PCIBD16L")> {
    let isAsmParserOnly = 1;
  }
}

//===----------------------------------------------------------------------===//
// MOVEQ
//===----------------------------------------------------------------------===//

/// ------------+---------+---+-----------------------
///  F  E  D  C | B  A  9 | 8 | 7  6  5  4  3  2  1  0
/// ------------+---------+---+-----------------------
///  0  1  1  1 |   REG   | 0 |          DATA
/// ------------+---------+---+-----------------------

// No pattern, as all immediate -> register moves are matched to the MOVI pseudo
let Defs = [CCR] in
def MOVQ : MxInst<(outs MxDRD32:$dst), (ins Mxi8imm:$imm),
                  "moveq\t$imm, $dst",
                  [(null_frag)]> {
  let Inst = (descend 0b0111, (operand "$dst", 3), 0b0,
                       (operand "$imm", 8,
                        (encoder "encodeImmediate<8>")));
}

//===----------------------------------------------------------------------===//
// MOVEM
//
// The mask is already pre-processed by the save/restore spill hook
//===----------------------------------------------------------------------===//

// Direction
defvar MxMOVEM_MR = false;
defvar MxMOVEM_RM = true;

// Size
defvar MxMOVEM_W = false;
defvar MxMOVEM_L = true;

/// ---------------+-------------+-------------+---------
///  F  E  D  C  B | A | 9  8  7 | 6 | 5  4  3 | 2  1  0
/// ---------------+---+---------+---+---------+---------
///  0  1  0  0  1 | D | 0  0  1 | S |   MODE  |   REG
/// ---------------+---+---------+---+---------+---------
///                  REGISTER LIST MASK
/// -----------------------------------------------------
/// D - direction(RM,MR)
/// S - size(W,L)
class MxMOVEMEncoding<MxEncMemOp opnd_enc, bit size, bit direction,
                      string mask_op_name> {
  dag Value = (ascend
    (descend 0b01001, direction, 0b001, size, opnd_enc.EA),
    // Mask
    (operand "$"#mask_op_name, 16),
    opnd_enc.Supplement
  );
}

let mayStore = 1 in
class MxMOVEM_MR<MxType TYPE, bit SIZE_ENC,
                 MxOperand MEMOp, MxEncMemOp MEM_ENC,
                 MxOp MASKOp>
    : MxInst<(outs), (ins MEMOp:$dst, MASKOp:$mask),
             "movem."#TYPE.Prefix#"\t$mask, $dst", []> {
  let Inst = MxMOVEMEncoding<MEM_ENC, SIZE_ENC, MxMOVEM_MR, "mask">.Value;
}

foreach AM = MxMoveDstAMs in {
  foreach TYPE = [MxType16, MxType32] in
  def MOVM # TYPE.Size # AM # m # TYPE.Postfix
      : MxMOVEM_MR<TYPE, !if(!eq(TYPE, MxType16), MxMOVEM_W, MxMOVEM_L),
                   !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#AM).Op,
                   !cast<MxEncMemOp>("MxMoveDstOpEnc_"#AM),
                   !if(!eq(AM, "e"), MxInverseMoveMask, MxMoveMask)>;
} // foreach AM

let mayLoad = 1 in
class MxMOVEM_RM<MxType TYPE, bit SIZE_ENC,
                 MxOperand MEMOp, MxEncMemOp MEM_ENC,
                 MxOp MASKOp>
    : MxInst<(outs), (ins MASKOp:$mask, MEMOp:$src),
             "movem."#TYPE.Prefix#"\t$src, $mask", []> {
  let Inst = MxMOVEMEncoding<MEM_ENC, SIZE_ENC, MxMOVEM_RM, "mask">.Value;
}

foreach AM = MxMoveSrcAMs in {
  foreach TYPE = [MxType16, MxType32] in
  def MOVM # TYPE.Size # m # AM # TYPE.Postfix
      : MxMOVEM_RM<TYPE, !if(!eq(TYPE, MxType16), MxMOVEM_W, MxMOVEM_L),
                   !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#AM).Op,
                   !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#AM),
                   !if(!eq(AM, "e"), MxInverseMoveMask, MxMoveMask)>;
} // foreach AM

// Pseudo versions. These a required by virtual register spill/restore since
// the mask requires real register to encode. These instruction will be expanded
// into real MOVEM after RA finishes.
let mayStore = 1 in
class MxMOVEM_MR_Pseudo<MxType TYPE, MxOperand MEMOp>
    : MxPseudo<(outs), (ins MEMOp:$dst, TYPE.ROp:$reg)>;
let mayLoad = 1 in
class MxMOVEM_RM_Pseudo<MxType TYPE, MxOperand MEMOp>
    : MxPseudo<(outs TYPE.ROp:$dst), (ins MEMOp:$src)>;

// Note that MOVEM doesn't natively support 8-bit values; the pseudos for these
// get expanded to MOVM16. But they keep the instruction verifier from reporting
// a mismatch on physical registers.

// Mem <- Reg
def MOVM8jm_P : MxMOVEM_MR_Pseudo<MxType8d, MxType8.JOp>;
def MOVM16jm_P : MxMOVEM_MR_Pseudo<MxType16r, MxType16.JOp>;
def MOVM32jm_P : MxMOVEM_MR_Pseudo<MxType32r, MxType32.JOp>;

def MOVM8pm_P : MxMOVEM_MR_Pseudo<MxType8d, MxType8.POp>;
def MOVM16pm_P : MxMOVEM_MR_Pseudo<MxType16r, MxType16.POp>;
def MOVM32pm_P : MxMOVEM_MR_Pseudo<MxType32r, MxType32.POp>;

// Reg <- Mem
def MOVM8mj_P : MxMOVEM_RM_Pseudo<MxType8d, MxType8.JOp>;
def MOVM16mj_P : MxMOVEM_RM_Pseudo<MxType16r, MxType16.JOp>;
def MOVM32mj_P : MxMOVEM_RM_Pseudo<MxType32r, MxType32.JOp>;

def MOVM8mp_P : MxMOVEM_RM_Pseudo<MxType8d, MxType8.POp>;
def MOVM16mp_P : MxMOVEM_RM_Pseudo<MxType16r, MxType16.POp>;
def MOVM32mp_P : MxMOVEM_RM_Pseudo<MxType32r, MxType32.POp>;

// Strict raw binary64 accesses carry one eight-byte MMO while MOVEM transfers
// the big-endian high/low longwords through two data registers. The pseudo is
// expanded after register allocation, where it can encode the two-register
// mask in architectural register order.
let mayLoad = 1 in
def MOVEM64_LOAD_P : MxPseudo<(outs MxDRD32:$hi, MxARD32_NOSP:$lo),
                              (ins MxType32.POp:$src)>;
let mayStore = 1 in
def MOVEM64_STORE_P : MxPseudo<(outs),
                               (ins MxType32.POp:$dst,
                                    MxDRD32:$hi, MxARD32_NOSP:$lo)>;


//===----------------------------------------------------------------------===//
// MOVE to/from SR/CCR
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
// MOVEC and MOVE USP
//===----------------------------------------------------------------------===//

let RenderMethod = "addRegOperands" in {
  def MxMOVECRegClass : MxOpClass<"MOVECControlReg">;
  def MxUSPRegClass : MxOpClass<"USPReg">;
}

let ParserMatchClass = MxMOVECRegClass in
def MxMOVECReg : MxRegOp<i32, MOVECRegC, MxSize32, "control">;
let ParserMatchClass = MxUSPRegClass in
def MxUSP : MxRegOp<i32, USPC, MxSize32, "usp">;

/// MOVEC Rc,Rn — transfer a supported control register to a general register.
class MxMOVEC_CReg_Rn
    : MxInst<(outs MxXRD32:$dst), (ins MxMOVECReg:$src),
             "movec\t$src, $dst", []>, Requires<[AtLeastM68010]> {
  let Inst = (ascend
    (descend 0b0100111001111010),
    (descend (operand "$dst", 4), (operand "$src", 12))
  );
}

/// MOVEC Rn,Rc — transfer a general register to a supported control register.
class MxMOVEC_Rn_CReg
    : MxInst<(outs MxMOVECReg:$dst), (ins MxXRD32:$src),
             "movec\t$src, $dst", []>, Requires<[AtLeastM68010]> {
  let Inst = (ascend
    (descend 0b0100111001111011),
    (descend (operand "$src", 4), (operand "$dst", 12))
  );
}

def MOVECControl_Rn : MxMOVEC_CReg_Rn;
def MOVEC_Rn_Control : MxMOVEC_Rn_CReg;

/// MOVE USP,An — transfer USP to an address register. USP is implicit in the
/// opcode and is materialized by the register class's decoder.
class MxMOVE_USP_An
    : MxInst<(outs MxARD32:$dst), (ins MxUSP:$src),
             "move.l\t$src, $dst", []> {
  let Uses = [USP];
  let Inst = (ascend
    (descend 0b0100111001101, (operand "$dst", 3))
  );
}

/// MOVE An,USP — transfer an address register to USP.
class MxMOVE_An_USP
    : MxInst<(outs MxUSP:$dst), (ins MxARD32:$src),
             "move.l\t$src, $dst", []> {
  let Defs = [USP];
  let Inst = (ascend
    (descend 0b0100111001100, (operand "$src", 3))
  );
}

def MOVE_USP_An : MxMOVE_USP_An;
def MOVE_An_USP : MxMOVE_An_USP;

/// Move to CCR
/// --------------------------------------------------
///  F  E  D  C  B  A  9  8  7  6 | 5  4  3 | 2  1  0
/// --------------------------------------------------
///                               | EFFECTIVE ADDRESS
///  0  1  0  0  0  1  0  0  1  1 |   MODE  |   REG
/// --------------------------------------------------
class MxMoveToCCR<MxOperand MEMOp, MxEncMemOp SRC_ENC>
    : MxInst<(outs CCRC:$dst), (ins MEMOp:$src), "move.w\t$src, $dst", []> {
  let Inst = (ascend
    (descend 0b0100010011, SRC_ENC.EA),
    SRC_ENC.Supplement
  );
}

class MxMoveToCCRPseudo<MxOperand MEMOp>
    : MxPseudo<(outs CCRC:$dst), (ins MEMOp:$src)>;

let mayLoad = 1 in
foreach AM = MxMoveSrcAMs in {
  def MOV16c # AM : MxMoveToCCR<!cast<MxOpBundle>("MxOp16AddrMode_"#AM).Op,
                                !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#AM)>;
  def MOV8c # AM  : MxMoveToCCRPseudo<!cast<MxOpBundle>("MxOp8AddrMode_"#AM).Op>;
} // foreach AM

def MOV16cd : MxMoveToCCR<MxOp16AddrMode_d.Op, MxMoveSrcOpEnc_d>;
def MOV16ci : MxMoveToCCR<MxOp16AddrMode_i.Op, MxEncAddrMode_i<"src", 16>>;

/// Move from CCR
/// --------------------------------------------------
///  F  E  D  C  B  A  9  8  7  6 | 5  4  3 | 2  1  0
/// --------------------------------------------------
///                               | EFFECTIVE ADDRESS
///  0  1  0  0  0  0  1  0  1  1 |   MODE  |   REG
/// --------------------------------------------------
class MxMoveFromCCR_R
    : MxInst<(outs MxDRD16:$dst), (ins CCRC:$src), "move.w\t$src, $dst", []>,
      Requires<[ AtLeastM68010 ]> {
  let Inst = (descend 0b0100001011, MxEncAddrMode_d<"dst">.EA);
}

class MxMoveFromCCR_M<MxOperand MEMOp, MxEncMemOp DST_ENC>
    : MxInst<(outs), (ins MEMOp:$dst, CCRC:$src), "move.w\t$src, $dst", []>,
      Requires<[ AtLeastM68010 ]> {
  let Inst = (ascend
    (descend 0b0100001011, DST_ENC.EA),
    DST_ENC.Supplement
  );
}

class MxMoveFromCCRPseudo<MxOperand MEMOp>
    : MxPseudo<(outs), (ins MEMOp:$dst, CCRC:$src)>;
class MxMoveFromCCR_RPseudo<MxOperand MEMOp>
    : MxPseudo<(outs MEMOp:$dst), (ins CCRC:$src)>;

let mayStore = 1 in
foreach AM = MxMoveDstAMs in {
  def MOV16 # AM # c
    : MxMoveFromCCR_M<!cast<MxOpBundle>("MxOp16AddrMode_"#AM).Op,
                      !cast<MxEncMemOp>("MxMoveDstOpEnc_"#AM)>;
  def MOV8 # AM # c
    : MxMoveFromCCRPseudo<!cast<MxOpBundle>("MxOp8AddrMode_"#AM).Op>;
} // foreach AM

def MOV16dc : MxMoveFromCCR_R;

/// Move to SR
/// --------------------------------------------------
///  F  E  D  C  B  A  9  8  7  6 | 5  4  3 | 2  1  0
/// --------------------------------------------------
///                               | EFFECTIVE ADDRESS
///  0  1  0  0  0  1  1  0  1  1 |   MODE  |   REG
/// --------------------------------------------------
class MxMoveToSR<MxOperand MEMOp, MxEncMemOp SRC_ENC>
    : MxInst<(outs SRC:$dst), (ins MEMOp:$src), "move.w\t$src, $dst", []> {
  let Inst = (ascend
    (descend 0b0100011011, SRC_ENC.EA),
    SRC_ENC.Supplement
  );
}

let mayLoad = 1 in
foreach AM = MxMoveSrcAMs in {
  def MOV16s # AM : MxMoveToSR<!cast<MxOpBundle>("MxOp16AddrMode_"#AM).Op,
                                !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#AM)>;
} // foreach AM

def MOV16sd : MxMoveToSR<MxOp16AddrMode_d.Op, MxMoveSrcOpEnc_d>;
def MOV16si : MxMoveToSR<MxOp16AddrMode_i.Op, MxEncAddrMode_i<"src", 16>>;

/// Move from SR
/// --------------------------------------------------
///  F  E  D  C  B  A  9  8  7  6 | 5  4  3 | 2  1  0
/// --------------------------------------------------
///                               | EFFECTIVE ADDRESS
///  0  1  0  0  0  0  0  0  1  1 |   MODE  |   REG
/// --------------------------------------------------
class MxMoveFromSR_R
    : MxInst<(outs MxDRD16:$dst), (ins SRC:$src), "move.w\t$src, $dst", []>,
      Requires<[ IsM68000 ]> {
  let Inst = (descend 0b0100000011, MxEncAddrMode_d<"dst">.EA);
}

class MxMoveFromSR_M<MxOperand MEMOp, MxEncMemOp DST_ENC>
    : MxInst<(outs), (ins MEMOp:$dst, SRC:$src), "move.w\t$src, $dst", []>,
      Requires<[ IsM68000 ]> {
  let Inst = (ascend
    (descend 0b0100000011, DST_ENC.EA),
    DST_ENC.Supplement
  );
}

let mayStore = 1 in
foreach AM = MxMoveDstAMs in {
  def MOV16 # AM # s
    : MxMoveFromSR_M<!cast<MxOpBundle>("MxOp16AddrMode_"#AM).Op,
                      !cast<MxEncMemOp>("MxMoveDstOpEnc_"#AM)>;
} // foreach AM

def MOV16ds : MxMoveFromSR_R;

//===----------------------------------------------------------------------===//
// LEA
//===----------------------------------------------------------------------===//

/// ----------------------------------------------------
///  F  E  D  C | B  A  9 | 8  7  6 | 5  4  3 | 2  1  0
/// ----------------------------------------------------
///  0  1  0  0 | DST REG | 1  1  1 |   MODE  |   REG
/// ----------------------------------------------------
class MxLEA<MxOpBundle SRC, MxEncMemOp SRC_ENC>
    : MxInst<(outs MxARD32:$dst), (ins SRC.Op:$src),
             "lea\t$src, $dst", [(set i32:$dst, SRC.Pat:$src)]> {
  let Inst = (ascend
    (descend 0b0100, (operand "$dst", 3), 0b111, SRC_ENC.EA),
    SRC_ENC.Supplement
  );
}

foreach AM = ["p", "f", "b", "q", "k", "l", "L"] in
def LEA32 # AM : MxLEA<!cast<MxOpBundle>("MxOp32AddrMode_"#AM),
                       !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#AM)>;

def LEA32PCIBD32W
    : MxLEA<MxOp32AddrMode_PCIBD32W, MxEncAddrMode_lbdw<"src">> {
  let Pattern = [];
}
def LEA32PCIBD16W
    : MxLEA<MxOp32AddrMode_PCIBD16W, MxEncAddrMode_Lbdw<"src">> {
  let Pattern = [];
}
def LEA32PCIBD32L
    : MxLEA<MxOp32AddrMode_PCIBD32L, MxEncAddrMode_lbdl<"src">> {
  let Pattern = [];
  let isAsmParserOnly = 1;
}
def LEA32PCIBD16L
    : MxLEA<MxOp32AddrMode_PCIBD16L, MxEncAddrMode_Lbdl<"src">> {
  let Pattern = [];
  let isAsmParserOnly = 1;
}

//===----------------------------------------------------------------------===//
// PEA
//===----------------------------------------------------------------------===//

/// PEA <ea> — push the effective address of a control addressing mode.
let Uses = [SP], Defs = [SP], mayStore = 1 in
class MxPEA<MxOpBundle SRC, MxEncMemOp SRC_ENC>
    : MxInst<(outs), (ins SRC.Op:$src), "pea\t$src", []> {
  let Inst = (ascend
    (descend 0b0100100001, SRC_ENC.EA),
    SRC_ENC.Supplement
  );
}

foreach AM = ["j", "p", "f", "b", "q", "k", "l", "L"] in
def PEA # AM : MxPEA<!cast<MxOpBundle>("MxOp32AddrMode_"#AM),
                     !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#AM)>;

def PEAPCIBD32W
    : MxPEA<MxOp32AddrMode_PCIBD32W, MxEncAddrMode_lbdw<"src">>;
def PEAPCIBD16W
    : MxPEA<MxOp32AddrMode_PCIBD16W, MxEncAddrMode_Lbdw<"src">>;
def PEAPCIBD32L
    : MxPEA<MxOp32AddrMode_PCIBD32L, MxEncAddrMode_lbdl<"src">> {
  let isAsmParserOnly = 1;
}
def PEAPCIBD16L
    : MxPEA<MxOp32AddrMode_PCIBD16L, MxEncAddrMode_Lbdl<"src">> {
  let isAsmParserOnly = 1;
}

// Keep absolute-word selection explicit, like the long divide absolute-word
// forms. Unqualified PEA operands continue to use the absolute-long record.
def MxOp32PEAAbsW : MxOpBundle<32, MxDivPairAS32, ?>;
def PEAB : MxPEA<MxOp32PEAAbsW, MxEncAddrMode_abs<"src">>;

//===----------------------------------------------------------------------===//
// LINK/UNLK
//===----------------------------------------------------------------------===//

let Uses = [SP], Defs = [SP] in {
let mayStore = 1 in {

def LINK16 : MxInst<(outs), (ins MxARD16:$src, Mxi16imm:$disp), "link.w\t$src, $disp", []> {
  let Inst = (ascend
    (descend 0b0100111001010, (operand "$src", 3)),
    (operand "$disp", 16, (encoder "encodeImmediate<16>"))
  );
}

def LINK32 : MxInst<(outs), (ins MxARD16:$src, Mxi32imm:$disp), "link.l\t$src, $disp", []> {
  let Inst = (ascend
    (descend 0b0100100000001, (operand "$src", 3)),
    (operand "$disp", 32, (encoder "encodeImmediate<32>"),
                      (decoder "DecodeImm32"))
  );
}

def UNLK : MxInst<(outs), (ins MxARD32:$src), "unlk\t$src", []> {
  let Inst = (descend 0b0100111001011, (operand "$src", 3));
}

} // let mayStore = 1
} // let Uses = [SP], Defs = [SP]

//===----------------------------------------------------------------------===//
// Pseudos
//===----------------------------------------------------------------------===//

/// Pushe/Pop to/from SP for simplicity
let Uses = [SP], Defs = [SP], hasSideEffects = 0 in {

// SP <- SP - <size>; (SP) <- Dn
let mayStore = 1 in {
def PUSH8d  : MxPseudo<(outs), (ins DR8:$reg)>;
def PUSH16d : MxPseudo<(outs), (ins DR16:$reg)>;
def PUSH32r : MxPseudo<(outs), (ins XR32:$reg)>;
} // let mayStore = 1

// Dn <- (SP); SP <- SP + <size>
let mayLoad = 1 in {
def POP8d  : MxPseudo<(outs DR8:$reg),  (ins)>;
def POP16d : MxPseudo<(outs DR16:$reg), (ins)>;
def POP32r : MxPseudo<(outs XR32:$reg), (ins)>;
} // let mayLoad = 1

} // let Uses/Defs = [SP], hasSideEffects = 0


let Defs = [CCR] in {
class MxPseudoMove_RR<MxType DST, MxType SRC, list<dag> PAT = []>
    : MxPseudo<(outs DST.ROp:$dst), (ins SRC.ROp:$src), PAT>;

class MxPseudoMove_RM<MxType DST, MxOperand SRCOpd, list<dag> PAT = []>
    : MxPseudo<(outs DST.ROp:$dst), (ins SRCOpd:$src), PAT>;


// These Pseudos handle loading immediates to registers.
// They are expanded post-RA into either move or moveq instructions,
// depending on size, destination register class, and immediate value.
// This is done with pseudoinstructions in order to not constrain RA to
// data registers if moveq matches.
// TODO: We should be more deliberate about whether or not these instructions
// are expected to preserve the upper bits of the register, because the free
// sext of moveq and movea have different utility from non-ext move.[bw].
class MxPseudoMove_DI<MxType TYPE>
    : MxPseudo<(outs TYPE.ROp:$dst), (ins TYPE.IOp:$src),
               [(set TYPE.ROp:$dst, imm:$src)]>;

// i8 imm -> reg can always be converted to moveq,
// but we still emit a pseudo for consistency.
def MOVI8di  : MxPseudoMove_DI<MxType8d>;
def MOVI16di : MxPseudoMove_DI<MxType16d>;
def MOVI32ri : MxPseudoMove_DI<MxType32r>;
} // let Defs = [CCR]

/// This group of Pseudos is analogues to the real x86 extending moves, but
/// since M68k does not have those we need to emulate. These instructions
/// will be expanded right after RA completed because we need to know precisely
/// what registers are allocated for the operands and if they overlap we just
/// extend the value if the registers are completely different we need to move
/// first.
foreach EXT = ["S", "Z"] in {
  let hasSideEffects = 0 in {

    def MOV#EXT#Xd16d8  : MxPseudoMove_RR<MxType16d,  MxType8d>;
    def MOV#EXT#Xd32d8  : MxPseudoMove_RR<MxType32d,  MxType8d>;
    def MOV#EXT#Xd32d16 : MxPseudoMove_RR<MxType32d, MxType16d>;

    let mayLoad = 1 in {

      def MOV#EXT#Xd16j8   : MxPseudoMove_RM<MxType16d,  MxType8.JOp>;
      def MOV#EXT#Xd32j8   : MxPseudoMove_RM<MxType32d,  MxType8.JOp>;
      def MOV#EXT#Xd32j16  : MxPseudoMove_RM<MxType32d, MxType16.JOp>;

      def MOV#EXT#Xd16p8   : MxPseudoMove_RM<MxType16d,  MxType8.POp>;
      def MOV#EXT#Xd32p8   : MxPseudoMove_RM<MxType32d,  MxType8.POp>;
      def MOV#EXT#Xd32p16  : MxPseudoMove_RM<MxType32d, MxType16.POp>;

      def MOV#EXT#Xd16f8   : MxPseudoMove_RM<MxType16d,  MxType8.FOp>;
      def MOV#EXT#Xd32f8   : MxPseudoMove_RM<MxType32d,  MxType8.FOp>;
      def MOV#EXT#Xd32f16  : MxPseudoMove_RM<MxType32d, MxType16.FOp>;

      def MOV#EXT#Xd16q8   : MxPseudoMove_RM<MxType16d,  MxType8.QOp>;
      def MOV#EXT#Xd32q8   : MxPseudoMove_RM<MxType32d,  MxType8.QOp>;
      def MOV#EXT#Xd32q16  : MxPseudoMove_RM<MxType32d,  MxType16.QOp>;

    }
  }
}

/// This group of instructions is similar to the group above but DOES NOT do
/// any value extension, they just load a smaller register into the lower part
/// of another register if operands' real registers are different or does
/// nothing if they are the same.
def MOVXd16d8  : MxPseudoMove_RR<MxType16d,  MxType8d>;
def MOVXd32d8  : MxPseudoMove_RR<MxType32d,  MxType8d>;
def MOVXd32d16 : MxPseudoMove_RR<MxType32r, MxType16r>;

//===----------------------------------------------------------------------===//
// Extend/Truncate Patterns
//===----------------------------------------------------------------------===//

// i16 <- sext i8
def: Pat<(i16 (sext i8:$src)),
          (EXTRACT_SUBREG (MOVSXd32d8 MxDRD8:$src), MxSubRegIndex16Lo)>;
def: Pat<(MxSExtLoadi16i8 MxCP_ARI:$src),
          (EXTRACT_SUBREG (MOVSXd32j8 MxARI8:$src), MxSubRegIndex16Lo)>;
def: Pat<(MxSExtLoadi16i8 MxCP_ARID:$src),
          (EXTRACT_SUBREG (MOVSXd32p8 MxARID8:$src), MxSubRegIndex16Lo)>;
def: Pat<(MxSExtLoadi16i8 MxCP_ARII:$src),
          (EXTRACT_SUBREG (MOVSXd32f8 MxARII8:$src), MxSubRegIndex16Lo)>;
def: Pat<(MxSExtLoadi16i8 MxCP_PCD:$src), (MOVSXd16q8 MxPCD8:$src)>;

// i32 <- sext i8
def: Pat<(i32 (sext i8:$src)), (MOVSXd32d8 MxDRD8:$src)>;
def: Pat<(MxSExtLoadi32i8 MxCP_ARI :$src), (MOVSXd32j8 MxARI8 :$src)>;
def: Pat<(MxSExtLoadi32i8 MxCP_ARID:$src), (MOVSXd32p8 MxARID8:$src)>;
def: Pat<(MxSExtLoadi32i8 MxCP_ARII:$src), (MOVSXd32f8 MxARII8:$src)>;
def: Pat<(MxSExtLoadi32i8 MxCP_PCD:$src),  (MOVSXd32q8 MxPCD8:$src)>;

// i32 <- sext i16
def: Pat<(i32 (sext i16:$src)), (MOVSXd32d16 MxDRD16:$src)>;
def: Pat<(MxSExtLoadi32i16 MxCP_ARI :$src), (MOVSXd32j16 MxARI16 :$src)>;
def: Pat<(MxSExtLoadi32i16 MxCP_ARID:$src), (MOVSXd32p16 MxARID16:$src)>;
def: Pat<(MxSExtLoadi32i16 MxCP_ARII:$src), (MOVSXd32f16 MxARII16:$src)>;
def: Pat<(MxSExtLoadi32i16 MxCP_PCD:$src),  (MOVSXd32q16 MxPCD16:$src)>;

// i16 <- zext i8
def: Pat<(i16 (zext i8:$src)),
          (EXTRACT_SUBREG (MOVZXd32d8 MxDRD8:$src), MxSubRegIndex16Lo)>;
def: Pat<(MxZExtLoadi16i8 MxCP_ARI:$src),
          (EXTRACT_SUBREG (MOVZXd32j8 MxARI8:$src), MxSubRegIndex16Lo)>;
def: Pat<(MxZExtLoadi16i8 MxCP_ARID:$src),
          (EXTRACT_SUBREG (MOVZXd32p8 MxARID8:$src), MxSubRegIndex16Lo)>;
def: Pat<(MxZExtLoadi16i8 MxCP_ARII:$src),
          (EXTRACT_SUBREG (MOVZXd32f8 MxARII8:$src), MxSubRegIndex16Lo)>;
def: Pat<(MxZExtLoadi16i8 MxCP_PCD :$src), (MOVZXd16q8 MxPCD8 :$src)>;

// i32 <- zext i8
def: Pat<(i32 (zext i8:$src)), (MOVZXd32d8 MxDRD8:$src)>;
def: Pat<(MxZExtLoadi32i8 MxCP_ARI :$src), (MOVZXd32j8 MxARI8 :$src)>;
def: Pat<(MxZExtLoadi32i8 MxCP_ARID:$src), (MOVZXd32p8 MxARID8:$src)>;
def: Pat<(MxZExtLoadi32i8 MxCP_ARII:$src), (MOVZXd32f8 MxARII8:$src)>;
def: Pat<(MxZExtLoadi32i8 MxCP_PCD :$src), (MOVZXd32q8 MxPCD8 :$src)>;

// i32 <- zext i16
def: Pat<(i32 (zext i16:$src)), (MOVZXd32d16 MxDRD16:$src)>;
def: Pat<(MxZExtLoadi32i16 MxCP_ARI :$src), (MOVZXd32j16 MxARI16 :$src)>;
def: Pat<(MxZExtLoadi32i16 MxCP_ARID:$src), (MOVZXd32p16 MxARID16:$src)>;
def: Pat<(MxZExtLoadi32i16 MxCP_ARII:$src), (MOVZXd32f16 MxARII16:$src)>;
def: Pat<(MxZExtLoadi32i16 MxCP_PCD :$src), (MOVZXd32q16 MxPCD16 :$src)>;

// i16 <- anyext i8
def: Pat<(i16 (anyext i8:$src)),
          (EXTRACT_SUBREG (MOVZXd32d8 MxDRD8:$src), MxSubRegIndex16Lo)>;
def: Pat<(MxExtLoadi16i8 MxCP_ARI:$src),
          (EXTRACT_SUBREG (MOVZXd32j8 MxARI8:$src), MxSubRegIndex16Lo)>;
def: Pat<(MxExtLoadi16i8 MxCP_ARID:$src),
          (EXTRACT_SUBREG (MOVZXd32p8 MxARID8:$src), MxSubRegIndex16Lo)>;
def: Pat<(MxExtLoadi16i8 MxCP_ARII:$src),
          (EXTRACT_SUBREG (MOVZXd32f8 MxARII8:$src), MxSubRegIndex16Lo)>;
def: Pat<(MxExtLoadi16i8 MxCP_PCD:$src),
          (EXTRACT_SUBREG (MOVZXd32q8 MxPCD8:$src), MxSubRegIndex16Lo)>;

// i32 <- anyext i8
def: Pat<(i32 (anyext i8:$src)), (MOVZXd32d8 MxDRD8:$src)>;
def: Pat<(MxExtLoadi32i8 MxCP_ARI :$src), (MOVZXd32j8 MxARI8 :$src)>;
def: Pat<(MxExtLoadi32i8 MxCP_ARID:$src), (MOVZXd32p8 MxARID8:$src)>;
def: Pat<(MxExtLoadi32i8 MxCP_ARII:$src), (MOVZXd32f8 MxARII8:$src)>;
def: Pat<(MxExtLoadi32i8 MxCP_PCD:$src), (MOVZXd32q8 MxPCD8:$src)>;

// i32 <- anyext i16
def: Pat<(i32 (anyext i16:$src)), (MOVZXd32d16 MxDRD16:$src)>;
def: Pat<(MxExtLoadi32i16 MxCP_ARI :$src), (MOVZXd32j16 MxARI16 :$src)>;
def: Pat<(MxExtLoadi32i16 MxCP_ARID:$src), (MOVZXd32p16 MxARID16:$src)>;
def: Pat<(MxExtLoadi32i16 MxCP_ARII:$src), (MOVZXd32f16 MxARII16:$src)>;
def: Pat<(MxExtLoadi32i16 MxCP_PCD:$src), (MOVZXd32q16 MxPCD16:$src)>;

// trunc patterns
def : Pat<(i16 (trunc i32:$src)),
          (EXTRACT_SUBREG MxXRD32:$src, MxSubRegIndex16Lo)>;
def : Pat<(i8  (trunc i32:$src)),
          (EXTRACT_SUBREG MxXRD32:$src, MxSubRegIndex8Lo)>;
def : Pat<(i8  (trunc i16:$src)),
          (EXTRACT_SUBREG MxXRD16:$src, MxSubRegIndex8Lo)>;

//===----------------------------------------------------------------------===//
// FMOVE
//===----------------------------------------------------------------------===//

let Defs = [FPS] in
class MxFMove<string size, dag outs, dag ins, list<dag> pattern,
              string rounding = "">
    : MxInst<outs, ins,
             "f"#rounding#"move."#size#"\t$src, $dst", pattern> {
  // Only FMOVE uses FPC
  let Uses = !if(!eq(rounding, ""), [FPC], []);

  // FSMOVE and FDMOVE are only available after M68040
  let Predicates = [!if(!eq(rounding, ""), AtLeastM68881, AtLeastM68040)];
}

// FPDR <- FPDR
class MxFMove_FF<string rounding, int size,
                 MxOpBundle Opnd = !cast<MxOpBundle>("MxOp"#size#"AddrMode_fpr")>
    : MxFMove<"x", (outs Opnd.Op:$dst), (ins Opnd.Op:$src),
              [(null_frag)], rounding> {
  let Inst = (ascend
    (descend 0b1111,
      /*COPROCESSOR ID*/0b001,
      0b000,
      /*MODE + REGISTER*/0b000000
    ),
    (descend 0b0, /* R/M */0b0, 0b0,
      /*SOURCE SPECIFIER*/
      (operand "$src", 3),
      /*DESTINATION*/
      (operand "$dst", 3),
      /*OPMODE*/
      !cond(!eq(rounding, "s"): 0b1000000,
            !eq(rounding, "d"): 0b1000100,
            true: 0b0000000)
    )
  );
}

foreach rounding = ["", "s", "d"] in {
  def F # !toupper(rounding) # MOV80fp_fp : MxFMove_FF<rounding, 80>;

  // We don't have `fmove.s` or `fmove.d` because values will be converted to
  // f80 upon storing into the register, but FMOV32/64fp_fp are still needed
  // to make codegen easier.
  let isCodeGenOnly = true in
  foreach size = [32, 64] in
    def F # !toupper(rounding) # MOV # size # fp_fp : MxFMove_FF<rounding, size>;
}
// Direction
defvar MxFMove_FP_EA = false;
defvar MxFMove_EA_FP = true;

// Encoding scheme for FPSYS <-> R/M
class MxEncFSysMove<bit dir, MxEncMemOp EAEnc, string fsys_reg> {
  dag Value = (ascend
    (descend 0b1111,
      /*COPROCESSOR ID*/0b001,
      0b000,
      /*MODE + REGISTER*/
      EAEnc.EA
    ),
    (descend 0b10, /*dir*/ dir,
      /*REGISTER SELECT*/
      (operand "$"#fsys_reg, 3, (encoder "encodeFPSYSSelect")),
      0b0000000000
    ),
    EAEnc.Supplement
  );
}

// FPSYS <-> R
class MxFMove_FSYS_R<string src_reg,
                     MxOpBundle SrcOpnd = !cast<MxOpBundle>("MxOp32AddrMode_"#src_reg),
                     MxOpBundle DstOpnd = !cond(!eq(src_reg, "d"): MxOp32AddrMode_fpcs,
                                                !eq(src_reg, "a"): MxOp32AddrMode_fpi),
                     MxEncMemOp SrcEnc = !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#src_reg)>
    : MxFMove<"l", (outs DstOpnd.Op:$dst), (ins SrcOpnd.Op:$src),
              [(null_frag)]> {
  let Inst = MxEncFSysMove<MxFMove_FP_EA, SrcEnc, "dst">.Value;
}

class MxFMove_R_FSYS<string dst_reg,
                     MxOpBundle SrcOpnd = !cond(!eq(dst_reg, "d"): MxOp32AddrMode_fpcs,
                                                !eq(dst_reg, "a"): MxOp32AddrMode_fpi),
                     MxOpBundle DstOpnd = !cast<MxOpBundle>("MxOp32AddrMode_"#dst_reg),
                     MxEncMemOp DstEnc = !cast<MxEncMemOp>("MxMoveDstOpEnc_"#dst_reg)>
    : MxFMove<"l", (outs DstOpnd.Op:$dst), (ins SrcOpnd.Op:$src),
              [(null_frag)]> {
  let Inst = MxEncFSysMove<MxFMove_EA_FP, DstEnc, "src">.Value;
}

def FMOVE32fpcs_d : MxFMove_FSYS_R<"d">;
def FMOVE32d_fpcs : MxFMove_R_FSYS<"d">;
def FMOVE32fpi_a  : MxFMove_FSYS_R<"a">;
def FMOVE32a_fpi  : MxFMove_R_FSYS<"a">;

// The historical NeXT libm uses the bare `fps` spelling with a general `g`
// constraint, which can put the value in a stack slot at low optimization.
class MxFMove_EA_FSYS<MxOpBundle EAOp, MxEncMemOp EAEnc>
    : MxFMove<"l", (outs MxOp32AddrMode_fpcs.Op:$dst),
              (ins EAOp.Op:$src), [(null_frag)]> {
  let Inst = MxEncFSysMove<false, EAEnc, "dst">.Value;
}

class MxFMove_FSYS_EA<MxOpBundle EAOp, MxEncMemOp EAEnc>
    : MxFMove<"l", (outs MxOp32AddrMode_fpcs.Op:$src),
              (ins EAOp.Op:$dst), [(null_frag)]> {
  let Inst = MxEncFSysMove<true, EAEnc, "src">.Value;
}

def FMOVE32fpcs_j
    : MxFMove_EA_FSYS<MxOp32AddrMode_j, MxEncAddrMode_j<"src">>;
def FMOVE32fpcs_p
    : MxFMove_EA_FSYS<MxOp32AddrMode_p, MxEncAddrMode_p<"src">>;
def FMOVE32fpcs_o
    : MxFMove_EA_FSYS<MxOp32AddrMode_o, MxEncAddrMode_o<"src">> {
  let Pattern = [];
  let mayLoad = 1;
}
def FMOVE32i_fpcs
    : MxFMove_EA_FSYS<MxOp32AddrMode_i, MxEncAddrMode_i<"src", 32>>;
def FMOVE32j_fpcs
    : MxFMove_FSYS_EA<MxOp32AddrMode_j, MxEncAddrMode_j<"dst">>;
def FMOVE32p_fpcs
    : MxFMove_FSYS_EA<MxOp32AddrMode_p, MxEncAddrMode_p<"dst">>;
def FMOVE32e_fpcs
    : MxFMove_FSYS_EA<MxOp32AddrMode_e, MxEncAddrMode_e<"dst">> {
  let Pattern = [];
  let mayStore = 1;
}

// Original cc-31.1 spells the FPU status register as bare `fps`.
def : MnemonicAlias<"fmovel", "fmove.l">;

// Scalar transfers between stack/memory and an FPU data register.  The FPU
// register itself keeps extended precision; S/D select only the memory
// representation.  The effective-address operand is a 32-bit address even
// though the transferred value is a float or double.
class MxFMove_EA_FP<string size, ValueType VT, bits<3> format,
                    MxOpBundle EAOp, MxEncMemOp EAEnc,
                    MxOpBundle FPOp = !cast<MxOpBundle>("MxOp"#EAOp.Size#"AddrMode_fpr")>
    : MxFMove<size, (outs FPOp.Op:$dst), (ins EAOp.Op:$src),
              [(set VT:$dst, (load EAOp.Pat:$src))]> {
  let mayLoad = 1;
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, EAEnc.EA),
    (descend 0b010, format, (operand "$dst", 3), 0b0000000),
    EAEnc.Supplement
  );
}

class MxFMove_FP_EA<string size, ValueType VT, bits<3> format,
                    MxOpBundle EAOp, MxEncMemOp EAEnc,
                    MxOpBundle FPOp = !cast<MxOpBundle>("MxOp"#EAOp.Size#"AddrMode_fpr")>
    : MxFMove<size, (outs), (ins EAOp.Op:$dst, FPOp.Op:$src),
              [(store VT:$src, EAOp.Pat:$dst)]> {
  let mayStore = 1;
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, EAEnc.EA),
    (descend 0b011, format, (operand "$src", 3), 0b0000000),
    EAEnc.Supplement
  );
}

// MC-only transfer forms use the same FPU register encoding, but do not
// advertise incomplete conversion semantics to code generation. Keep each
// operand set explicit; Dn direct and immediate sources are enabled only for
// the formats listed below. Other architecturally valid formats are separate
// unsupported encodings.
class MxFMove_EA_FP_MC<string size, bits<3> format,
                       MxOpBundle EAOp, MxEncMemOp EAEnc,
                       MxOpBundle FPOp = MxOp32AddrMode_fpr>
    : MxFMove<size, (outs FPOp.Op:$dst), (ins EAOp.Op:$src), []> {
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, EAEnc.EA),
    (descend 0b010, format, (operand "$dst", 3), 0b0000000),
    EAEnc.Supplement
  );
}

class MxFMove_FP_EA_MC<string size, bits<3> format,
                       MxOpBundle EAOp, MxEncMemOp EAEnc,
                       MxOpBundle FPOp = MxOp32AddrMode_fpr>
    : MxFMove<size, (outs), (ins EAOp.Op:$dst, FPOp.Op:$src), []> {
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, EAEnc.EA),
    (descend 0b011, format, (operand "$src", 3), 0b0000000),
    EAEnc.Supplement
  );
}

// A double-to-float conversion needs a true single-precision memory store;
// rounding only the FP register leaves its exponent range extended.
let isCodeGenOnly = 1, mayStore = 1 in
def FMOVE_F64_TO_S32 : MxFMove_FP_EA_MC<"s", 0b001, MxOp32AddrMode_p,
                                         MxEncAddrMode_p<"dst">,
                                         MxOp64AddrMode_fpr>;
def FPROUND64to32 : MxPseudo<(outs FPDR32:$dst), (ins FPDR64:$src)>;
let Predicates = [NativeFPU] in
  def : Pat<(f32 (fpround FPDR64:$src)), (FPROUND64to32 $src)>;
let Predicates = [HardFloat040] in
  def : Pat<(f64 (fpextend FPDR32:$src)),
            (COPY_TO_REGCLASS FPDR32:$src, FPDR64)>;

// The ROM uses source-format FADD/FSUB forms without result-rounding suffixes.
// Keep these MC-only until their floating-point code-generation semantics are
// modeled.  This narrow batch covers Dn single sources and immediate byte,
// word, and long sources.
class MxFAddSub_EA_FP_MC<string mnemonic, string size, bits<3> format,
                        bits<7> opmode, MxOpBundle EAOp, MxEncMemOp EAEnc>
    : MxInst<(outs MxOp32AddrMode_fpr.Op:$dst),
             (ins MxOp32AddrMode_fpr.Op:$srcdst, EAOp.Op:$src),
             "f"#mnemonic#"."#size#"\t$src, $dst", []> {
  let Constraints = "$srcdst = $dst";
  let Defs = [FPS];
  let Uses = [FPC];
  let Predicates = [AtLeastM68881];
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, EAEnc.EA),
    (descend 0b010, format, (operand "$dst", 3), opmode),
    EAEnc.Supplement
  );
}

def FADD_S_d_FP
    : MxFAddSub_EA_FP_MC<"add", "s", 0b001, 0b0100010,
                         MxOp32AddrMode_d, MxEncAddrMode_d<"src">>;
def FADD_B_i_FP
    : MxFAddSub_EA_FP_MC<"add", "b", 0b110, 0b0100010,
                         MxOp8AddrMode_i, MxEncAddrMode_i<"src", 8>>;
def FADD_W_i_FP
    : MxFAddSub_EA_FP_MC<"add", "w", 0b100, 0b0100010,
                         MxOp16AddrMode_i, MxEncAddrMode_i<"src", 16>>;
def FADD_L_i_FP
    : MxFAddSub_EA_FP_MC<"add", "l", 0b000, 0b0100010,
                         MxOp32AddrMode_i, MxEncAddrMode_i<"src", 32>>;

def FSUB_S_d_FP
    : MxFAddSub_EA_FP_MC<"sub", "s", 0b001, 0b0101000,
                         MxOp32AddrMode_d, MxEncAddrMode_d<"src">>;
def FSUB_B_i_FP
    : MxFAddSub_EA_FP_MC<"sub", "b", 0b110, 0b0101000,
                         MxOp8AddrMode_i, MxEncAddrMode_i<"src", 8>>;
def FSUB_W_i_FP
    : MxFAddSub_EA_FP_MC<"sub", "w", 0b100, 0b0101000,
                         MxOp16AddrMode_i, MxEncAddrMode_i<"src", 16>>;
def FSUB_L_i_FP
    : MxFAddSub_EA_FP_MC<"sub", "l", 0b000, 0b0101000,
                         MxOp32AddrMode_i, MxEncAddrMode_i<"src", 32>>;

// This batch enables Dn direct only for integer-long and single formats, and
// immediate sources only for their 32-bit encodings. The PRM also defines
// immediate source forms for other formats, which remain unimplemented here.
def FMOVE32d_fp_l : MxFMove_EA_FP_MC<"l", 0b000, MxOp32AddrMode_d,
                                      MxEncAddrMode_d<"src">>;
let isCodeGenOnly = 1 in {
def FMOVE_SI32_TO_F32 : MxFMove_EA_FP_MC<"l", 0b000, MxOp32AddrMode_d,
                                         MxEncAddrMode_d<"src">,
                                         MxOp32AddrMode_fpr>;
def FMOVE_SI32_TO_F64 : MxFMove_EA_FP_MC<"l", 0b000, MxOp32AddrMode_d,
                                         MxEncAddrMode_d<"src">,
                                         MxOp64AddrMode_fpr>;
}
let Predicates = [HardFloat040] in {
  def : Pat<(f32 (sint_to_fp i32:$src)), (FMOVE_SI32_TO_F32 $src)>;
  def : Pat<(f64 (sint_to_fp i32:$src)), (FMOVE_SI32_TO_F64 $src)>;
}
def FMOVE32d_fp_s : MxFMove_EA_FP_MC<"s", 0b001, MxOp32AddrMode_d,
                                      MxEncAddrMode_d<"src">>;
def FMOVE32fp_d_l : MxFMove_FP_EA_MC<"l", 0b000, MxOp32AddrMode_d,
                                      MxEncAddrMode_d<"dst">>;
def FMOVE32fp_d_s : MxFMove_FP_EA_MC<"s", 0b001, MxOp32AddrMode_d,
                                      MxEncAddrMode_d<"dst">>;

def FMOVE32i_fp_l
    : MxFMove_EA_FP_MC<"l", 0b000, MxOp32AddrMode_i,
                       MxEncAddrMode_i<"src", 32>>;
def FMOVE32i_fp_s
    : MxFMove_EA_FP_MC<"s", 0b001, MxOp32AddrMode_i,
                       MxEncAddrMode_i<"src", 32>>;

// PC-relative effective addresses are valid sources but are not memory
// alterable destinations, so keep q only on the load definitions.
foreach AM = ["j", "o", "e", "p", "f", "q"] in {
  def FMOVE32 # AM # fp : MxFMove_EA_FP<"s", f32, 0b001,
      !cast<MxOpBundle>("MxOp32AddrMode_"#AM),
      !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#AM), MxOp32AddrMode_fpr>;
  def FMOVE64 # AM # fp : MxFMove_EA_FP<"d", f64, 0b101,
      !cast<MxOpBundle>("MxOp32AddrMode_"#AM),
      !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#AM), MxOp64AddrMode_fpr>;
}

foreach AM = ["j", "o", "e", "p", "f"] in {
  def FMOVE32fp_ # AM : MxFMove_FP_EA<"s", f32, 0b001,
      !cast<MxOpBundle>("MxOp32AddrMode_"#AM),
      !cast<MxEncMemOp>("MxMoveDstOpEnc_"#AM), MxOp32AddrMode_fpr>;
  def FMOVE64fp_ # AM : MxFMove_FP_EA<"d", f64, 0b101,
      !cast<MxOpBundle>("MxOp32AddrMode_"#AM),
      !cast<MxEncMemOp>("MxMoveDstOpEnc_"#AM), MxOp64AddrMode_fpr>;
}

// Long-integer memory transfers use format 000. These MC definitions cover
// the predecrement store and postincrement load forms used by the ROM, without
// advertising incomplete conversion patterns to code generation.
let mayLoad = 1 in
def FMOVE32o_fp_l
    : MxFMove_EA_FP_MC<"l", 0b000, MxOp32AddrMode_o,
                       MxEncAddrMode_o<"src">>;
// Original NeXT sources also load native 32-bit integers from absolute-long
// memory. Keep this MC-only and source-only until codegen models conversion.
def MxFMove32AbsLongOp : MxOpBundle<32, MxAbsAddrL, MxCP_AL>;
let mayLoad = 1 in
def FMOVE32b_fp_l
    : MxFMove_EA_FP_MC<"l", 0b000, MxFMove32AbsLongOp,
                       MxEncAddrMode_abs<"src", true>>;
let mayStore = 1 in
def FMOVE32fp_e_l
    : MxFMove_FP_EA_MC<"l", 0b000, MxOp32AddrMode_e,
                       MxEncAddrMode_e<"dst">>;

// Absolute address width is independent of the FPU data format. Keep these
// width-aware operands private to FMOVE so the MC-only records do not select
// code-generation patterns for absolute addresses.
def MxFMoveAbsWOp : MxOpBundle<32, MxAbsAddrW, MxCP_AL>;
def MxFMoveAbsLOp : MxOpBundle<32, MxAbsAddrL, MxCP_AL>;

// Integer-format FMOVE uses the B/W/L format selector for both register and
// memory operands.  Keep these MC-only until code generation models the
// conversions to and from the floating-point register format.
def FMOVEB_d_fp_MC
    : MxFMove_EA_FP_MC<"b", 0b110, MxOp32AddrMode_d,
                       MxEncAddrMode_d<"src">>;
def FMOVEW_d_fp_MC
    : MxFMove_EA_FP_MC<"w", 0b100, MxOp32AddrMode_d,
                       MxEncAddrMode_d<"src">>;
def FMOVEB_fp_d_MC
    : MxFMove_FP_EA_MC<"b", 0b110, MxOp32AddrMode_d,
                       MxEncAddrMode_d<"dst">>;
def FMOVEW_fp_d_MC
    : MxFMove_FP_EA_MC<"w", 0b100, MxOp32AddrMode_d,
                       MxEncAddrMode_d<"dst">>;

// FMOVE's integer format does not restrict the EA fields to memory widths:
// the immediate extension is sized by the source data format, while absolute
// address width remains an independent property of the address operand.
def FMOVEB_i_fp_MC
    : MxFMove_EA_FP_MC<"b", 0b110, MxOp8AddrMode_i,
                       MxEncAddrMode_i<"src", 8>>;
def FMOVEW_i_fp_MC
    : MxFMove_EA_FP_MC<"w", 0b100, MxOp16AddrMode_i,
                       MxEncAddrMode_i<"src", 16>>;

let mayLoad = 1 in {
foreach AM = ["j", "o", "e", "p", "f", "q"] in {
  def FMOVEB # AM # _fp_MC
      : MxFMove_EA_FP_MC<"b", 0b110,
                         !cast<MxOpBundle>("MxOp32AddrMode_"#AM),
                         !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#AM)>;
  def FMOVEW # AM # _fp_MC
      : MxFMove_EA_FP_MC<"w", 0b100,
                         !cast<MxOpBundle>("MxOp32AddrMode_"#AM),
                         !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#AM)>;
}
}

// The preexisting postincrement load and absolute-long load records cover o
// and absolute.L for the long-integer format.
let mayLoad = 1 in {
foreach AM = ["j", "e", "p", "f", "q"] in {
  def FMOVEL # AM # _fp_MC
      : MxFMove_EA_FP_MC<"l", 0b000,
                         !cast<MxOpBundle>("MxOp32AddrMode_"#AM),
                         !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#AM)>;
}
}

let mayStore = 1 in {
foreach AM = ["j", "o", "e", "p", "f"] in {
  def FMOVEB_fp_ # AM # _MC
      : MxFMove_FP_EA_MC<"b", 0b110,
                         !cast<MxOpBundle>("MxOp32AddrMode_"#AM),
                         !cast<MxEncMemOp>("MxMoveDstOpEnc_"#AM)>;
  def FMOVEW_fp_ # AM # _MC
      : MxFMove_FP_EA_MC<"w", 0b100,
                         !cast<MxOpBundle>("MxOp32AddrMode_"#AM),
                         !cast<MxEncMemOp>("MxMoveDstOpEnc_"#AM)>;
}
}

// The existing predecrement long-integer store covers e.
let mayStore = 1 in {
foreach AM = ["j", "o", "p", "f"] in {
  def FMOVEL_fp_ # AM # _MC
      : MxFMove_FP_EA_MC<"l", 0b000,
                         !cast<MxOpBundle>("MxOp32AddrMode_"#AM),
                         !cast<MxEncMemOp>("MxMoveDstOpEnc_"#AM)>;
}
}

let mayLoad = 1 in {
  def FMOVEBAbsW_fp_MC
      : MxFMove_EA_FP_MC<"b", 0b110, MxFMoveAbsWOp,
                         MxEncAddrMode_abs<"src">>;
  def FMOVEBAbsL_fp_MC
      : MxFMove_EA_FP_MC<"b", 0b110, MxFMoveAbsLOp,
                         MxEncAddrMode_abs<"src", true>>;
  def FMOVEWAbsW_fp_MC
      : MxFMove_EA_FP_MC<"w", 0b100, MxFMoveAbsWOp,
                         MxEncAddrMode_abs<"src">>;
  def FMOVEWAbsL_fp_MC
      : MxFMove_EA_FP_MC<"w", 0b100, MxFMoveAbsLOp,
                         MxEncAddrMode_abs<"src", true>>;
  def FMOVELAbsW_fp_MC
      : MxFMove_EA_FP_MC<"l", 0b000, MxFMoveAbsWOp,
                         MxEncAddrMode_abs<"src">>;
}
let mayStore = 1 in {
  def FMOVEB_fp_AbsW_MC
      : MxFMove_FP_EA_MC<"b", 0b110, MxFMoveAbsWOp,
                         MxEncAddrMode_abs<"dst">>;
  def FMOVEB_fp_AbsL_MC
      : MxFMove_FP_EA_MC<"b", 0b110, MxFMoveAbsLOp,
                         MxEncAddrMode_abs<"dst", true>>;
  def FMOVEW_fp_AbsW_MC
      : MxFMove_FP_EA_MC<"w", 0b100, MxFMoveAbsWOp,
                         MxEncAddrMode_abs<"dst">>;
  def FMOVEW_fp_AbsL_MC
      : MxFMove_FP_EA_MC<"w", 0b100, MxFMoveAbsLOp,
                         MxEncAddrMode_abs<"dst", true>>;
  def FMOVEL_fp_AbsW_MC
      : MxFMove_FP_EA_MC<"l", 0b000, MxFMoveAbsWOp,
                         MxEncAddrMode_abs<"dst">>;
  def FMOVEL_fp_AbsL_MC
      : MxFMove_FP_EA_MC<"l", 0b000, MxFMoveAbsLOp,
                         MxEncAddrMode_abs<"dst", true>>;
}

// FMOVE to and from an FPU control register also accepts absolute-long
// memory. The selector in the coprocessor extension remains independent of
// the effective-address field.
let mayLoad = 1 in
def FMOVE32AbsL_fpcs
    : MxFMove_EA_FSYS<MxFMoveAbsLOp, MxEncAddrMode_abs<"src", true>>;
let mayStore = 1 in
def FMOVE32fpcs_AbsL
    : MxFMove_FSYS_EA<MxFMoveAbsLOp, MxEncAddrMode_abs<"dst", true>>;

// Source-format FADD/FSUB support Dn direct for the integer formats as well as
// the existing immediate byte/word/long definitions below.
def FADD_B_d_FP
    : MxFAddSub_EA_FP_MC<"add", "b", 0b110, 0b0100010,
                         MxOp32AddrMode_d, MxEncAddrMode_d<"src">>;
def FADD_W_d_FP
    : MxFAddSub_EA_FP_MC<"add", "w", 0b100, 0b0100010,
                         MxOp32AddrMode_d, MxEncAddrMode_d<"src">>;
def FADD_L_d_FP
    : MxFAddSub_EA_FP_MC<"add", "l", 0b000, 0b0100010,
                         MxOp32AddrMode_d, MxEncAddrMode_d<"src">>;
def FSUB_B_d_FP
    : MxFAddSub_EA_FP_MC<"sub", "b", 0b110, 0b0101000,
                         MxOp32AddrMode_d, MxEncAddrMode_d<"src">>;
def FSUB_W_d_FP
    : MxFAddSub_EA_FP_MC<"sub", "w", 0b100, 0b0101000,
                         MxOp32AddrMode_d, MxEncAddrMode_d<"src">>;
def FSUB_L_d_FP
    : MxFAddSub_EA_FP_MC<"sub", "l", 0b000, 0b0101000,
                         MxOp32AddrMode_d, MxEncAddrMode_d<"src">>;

// Absolute-word and absolute-long S/D loads and stores are legal FMOVE EAs.
// Keep the additions MC-only; the existing patterned S/D forms above retain
// their established code-generation behavior.
let mayLoad = 1 in {
  def FMOVE32AbsW_fp_s_MC
      : MxFMove_EA_FP_MC<"s", 0b001, MxFMoveAbsWOp,
                         MxEncAddrMode_abs<"src">, MxOp32AddrMode_fpr>;
  def FMOVE32AbsL_fp_s_MC
      : MxFMove_EA_FP_MC<"s", 0b001, MxFMoveAbsLOp,
                         MxEncAddrMode_abs<"src", true>, MxOp32AddrMode_fpr>;
  def FMOVE64AbsW_fp_d_MC
      : MxFMove_EA_FP_MC<"d", 0b101, MxFMoveAbsWOp,
                         MxEncAddrMode_abs<"src">, MxOp64AddrMode_fpr>;
  def FMOVE64AbsL_fp_d_MC
      : MxFMove_EA_FP_MC<"d", 0b101, MxFMoveAbsLOp,
                         MxEncAddrMode_abs<"src", true>, MxOp64AddrMode_fpr>;
}
let mayStore = 1 in {
  def FMOVE32fp_s_AbsW_MC
      : MxFMove_FP_EA_MC<"s", 0b001, MxFMoveAbsWOp,
                         MxEncAddrMode_abs<"dst">, MxOp32AddrMode_fpr>;
  def FMOVE32fp_s_AbsL_MC
      : MxFMove_FP_EA_MC<"s", 0b001, MxFMoveAbsLOp,
                         MxEncAddrMode_abs<"dst", true>, MxOp32AddrMode_fpr>;
  def FMOVE64fp_d_AbsW_MC
      : MxFMove_FP_EA_MC<"d", 0b101, MxFMoveAbsWOp,
                         MxEncAddrMode_abs<"dst">, MxOp64AddrMode_fpr>;
  def FMOVE64fp_d_AbsL_MC
      : MxFMove_FP_EA_MC<"d", 0b101, MxFMoveAbsLOp,
                         MxEncAddrMode_abs<"dst", true>, MxOp64AddrMode_fpr>;
}

// X-format FMOVE uses all 80 bits of the FP register and converts to or from
// the full 12-byte memory representation. Add the missing data-alterable
// memory EAs as MC-only records; existing displacement and update forms above
// remain the same.
let mayLoad = 1 in {
  def FMOVE80j_fp_MC
      : MxFMove_EA_FP_MC<"x", 0b010, MxOp32AddrMode_j,
                         MxEncAddrMode_j<"src">, MxOp80AddrMode_fpr>;
  def FMOVE80e_fp_MC
      : MxFMove_EA_FP_MC<"x", 0b010, MxOp32AddrMode_e,
                         MxEncAddrMode_e<"src">, MxOp80AddrMode_fpr>;
  def FMOVE80f_fp_MC
      : MxFMove_EA_FP_MC<"x", 0b010, MxOp32AddrMode_f,
                         MxEncAddrMode_f<"src">, MxOp80AddrMode_fpr>;
  def FMOVE80AbsW_fp_MC
      : MxFMove_EA_FP_MC<"x", 0b010, MxFMoveAbsWOp,
                         MxEncAddrMode_abs<"src">, MxOp80AddrMode_fpr>;
  def FMOVE80AbsL_fp_MC
      : MxFMove_EA_FP_MC<"x", 0b010, MxFMoveAbsLOp,
                         MxEncAddrMode_abs<"src", true>, MxOp80AddrMode_fpr>;
}
let mayStore = 1 in {
  def FMOVE80fp_j_MC
      : MxFMove_FP_EA_MC<"x", 0b010, MxOp32AddrMode_j,
                         MxEncAddrMode_j<"dst">, MxOp80AddrMode_fpr>;
  def FMOVE80fp_o_MC
      : MxFMove_FP_EA_MC<"x", 0b010, MxOp32AddrMode_o,
                         MxEncAddrMode_o<"dst">, MxOp80AddrMode_fpr>;
  def FMOVE80fp_f_MC
      : MxFMove_FP_EA_MC<"x", 0b010, MxOp32AddrMode_f,
                         MxEncAddrMode_f<"dst">, MxOp80AddrMode_fpr>;
  def FMOVE80fp_AbsW_MC
      : MxFMove_FP_EA_MC<"x", 0b010, MxFMoveAbsWOp,
                         MxEncAddrMode_abs<"dst">, MxOp80AddrMode_fpr>;
  def FMOVE80fp_AbsL_MC
      : MxFMove_FP_EA_MC<"x", 0b010, MxFMoveAbsLOp,
                         MxEncAddrMode_abs<"dst", true>, MxOp80AddrMode_fpr>;
}

// Full-precision transfers preserve the physical 80-bit registers across ABI
// calls.  The memory format occupies 12 bytes; the spill slot may be padded.
def FMOVE80p_fp : MxFMove_EA_FP<"x", f80, 0b010, MxOp32AddrMode_p,
                                 MxMoveSrcOpEnc_p, MxOp80AddrMode_fpr>;
def FMOVE80fp_p : MxFMove_FP_EA<"x", f80, 0b010, MxOp32AddrMode_p,
                                 MxMoveDstOpEnc_p, MxOp80AddrMode_fpr>;
def FMOVE80o_fp : MxFMove_EA_FP<"x", f80, 0b010, MxOp32AddrMode_o,
                                 MxMoveSrcOpEnc_o, MxOp80AddrMode_fpr>;
def FMOVE80fp_e : MxFMove_FP_EA<"x", f80, 0b010, MxOp32AddrMode_e,
                                 MxMoveDstOpEnc_e, MxOp80AddrMode_fpr>;

//===----------------------------------------------------------------------===//
// FMOVEM and floating-point coprocessor control instructions
//===----------------------------------------------------------------------===//

class MxFMovemData_MR<MxOpBundle EAOp, MxEncMemOp EAEnc,
                      bits<2> Mode, Operand MaskOp>
    : MxInst<(outs), (ins EAOp.Op:$dst, MaskOp:$mask),
             "fmovem.x\t$mask, $dst", []> {
  let Predicates = [AtLeastM68881];
  let mayStore = 1;
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, EAEnc.EA),
    (descend 0b11, 0b1, Mode, 0b000, (operand "$mask", 8)),
    EAEnc.Supplement
  );
}

class MxFMovemData_RM<MxOpBundle EAOp, MxEncMemOp EAEnc,
                      bits<2> Mode, Operand MaskOp>
    : MxInst<(outs), (ins EAOp.Op:$src, MaskOp:$mask),
             "fmovem.x\t$src, $mask", []> {
  let Predicates = [AtLeastM68881];
  let mayLoad = 1;
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, EAEnc.EA),
    (descend 0b11, 0b0, Mode, 0b000, (operand "$mask", 8)),
    EAEnc.Supplement
  );
}

// The static mask's bit order depends on the addressing mode: predecrement
// uses FP7..FP0, while postincrement and control modes use FP0..FP7.
def FMOVEMX_e_M
    : MxFMovemData_MR<MxOp32AddrMode_e, MxEncAddrMode_e<"dst">,
                      0b00, MxFPMoveMask>;
def FMOVEMX_o_M
    : MxFMovemData_RM<MxOp32AddrMode_o, MxEncAddrMode_o<"src">,
                      0b10, MxInverseFPMoveMask>;
def FMOVEMX_p_M
    : MxFMovemData_MR<MxOp32AddrMode_p, MxEncAddrMode_p<"dst">,
                      0b10, MxInverseFPMoveMask>;
def FMOVEMX_p_R
    : MxFMovemData_RM<MxOp32AddrMode_p, MxEncAddrMode_p<"src">,
                      0b10, MxInverseFPMoveMask>;

// Control effective addresses are shared by static FMOVEM.X in both
// directions. These MC-only forms fill the indirect and absolute gaps while
// retaining the existing displacement/update forms.
def FMOVEMX_j_R
    : MxFMovemData_RM<MxOp32AddrMode_j, MxEncAddrMode_j<"src">,
                      0b10, MxInverseFPMoveMask>;
def FMOVEMXAbsW_R
    : MxFMovemData_RM<MxFMoveAbsWOp, MxEncAddrMode_abs<"src">,
                      0b10, MxInverseFPMoveMask>;
def FMOVEMXAbsL_R
    : MxFMovemData_RM<MxFMoveAbsLOp, MxEncAddrMode_abs<"src", true>,
                      0b10, MxInverseFPMoveMask>;
def FMOVEMX_j_M
    : MxFMovemData_MR<MxOp32AddrMode_j, MxEncAddrMode_j<"dst">,
                      0b10, MxInverseFPMoveMask>;
def FMOVEMXAbsW_M
    : MxFMovemData_MR<MxFMoveAbsWOp, MxEncAddrMode_abs<"dst">,
                      0b10, MxInverseFPMoveMask>;
def FMOVEMXAbsL_M
    : MxFMovemData_MR<MxFMoveAbsLOp, MxEncAddrMode_abs<"dst", true>,
                      0b10, MxInverseFPMoveMask>;

// Dynamic FMOVEM.X lists take their register number from Dn. The extension
// word keeps only Dn[2:0] in bits 6:4; bit 7 and bits 3:0 are reserved zeroes.
class MxFMovemDynamic_MR<MxOpBundle EAOp, MxEncMemOp EAEnc, bits<2> Mode>
    : MxInst<(outs), (ins EAOp.Op:$dst, MxOp32AddrMode_d.Op:$mask),
             "fmovem.x\t$mask, $dst", []> {
  let Predicates = [AtLeastM68881];
  let mayStore = 1;
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, EAEnc.EA),
    (descend 0b11, 0b1, Mode, 0b0000, (operand "$mask", 3), 0b0000),
    EAEnc.Supplement
  );
}

class MxFMovemDynamic_RM<MxOpBundle EAOp, MxEncMemOp EAEnc,
                        bits<2> Mode>
    : MxInst<(outs), (ins EAOp.Op:$src, MxOp32AddrMode_d.Op:$mask),
             "fmovem.x\t$src, $mask", []> {
  let Predicates = [AtLeastM68881];
  let mayLoad = 1;
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, EAEnc.EA),
    (descend 0b11, 0b0, Mode, 0b0000, (operand "$mask", 3), 0b0000),
    EAEnc.Supplement
  );
}

// The dynamic list can use the same control EAs as the static list. Only
// register-to-memory supports predecrement; only memory-to-register supports
// postincrement.
def FMOVEMX_dynamic_e_M
    : MxFMovemDynamic_MR<MxOp32AddrMode_e, MxEncAddrMode_e<"dst">, 0b01>;
def FMOVEMX_dynamic_j_M
    : MxFMovemDynamic_MR<MxOp32AddrMode_j, MxEncAddrMode_j<"dst">, 0b11>;
def FMOVEMX_dynamic_p_M
    : MxFMovemDynamic_MR<MxOp32AddrMode_p, MxEncAddrMode_p<"dst">, 0b11>;
def FMOVEMX_dynamicAbsW_M
    : MxFMovemDynamic_MR<MxFMoveAbsWOp, MxEncAddrMode_abs<"dst">, 0b11>;
def FMOVEMX_dynamicAbsL_M
    : MxFMovemDynamic_MR<MxFMoveAbsLOp,
                         MxEncAddrMode_abs<"dst", true>, 0b11>;
def FMOVEMX_dynamic_o_R
    : MxFMovemDynamic_RM<MxOp32AddrMode_o, MxEncAddrMode_o<"src">, 0b11>;
def FMOVEMX_dynamic_j_R
    : MxFMovemDynamic_RM<MxOp32AddrMode_j, MxEncAddrMode_j<"src">, 0b11>;
def FMOVEMX_dynamic_p_R
    : MxFMovemDynamic_RM<MxOp32AddrMode_p, MxEncAddrMode_p<"src">, 0b11>;
def FMOVEMX_dynamicAbsW_R
    : MxFMovemDynamic_RM<MxFMoveAbsWOp, MxEncAddrMode_abs<"src">, 0b11>;
def FMOVEMX_dynamicAbsL_R
    : MxFMovemDynamic_RM<MxFMoveAbsLOp,
                         MxEncAddrMode_abs<"src", true>, 0b11>;

class MxFMovemControl_MR<MxOpBundle EAOp, MxEncMemOp EAEnc>
    : MxInst<(outs), (ins EAOp.Op:$dst, MxFPUControlMask:$mask),
             "fmovem.l\t$mask, $dst", []> {
  let Predicates = [AtLeastM68881];
  let mayStore = 1;
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, EAEnc.EA),
    (descend 0b10, 0b1, (operand "$mask", 3), 0b0000000000),
    EAEnc.Supplement
  );
}

class MxFMovemControl_RM<MxOpBundle EAOp, MxEncMemOp EAEnc>
    : MxInst<(outs), (ins EAOp.Op:$src, MxFPUControlMask:$mask),
             "fmovem.l\t$src, $mask", []> {
  let Predicates = [AtLeastM68881];
  let mayLoad = 1;
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, EAEnc.EA),
    (descend 0b10, 0b0, (operand "$mask", 3), 0b0000000000),
    EAEnc.Supplement
  );
}

// A memory FMOVEM control mask shares its selector bits with scalar FMOVE
// control-register transfers. Keep update and displacement FMOVEM in a
// fallback decoder table so scalar FPCR/FPSR encodings keep their canonical
// disassembly while multi-register masks still reach FMOVEM.
let DecoderNamespace = "FPUControl" in {
def FMOVEML_e_C
    : MxFMovemControl_MR<MxOp32AddrMode_e, MxEncAddrMode_e<"dst">>;
def FMOVEML_o_C
    : MxFMovemControl_RM<MxOp32AddrMode_o, MxEncAddrMode_o<"src">>;
def FMOVEML_p_C
    : MxFMovemControl_MR<MxOp32AddrMode_p, MxEncAddrMode_p<"dst">>;
def FMOVEML_p_R
    : MxFMovemControl_RM<MxOp32AddrMode_p, MxEncAddrMode_p<"src">>;
}

// FINT's memory form uses the source data format in the extension word and
// the normal EA encoding. Keep the MC-only definition separate from the
// register-to-register form so its EA semantics are explicit.
class MxFINT_EA_FP_MC<string Size, bits<3> Format,
                      MxOpBundle EAOp, MxEncMemOp EAEnc>
    : MxInst<(outs MxOp32AddrMode_fpr.Op:$dst), (ins EAOp.Op:$src),
             "fint."#Size#"\t$src, $dst", []> {
  let Defs = [FPS];
  let Uses = [FPC];
  let Predicates = [AtLeastM68881OrFPUEmulationOrM68060];
  let mayLoad = 1;
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, EAEnc.EA),
    (descend 0b010, Format, (operand "$dst", 3), 0b0000001),
    EAEnc.Supplement
  );
}

def FINT_D_p_FP
    : MxFINT_EA_FP_MC<"d", 0b101, MxOp32AddrMode_p,
                      MxEncAddrMode_p<"src">>;

class MxFPUCoprocessorOp<dag outs, dag ins, string asm>
    : MxInst<outs, ins, asm, []> {
  let Predicates = [AtLeastM68881];
}

def FNOP : MxFPUCoprocessorOp<(outs), (ins), "fnop"> {
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b010, 0b000000),
    0b0000000000000000
  );
}

// FTST.X reads an FP register with R/M clear.  The otherwise unused
// destination field is reserved zeroes; the operation mode is 0b0111010.
def FTST80fp
    : MxFPUCoprocessorOp<(outs), (ins MxOp80AddrMode_fpr.Op:$src),
                         "ftst.x\t$src"> {
  let Defs = [FPS];
  let Uses = [FPC];
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, 0b000000),
    (descend 0b0, 0b0, 0b0, (operand "$src", 3), 0b000, 0b0111010)
  );
}

class MxFStateOp<MxOpBundle EAOp, MxEncMemOp EAEnc,
                 bits<3> Operation, bit Load>
    : MxFPUCoprocessorOp<(outs), (ins EAOp.Op:$ea),
                         !if(Load, "frestore\t$ea", "fsave\t$ea")> {
  let mayLoad = Load;
  let mayStore = !not(Load);
  let Inst = (ascend
    (descend 0b1111, 0b001, Operation, EAEnc.EA),
    EAEnc.Supplement
  );
}

def FSAVE_e : MxFStateOp<MxOp32AddrMode_e, MxEncAddrMode_e<"ea">,
                         0b100, false>;
def FSAVE_j : MxFStateOp<MxOp32AddrMode_j, MxEncAddrMode_j<"ea">,
                         0b100, false>;
def FSAVE_p : MxFStateOp<MxOp32AddrMode_p, MxEncAddrMode_p<"ea">,
                         0b100, false>;
def FSAVE_f : MxFStateOp<MxOp32AddrMode_f, MxEncAddrMode_f<"ea">,
                         0b100, false>;
def FSAVE_b : MxFStateOp<MxOp32AddrMode_b, MxEncAddrMode_abs<"ea", true>,
                         0b100, false>;

def FRESTORE_o : MxFStateOp<MxOp32AddrMode_o, MxEncAddrMode_o<"ea">,
                            0b101, true>;
def FRESTORE_j : MxFStateOp<MxOp32AddrMode_j, MxEncAddrMode_j<"ea">,
                            0b101, true>;
def FRESTORE_p : MxFStateOp<MxOp32AddrMode_p, MxEncAddrMode_p<"ea">,
                            0b101, true>;
def FRESTORE_f : MxFStateOp<MxOp32AddrMode_f, MxEncAddrMode_f<"ea">,
                            0b101, true>;
def FRESTORE_b : MxFStateOp<MxOp32AddrMode_b, MxEncAddrMode_abs<"ea", true>,
                            0b101, true>;
def FRESTORE_q : MxFStateOp<MxOp32AddrMode_q, MxEncAddrMode_q<"ea">,
                            0b101, true>;
def FRESTORE_k : MxFStateOp<MxOp32AddrMode_k, MxEncAddrMode_k<"ea">,
                            0b101, true>;

class MxFCmp_FF<MxOpBundle FPOp = MxOp80AddrMode_fpr>
    : MxFPUCoprocessorOp<(outs),
                         (ins FPOp.Op:$src, FPOp.Op:$dst),
                         "fcmp.x\t$src, $dst"> {
  let Defs = [FPS];
  let Uses = [FPC];
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, 0b000000),
    (descend 0b0, 0b0, 0b0,
               (operand "$src", 3), (operand "$dst", 3), 0b0111000)
  );
}
def FCMP80fp_fp : MxFCmp_FF<>;
let isCodeGenOnly = 1 in {
  def FCMP32fp_fp : MxFCmp_FF<MxOp32AddrMode_fpr> {
    let Pattern = [(set FPS, (MxFCmp f32:$src, f32:$dst))];
  }
  def FCMP64fp_fp : MxFCmp_FF<MxOp64AddrMode_fpr> {
    let Pattern = [(set FPS, (MxFCmp f64:$src, f64:$dst))];
  }
}

class MxFScc_R<string CC, bits<5> Condition>
    : MxFPUCoprocessorOp<(outs MxDRD8:$dst), (ins), "fs"#CC#"\t$dst"> {
  let Uses = [FPS];
  let Pattern = [(set i8:$dst, (MxFSetCC !cast<PatLeaf>("MxFCOND"#CC), FPS))];
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b001, MxEncAddrMode_d<"dst">.EA),
    (descend 0b0000000000, 0b0, Condition)
  );
}
def MxFCONDeq  : PatLeaf<(i8 1)>;
def MxFCONDogt : PatLeaf<(i8 2)>;
def MxFCONDoge : PatLeaf<(i8 3)>;
def MxFCONDolt : PatLeaf<(i8 4)>;
def MxFCONDole : PatLeaf<(i8 5)>;
def MxFCONDogl : PatLeaf<(i8 6)>;
def MxFCONDor  : PatLeaf<(i8 7)>;
def MxFCONDun  : PatLeaf<(i8 8)>;
def MxFCONDueq : PatLeaf<(i8 9)>;
def MxFCONDugt : PatLeaf<(i8 10)>;
def MxFCONDuge : PatLeaf<(i8 11)>;
def MxFCONDult : PatLeaf<(i8 12)>;
def MxFCONDule : PatLeaf<(i8 13)>;
def MxFCONDne  : PatLeaf<(i8 14)>;

def FSEQ8d  : MxFScc_R<"eq",  0b00001>;
def FSOGT8d : MxFScc_R<"ogt", 0b00010>;
def FSOGE8d : MxFScc_R<"oge", 0b00011>;
def FSOLT8d : MxFScc_R<"olt", 0b00100>;
def FSOLE8d : MxFScc_R<"ole", 0b00101>;
def FSOGL8d : MxFScc_R<"ogl", 0b00110>;
def FSOR8d  : MxFScc_R<"or",  0b00111>;
def FSUN8d  : MxFScc_R<"un",  0b01000>;
def FSUEQ8d : MxFScc_R<"ueq", 0b01001>;
def FSUGT8d : MxFScc_R<"ugt", 0b01010>;
def FSUGE8d : MxFScc_R<"uge", 0b01011>;
def FSULT8d : MxFScc_R<"ult", 0b01100>;
def FSULE8d : MxFScc_R<"ule", 0b01101>;
def FSNE8d  : MxFScc_R<"ne",  0b01110>;
