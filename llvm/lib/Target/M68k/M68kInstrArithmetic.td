//===-- M68kInstrArithmetic.td - Integer Arith Instrs ------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// This file describes the integer arithmetic instructions in the M68k
/// architecture. Here is the current status of the file:
///
///  Machine:
///
///    ADD       [~]   ADDA      [~]   ADDI        [~]   ADDQ [~]   ADDX [~]
///    CLR       [~]   CMP       [~]   CMPA        [~]   CMPI [~]   CMPM [X]
///    CMP2      [ ]   DIVS/DIVU [~]   DIVSL/DIVUL [ ]   EXT  [~]   EXTB [X]
///    MULS/MULU [~]   NEG       [~]   NEGX        [~]   NOT  [~]   SUB  [~]
///    SUBA      [~]   SUBI      [~]   SUBQ        [~]   SUBX [~]
///
///  Map:
///
///   [ ] - was not touched at all
///   [!] - requires extarnal stuff implemented
///   [~] - functional implementation
///   [X] - complete implementation
///
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
// OPMODE Encoding
//===----------------------------------------------------------------------===//
class MxOpModeEncoding<bits<3> encoding> {
  bits<3> Value = encoding;
}

// op EA, Dn
def MxOpMode8_d_EA  : MxOpModeEncoding<0b000>;
def MxOpMode16_d_EA : MxOpModeEncoding<0b001>;
def MxOpMode32_d_EA : MxOpModeEncoding<0b010>;

// op Dn, EA
def MxOpMode8_EA_d  : MxOpModeEncoding<0b100>;
def MxOpMode16_EA_d : MxOpModeEncoding<0b101>;
def MxOpMode32_EA_d : MxOpModeEncoding<0b110>;

// op EA, An
def MxOpMode16_a_EA : MxOpModeEncoding<0b011>;
def MxOpMode32_a_EA : MxOpModeEncoding<0b111>;

// Logical immediates use the complete encoded field as their accepted range:
// signed negative values and unsigned positive values are both valid. Keep
// these parser match classes separate from the generic immediate operands,
// which do not check that a constant fits before encoding.
def MxLogicalImm8Class : AsmOperandClass {
  let Name = "LogicalImm8";
  let PredicateMethod = "isLogicalImm8";
  let RenderMethod = "addImmOperands";
  let ParserMethod = "parseImm";
  let SuperClasses = [MxImm];
}

def MxLogicalImm16Class : AsmOperandClass {
  let Name = "LogicalImm16";
  let PredicateMethod = "isLogicalImm16";
  let RenderMethod = "addImmOperands";
  let ParserMethod = "parseImm";
  let SuperClasses = [MxImm];
}

def MxLogicalImm32Class : AsmOperandClass {
  let Name = "LogicalImm32";
  let PredicateMethod = "isLogicalImm32";
  let RenderMethod = "addImmOperands";
  let ParserMethod = "parseImm";
  let SuperClasses = [MxImm];
}

def MxLogicalImm8Op : MxOp<i8, MxSize8, "i"> {
  let OperandType = "OPERAND_IMMEDIATE";
  let PrintMethod = "printImmediate";
  let ParserMatchClass = MxLogicalImm8Class;
}

def MxLogicalImm16Op : MxOp<i16, MxSize16, "i"> {
  let OperandType = "OPERAND_IMMEDIATE";
  let PrintMethod = "printImmediate";
  let ParserMatchClass = MxLogicalImm16Class;
}

def MxLogicalImm32Op : MxOp<i32, MxSize32, "i"> {
  let OperandType = "OPERAND_IMMEDIATE";
  let PrintMethod = "printImmediate";
  let ParserMatchClass = MxLogicalImm32Class;
}

//===----------------------------------------------------------------------===//
// Encoding
//===----------------------------------------------------------------------===//

let Defs = [CCR] in {
let Constraints = "$src = $dst" in {

/// Encoding for Normal forms
/// ----------------------------------------------------
///  F  E  D  C | B  A  9 | 8  7  6 | 5  4  3 | 2  1  0
/// ----------------------------------------------------
///             |         |         | EFFECTIVE ADDRESS
///  x  x  x  x |   REG   | OP MODE |   MODE  |   REG
/// ----------------------------------------------------

// $reg, $ccr <- $reg op $reg
class MxBiArOp_R_RR_xEA<string MN, SDNode NODE, MxType DST_TYPE, MxType SRC_TYPE,
                        bits<4> CMD>
    : MxInst<(outs DST_TYPE.ROp:$dst), (ins DST_TYPE.ROp:$src, SRC_TYPE.ROp:$opd),
             MN#"."#DST_TYPE.Prefix#"\t$opd, $dst",
             [(set DST_TYPE.VT:$dst, CCR, (NODE DST_TYPE.VT:$src, SRC_TYPE.VT:$opd))]> {
  let Inst = (descend
    CMD, (operand "$dst", 3),
    !cast<MxOpModeEncoding>("MxOpMode"#DST_TYPE.Size#"_"#DST_TYPE.RLet#"_EA").Value,
    !cond(
      !eq(SRC_TYPE.RLet, "r") : (descend 0b00, (operand "$opd", 4)),
      !eq(SRC_TYPE.RLet, "d") : (descend 0b000, (operand "$opd", 3))
    )
  );
}

/// This Op is similar to the one above except it uses reversed opmode, some
/// commands(e.g. eor) do not support dEA or rEA modes and require EAd for
/// register only operations.
/// NOTE when using dd commands it is irrelevant which opmode to use(as it seems)
/// but some opcodes support address register and some do not which creates this
/// mess.
class MxBiArOp_R_RR_EAd<string MN, SDNode NODE, MxType TYPE, bits<4> CMD>
    : MxInst<(outs TYPE.ROp:$dst), (ins TYPE.ROp:$src, TYPE.ROp:$opd),
             MN#"."#TYPE.Prefix#"\t$opd, $dst",
             [(set TYPE.VT:$dst, CCR, (NODE TYPE.VT:$src, TYPE.VT:$opd))]> {
  let Inst = (descend
    CMD, (operand "$opd", 3),
    !cast<MxOpModeEncoding>("MxOpMode"#TYPE.Size#"_EA_"#TYPE.RLet).Value,
    /*Destination can only be a data register*/
    /*MODE*/0b000,
    /*REGISTER*/(operand "$dst", 3));
}

let mayLoad = 1 in
class MxBiArOp_R_RM<string MN, SDNode NODE, MxType TYPE, MxOperand OPD, ComplexPattern PAT,
                    bits<4> CMD, MxEncMemOp SRC_ENC>
    : MxInst<(outs TYPE.ROp:$dst), (ins TYPE.ROp:$src, OPD:$opd),
             MN#"."#TYPE.Prefix#"\t$opd, $dst",
             [(set TYPE.VT:$dst, CCR, (NODE TYPE.VT:$src, (TYPE.Load PAT:$opd)))]> {
  let Inst = (ascend
    (descend CMD, (operand "$dst", 3),
             !cast<MxOpModeEncoding>("MxOpMode"#TYPE.Size#"_"#TYPE.RLet#"_EA").Value,
             SRC_ENC.EA),
    SRC_ENC.Supplement
  );
}

/// Encoding for Immediate forms
/// ---------------------------------------------------
///  F  E  D  C  B  A  9  8 | 7  6 | 5  4  3 | 2  1  0
/// ---------------------------------------------------
///                         |      | EFFECTIVE ADDRESS
///  x  x  x  x  x  x  x  x | SIZE |   MODE  |   REG
/// ---------------------------------------------------
///     16-BIT WORD DATA    |     8-BIT BYTE DATA
/// ---------------------------------------------------
///                 32-BIT LONG DATA
/// ---------------------------------------------------
/// NOTE It is used to store an immediate to memory, imm-to-reg are handled with
/// normal version

// $reg <- $reg op $imm
class MxBiArOp_R_RI_xEA<string MN, SDNode NODE, MxType TYPE, bits<4> CMD>
    : MxInst<(outs TYPE.ROp:$dst), (ins TYPE.ROp:$src, TYPE.IOp:$opd),
             MN#"."#TYPE.Prefix#"\t$opd, $dst",
             [(set TYPE.VT:$dst, CCR, (NODE TYPE.VT:$src, TYPE.IPat:$opd))]> {
  let Inst = (ascend
    (descend CMD, (operand "$dst", 3),
             !cast<MxOpModeEncoding>("MxOpMode"#TYPE.Size#"_"#TYPE.RLet#"_EA").Value,
             MxEncAddrMode_i<"opd", TYPE.Size>.EA),
    MxEncAddrMode_i<"opd", TYPE.Size>.Supplement
  );
}

// Again, there are two ways to write an immediate to Dn register either dEA
// opmode or using *I encoding, and again some instructions also support address
// registers some do not.
class MxBiArOp_R_RI<string MN, SDNode NODE, MxType TYPE, bits<4> CMD,
                    MxOperand IMM = TYPE.IOp>
    : MxInst<(outs TYPE.ROp:$dst), (ins TYPE.ROp:$src, IMM:$opd),
             MN#"i."#TYPE.Prefix#"\t$opd, $dst",
             [(set TYPE.VT:$dst, CCR, (NODE TYPE.VT:$src, TYPE.IPat:$opd))]> {
  let Inst = (ascend
    (descend 0b0000, CMD,
             !cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
             // The destination cannot be address register, so it's always
             // the MODE for data register direct mode.
             /*MODE*/0b000,
             /*REGISTER*/(operand "$dst", 3)),
    // Source (i.e. immediate value) encoding
    MxEncAddrMode_i<"opd", TYPE.Size>.Supplement
  );
}

// Dedicated ADDI/SUBI/ANDI data-register encodings are useful to MC clients,
// while code generation continues to use the generic arithmetic
// effective-address immediate forms above.
class MxBiArOp_R_RI_NoPattern<string MN, SDNode NODE, MxType TYPE,
                             bits<4> CMD, MxOperand IMM = TYPE.IOp>
    : MxBiArOp_R_RI<MN, NODE, TYPE, CMD, IMM> {
  let Pattern = [];
}
} // Constraints

let mayLoad = 1, mayStore = 1 in {

// FIXME MxBiArOp_FMR/FMI cannot consume CCR from MxAdd/MxSub which leads for
// MxAdd to survive the match and subsequent mismatch.
class MxBiArOp_MR<string MN, MxType TYPE,
                  MxOperand MEMOpd, bits<4> CMD, MxEncMemOp DST_ENC>
    : MxInst<(outs), (ins MEMOpd:$dst, TYPE.ROp:$opd),
             MN#"."#TYPE.Prefix#"\t$opd, $dst", []> {
  let Inst = (ascend
    (descend CMD, (operand "$opd", 3),
             !cast<MxOpModeEncoding>("MxOpMode"#TYPE.Size#"_EA_"#TYPE.RLet).Value,
             DST_ENC.EA),
    DST_ENC.Supplement
  );
}

class MxBiArOp_MI<string MN, MxType TYPE,
                  MxOperand MEMOpd, bits<4> CMD, MxEncMemOp DST_ENC,
                  MxOperand IMM = TYPE.IOp>
    : MxInst<(outs), (ins MEMOpd:$dst, IMM:$opd),
             MN#"."#TYPE.Prefix#"\t$opd, $dst", []> {
  let Inst = (ascend
    (descend 0b0000, CMD,
             !cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
             DST_ENC.EA),
    // Source (i.e. immediate value) encoding
    MxEncAddrMode_i<"opd", TYPE.Size>.Supplement,
    // Destination encoding
    DST_ENC.Supplement
  );
}
} // mayLoad, mayStore
} // Defs = [CCR]

multiclass MxBiArOp_DF<string MN, SDNode NODE, bit isComm,
                       bits<4> CMD, bits<4> CMDI,
                       bit isARSourceLegal = 1> {

  foreach SZ = [8, 16, 32] in {
    // op $mem, $reg
    def NAME#SZ#"dk"  : MxBiArOp_R_RM<MN, NODE,
                                      !cast<MxType>("MxType"#SZ#"d"),
                                      !cast<MxType>("MxType"#SZ).KOp,
                                      !cast<MxType>("MxType"#SZ).KPat,
                                      CMD, MxEncAddrMode_k<"opd">>;

    def NAME#SZ#"dq"  : MxBiArOp_R_RM<MN, NODE,
                                      !cast<MxType>("MxType"#SZ#"d"),
                                      !cast<MxType>("MxType"#SZ).QOp,
                                      !cast<MxType>("MxType"#SZ).QPat,
                                      CMD, MxEncAddrMode_q<"opd">>;

    def NAME#SZ#"dp"  : MxBiArOp_R_RM<MN, NODE,
                                      !cast<MxType>("MxType"#SZ#"d"),
                                      !cast<MxType>("MxType"#SZ).POp,
                                      !cast<MxType>("MxType"#SZ).PPat,
                                      CMD, MxEncAddrMode_p<"opd">>;

    def NAME#SZ#"df"  : MxBiArOp_R_RM<MN, NODE,
                                      !cast<MxType>("MxType"#SZ#"d"),
                                      !cast<MxType>("MxType"#SZ).FOp,
                                      !cast<MxType>("MxType"#SZ).FPat,
                                      CMD, MxEncAddrMode_f<"opd">>;

    def NAME#SZ#"dj"  : MxBiArOp_R_RM<MN, NODE,
                                      !cast<MxType>("MxType"#SZ#"d"),
                                      !cast<MxType>("MxType"#SZ).JOp,
                                      !cast<MxType>("MxType"#SZ).JPat,
                                      CMD, MxEncAddrMode_j<"opd">>;
    // op $imm, $reg
    def NAME#SZ#"di"  : MxBiArOp_R_RI_xEA<MN, NODE,
                                          !cast<MxType>("MxType"#SZ#"d"),
                                          CMD>;
    // op $reg, $mem
    def NAME#SZ#"pd"  : MxBiArOp_MR<MN,
                                    !cast<MxType>("MxType"#SZ#"d"),
                                    !cast<MxType>("MxType"#SZ).POp,
                                    CMD, MxEncAddrMode_p<"dst">>;

    def NAME#SZ#"fd"  : MxBiArOp_MR<MN,
                                    !cast<MxType>("MxType"#SZ#"d"),
                                    !cast<MxType>("MxType"#SZ).FOp,
                                    CMD, MxEncAddrMode_f<"dst">>;

    def NAME#SZ#"jd"  : MxBiArOp_MR<MN,
                                    !cast<MxType>("MxType"#SZ#"d"),
                                    !cast<MxType>("MxType"#SZ).JOp,
                                    CMD, MxEncAddrMode_j<"dst">>;
    // op $imm, $mem
    def NAME#SZ#"pi"  : MxBiArOp_MI<MN,
                                    !cast<MxType>("MxType"#SZ),
                                    !cast<MxType>("MxType"#SZ).POp,
                                    CMDI, MxEncAddrMode_p<"dst">>;

    def NAME#SZ#"fi"  : MxBiArOp_MI<MN,
                                    !cast<MxType>("MxType"#SZ),
                                    !cast<MxType>("MxType"#SZ).FOp,
                                    CMDI, MxEncAddrMode_f<"dst">>;

    def NAME#SZ#"ji"  : MxBiArOp_MI<MN,
                                    !cast<MxType>("MxType"#SZ),
                                    !cast<MxType>("MxType"#SZ).JOp,
                                    CMDI, MxEncAddrMode_j<"dst">>;
    // op $reg, $reg
    let isCommutable = isComm in
    def NAME#SZ#"dd" : MxBiArOp_R_RR_xEA<MN, NODE,
                                         !cast<MxType>("MxType"#SZ#"d"),
                                         !cast<MxType>("MxType"#SZ#"d"),
                                         CMD>;
  } // foreach SZ

  if isARSourceLegal then
    foreach SZ = [16, 32] in
    def NAME#SZ#"dr" : MxBiArOp_R_RR_xEA<MN, NODE,
                                         !cast<MxType>("MxType"#SZ#"d"),
                                         !cast<MxType>("MxType"#SZ#"r"),
                                         CMD>;

} // MxBiArOp_DF


// These special snowflakes allowed to match address registers but since *A
// operations do not produce CCR we should not match them against Mx nodes that
// produce it.
let Pattern = [(null_frag)] in
multiclass MxBiArOp_AF<string MN, SDNode NODE, bits<4> CMD> {

  def NAME#"32ak" : MxBiArOp_R_RM<MN, NODE, MxType32a, MxType32.KOp, MxType32.KPat,
                                  CMD, MxEncAddrMode_k<"opd">>;
  def NAME#"32aq" : MxBiArOp_R_RM<MN, NODE, MxType32a, MxType32.QOp, MxType32.QPat,
                                  CMD, MxEncAddrMode_q<"opd">>;
  def NAME#"32af" : MxBiArOp_R_RM<MN, NODE, MxType32a, MxType32.FOp, MxType32.FPat,
                                  CMD, MxEncAddrMode_f<"opd">>;
  def NAME#"32ap" : MxBiArOp_R_RM<MN, NODE, MxType32a, MxType32.POp, MxType32.PPat,
                                  CMD, MxEncAddrMode_p<"opd">>;
  def NAME#"32aj" : MxBiArOp_R_RM<MN, NODE, MxType32a, MxType32.JOp, MxType32.JPat,
                                  CMD, MxEncAddrMode_j<"opd">>;
  def NAME#"32ab" : MxBiArOp_R_RM<MN, NODE, MxType32a, MxType32.BOp, MxType32.BPat,
                                  CMD, MxEncAddrMode_abs<"opd", true>>;
  def NAME#"32ai" : MxBiArOp_R_RI_xEA<MN, NODE, MxType32a, CMD>;

  def NAME#"32ar" : MxBiArOp_R_RR_xEA<MN, NODE, MxType32a, MxType32r, CMD>;

} // MxBiArOp_AF

// NOTE These naturally produce CCR

//===----------------------------------------------------------------------===//
// Add/Sub
//===----------------------------------------------------------------------===//

defm ADD : MxBiArOp_DF<"add",  MxAdd, 1, 0xD, 0x6>;
let Defs = []<Register> in
defm ADD : MxBiArOp_AF<"adda", MxAdd, 0xD>;
// Keep dedicated ADDI data-register forms distinct from ADD with an immediate
// effective-address source. Legacy ADDI spellings select the 0000 opcode
// family, while code generation continues to use the existing ADD patterns.
foreach SZ = [8, 16] in
  def ADDI#SZ#"di" : MxBiArOp_R_RI_NoPattern<
      "add", MxAdd, !cast<MxType>("MxType"#SZ#"d"), 0x6>;
def ADDI32di : MxBiArOp_R_RI_NoPattern<"add", MxAdd, MxType32d, 0x6>;
// ADD.L absolute-long memory-to-Dn uses the same destination/opmode encoding
// as the other source-EA forms, with a four-byte absolute address extension.
def ADD32db : MxBiArOp_R_RM<"add", MxAdd, MxType32d, MxDivPairAL32,
                            MxType32.BPat, 0xD,
                            MxEncAddrMode_abs<"opd", true>>;
// Ordinary ADD absolute-long sources also accept unqualified data symbols.
// Keep this MC-only because ADD32db retains the explicit divide-pair operand
// class used by the existing decoder and code-generation path.
def ADD32dbL : MxBiArOp_R_RM<"add", MxAdd, MxType32d, MxAbsAddrL, MxCP_AL,
                             0xD, MxEncAddrMode_abs<"opd", true>> {
  let Pattern = [];
  let isAsmParserOnly = 1;
}
defm SUB : MxBiArOp_DF<"sub",  MxSub, 0, 0x9, 0x4>;
let Defs = []<Register> in
defm SUB : MxBiArOp_AF<"suba", MxSub, 0x9>;
foreach SZ = [8, 16] in
  def SUBI#SZ#"di" : MxBiArOp_R_RI_NoPattern<
      "sub", MxSub, !cast<MxType>("MxType"#SZ#"d"), 0x4>;
def SUBI32di : MxBiArOp_R_RI_NoPattern<"sub", MxSub, MxType32d, 0x4>;

// ADD to an absolute-long memory destination is data-alterable. This record
// adds its encoding to the decoder; its empty pattern leaves code generation
// unchanged.
def ADD16bL : MxBiArOp_MR<"add", MxType16d, MxAbsAddrL, 0xD,
                          MxEncAddrMode_abs<"dst", true>>;

// ADDQ/SUBQ encode the quick value in a three-bit field, where zero denotes
// eight. Keep the source operand constrained to constants in the architectural
// range so values outside 1..8 cannot silently truncate during encoding.
def MxQuickImm : AsmOperandClass {
  let Name = "MxQuickImm";
  let PredicateMethod = "isQuickImm";
  let RenderMethod = "addImmOperands";
  let ParserMethod = "parseImm";
  let SuperClasses = [MxImm];
}

def MxQuickImmediate : Operand<i8> {
  let OperandType = "OPERAND_IMMEDIATE";
  let PrintMethod = "printImmediate";
  let ParserMatchClass = MxQuickImm;
  let MCOperandPredicate = [{
    int64_t Imm;
    if (!MCOp.evaluateAsConstantImm(Imm))
      return false;
    return Imm >= 1 && Imm <= 8;
  }];
}

class MxQuickOpMem<MxSize SIZE, bit IS_SUB, MxOperand DST,
                   MxEncMemOp DST_ENC>
    : MxInst<(outs), (ins MxQuickImmediate:$imm, DST:$dst),
             !if(IS_SUB, "subq.", "addq.")#SIZE.Id#"\t$imm, $dst", []> {
  let Defs = [CCR];
  let mayLoad = 1;
  let mayStore = 1;
  let Inst = (ascend
    (descend 0b0101, (operand "$imm", 3, (decoder "DecodeShiftCount")),
             IS_SUB, !cast<MxEncSize>("MxEncSize"#SIZE.Num).Value,
             DST_ENC.EA),
    DST_ENC.Supplement
  );
}

class MxQuickOpReg<MxSize SIZE, bit IS_SUB, RegisterOperand REG,
                   MxEncMemOp REG_ENC, bit AFFECTS_CCR>
    : MxInst<(outs REG:$dst), (ins MxQuickImmediate:$imm, REG:$src),
             !if(IS_SUB, "subq.", "addq.")#SIZE.Id#"\t$imm, $src", []> {
  let Constraints = "$src = $dst";
  let Defs = !if(AFFECTS_CCR, [CCR], []);
  let Inst = (descend 0b0101,
    (operand "$imm", 3, (decoder "DecodeShiftCount")),
    IS_SUB, !cast<MxEncSize>("MxEncSize"#SIZE.Num).Value,
    REG_ENC.EA);
}

multiclass MxQuickOpReg<bit IS_SUB> {
  foreach SZ = [8, 16, 32] in
    def NAME#SZ#"d" : MxQuickOpReg<!cast<MxSize>("MxSize"#SZ), IS_SUB,
      !cast<RegisterOperand>("MxDRD"#SZ), MxEncAddrMode_d<"src">, true>;

  foreach SZ = [16, 32] in
    def NAME#SZ#"a" : MxQuickOpReg<!cast<MxSize>("MxSize"#SZ), IS_SUB,
      MxARD32, MxEncAddrMode_a<"src">, false>;
}

multiclass MxQuickOpPostInc<bit IS_SUB> {
  foreach SZ = [8, 16, 32] in
    def NAME#SZ#"o" : MxQuickOpMem<!cast<MxSize>("MxSize"#SZ), IS_SUB,
      !cast<MxOperand>("MxARIPI"#SZ), MxEncAddrMode_o<"dst">>;
}

// Quick arithmetic targets alterable memory EAs, but not address registers,
// PC-relative addresses, or immediate operands. Keep the memory operand types
// explicit so the generated parser records only those legal destination
// classes. Postincrement is defined separately above.
multiclass MxQuickOpAlterableMem<bit IS_SUB> {
  foreach SZ = [8, 16, 32] in {
    def NAME#SZ#"j" : MxQuickOpMem<!cast<MxSize>("MxSize"#SZ), IS_SUB,
      !cast<MxType>("MxType"#SZ).JOp, MxEncAddrMode_j<"dst">>;
    def NAME#SZ#"e" : MxQuickOpMem<!cast<MxSize>("MxSize"#SZ), IS_SUB,
      !cast<MxType>("MxType"#SZ).EOp, MxEncAddrMode_e<"dst">>;
    def NAME#SZ#"p" : MxQuickOpMem<!cast<MxSize>("MxSize"#SZ), IS_SUB,
      !cast<MxType>("MxType"#SZ).POp, MxEncAddrMode_p<"dst">>;
    def NAME#SZ#"f" : MxQuickOpMem<!cast<MxSize>("MxSize"#SZ), IS_SUB,
      !cast<MxType>("MxType"#SZ).FOp, MxEncAddrMode_f<"dst">>;
    def NAME#SZ#"B" : MxQuickOpMem<!cast<MxSize>("MxSize"#SZ), IS_SUB,
      MxAbsAddrW, MxEncAddrMode_abs<"dst">>;
    def NAME#SZ#"b" : MxQuickOpMem<!cast<MxSize>("MxSize"#SZ), IS_SUB,
      MxAbsAddrL, MxEncAddrMode_abs<"dst", true>>;
  }
}

defm ADDQ : MxQuickOpReg<0>;
defm ADDQ : MxQuickOpPostInc<0>;
defm ADDQ : MxQuickOpAlterableMem<0>;
defm SUBQ : MxQuickOpReg<1>;
defm SUBQ : MxQuickOpPostInc<1>;
def SUBQ32p : MxQuickOpMem<MxSize32, 1, MxARID32,
                           MxEncAddrMode_p<"dst">>;
def SUBQ32f : MxQuickOpMem<MxSize32, 1, MxType32.FOp,
                           MxEncAddrMode_f<"dst">>;
def SUBQ16p : MxQuickOpMem<MxSize16, 1, MxARID16,
                           MxEncAddrMode_p<"dst">>;

// SUBA.W sign-extends its immediate word to the 32-bit address register and
// does not modify the condition codes.
class MxSubA16Imm
    : MxInst<(outs MxARD32:$dst), (ins Mxi16imm:$imm, MxARD32:$src),
             "suba.w\t$imm, $src", []> {
  let Constraints = "$src = $dst";
  let Inst = (ascend
    (descend 0b1001, (operand "$src", 3), 0b011,
             MxEncAddrMode_i<"imm", 16>.EA),
    MxEncAddrMode_i<"imm", 16>.Supplement);
}

def SUBA16ai : MxSubA16Imm;

class MxAddA16Imm
    : MxInst<(outs MxARD32:$dst), (ins Mxi16imm:$imm, MxARD32:$src),
             "adda.w\t$imm, $src", []> {
  let Constraints = "$src = $dst";
  let Inst = (ascend
    (descend 0b1101, (operand "$src", 3), 0b011,
             MxEncAddrMode_i<"imm", 16>.EA),
    MxEncAddrMode_i<"imm", 16>.Supplement);
}

def ADDA16ai : MxAddA16Imm;

class MxAddA16EA<MxOperand OPD, MxEncMemOp EA>
    : MxInst<(outs MxARD32:$dst), (ins MxARD32:$src, OPD:$opd),
             "adda.w\t$opd, $src", []> {
  let Constraints = "$src = $dst";
  let Inst = (ascend
    (descend 0b1101, (operand "$dst", 3), 0b011, EA.EA),
    EA.Supplement
  );
}

// ADDA.W sign-extends its source word. Keep the source EA at word width while
// the tied destination remains a full 32-bit address register.
def ADDA16d : MxAddA16EA<MxDRD16, MxEncAddrMode_d<"opd">>;
def ADDA16a : MxAddA16EA<MxARD16, MxEncAddrMode_a<"opd">>;
let mayLoad = 1 in {
def ADDA16j : MxAddA16EA<MxARI16, MxEncAddrMode_j<"opd">>;
def ADDA16o : MxAddA16EA<MxARIPI16, MxEncAddrMode_o<"opd">>;
def ADDA16e : MxAddA16EA<MxARIPD16, MxEncAddrMode_e<"opd">>;
def ADDA16p : MxAddA16EA<MxARID16, MxEncAddrMode_p<"opd">>;
def ADDA16f : MxAddA16EA<MxARII16, MxEncAddrMode_f<"opd">>;
def ADDA16B : MxAddA16EA<MxAbsAddrW, MxEncAddrMode_abs<"opd">>;
def ADDA16b : MxAddA16EA<MxAbsAddrL, MxEncAddrMode_abs<"opd", true>>;
def ADDA16q : MxAddA16EA<MxPCD16, MxEncAddrMode_q<"opd">>;
def ADDA16k : MxAddA16EA<MxPCI16, MxEncAddrMode_k<"opd">>;
def ADDA16l : MxAddA16EA<MxPCIBD32, MxEncAddrMode_l<"opd">>;
def ADDA16L : MxAddA16EA<MxPCIBD16, MxEncAddrMode_L<"opd">>;
def ADDA16PCIBD32W
    : MxAddA16EA<MxPCIBD32W, MxEncAddrMode_lbdw<"opd">>;
def ADDA16PCIBD16W
    : MxAddA16EA<MxPCIBD16W, MxEncAddrMode_Lbdw<"opd">>;
def ADDA16PCIBD32L
    : MxAddA16EA<MxPCIBD32L, MxEncAddrMode_lbdl<"opd">> {
  let isAsmParserOnly = 1;
}
def ADDA16PCIBD16L
    : MxAddA16EA<MxPCIBD16L, MxEncAddrMode_Lbdl<"opd">> {
  let isAsmParserOnly = 1;
}
} // mayLoad

class MxSubA16EA<MxOperand OPD, MxEncMemOp EA>
    : MxInst<(outs MxARD32:$dst), (ins MxARD32:$src, OPD:$opd),
             "suba.w\t$opd, $src", []> {
  let Constraints = "$src = $dst";
  let Inst = (ascend
    (descend 0b1001, (operand "$dst", 3), 0b011, EA.EA),
    EA.Supplement
  );
}

// SUBA.W sign-extends its source word. Keep the source EA at word width while
// the tied destination remains a full 32-bit address register.
def SUBA16d : MxSubA16EA<MxDRD16, MxEncAddrMode_d<"opd">>;
def SUBA16a : MxSubA16EA<MxARD16, MxEncAddrMode_a<"opd">>;
let mayLoad = 1 in {
def SUBA16j : MxSubA16EA<MxARI16, MxEncAddrMode_j<"opd">>;
def SUBA16o : MxSubA16EA<MxARIPI16, MxEncAddrMode_o<"opd">>;
def SUBA16e : MxSubA16EA<MxARIPD16, MxEncAddrMode_e<"opd">>;
def SUBA16p : MxSubA16EA<MxARID16, MxEncAddrMode_p<"opd">>;
def SUBA16f : MxSubA16EA<MxARII16, MxEncAddrMode_f<"opd">>;
def SUBA16B : MxSubA16EA<MxAbsAddrW, MxEncAddrMode_abs<"opd">>;
def SUBA16b : MxSubA16EA<MxAbsAddrL, MxEncAddrMode_abs<"opd", true>>;
def SUBA16q : MxSubA16EA<MxPCD16, MxEncAddrMode_q<"opd">>;
def SUBA16k : MxSubA16EA<MxPCI16, MxEncAddrMode_k<"opd">>;
def SUBA16l : MxSubA16EA<MxPCIBD32, MxEncAddrMode_l<"opd">>;
def SUBA16L : MxSubA16EA<MxPCIBD16, MxEncAddrMode_L<"opd">>;
def SUBA16PCIBD32W
    : MxSubA16EA<MxPCIBD32W, MxEncAddrMode_lbdw<"opd">>;
def SUBA16PCIBD16W
    : MxSubA16EA<MxPCIBD16W, MxEncAddrMode_Lbdw<"opd">>;
def SUBA16PCIBD32L
    : MxSubA16EA<MxPCIBD32L, MxEncAddrMode_lbdl<"opd">> {
  let isAsmParserOnly = 1;
}
def SUBA16PCIBD16L
    : MxSubA16EA<MxPCIBD16L, MxEncAddrMode_Lbdl<"opd">> {
  let isAsmParserOnly = 1;
}
} // mayLoad

// Complete the long address-operation effective addresses missing from the
// original code-generation records. These records are MC-only and do not
// define the condition codes.
class MxAddressLongEA<string MN, bits<4> OPCODE, MxOperand OPD, MxEncMemOp EA>
    : MxInst<(outs MxARD32:$dst), (ins MxARD32:$src, OPD:$opd),
             MN#".l\t$opd, $src", []> {
  let Constraints = "$src = $dst";
  let mayLoad = 1;
  let Inst = (ascend (descend OPCODE, (operand "$dst", 3), 0b111, EA.EA),
                     EA.Supplement);
}
multiclass MxAddressLongExtra<string MN, bits<4> OPCODE> {
  def NAME#"32o" : MxAddressLongEA<MN, OPCODE, MxARIPI32, MxEncAddrMode_o<"opd">>;
  def NAME#"32e" : MxAddressLongEA<MN, OPCODE, MxARIPD32, MxEncAddrMode_e<"opd">>;
  def NAME#"32B" : MxAddressLongEA<MN, OPCODE, MxAbsAddrW, MxEncAddrMode_abs<"opd">>;
  def NAME#"32l" : MxAddressLongEA<MN, OPCODE, MxPCIBD32, MxEncAddrMode_l<"opd">>;
  def NAME#"32L" : MxAddressLongEA<MN, OPCODE, MxPCIBD16, MxEncAddrMode_L<"opd">>;
}
defm ADDA : MxAddressLongExtra<"adda", 0b1101>;
defm SUBA : MxAddressLongExtra<"suba", 0b1001>;

// This pattern is used to enable the instruction selector to select ADD32ab
// for global values that are allocated in thread-local storage, i.e.:
//   t8: i32 = ISD::ADD GLOBAL_OFFSET_TABLE, TargetGlobalTLSAddress:i32<ptr @myvar>
//     ====>
//   t8: i32,i8 = ADD32ab GLOBAL_OFFSET_TABLE, TargetGlobalTLSAddress:i32<ptr @myvar>
def : Pat<(add MxARD32:$src, tglobaltlsaddr:$opd), (ADD32ab MxARD32:$src, MxAL32:$opd)>;

let Uses = [CCR], Defs = [CCR] in {
let Constraints = "$src = $dst" in {

/// Encoding for Extended forms
/// ------------------------------------------------------
///  F  E  D  C | B  A  9 | 8 | 7  6 | 5  4 | 3 | 2  1  0
/// ------------------------------------------------------
///  x  x  x  x |  REG Rx | 1 | SIZE | 0  0 | M |  REG Ry
/// ------------------------------------------------------
/// Rx - destination
/// Ry - source
/// M  - address mode switch

// $reg, ccr <- $reg op $reg op ccr
class MxBiArOp_R_RRX<string MN, SDNode NODE, MxType TYPE, bits<4> CMD>
    : MxInst<(outs TYPE.ROp:$dst), (ins TYPE.ROp:$src, TYPE.ROp:$opd),
             MN#"."#TYPE.Prefix#"\t$opd, $dst",
             [(set TYPE.VT:$dst, CCR, (NODE TYPE.VT:$src, TYPE.VT:$opd, CCR))]> {
  let Inst = (descend CMD,
    // Destination register
    (operand "$dst", 3),
    0b1,
    // SIZE
    !cond(!eq(TYPE.Size, 8): 0b00,
          !eq(TYPE.Size, 16): 0b01,
          !eq(TYPE.Size, 32): 0b10),
    0b00, /*R/M*/0b0,
    // Source register
    (operand "$opd", 3)
  );
}
} // Constraints
} // Uses, Defs

multiclass MxBiArOp_RFF<string MN, SDNode NODE, bit isComm, bits<4> CMD> {

let isCommutable = isComm in {
  foreach SZ = [8, 16, 32] in
  def NAME#SZ#"dd"  : MxBiArOp_R_RRX<MN, NODE, !cast<MxType>("MxType"#SZ#"d"), CMD>;
} // isComm

} // MxBiArOp_RFF

// NOTE These consume and produce CCR
defm ADDX : MxBiArOp_RFF<"addx", MxAddX, 1, 0xD>;
defm SUBX : MxBiArOp_RFF<"subx", MxSubX, 0, 0x9>;


//===----------------------------------------------------------------------===//
// And/Xor/Or
//===----------------------------------------------------------------------===//

// Logical EA-to-Dn sources do not permit address-register direct. The `dd`
// forms above still provide their legal data-register direct encodings.
defm AND : MxBiArOp_DF<"and", MxAnd, 1, 0xC, 0x2, /*isARSourceLegal=*/0>;

// Absolute memory sources use the same EA-to-Dn opcode family as other AND
// sources. Keep these records assembler/disassembler-only so adding the
// absolute-width operands does not change instruction-selection policy.
foreach SZ = [8, 16, 32] in {
  def AND#SZ#"dbW" : MxBiArOp_R_RM<"and", MxAnd,
      !cast<MxType>("MxType"#SZ#"d"), MxAbsAddrW, MxCP_AL, 0xC,
      MxEncAddrMode_abs<"opd">> {
    let Pattern = [];
  }
  def AND#SZ#"dbL" : MxBiArOp_R_RM<"and", MxAnd,
      !cast<MxType>("MxType"#SZ#"d"), MxAbsAddrL, MxCP_AL, 0xC,
      MxEncAddrMode_abs<"opd", true>> {
    let Pattern = [];
  }
}

foreach SZ = [8, 16] in
  def ANDI#SZ#"di" : MxBiArOp_R_RI_NoPattern<
      "and", MxAnd, !cast<MxType>("MxType"#SZ#"d"), 0x2,
      !cast<MxOperand>("MxLogicalImm"#SZ#"Op")>;

def ANDI32di : MxBiArOp_R_RI_NoPattern<
    "and", MxAnd, MxType32d, 0x2, MxLogicalImm32Op>;
defm OR  : MxBiArOp_DF<"or",  MxOr,  1, 0x8, 0x0, /*isARSourceLegal=*/0>;

// ORI uses the immediate logical opcode family, not OR's effective-address
// source form. Keep the data-register forms separate from OR#SZdi above.
foreach SZ = [8, 16, 32] in
  def ORI#SZ#"di" : MxBiArOp_R_RI_NoPattern<
      "or", MxOr, !cast<MxType>("MxType"#SZ#"d"), 0x0,
      !cast<MxOperand>("MxLogicalImm"#SZ#"Op")>;

// The data-register forms above cover address-register indirect, displacement,
// indexed, and PC-relative sources. Keep the postincrement source form
// assembler/disassembler-only so its address-register side effect is not
// introduced into instruction selection without an explicit update pattern.
def AND16do : MxBiArOp_R_RM<"and", MxAnd, MxType16d, MxARIPI16, MxCP_ARIPI,
                            0xC, MxEncAddrMode_o<"opd">> {
  let Pattern = [];
}

multiclass MxBiArOp_DF_PostIncPreDecAbs<string MN, bits<4> CMD> {
  foreach SZ = [8, 16, 32] in {
    def NAME#SZ#"od" : MxBiArOp_MR<MN,
        !cast<MxType>("MxType"#SZ#"d"),
        !cast<MxType>("MxType"#SZ).OOp, CMD, MxEncAddrMode_o<"dst">>;
    def NAME#SZ#"ed" : MxBiArOp_MR<MN,
        !cast<MxType>("MxType"#SZ#"d"),
        !cast<MxType>("MxType"#SZ).EOp, CMD, MxEncAddrMode_e<"dst">>;
    def NAME#SZ#"bW" : MxBiArOp_MR<MN,
        !cast<MxType>("MxType"#SZ#"d"), MxAbsAddrW, CMD,
        MxEncAddrMode_abs<"dst">>;
    def NAME#SZ#"bL" : MxBiArOp_MR<MN,
        !cast<MxType>("MxType"#SZ#"d"), MxAbsAddrL, CMD,
        MxEncAddrMode_abs<"dst", true>>;
  }
}

defm AND : MxBiArOp_DF_PostIncPreDecAbs<"and", 0xC>;
defm OR : MxBiArOp_DF_PostIncPreDecAbs<"or", 0x8>;

// Immediate logical operations also accept absolute-long destinations. These
// are the absolute-address forms used by the NeXT ROM.
foreach SZ = [8, 16, 32] in {
  def AND#SZ#"bi" : MxBiArOp_MI<"and", !cast<MxType>("MxType"#SZ),
                                MxAL32, 0x2,
                                MxEncAddrMode_abs<"dst", true>>;
  def OR#SZ#"bi" : MxBiArOp_MI<"or", !cast<MxType>("MxType"#SZ),
                               MxAL32, 0x0,
                               MxEncAddrMode_abs<"dst", true>>;
}

// Dedicated ANDI/ORI immediate operations also accept data-alterable
// address-register indirect and displacement destinations. Keep these
// assembler-only, with the existing AND/OR records retaining canonical
// disassembly and code generation for these encodings.
foreach SZ = [8, 16, 32] in {
  def ANDI#SZ#"ji" : MxBiArOp_MI<"andi", !cast<MxType>("MxType"#SZ),
                                 !cast<MxType>("MxType"#SZ).JOp, 0x2,
                                 MxEncAddrMode_j<"dst">,
                                 !cast<MxOperand>("MxLogicalImm"#SZ#"Op")> {
    let isAsmParserOnly = 1;
  }
  def ANDI#SZ#"pi" : MxBiArOp_MI<"andi", !cast<MxType>("MxType"#SZ),
                                 !cast<MxType>("MxType"#SZ).POp, 0x2,
                                 MxEncAddrMode_p<"dst">,
                                 !cast<MxOperand>("MxLogicalImm"#SZ#"Op")> {
    let isAsmParserOnly = 1;
  }
  def ORI#SZ#"ji" : MxBiArOp_MI<"ori", !cast<MxType>("MxType"#SZ),
                                !cast<MxType>("MxType"#SZ).JOp, 0x0,
                                MxEncAddrMode_j<"dst">,
                                !cast<MxOperand>("MxLogicalImm"#SZ#"Op")> {
    let isAsmParserOnly = 1;
  }
  def ORI#SZ#"pi" : MxBiArOp_MI<"ori", !cast<MxType>("MxType"#SZ),
                                !cast<MxType>("MxType"#SZ).POp, 0x0,
                                MxEncAddrMode_p<"dst">,
                                !cast<MxOperand>("MxLogicalImm"#SZ#"Op")> {
    let isAsmParserOnly = 1;
  }

  // The fused ANDI/ORI spellings also accept absolute-long destinations.
  // Generic AND/OR records retain the existing immediate decoder selection.
  def ANDI#SZ#"bL" : MxBiArOp_MI<"andi", !cast<MxType>("MxType"#SZ),
                                 MxAbsAddrL, 0x2,
                                 MxEncAddrMode_abs<"dst", true>,
                                 !cast<MxOperand>("MxLogicalImm"#SZ#"Op")> {
    let isAsmParserOnly = 1;
  }
  def ORI#SZ#"bL" : MxBiArOp_MI<"ori", !cast<MxType>("MxType"#SZ),
                                MxAbsAddrL, 0x0,
                                MxEncAddrMode_abs<"dst", true>,
                                !cast<MxOperand>("MxLogicalImm"#SZ#"Op")> {
    let isAsmParserOnly = 1;
  }
}

// EORI immediate-to-memory is required by original FPSP code. These records
// add the missing memory decoder forms without introducing code-generation
// patterns, and retain width-specific validation and extension ordering.
foreach SZ = [8, 16, 32] in {
  def EORI#SZ#"ji" : MxBiArOp_MI<"eori", !cast<MxType>("MxType"#SZ),
                                 !cast<MxType>("MxType"#SZ).JOp, 0xA,
                                 MxEncAddrMode_j<"dst">,
                                 !cast<MxOperand>("MxLogicalImm"#SZ#"Op")>;
  def EORI#SZ#"bL" : MxBiArOp_MI<"eori", !cast<MxType>("MxType"#SZ),
                                 MxAbsAddrL, 0xA,
                                 MxEncAddrMode_abs<"dst", true>,
                                 !cast<MxOperand>("MxLogicalImm"#SZ#"Op")>;
}

// ORI.W to a predecrement destination is used by the NeXT ROM startup code.
def OR16ei : MxBiArOp_MI<"or", MxType16, MxType16.EOp, 0x0,
                         MxEncAddrMode_e<"dst">>;

class MxLogicalToSR<string MN, bits<4> CMD>
    : MxInst<(outs MxSR:$dst), (ins Mxi16imm:$imm, MxSR:$src),
             MN#".w\t$imm, $dst", []> {
  let Constraints = "$src = $dst";
  let Defs = [CCR];
  let Inst = (ascend
    (descend 0b0000, CMD, 0b01, 0b111, 0b100),
    (operand "$imm", 16, (encoder "encodeImmediate<16>")));
}

def ANDI16sr : MxLogicalToSR<"andi", 0x2>;
def ORI16sr : MxLogicalToSR<"ori", 0x0>;

// Accept the ROM's shorter source spellings while keeping the standard
// immediate mnemonics canonical in disassembly.
def AND16srAsm : MxLogicalToSR<"and", 0x2> {
  let isAsmParserOnly = 1;
}
def OR16srAsm : MxLogicalToSR<"or", 0x0> {
  let isAsmParserOnly = 1;
}

class MxEORIToCCR
    : MxInst<(outs MxCCR:$dst), (ins MxCCR:$src, Mxi8imm:$imm),
             "eori.b\t$imm, $src", []> {
  let Constraints = "$src = $dst";
  let Defs = [CCR];
  let Inst = (ascend
    (descend 0b0000, 0b1010, 0b00, 0b111, 0b100),
    MxEncAddrMode_i<"imm", 8>.Supplement
  );
}

def EORI8ccr : MxEORIToCCR;

multiclass MxBiArOp_DF_EAd<string MN, SDNode NODE, bits<4> CMD, bits<4> CMDI> {
  foreach SZ = [8, 16, 32] in {
    let isCommutable = 1 in
    def NAME#SZ#"dd"  : MxBiArOp_R_RR_EAd<MN, NODE,
                                          !cast<MxType>("MxType"#SZ#"d"),
                                          CMD>;

    def NAME#SZ#"di"  : MxBiArOp_R_RI<MN, NODE,
                                      !cast<MxType>("MxType"#SZ#"d"),
                                      CMDI>;
  } // foreach SZ

  // EOR's register-to-memory form uses the reverse opmode from its existing
  // data-register form and permits only data-alterable destinations.
  foreach SZ = [8, 16, 32] in {
    def NAME#SZ#"jd" : MxBiArOp_MR<MN,
        !cast<MxType>("MxType"#SZ#"d"),
        !cast<MxType>("MxType"#SZ).JOp, CMD, MxEncAddrMode_j<"dst">>;
    def NAME#SZ#"od" : MxBiArOp_MR<MN,
        !cast<MxType>("MxType"#SZ#"d"),
        !cast<MxType>("MxType"#SZ).OOp, CMD, MxEncAddrMode_o<"dst">>;
    def NAME#SZ#"ed" : MxBiArOp_MR<MN,
        !cast<MxType>("MxType"#SZ#"d"),
        !cast<MxType>("MxType"#SZ).EOp, CMD, MxEncAddrMode_e<"dst">>;
    def NAME#SZ#"pd" : MxBiArOp_MR<MN,
        !cast<MxType>("MxType"#SZ#"d"),
        !cast<MxType>("MxType"#SZ).POp, CMD, MxEncAddrMode_p<"dst">>;
    def NAME#SZ#"fd" : MxBiArOp_MR<MN,
        !cast<MxType>("MxType"#SZ#"d"),
        !cast<MxType>("MxType"#SZ).FOp, CMD, MxEncAddrMode_f<"dst">>;
    def NAME#SZ#"bW" : MxBiArOp_MR<MN,
        !cast<MxType>("MxType"#SZ#"d"), MxAbsAddrW, CMD,
        MxEncAddrMode_abs<"dst">>;
    def NAME#SZ#"bL" : MxBiArOp_MR<MN,
        !cast<MxType>("MxType"#SZ#"d"), MxAbsAddrL, CMD,
        MxEncAddrMode_abs<"dst", true>>;
  }
} // MxBiArOp_DF_EAd

defm XOR : MxBiArOp_DF_EAd<"eor", MxXor, 0xB, 0xA>;


//===----------------------------------------------------------------------===//
// CMP
//===----------------------------------------------------------------------===//

let Defs = [CCR] in {
class MxCmp_RR<MxType LHS_TYPE, MxType RHS_TYPE = LHS_TYPE>
    : MxInst<(outs), (ins LHS_TYPE.ROp:$lhs, RHS_TYPE.ROp:$rhs),
             "cmp."#RHS_TYPE.Prefix#"\t$lhs, $rhs",
             [(set CCR, (MxCmp LHS_TYPE.VT:$lhs, RHS_TYPE.VT:$rhs))]> {
  let Inst = (descend 0b1011,
    // REGISTER
    (operand "$rhs", 3),
    // OPMODE
    !cast<MxOpModeEncoding>("MxOpMode"#RHS_TYPE.Size#"_"#RHS_TYPE.RLet#"_EA").Value,
    // MODE without last bit
    0b00,
    // REGISTER prefixed by D/A bit
    (operand "$lhs", 4)
  );
}

class MxCmp_RI<MxType TYPE>
    : MxInst<(outs), (ins TYPE.IOp:$imm, TYPE.ROp:$reg),
             "cmpi."#TYPE.Prefix#"\t$imm, $reg",
             [(set CCR, (MxCmp TYPE.IPat:$imm, TYPE.VT:$reg))]> {
  let Inst = (ascend
    (descend 0b00001100,
             !cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
             // The destination cannot be address register, so it's always
             // the MODE for data register direct mode.
             /*MODE*/0b000,
             /*REGISTER*/(operand "$reg", 3)),
    // Source (i.e. immediate value) encoding
    MxEncAddrMode_i<"imm", TYPE.Size>.Supplement
  );
}

let mayLoad = 1 in {

class MxCmp_MI<MxType TYPE, MxOperand MEMOpd, ComplexPattern MEMPat,
               MxEncMemOp MEM_ENC>
    : MxInst<(outs), (ins TYPE.IOp:$imm, MEMOpd:$mem),
             "cmpi."#TYPE.Prefix#"\t$imm, $mem",
             [(set CCR, (MxCmp TYPE.IPat:$imm, (load MEMPat:$mem)))]> {
  let Inst = (ascend
    (descend 0b00001100,
             !cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
             MEM_ENC.EA),
    // Source (i.e. immediate value) encoding
    MxEncAddrMode_i<"imm", TYPE.Size>.Supplement,
    // Destination (i.e. memory operand) encoding
    MEM_ENC.Supplement
  );
}

// FIXME: What about abs.W?
class MxCmp_BI<MxType TYPE>
    : MxInst<(outs), (ins TYPE.IOp:$imm, MxAL32:$abs),
             "cmpi."#TYPE.Prefix#"\t$imm, $abs",
             [(set CCR, (MxCmp TYPE.IPat:$imm,
                               (load (i32 (MxWrapper tglobaladdr:$abs)))))]> {
  defvar AbsEncoding = MxEncAddrMode_abs<"abs", true>;
  let Inst = (ascend
    (descend 0b00001100,
             !cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
             AbsEncoding.EA),
    // Source (i.e. immediate value) encoding
    MxEncAddrMode_i<"imm", TYPE.Size>.Supplement,
    // Destination (i.e. memory operand) encoding
    AbsEncoding.Supplement
  );
}

class MxCmp_RM<MxType TYPE, MxOperand MEMOpd, ComplexPattern MEMPat,
               MxEncMemOp MEM_ENC>
    : MxInst<(outs), (ins TYPE.ROp:$reg, MEMOpd:$mem),
             "cmp."#TYPE.Prefix#"\t$mem, $reg",
             [(set CCR, (MxCmp (load MEMPat:$mem), TYPE.ROp:$reg))]> {
  let Inst = (ascend
    (descend 0b1011,
      // REGISTER
      (operand "$reg", 3),
      // OPMODE
      !cast<MxOpModeEncoding>("MxOpMode"#TYPE.Size#"_d_EA").Value,
      MEM_ENC.EA),
    MEM_ENC.Supplement
  );
}
} // let mayLoad = 1

} // let Defs = [CCR]

multiclass MMxCmp_RM<MxType TYPE> {
  def NAME#TYPE.KOp.Letter : MxCmp_RM<TYPE, TYPE.KOp, TYPE.KPat, MxEncAddrMode_k<"mem">>;
  def NAME#TYPE.QOp.Letter : MxCmp_RM<TYPE, TYPE.QOp, TYPE.QPat, MxEncAddrMode_q<"mem">>;
  def NAME#TYPE.POp.Letter : MxCmp_RM<TYPE, TYPE.POp, TYPE.PPat, MxEncAddrMode_p<"mem">>;
  def NAME#TYPE.OOp.Letter : MxCmp_RM<TYPE, TYPE.OOp, TYPE.OPat, MxEncAddrMode_o<"mem">>;
  def NAME#TYPE.FOp.Letter : MxCmp_RM<TYPE, TYPE.FOp, TYPE.FPat, MxEncAddrMode_f<"mem">>;
  def NAME#TYPE.JOp.Letter : MxCmp_RM<TYPE, TYPE.JOp, TYPE.JPat, MxEncAddrMode_j<"mem">>;
  def NAME#TYPE.BOp.Letter : MxCmp_RM<TYPE, TYPE.BOp, TYPE.BPat,
                                      MxEncAddrMode_abs<"mem", true>>;
}

multiclass MMxCmp_MI<MxType TYPE> {
  def NAME#TYPE.KOp.Letter#"i" : MxCmp_MI<TYPE, TYPE.KOp, TYPE.KPat,
                                          MxEncAddrMode_k<"mem">>;
  def NAME#TYPE.QOp.Letter#"i" : MxCmp_MI<TYPE, TYPE.QOp, TYPE.QPat,
                                          MxEncAddrMode_q<"mem">>;
  def NAME#TYPE.POp.Letter#"i" : MxCmp_MI<TYPE, TYPE.POp, TYPE.PPat,
                                          MxEncAddrMode_p<"mem">>;
  def NAME#TYPE.FOp.Letter#"i" : MxCmp_MI<TYPE, TYPE.FOp, TYPE.FPat,
                                          MxEncAddrMode_f<"mem">>;
  def NAME#TYPE.JOp.Letter#"i" : MxCmp_MI<TYPE, TYPE.JOp, TYPE.JPat,
                                          MxEncAddrMode_j<"mem">>;
  def NAME#TYPE.OOp.Letter#"i" : MxCmp_MI<TYPE, TYPE.OOp, TYPE.OPat,
                                          MxEncAddrMode_o<"mem">>;
}

foreach S = [8, 16, 32] in {
  def CMP#S#di : MxCmp_RI<!cast<MxType>("MxType"#S#"d")>;
  def CMP#S#bi : MxCmp_BI<!cast<MxType>("MxType"#S#"d")>;
} // foreach

def CMP8dd : MxCmp_RR<MxType8d>;
foreach S = [16, 32] in {
  def CMP#S#dr : MxCmp_RR<!cast<MxType>("MxType"#S#"r"),
                          !cast<MxType>("MxType"#S#"d")>;
}

// cmp mem, Dn
defm CMP8d  : MMxCmp_RM<MxType8d>;
defm CMP16d : MMxCmp_RM<MxType16d>;
defm CMP32d : MMxCmp_RM<MxType32d>;

// cmp #imm, mem
defm CMP8  : MMxCmp_MI<MxType8d>;
defm CMP16 : MMxCmp_MI<MxType16d>;
defm CMP32 : MMxCmp_MI<MxType32d>;

// CMP2.L compares a Dn against the bounds pair at an absolute-long address
// and updates the condition codes. This MC-only record covers the original
// FPSP spelling without changing instruction-selection policy.
class MxCmp2LongAbs
    : MxInst<(outs), (ins MxAbsAddrL:$mem, MxType32d.ROp:$reg),
             "cmp2.l\t$mem, $reg", []> {
  let Predicates = [AtLeastM68020];
  let Defs = [CCR];
  let mayLoad = 1;
  let Inst = (ascend
    (descend 0b0000010011, MxEncAddrMode_abs<"mem", true>.EA),
    // Extension bit 11 distinguishes CHK2 (1) from CMP2 (0).
    (descend 0b0, (operand "$reg", 3), 0b0, 0b00000000000),
    MxEncAddrMode_abs<"mem", true>.Supplement
  );
}

def CMP2LAbs : MxCmp2LongAbs;

// CMPA uses an address-register destination and permits either register class
// in its effective-address source field. The mixed XR operand encodes the D/A
// selector together with the three-bit register number.
let Defs = [CCR] in
class MxCmpA_RR
    : MxInst<(outs), (ins MxXRD32:$src, MxARD32:$dst),
             "cmpa.l\t$src, $dst", []> {
  let Inst = (descend 0b1011, (operand "$dst", 3), 0b111, 0b00,
                       (operand "$src", 4));
}

def CMPA32rr : MxCmpA_RR;

let Defs = [CCR] in
class MxCmpAWordReg
    : MxInst<(outs), (ins MxXRD16:$src, MxARD32:$dst),
             "cmpa.w\t$src, $dst", []> {
  let Inst = (descend 0b1011, (operand "$dst", 3), 0b011, 0b00,
                       (operand "$src", 4));
}
def CMPA16rr : MxCmpAWordReg;

let Defs = [CCR], mayLoad = 1 in
class MxCmpAEA<string SIZE, bits<3> OPMODE, MxOperand OPD, MxEncMemOp EA>
    : MxInst<(outs), (ins OPD:$src, MxARD32:$dst),
             "cmpa."#SIZE#"\t$src, $dst", []> {
  let Inst = (ascend
    (descend 0b1011, (operand "$dst", 3), OPMODE, EA.EA), EA.Supplement);
}

foreach S = [16, 32] in {
  def CMPA#S#j : MxCmpAEA<!if(!eq(S, 16), "w", "l"),
      !if(!eq(S, 16), 0b011, 0b111), !cast<MxOperand>("MxARI"#S), MxEncAddrMode_j<"src">>;
  def CMPA#S#o : MxCmpAEA<!if(!eq(S, 16), "w", "l"),
      !if(!eq(S, 16), 0b011, 0b111), !cast<MxOperand>("MxARIPI"#S), MxEncAddrMode_o<"src">>;
  def CMPA#S#e : MxCmpAEA<!if(!eq(S, 16), "w", "l"),
      !if(!eq(S, 16), 0b011, 0b111), !cast<MxOperand>("MxARIPD"#S), MxEncAddrMode_e<"src">>;
  def CMPA#S#p : MxCmpAEA<!if(!eq(S, 16), "w", "l"),
      !if(!eq(S, 16), 0b011, 0b111), !cast<MxOperand>("MxARID"#S), MxEncAddrMode_p<"src">>;
  def CMPA#S#f : MxCmpAEA<!if(!eq(S, 16), "w", "l"),
      !if(!eq(S, 16), 0b011, 0b111), !cast<MxOperand>("MxARII"#S), MxEncAddrMode_f<"src">>;
  def CMPA#S#q : MxCmpAEA<!if(!eq(S, 16), "w", "l"),
      !if(!eq(S, 16), 0b011, 0b111), !cast<MxOperand>("MxPCD"#S), MxEncAddrMode_q<"src">>;
  def CMPA#S#k : MxCmpAEA<!if(!eq(S, 16), "w", "l"),
      !if(!eq(S, 16), 0b011, 0b111), !cast<MxOperand>("MxPCI"#S), MxEncAddrMode_k<"src">>;
  def CMPA#S#l : MxCmpAEA<!if(!eq(S, 16), "w", "l"),
      !if(!eq(S, 16), 0b011, 0b111), MxPCIBD32, MxEncAddrMode_l<"src">>;
  def CMPA#S#L : MxCmpAEA<!if(!eq(S, 16), "w", "l"),
      !if(!eq(S, 16), 0b011, 0b111), MxPCIBD16, MxEncAddrMode_L<"src">>;
  def CMPA#S#B : MxCmpAEA<!if(!eq(S, 16), "w", "l"),
      !if(!eq(S, 16), 0b011, 0b111), MxAbsAddrW, MxEncAddrMode_abs<"src">>;
  def CMPA#S#b : MxCmpAEA<!if(!eq(S, 16), "w", "l"),
      !if(!eq(S, 16), 0b011, 0b111), MxAbsAddrL, MxEncAddrMode_abs<"src", true>>;
}

class MxCmpA_Immediate<MxSize SIZE, MxOperand IMM, bits<3> OPMODE>
    : MxInst<(outs), (ins IMM:$imm, MxARD32:$dst),
             "cmpa."#SIZE.Id#"\t$imm, $dst", []> {
  let Defs = [CCR];
  let Inst = (ascend
    (descend 0b1011, (operand "$dst", 3), OPMODE,
             MxEncAddrMode_i<"imm", SIZE.Num>.EA),
    MxEncAddrMode_i<"imm", SIZE.Num>.Supplement
  );
}

def CMPA16i : MxCmpA_Immediate<MxSize16, Mxi16imm, 0b011>;
def CMPA32i : MxCmpA_Immediate<MxSize32, Mxi32imm, 0b111>;

class MxCmpM<MxSize SIZE, MxOperand ARIPI>
    : MxInst<(outs), (ins ARIPI:$src, ARIPI:$dst),
             "cmpm."#SIZE.Id#"\t$src, $dst", []> {
  let Defs = [CCR];
  let mayLoad = 1;
  let Inst = (descend 0b1011, (operand "$dst", 3), 0b1,
              !cast<MxEncSize>("MxEncSize"#SIZE.Num).Value, 0b001,
              (operand "$src", 3));
}

def CMPM8oo  : MxCmpM<MxSize8, MxARIPI8>;
def CMPM16oo : MxCmpM<MxSize16, MxARIPI16>;
def CMPM32oo : MxCmpM<MxSize32, MxARIPI32>;

class MxTstReg<MxType TYPE>
    : MxInst<(outs), (ins TYPE.ROp:$reg), "tst."#TYPE.Prefix#"\t$reg", []> {
  let Defs = [CCR];
  let Inst = (descend 0b01001010,
              !cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
              0b000, (operand "$reg", 3));
}

class MxTstMem<MxType TYPE, MxOperand MEM, MxEncMemOp ENC>
    : MxInst<(outs), (ins MEM:$mem), "tst."#TYPE.Prefix#"\t$mem", []> {
  let Defs = [CCR];
  let mayLoad = 1;
  let Inst = (ascend
    (descend 0b01001010,
              !cast<MxEncSize>("MxEncSize"#TYPE.Size).Value, ENC.EA),
    ENC.Supplement);
}

def TST8d  : MxTstReg<MxType8d>;
def TST16d : MxTstReg<MxType16d>;
def TST8j  : MxTstMem<MxType8, MxType8.JOp, MxEncAddrMode_j<"mem">>;
def TST8o  : MxTstMem<MxType8, MxARIPI8, MxEncAddrMode_o<"mem">>;
def TST8p  : MxTstMem<MxType8, MxARID8, MxEncAddrMode_p<"mem">>;
def TST8f  : MxTstMem<MxType8, MxType8.FOp, MxEncAddrMode_f<"mem">>;

def TST32d : MxTstReg<MxType32d>;
def TST32j : MxTstMem<MxType32, MxType32.JOp, MxEncAddrMode_j<"mem">>;
def TST32o : MxTstMem<MxType32, MxType32.OOp, MxEncAddrMode_o<"mem">>;
def TST32e : MxTstMem<MxType32, MxType32.EOp, MxEncAddrMode_e<"mem">>;
def TST32p : MxTstMem<MxType32, MxType32.POp, MxEncAddrMode_p<"mem">>;
def TST32f : MxTstMem<MxType32, MxType32.FOp, MxEncAddrMode_f<"mem">>;
def TST32b : MxTstMem<MxType32, MxType32.BOp,
                      MxEncAddrMode_abs<"mem", true>>;

class MxTstAReg<MxType TYPE>
    : MxInst<(outs), (ins TYPE.ROp:$reg),
             "tst."#TYPE.Prefix#"\t$reg", []> {
  let Predicates = [AtLeastM68020];
  let Defs = [CCR];
  let Inst = (descend 0b01001010,
              !cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
              MxEncAddrMode_a<"reg">.EA);
}

def TST16a : MxTstAReg<MxType16a>;
def TST32a : MxTstAReg<MxType32a>;


//===----------------------------------------------------------------------===//
// EXT
//===----------------------------------------------------------------------===//

/// ---------------------------------------------------
///  F  E  D  C  B  A  9 | 8  7  6 | 5  4  3 | 2  1  0
/// ---------------------------------------------------
///  0  1  0  0  1  0  0 |  OPMODE | 0  0  0 |   REG
/// ---------------------------------------------------
let Defs = [CCR] in
let Constraints = "$src = $dst" in
class MxExt<MxType TO, MxType FROM>
    : MxInst<(outs TO.ROp:$dst), (ins TO.ROp:$src),
             "ext."#TO.Prefix#"\t$src", []> {
  let Inst = (descend 0b0100100,
    // OPMODE
    !cond(
      // byte -> word
      !and(!eq(FROM.Size, 8), !eq(TO.Size, 16)): 0b010,
      // word -> long
      !and(!eq(FROM.Size, 16), !eq(TO.Size, 32)): 0b011,
      // byte -> long
      !and(!eq(FROM.Size, 8), !eq(TO.Size, 32)): 0b111
    ),
    0b000,
    // REGISTER
    (operand "$src", 3)
  );
}

def EXT16 : MxExt<MxType16d, MxType8d>;
def EXT32 : MxExt<MxType32d, MxType16d>;

let Predicates = [AtLeastM68020], Defs = [CCR],
    Constraints = "$src = $dst" in
class MxExtB32
    : MxInst<(outs MxDRD32:$dst), (ins MxDRD32:$src),
             "extb.l\t$src", []> {
  let Inst = (descend 0b0100100, 0b111, 0b000, (operand "$src", 3));
}

def EXTB32 : MxExtB32;

def : Pat<(sext_inreg i16:$src, i8),  (EXT16 $src)>;
def : Pat<(sext_inreg i32:$src, i16), (EXT32 $src)>;
def : Pat<(sext_inreg i32:$src, i8),
          (EXT32 (MOVXd32d16 (EXT16 (EXTRACT_SUBREG $src, MxSubRegIndex16Lo))))>;


//===----------------------------------------------------------------------===//
// DIV/MUL
//===----------------------------------------------------------------------===//

/// Word operation:
/// ----------------------------------------------------
///  F  E  D  C | B  A  9 | 8  7  6 | 5  4  3 | 2  1  0
/// ----------------------------------------------------
///             |         |         | EFFECTIVE ADDRESS
///  x  x  x  x |   REG   | OP MODE |   MODE  |   REG
/// ----------------------------------------------------
let Defs = [CCR] in {
let Constraints = "$src = $dst" in {
// $dreg <- $dreg op $dreg
class MxDiMuOp_DD<string MN, bits<4> CMD, bit SIGNED = false,
                  MxOperand DST, MxOperand OPD>
    : MxInst<(outs DST:$dst), (ins DST:$src, OPD:$opd), MN#"\t$opd, $dst", []> {
  let Inst = (descend CMD,
    // REGISTER
    (operand "$dst", 3),
    !if(SIGNED, 0b111, 0b011),
    /*MODE*/0b000, /*REGISTER*/(operand "$opd", 3)
  );
}

// $dreg <- $dreg op $dreg
class MxDiMuOp_DD_Long<string MN, SDNode NODE, bits<10> CMD, bit SIGNED = false,
                       bit IS_DIVIDE = false>
    : MxInst<(outs MxDRD32:$dst), (ins MxDRD32:$src, MxDRD32:$opd), MN#"\t$opd, $dst",
             [(set i32:$dst, CCR, (NODE i32:$src, i32:$opd))]>,
      Requires<[AtLeastM68020]> {
  let Inst = (ascend
    (descend CMD,
      /*MODE*/0b000, /*REGISTER*/(operand "$opd", 3)),
    (descend 0b0,
      // REGISTER
      (operand "$dst", 3),
      !if(SIGNED, 0b1, 0b0),
      /*SIZE*/0b0, 0b0000000,
      // DIV.L also returns a remainder in Dr. This is quotient-only codegen,
      // so alias Dr with Dq (dst) to avoid clobbering another live register.
      !if(IS_DIVIDE, (operand "$dst", 3), (descend 0b000)))
  );
}

class MxDiMuOp_LongScalarEAInst<string MN, MxOperand OPD,
                                MxEncMemOp EA, bits<10> CMD,
                                bit SIGNED, bit MAYLOAD>
    : MxInst<(outs MxDRD32:$dst), (ins MxDRD32:$src, OPD:$opd),
             MN#"\t$opd, $dst", []>,
      Requires<[AtLeastM68020]> {
  let Constraints = "$src = $dst";
  let mayLoad = MAYLOAD;
  let Defs = [CCR];
  let Inst = (ascend
    (descend CMD, EA.EA),
    (descend 0b0, (operand "$dst", 3), SIGNED, 0b0, 0b0000000, 0b000),
    EA.Supplement
  );
}

class MxDiMuOp_LongMulPairEAInst<string MN, MxOperand OPD,
                                 MxEncMemOp EA, bits<10> CMD,
                                 bit SIGNED, bit MAYLOAD>
    : MxInst<(outs MxDRegPair:$pair),
             (ins OPD:$opd),
             MN#"\t$opd, $pair", []>,
      Requires<[AtLeastM68020]> {
  // This is an MC-only form. The pair operand carries both encoded registers;
  // avoid a hidden scalar input tied to its suboperand because disassembler
  // operand flattening cannot represent that tie.
  let Constraints = "";
  let mayLoad = MAYLOAD;
  let Defs = [CCR];
  let Inst = (ascend
    (descend CMD, EA.EA),
    (descend 0b0, (operand "$pair.dr", 3), SIGNED, 0b1, 0b0000000,
             (operand "$pair.dq", 3)),
    EA.Supplement
  );
}

// $reg <- $reg op $imm
class MxDiMuOp_DI<string MN, bits<4> CMD, bit SIGNED = false,
                  MxOperand DST, MxOperand OPD>
    : MxInst<(outs DST:$dst), (ins DST:$src, OPD:$opd), MN#"\t$opd, $dst", []> {
  // FIXME: Support immediates with different widths.
  defvar ImmEnc = MxEncAddrMode_i<"opd", 16>;
  let Inst = (ascend
    (descend CMD,
      // REGISTER
      (operand "$dst", 3),
      !if(SIGNED, 0b111, 0b011), ImmEnc.EA),
    ImmEnc.Supplement
  );
}

// Word MULS/MULU take a data effective address as a 16-bit source. These
// records deliberately have no SelectionDAG pattern; they complete MC
// assembly/disassembly without changing code-generation choices.
class MxDiMuOp_RM<string MN, MxOperand OPD, MxEncMemOp EA,
                  bits<4> CMD, bit SIGNED>
    : MxInst<(outs MxDRD32:$dst), (ins MxDRD32:$src, OPD:$opd),
             MN#"\t$opd, $dst", []> {
  let Constraints = "$src = $dst";
  let mayLoad = 1;
  let Inst = (ascend
    (descend CMD, (operand "$dst", 3),
             !if(SIGNED, 0b111, 0b011), EA.EA),
    EA.Supplement
  );
}

class MxDiMuOp_LongImm<string MN, MxDRegPairOperand PAIR, bits<10> CMD>
    : MxInst<(outs PAIR:$pair), (ins Mxi32imm:$imm, MxDRD32PairDr:$src),
             MN#"\t$imm, $pair", []>,
      Requires<[AtLeastM68020]> {
  let Constraints = "$src = $pair.dr";
  let Inst = (ascend
    (descend CMD, MxEncAddrMode_i<"imm", 32>.EA),
    // The syntax is Dq:Dr. Bit 10 selects the full 64-bit result pair.
    (descend 0b0, (operand "$pair.dr", 3), 0b0, 0b1, 0b0000000,
             (operand "$pair.dq", 3)),
    MxEncAddrMode_i<"imm", 32>.Supplement);
}

// Signed/unsigned 32-bit dividend division returns quotient in Dq and
// remainder in Dr. The dividend is tied to Dq, and Dr is early-clobbered so
// register allocation cannot alias the two results when the quotient is dead.
class MxDiMuOp_LongPair32<string MN, SDNode NODE, bits<10> CMD,
                          bit SIGNED>
    : MxInst<(outs MxDRD32:$dq, MxDRD32:$dr),
             (ins MxDRD32:$dividend, MxDRD32:$opd),
             MN#"\t$opd, $dr:$dq",
             [(set i32:$dq, i32:$dr,
                   (NODE i32:$dividend, i32:$opd))]>,
      Requires<[AtLeastM68020]> {
  let isCodeGenOnly = 1;
  let Constraints = "@earlyclobber $dr, $dividend = $dq";
  let Inst = (ascend
    (descend CMD,
      /*MODE*/0b000, /*REGISTER*/(operand "$opd", 3)),
    // Bit 11 selects signed division, bit 10 selects the dividend width.
    // Size 0 consumes the 32-bit dividend in Dq.
    (descend 0b0, (operand "$dq", 3), !if(SIGNED, 0b1, 0b0),
             0b0, 0b0000000, (operand "$dr", 3))
  );
}
} // let Constraints

// These MC-visible pair forms cover the source forms explicitly modeled below.
// The size bit selects a 32-bit dividend in Dq or a 64-bit dividend in Dr:Dq.
// The M68060 implements the former natively; its software package handles the
// latter.
class MxDiMuOp_LongPairEAInst<string MN, MxOperand OPD, MxEncMemOp EA,
                              bits<10> CMD, bit SIGNED, bit SIZE64,
                              bit MAYLOAD>
    : MxInst<(outs MxDRegPairDrDq:$pair), (ins OPD:$opd),
             MN#"\t$opd, $pair", []>,
      Requires<[AtLeastM68020]> {
  let Constraints = "";
  let mayLoad = MAYLOAD;
  let Defs = [CCR];
  let Inst = (ascend
    (descend CMD, EA.EA),
    // Size 0 consumes the 32-bit dividend in Dq; size 1 consumes Dr:Dq.
    (descend 0b0, (operand "$pair.dq", 3), !if(SIGNED, 0b1, 0b0),
             SIZE64, 0b0000000, (operand "$pair.dr", 3)),
    EA.Supplement
  );
}

multiclass MxDiMuOp_LongPairEA<string MN, bits<10> CMD, bit SIGNED,
                               bit SIZE64, bit INCLUDE_DREG = true> {
  if INCLUDE_DREG then
    def NAME#"d" : MxDiMuOp_LongPairEAInst<MN, MxDRD32,
        MxEncAddrMode_d<"opd">, CMD, SIGNED, SIZE64, /*MAYLOAD*/false>;
  def NAME#"j" : MxDiMuOp_LongPairEAInst<MN, MxARI32,
      MxEncAddrMode_j<"opd">, CMD, SIGNED, SIZE64, /*MAYLOAD*/true>;
  def NAME#"o" : MxDiMuOp_LongPairEAInst<MN, MxARIPI32,
      MxEncAddrMode_o<"opd">, CMD, SIGNED, SIZE64, /*MAYLOAD*/true>;
  def NAME#"e" : MxDiMuOp_LongPairEAInst<MN, MxARIPD32,
      MxEncAddrMode_e<"opd">, CMD, SIGNED, SIZE64, /*MAYLOAD*/true>;
  def NAME#"p" : MxDiMuOp_LongPairEAInst<MN, MxARID32,
      MxEncAddrMode_p<"opd">, CMD, SIGNED, SIZE64, /*MAYLOAD*/true>;
  def NAME#"f" : MxDiMuOp_LongPairEAInst<MN, MxARII32,
      MxEncAddrMode_f<"opd">, CMD, SIGNED, SIZE64, /*MAYLOAD*/true>;
  def NAME#"i" : MxDiMuOp_LongPairEAInst<MN, Mxi32imm,
      MxEncAddrMode_i<"opd", 32>, CMD, SIGNED, SIZE64, /*MAYLOAD*/false>;
  def NAME#"B" : MxDiMuOp_LongPairEAInst<MN, MxDivPairAS32,
      MxEncAddrMode_abs<"opd">, CMD, SIGNED, SIZE64, /*MAYLOAD*/true>;
  def NAME#"b" : MxDiMuOp_LongPairEAInst<MN, MxDivPairAL32,
      MxEncAddrMode_abs<"opd", true>, CMD, SIGNED, SIZE64, /*MAYLOAD*/true>;
  def NAME#"q" : MxDiMuOp_LongPairEAInst<MN, MxDivPairPCD32,
      MxEncAddrMode_DivPairPCD<"opd">, CMD, SIGNED, SIZE64,
      /*MAYLOAD*/true>;
  def NAME#"K" : MxDiMuOp_LongPairEAInst<MN, MxDivPairPCIndexW,
      MxEncAddrMode_DivPairPCIndexW<"opd">, CMD, SIGNED, SIZE64,
      /*MAYLOAD*/true>;
  def NAME#"k" : MxDiMuOp_LongPairEAInst<MN, MxDivPairPCIndexL,
      MxEncAddrMode_DivPairPCIndexL<"opd">, CMD, SIGNED, SIZE64,
      /*MAYLOAD*/true>;
}
} // Defs = [CCR]

// Keep this multiclass outside the generic $src = $dst constraint scope above:
// scalar records define their own tie, while pair records use the compound
// output operand directly.
multiclass MxDiMuOp_LongEAForms<string MN, bits<10> CMD, bit SIGNED,
                               bit INCLUDE_PAIR_IMM = true> {
  // Memory effective-address sources, in scalar and pair destination forms.
  // The existing scalar Dn form is defined separately; An is not a data EA.
  def NAME#"32j" : MxDiMuOp_LongScalarEAInst<MN, MxARI32,
      MxEncAddrMode_j<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"32o" : MxDiMuOp_LongScalarEAInst<MN, MxARIPI32,
      MxEncAddrMode_o<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"32e" : MxDiMuOp_LongScalarEAInst<MN, MxARIPD32,
      MxEncAddrMode_e<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"32p" : MxDiMuOp_LongScalarEAInst<MN, MxARID32,
      MxEncAddrMode_p<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"32f" : MxDiMuOp_LongScalarEAInst<MN, MxARII32,
      MxEncAddrMode_f<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"32B" : MxDiMuOp_LongScalarEAInst<MN, MxMulLongAbsW,
      MxEncAddrMode_abs<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"32b" : MxDiMuOp_LongScalarEAInst<MN, MxMulLongAbsL,
      MxEncAddrMode_abs<"opd", true>, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"32q" : MxDiMuOp_LongScalarEAInst<MN, MxPCD32,
      MxEncAddrMode_q<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"32k" : MxDiMuOp_LongScalarEAInst<MN, MxPCI32,
      MxEncAddrMode_k<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"32l" : MxDiMuOp_LongScalarEAInst<MN, MxPCIBD32,
      MxEncAddrMode_l<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"32L" : MxDiMuOp_LongScalarEAInst<MN, MxPCIBD16,
      MxEncAddrMode_L<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"32lbdw" : MxDiMuOp_LongScalarEAInst<MN, MxPCIBD32W,
      MxEncAddrMode_lbdw<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"32Lbdw" : MxDiMuOp_LongScalarEAInst<MN, MxPCIBD16W,
      MxEncAddrMode_Lbdw<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"32lbdl" : MxDiMuOp_LongScalarEAInst<MN, MxPCIBD32L,
      MxEncAddrMode_lbdl<"opd">, CMD, SIGNED, /*MAYLOAD*/true> {
    let isAsmParserOnly = 1;
  }
  def NAME#"32Lbdl" : MxDiMuOp_LongScalarEAInst<MN, MxPCIBD16L,
      MxEncAddrMode_Lbdl<"opd">, CMD, SIGNED, /*MAYLOAD*/true> {
    let isAsmParserOnly = 1;
  }
  def NAME#"32i" : MxDiMuOp_LongScalarEAInst<MN, Mxi32imm,
      MxEncAddrMode_i<"opd", 32>, CMD, SIGNED, /*MAYLOAD*/false>;

  def NAME#"Pair32d" : MxDiMuOp_LongMulPairEAInst<MN, MxDRD32,
      MxEncAddrMode_d<"opd">, CMD, SIGNED, /*MAYLOAD*/false>;
  def NAME#"Pair32j" : MxDiMuOp_LongMulPairEAInst<MN, MxARI32,
      MxEncAddrMode_j<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"Pair32o" : MxDiMuOp_LongMulPairEAInst<MN, MxARIPI32,
      MxEncAddrMode_o<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"Pair32e" : MxDiMuOp_LongMulPairEAInst<MN, MxARIPD32,
      MxEncAddrMode_e<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"Pair32p" : MxDiMuOp_LongMulPairEAInst<MN, MxARID32,
      MxEncAddrMode_p<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"Pair32f" : MxDiMuOp_LongMulPairEAInst<MN, MxARII32,
      MxEncAddrMode_f<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"Pair32B" : MxDiMuOp_LongMulPairEAInst<MN, MxMulLongAbsW,
      MxEncAddrMode_abs<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"Pair32b" : MxDiMuOp_LongMulPairEAInst<MN, MxMulLongAbsL,
      MxEncAddrMode_abs<"opd", true>, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"Pair32q" : MxDiMuOp_LongMulPairEAInst<MN, MxPCD32,
      MxEncAddrMode_q<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"Pair32k" : MxDiMuOp_LongMulPairEAInst<MN, MxPCI32,
      MxEncAddrMode_k<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"Pair32l" : MxDiMuOp_LongMulPairEAInst<MN, MxPCIBD32,
      MxEncAddrMode_l<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"Pair32L" : MxDiMuOp_LongMulPairEAInst<MN, MxPCIBD16,
      MxEncAddrMode_L<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"Pair32lbdw" : MxDiMuOp_LongMulPairEAInst<MN, MxPCIBD32W,
      MxEncAddrMode_lbdw<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"Pair32Lbdw" : MxDiMuOp_LongMulPairEAInst<MN, MxPCIBD16W,
      MxEncAddrMode_Lbdw<"opd">, CMD, SIGNED, /*MAYLOAD*/true>;
  def NAME#"Pair32lbdl" : MxDiMuOp_LongMulPairEAInst<MN, MxPCIBD32L,
      MxEncAddrMode_lbdl<"opd">, CMD, SIGNED, /*MAYLOAD*/true> {
    let isAsmParserOnly = 1;
  }
  def NAME#"Pair32Lbdl" : MxDiMuOp_LongMulPairEAInst<MN, MxPCIBD16L,
      MxEncAddrMode_Lbdl<"opd">, CMD, SIGNED, /*MAYLOAD*/true> {
    let isAsmParserOnly = 1;
  }
  if INCLUDE_PAIR_IMM then
    def NAME#"Pair32i" : MxDiMuOp_LongMulPairEAInst<MN, Mxi32imm,
        MxEncAddrMode_i<"opd", 32>, CMD, SIGNED, /*MAYLOAD*/false>;
}

multiclass MxDiMuOp<string MN, bits<4> CMD> {
  def "S"#NAME#"d32d16" : MxDiMuOp_DD<MN#"s", CMD, /*SIGNED*/true, MxDRD32, MxDRD16>;
  def "U"#NAME#"d32d16" : MxDiMuOp_DD<MN#"u", CMD, /*SIGNED*/false, MxDRD32, MxDRD16>;

  def "S"#NAME#"d32i16" : MxDiMuOp_DI<MN#"s", CMD, /*SIGNED*/true, MxDRD32, Mxi16imm>;
  def "U"#NAME#"d32i16" : MxDiMuOp_DI<MN#"u", CMD, /*SIGNED*/false, MxDRD32, Mxi16imm>;
}

defm DIV : MxDiMuOp<"div", 0x8>;

def SDIVd32d32 : MxDiMuOp_DD_Long<"divs.l", sdiv, 0x131, /*SIGNED*/true,
                                  /*IS_DIVIDE*/true> {
  let isCodeGenOnly = 1;
}
def UDIVd32d32 : MxDiMuOp_DD_Long<"divu.l", udiv, 0x131, /*SIGNED*/false,
                                  /*IS_DIVIDE*/true> {
  let isCodeGenOnly = 1;
}

// The scalar spelling shares the size-0 divide encoding with the result-pair
// spelling when Dr == Dq. Keep scalar aliases for the assembler, while the
// pair form supplies the unambiguous disassembler record.
def SDIVd32d32Asm : MxDiMuOp_DD_Long<"divs.l", sdiv, 0x131,
                                     /*SIGNED*/true, /*IS_DIVIDE*/true> {
  let Pattern = [];
  let isAsmParserOnly = 1;
}
def UDIVd32d32Asm : MxDiMuOp_DD_Long<"divu.l", udiv, 0x131,
                                     /*SIGNED*/false, /*IS_DIVIDE*/true> {
  let Pattern = [];
  let isAsmParserOnly = 1;
}

def SDIVREMd32d32 : MxDiMuOp_LongPair32<"divsl.l", sdivrem, 0x131,
                                         /*SIGNED*/true>;
def UDIVREMd32d32 : MxDiMuOp_LongPair32<"divul.l", udivrem, 0x131,
                                         /*SIGNED*/false>;
defm SDIVREM32 : MxDiMuOp_LongPairEA<"divsl.l", 0x131,
                                     /*SIGNED*/true, /*SIZE64*/false>;
defm SDIVREM64 : MxDiMuOp_LongPairEA<"divs.l", 0x131,
                                     /*SIGNED*/true, /*SIZE64*/true>;
defm UDIVREM32 : MxDiMuOp_LongPairEA<"divul.l", 0x131,
                                     /*SIGNED*/false, /*SIZE64*/false>;
defm UDIVREM64 : MxDiMuOp_LongPairEA<"divu.l", 0x131,
                                     /*SIGNED*/false, /*SIZE64*/true>;

// This is used to cast immediates to 16-bits for operations which don't
// support smaller immediate sizes.
def as_i16imm : SDNodeXForm<imm, [{
  return CurDAG->getTargetConstant(N->getSExtValue(), SDLoc(N), MVT::i16);
}]>;

// M68k divs/divu outputs the quotient in the lower 16 bits and the remainder
// in the upper 16 bits of the register.

// RR i8
def : Pat<(sdiv i8:$dst, i8:$opd),
          (EXTRACT_SUBREG
            (SDIVd32d16 (MOVSXd32d8 $dst), (MOVSXd16d8 $opd)),
             MxSubRegIndex8Lo)>;

def : Pat<(udiv i8:$dst, i8:$opd),
          (EXTRACT_SUBREG
            (UDIVd32d16 (MOVZXd32d8 $dst), (MOVZXd16d8 $opd)),
             MxSubRegIndex8Lo)>;

def : Pat<(srem i8:$dst, i8:$opd),
          (EXTRACT_SUBREG
            (SWAP (SDIVd32d16 (MOVSXd32d8 $dst), (MOVSXd16d8 $opd))),
             MxSubRegIndex8Lo)>;

def : Pat<(urem i8:$dst, i8:$opd),
          (EXTRACT_SUBREG
            (SWAP (UDIVd32d16 (MOVZXd32d8 $dst), (MOVZXd16d8 $opd))),
             MxSubRegIndex8Lo)>;

// RR i16
def : Pat<(sdiv i16:$dst, i16:$opd),
          (EXTRACT_SUBREG
            (SDIVd32d16 (MOVSXd32d16 $dst), $opd),
             MxSubRegIndex16Lo)>;

def : Pat<(udiv i16:$dst, i16:$opd),
          (EXTRACT_SUBREG
            (UDIVd32d16 (MOVZXd32d16 $dst), $opd),
             MxSubRegIndex16Lo)>;

def : Pat<(srem i16:$dst, i16:$opd),
          (EXTRACT_SUBREG
            (SWAP (SDIVd32d16 (MOVSXd32d16 $dst), $opd)),
             MxSubRegIndex16Lo)>;

def : Pat<(urem i16:$dst, i16:$opd),
          (EXTRACT_SUBREG
            (SWAP (UDIVd32d16 (MOVZXd32d16 $dst), $opd)),
             MxSubRegIndex16Lo)>;

// RI i8
def : Pat<(sdiv i8:$dst, Mxi8immSExt8:$opd),
          (EXTRACT_SUBREG
            (SDIVd32i16 (MOVSXd32d8 $dst), (as_i16imm $opd)),
             MxSubRegIndex8Lo)>;

def : Pat<(udiv i8:$dst, Mxi8immSExt8:$opd),
          (EXTRACT_SUBREG
            (UDIVd32i16 (MOVZXd32d8 $dst), (as_i16imm $opd)),
             MxSubRegIndex8Lo)>;

def : Pat<(srem i8:$dst, Mxi8immSExt8:$opd),
          (EXTRACT_SUBREG
            (SWAP (SDIVd32i16 (MOVSXd32d8 $dst), (as_i16imm $opd))),
             MxSubRegIndex8Lo)>;

def : Pat<(urem i8:$dst, Mxi8immSExt8:$opd),
          (EXTRACT_SUBREG
            (SWAP (UDIVd32i16 (MOVZXd32d8 $dst), (as_i16imm $opd))),
             MxSubRegIndex8Lo)>;

// RI i16
def : Pat<(sdiv i16:$dst, Mxi16immSExt16:$opd),
          (EXTRACT_SUBREG
            (SDIVd32i16 (MOVSXd32d16 $dst), imm:$opd),
             MxSubRegIndex16Lo)>;

def : Pat<(udiv i16:$dst, Mxi16immSExt16:$opd),
          (EXTRACT_SUBREG
            (UDIVd32i16 (MOVZXd32d16 $dst), imm:$opd),
             MxSubRegIndex16Lo)>;

def : Pat<(srem i16:$dst, Mxi16immSExt16:$opd),
          (EXTRACT_SUBREG
            (SWAP (SDIVd32i16 (MOVSXd32d16 $dst), imm:$opd)),
             MxSubRegIndex16Lo)>;

def : Pat<(urem i16:$dst, Mxi16immSExt16:$opd),
          (EXTRACT_SUBREG
            (SWAP (UDIVd32i16 (MOVZXd32d16 $dst), imm:$opd)),
             MxSubRegIndex16Lo)>;


defm MUL : MxDiMuOp<"mul", 0xC>;

def SMULd32p : MxDiMuOp_RM<"muls", MxARID16, MxEncAddrMode_p<"opd">,
                            0xC, /*SIGNED*/true>;
def UMULd32p : MxDiMuOp_RM<"mulu", MxARID16, MxEncAddrMode_p<"opd">,
                            0xC, /*SIGNED*/false>;

// Also accept the ROM's explicit word-size spelling. The existing unsuffixed
// instruction remains the decoder and canonical disassembly form.
def UMULd32i16Asm
    : MxDiMuOp_DI<"mulu.w", 0xC, /*SIGNED*/false, MxDRD32, Mxi16imm> {
  let isAsmParserOnly = 1;
}

def UMULd32i32 : MxDiMuOp_LongImm<"mulu.l", MxDRegPair, 0x130>;

def SMULd32d32 : MxDiMuOp_DD_Long<"muls.l", MxSMul, 0x130, /*SIGNED*/true>;
def UMULd32d32 : MxDiMuOp_DD_Long<"mulu.l", MxUMul, 0x130, /*SIGNED*/false>;

// 68020 long multiply also accepts data-memory, PC-relative and immediate
// source EAs, with either the scalar Dl or full Dh:Dl product form.
defm SMUL : MxDiMuOp_LongEAForms<"muls.l", 0x130, /*SIGNED*/true>;
// The existing UMULd32i32 record already covers the unsigned pair-immediate
// encoding, so do not emit a second decoder record for that same opcode.
defm UMUL : MxDiMuOp_LongEAForms<"mulu.l", 0x130, /*SIGNED*/false,
                                 /*INCLUDE_PAIR_IMM*/false>;

// RR
def : Pat<(mul i16:$dst, i16:$opd),
          (EXTRACT_SUBREG
            (SMULd32d16 (MOVXd32d16 $dst), $opd),
             MxSubRegIndex16Lo)>;

def : Pat<(mulhs i16:$dst, i16:$opd),
          (EXTRACT_SUBREG
            (SWAP (SMULd32d16 (MOVXd32d16 $dst), $opd)),
             MxSubRegIndex16Lo)>;

def : Pat<(mulhu i16:$dst, i16:$opd),
          (EXTRACT_SUBREG
            (SWAP (UMULd32d16 (MOVXd32d16 $dst), $opd)),
             MxSubRegIndex16Lo)>;

def : Pat<(mul i32:$dst, i32:$opd), (SMULd32d32 $dst, $opd)>;


// RI
def : Pat<(mul i16:$dst, Mxi16immSExt16:$opd),
          (EXTRACT_SUBREG
            (SMULd32i16 (MOVXd32d16 $dst), imm:$opd),
             MxSubRegIndex16Lo)>;

def : Pat<(mulhs i16:$dst, Mxi16immSExt16:$opd),
          (EXTRACT_SUBREG
            (SWAP (SMULd32i16 (MOVXd32d16 $dst), imm:$opd)),
             MxSubRegIndex16Lo)>;

def : Pat<(mulhu i16:$dst, Mxi16immSExt16:$opd),
          (EXTRACT_SUBREG
            (SWAP (UMULd32i16 (MOVXd32d16 $dst), imm:$opd)),
             MxSubRegIndex16Lo)>;


//===----------------------------------------------------------------------===//
// NEG/NEGX/NOT
//===----------------------------------------------------------------------===//

/// ------------+------------+------+---------+---------
///  F  E  D  C | B  A  9  8 | 7  6 | 5  4  3 | 2  1  0
/// ------------+------------+------+-------------------
///             |            |      | EFFECTIVE ADDRESS
///  0  1  0  0 | x  x  x  x | SIZE |   MODE  |   REG
/// ------------+------------+------+---------+---------
let Defs = [CCR] in {
let Constraints = "$src = $dst" in {

class MxNeg_D<MxType TYPE>
    : MxInst<(outs TYPE.ROp:$dst), (ins TYPE.ROp:$src),
             "neg."#TYPE.Prefix#"\t$dst",
             [(set TYPE.VT:$dst, (ineg TYPE.VT:$src))]> {
  let Inst = (descend 0b01000100,
    /*SIZE*/!cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
    //MODE without last bit
    0b00,
    //REGISTER prefixed by D/A bit
    (operand "$dst", 4)
  );
}

let Uses = [CCR] in {
class MxNegX_D<MxType TYPE>
    : MxInst<(outs TYPE.ROp:$dst), (ins TYPE.ROp:$src),
             "negx."#TYPE.Prefix#"\t$dst",
             [(set TYPE.VT:$dst, (MxSubX 0, TYPE.VT:$src, CCR))]> {
  let Inst = (descend 0b01000000,
    /*SIZE*/!cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
    //MODE without last bit
    0b00,
    //REGISTER prefixed by D/A bit
    (operand "$dst", 4)
  );
}
}

class MxNot_D<MxType TYPE>
    : MxInst<(outs TYPE.ROp:$dst), (ins TYPE.ROp:$src),
             "not."#TYPE.Prefix#"\t$dst",
             [(set TYPE.VT:$dst, (not TYPE.VT:$src))]> {
  let Inst = (descend 0b01000110,
    /*SIZE*/!cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
    //MODE without last bit
    0b00,
    //REGISTER prefixed by D/A bit
    (operand "$dst", 4)
  );
}

class MxNot_M<MxType TYPE, MxOperand MEM, MxEncMemOp EA>
    : MxInst<(outs), (ins MEM:$dst), "not."#TYPE.Prefix#"\t$dst", []> {
  let Constraints = "";
  let mayLoad = 1;
  let mayStore = 1;
  let Defs = [CCR];
  let Inst = (ascend
    (descend 0b01000110,
             !cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
             EA.EA),
    EA.Supplement
  );
}

} // let Constraints
} // let Defs = [CCR]

foreach S = [8, 16, 32] in {
  def NEG#S#d  : MxNeg_D<!cast<MxType>("MxType"#S#"d")>;
  def NEGX#S#d : MxNegX_D<!cast<MxType>("MxType"#S#"d")>;
  def NOT#S#d  : MxNot_D<!cast<MxType>("MxType"#S#"d")>;
}

def NOT32p : MxNot_M<MxType32, MxARID32, MxEncAddrMode_p<"dst">>;

def : Pat<(MxSub 0, i8 :$src), (NEG8d  MxDRD8 :$src)>;
def : Pat<(MxSub 0, i16:$src), (NEG16d MxDRD16:$src)>;
def : Pat<(MxSub 0, i32:$src), (NEG32d MxDRD32:$src)>;
// SExt of i1 values.
// Although we specify `ZeroOrNegativeOneBooleanContent` for boolean content,
// we're still adding an AND here as we don't know the origin of the i1 value.
def : Pat<(sext_inreg i8:$src,  i1), (NEG8d  (AND8di  MxDRD8:$src,  1))>;
def : Pat<(sext_inreg i16:$src, i1), (NEG16d (AND16di MxDRD16:$src, 1))>;
def : Pat<(sext_inreg i32:$src, i1), (NEG32d (AND32di MxDRD32:$src, 1))>;

//===----------------------------------------------------------------------===//
// no-CCR Patterns
//===----------------------------------------------------------------------===//

/// Basically the reason for this stuff is that add and addc share the same
/// operand types constraints for whatever reasons and I had to define a common
/// MxAdd and MxSub instructions that produce CCR and then pattern-map add and addc
/// to it.
/// NOTE On the other hand I see no reason why I cannot just drop explicit CCR
/// result. Anyway works for now, hopefully I will better understand how this stuff
/// is designed later
foreach N = ["add", "addc"] in {

  // add reg, reg
  def : Pat<(!cast<SDNode>(N) i8 :$src, i8 :$opd),
            (ADD8dd  MxDRD8 :$src, MxDRD8 :$opd)>;
  def : Pat<(!cast<SDNode>(N) i16:$src, i16:$opd),
            (ADD16dr MxXRD16:$src, MxDRD16:$opd)>;
  def : Pat<(!cast<SDNode>(N) i32:$src, i32:$opd),
            (ADD32dr MxXRD32:$src, MxDRD32:$opd)>;

  // add (An), reg
  def : Pat<(!cast<SDNode>(N) MxType8.VT:$src, (Mxloadi8 MxType8.JPat:$opd)),
            (ADD8dj MxDRD8:$src, MxType8.JOp:$opd)>;
  def : Pat<(!cast<SDNode>(N) MxType16.VT:$src, (Mxloadi16 MxType16.JPat:$opd)),
            (ADD16dj MxDRD16:$src, MxType16.JOp:$opd)>;
  def : Pat<(!cast<SDNode>(N) MxType32.VT:$src, (Mxloadi32 MxType32.JPat:$opd)),
            (ADD32dj MxDRD32:$src, MxType32.JOp:$opd)>;

  // add (i,An), reg
  def : Pat<(!cast<SDNode>(N) MxType8.VT:$src, (Mxloadi8 MxType8.PPat:$opd)),
            (ADD8dp MxDRD8:$src, MxType8.POp:$opd)>;
  def : Pat<(!cast<SDNode>(N) MxType16.VT:$src, (Mxloadi16 MxType16.PPat:$opd)),
            (ADD16dp MxDRD16:$src, MxType16.POp:$opd)>;
  def : Pat<(!cast<SDNode>(N) MxType32.VT:$src, (Mxloadi32 MxType32.PPat:$opd)),
            (ADD32dp MxDRD32:$src, MxType32.POp:$opd)>;

  // add (i,An,Xn), reg
  def : Pat<(!cast<SDNode>(N) MxType8.VT:$src, (Mxloadi8 MxType8.FPat:$opd)),
            (ADD8df MxDRD8:$src, MxType8.FOp:$opd)>;
  def : Pat<(!cast<SDNode>(N) MxType16.VT:$src, (Mxloadi16 MxType16.FPat:$opd)),
            (ADD16df MxDRD16:$src, MxType16.FOp:$opd)>;
  def : Pat<(!cast<SDNode>(N) MxType32.VT:$src, (Mxloadi32 MxType32.FPat:$opd)),
            (ADD32df MxDRD32:$src, MxType32.FOp:$opd)>;

  // add reg, imm
  def : Pat<(!cast<SDNode>(N) i8: $src, Mxi8immSExt8:$opd),
            (ADD8di  MxDRD8 :$src, imm:$opd)>;
  def : Pat<(!cast<SDNode>(N) i16:$src, Mxi16immSExt16:$opd),
            (ADD16di MxDRD16:$src, imm:$opd)>;

  // LEAp is more complex and thus will be selected over normal ADD32ri but it cannot
  // be used with data registers, here by adding complexity to a simple ADD32ri insts
  // we make sure it will be selected over LEAp
  let AddedComplexity = 15 in {
  def : Pat<(!cast<SDNode>(N) i32:$src, Mxi32immSExt32:$opd),
            (ADD32di MxDRD32:$src, imm:$opd)>;
  } // AddedComplexity = 15

  // add imm, (An)
  def : Pat<(store (!cast<SDNode>(N) (load MxType8.JPat:$dst), MxType8.IPat:$opd),
                   MxType8.JPat:$dst),
            (ADD8ji MxType8.JOp:$dst, imm:$opd)>;
  def : Pat<(store (!cast<SDNode>(N) (load MxType16.JPat:$dst), MxType16.IPat:$opd),
                   MxType16.JPat:$dst),
            (ADD16ji MxType16.JOp:$dst, imm:$opd)>;
  def : Pat<(store (!cast<SDNode>(N) (load MxType32.JPat:$dst), MxType32.IPat:$opd),
                   MxType32.JPat:$dst),
            (ADD32ji MxType32.JOp:$dst, imm:$opd)>;

} // foreach add, addc

def : Pat<(adde i8 :$src, i8 :$opd), (ADDX8dd  MxDRD8 :$src, MxDRD8 :$opd)>;
def : Pat<(adde i16:$src, i16:$opd), (ADDX16dd MxDRD16:$src, MxDRD16:$opd)>;
def : Pat<(adde i32:$src, i32:$opd), (ADDX32dd MxDRD32:$src, MxDRD32:$opd)>;



foreach N = ["sub", "subc"] in {

  // sub reg, reg
  def : Pat<(!cast<SDNode>(N) i8 :$src, i8 :$opd),
            (SUB8dd  MxDRD8 :$src, MxDRD8 :$opd)>;
  def : Pat<(!cast<SDNode>(N) i16:$src, i16:$opd),
            (SUB16dd MxDRD16:$src, MxDRD16:$opd)>;
  def : Pat<(!cast<SDNode>(N) i32:$src, i32:$opd),
            (SUB32dd MxDRD32:$src, MxDRD32:$opd)>;


  // sub (An), reg
  def : Pat<(!cast<SDNode>(N) MxType8.VT:$src, (Mxloadi8 MxType8.JPat:$opd)),
            (SUB8dj MxDRD8:$src, MxType8.JOp:$opd)>;
  def : Pat<(!cast<SDNode>(N) MxType16.VT:$src, (Mxloadi16 MxType16.JPat:$opd)),
            (SUB16dj MxDRD16:$src, MxType16.JOp:$opd)>;
  def : Pat<(!cast<SDNode>(N) MxType32.VT:$src, (Mxloadi32 MxType32.JPat:$opd)),
            (SUB32dj MxDRD32:$src, MxType32.JOp:$opd)>;

  // sub (i,An), reg
  def : Pat<(!cast<SDNode>(N) MxType8.VT:$src, (Mxloadi8 MxType8.PPat:$opd)),
            (SUB8dp MxDRD8:$src, MxType8.POp:$opd)>;
  def : Pat<(!cast<SDNode>(N) MxType16.VT:$src, (Mxloadi16 MxType16.PPat:$opd)),
            (SUB16dp MxDRD16:$src, MxType16.POp:$opd)>;
  def : Pat<(!cast<SDNode>(N) MxType32.VT:$src, (Mxloadi32 MxType32.PPat:$opd)),
            (SUB32dp MxDRD32:$src, MxType32.POp:$opd)>;

  // sub (i,An,Xn), reg
  def : Pat<(!cast<SDNode>(N) MxType8.VT:$src, (Mxloadi8 MxType8.FPat:$opd)),
            (SUB8df MxDRD8:$src, MxType8.FOp:$opd)>;
  def : Pat<(!cast<SDNode>(N) MxType16.VT:$src, (Mxloadi16 MxType16.FPat:$opd)),
            (SUB16df MxDRD16:$src, MxType16.FOp:$opd)>;
  def : Pat<(!cast<SDNode>(N) MxType32.VT:$src, (Mxloadi32 MxType32.FPat:$opd)),
            (SUB32df MxDRD32:$src, MxType32.FOp:$opd)>;

  // sub reg, imm
  def : Pat<(!cast<SDNode>(N) i8 :$src, Mxi8immSExt8 :$opd),
            (SUB8di  MxDRD8 :$src, imm:$opd)>;
  def : Pat<(!cast<SDNode>(N) i16:$src, Mxi16immSExt16:$opd),
            (SUB16di MxDRD16:$src, imm:$opd)>;
  def : Pat<(!cast<SDNode>(N) i32:$src, Mxi32immSExt32:$opd),
            (SUB32di MxDRD32:$src, imm:$opd)>;

  // sub imm, (An)
  def : Pat<(store (!cast<SDNode>(N) (load MxType8.JPat:$dst), MxType8.IPat:$opd),
                   MxType8.JPat:$dst),
            (SUB8ji MxType8.JOp:$dst, imm:$opd)>;
  def : Pat<(store (!cast<SDNode>(N) (load MxType16.JPat:$dst), MxType16.IPat:$opd),
                   MxType16.JPat:$dst),
            (SUB16ji MxType16.JOp:$dst, imm:$opd)>;
  def : Pat<(store (!cast<SDNode>(N) (load MxType32.JPat:$dst), MxType32.IPat:$opd),
                   MxType32.JPat:$dst),
            (SUB32ji MxType32.JOp:$dst, imm:$opd)>;

} // foreach sub, subx

def : Pat<(sube i8 :$src, i8 :$opd), (SUBX8dd  MxDRD8 :$src, MxDRD8 :$opd)>;
def : Pat<(sube i16:$src, i16:$opd), (SUBX16dd MxDRD16:$src, MxDRD16:$opd)>;
def : Pat<(sube i32:$src, i32:$opd), (SUBX32dd MxDRD32:$src, MxDRD32:$opd)>;

multiclass BitwisePat<string INST, SDNode OP> {
  // op reg, reg
  def : Pat<(OP i8 :$src, i8 :$opd),
            (!cast<MxInst>(INST#"8dd")  MxDRD8 :$src, MxDRD8 :$opd)>;
  def : Pat<(OP i16:$src, i16:$opd),
            (!cast<MxInst>(INST#"16dd") MxDRD16:$src, MxDRD16:$opd)>;
  def : Pat<(OP i32:$src, i32:$opd),
            (!cast<MxInst>(INST#"32dd") MxDRD32:$src, MxDRD32:$opd)>;
  // op reg, imm
  def : Pat<(OP i8: $src, Mxi8immSExt8 :$opd),
            (!cast<MxInst>(INST#"8di")  MxDRD8 :$src, imm:$opd)>;
  def : Pat<(OP i16:$src, Mxi16immSExt16:$opd),
            (!cast<MxInst>(INST#"16di") MxDRD16:$src, imm:$opd)>;
  def : Pat<(OP i32:$src, Mxi32immSExt32:$opd),
            (!cast<MxInst>(INST#"32di") MxDRD32:$src, imm:$opd)>;
}

defm : BitwisePat<"AND", and>;
defm : BitwisePat<"OR",  or>;
defm : BitwisePat<"XOR", xor>;

//===----------------------------------------------------------------------===//
// Floating point arithmetic instruction
//===----------------------------------------------------------------------===//

let Defs = [FPS] in
class MxFArithBase_FF<dag outs, dag ins, string asm, string rounding,
                      list<dag> patterns>
    : MxInst<outs, ins, asm, patterns> {
  let Uses = [FPC];

  let Predicates = !if(!eq(rounding, ""), [AtLeastM68881], [AtLeastM68040]);
}

class MxFPOpModeSelector<string rounding, bits<7> single, bits<7> double,
                         bits<7> extended> {
  bits<7> Mode = !cond(!eq(rounding, "s"): single,
                       !eq(rounding, "d"): double,
                       !eq(rounding, ""): extended);
}

//===----------------------------------------------------------------------===//
// Unary floating point instruction
//===----------------------------------------------------------------------===//

class MxFUnary_FF<MxOpBundle Opnd, string rounding,
                  string mnemonic, bits<7> opmode>
    : MxFArithBase_FF<(outs Opnd.Op:$dst), (ins Opnd.Op:$src),
                    "f"#rounding#mnemonic#".x\t$src, $dst", rounding, [(null_frag)]> {
  let mayRaiseFPException = !eq(mnemonic, "sqrt");
  let Inst = (ascend
  (descend 0b1111,
    /*COPROCESSOR ID*/0b001,
    0b000,
    /*MODE+REGISTER*/0b000000),
  (descend 0b0, /* R/M */ 0b0, 0b0,
    /*SOURCE SPECIFIER*/
    (operand "$src", 3),
    /*DESTINATION*/
    (operand "$dst", 3),
    /*OPMODE*/
    opmode)
  );
}

multiclass MxFUnaryOp<string mnemonic, bits<7> single, bits<7> double,
                      bits<7> extended> {
  foreach rounding = ["", "s", "d"] in {
    defvar opmode = MxFPOpModeSelector<rounding, single, double, extended>.Mode;

    def F # !toupper(rounding) # !substr(NAME, 1) # "80fp_fp"
      : MxFUnary_FF<MxOp80AddrMode_fpr, rounding, mnemonic, opmode>;
  
    let isCodeGenOnly = 1 in
    foreach size = [32, 64] in
      def F # !toupper(rounding) # !substr(NAME, 1) # size # "fp_fp"
        : MxFUnary_FF<!cast<MxOpBundle>("MxOp"#size#"AddrMode_fpr"),
                      rounding, mnemonic, opmode>;
  }
}

defm FABS : MxFUnaryOp<"abs", 0b1011000, 0b1011100, 0b0011000>;
defm FNEG : MxFUnaryOp<"neg", 0b1011010, 0b1011110, 0b0011010>;
defm FSQRT : MxFUnaryOp<"sqrt", 0b1000001, 0b1000101, 0b0000100>;

// These operations have direct native 68040 FPU instructions. Values in the
// scalar FP register classes use the extended-register opmode for the exact
// sign operations. Linux hard-float square roots select the 040's explicit
// precision and are materialized through typed memory by the FPU pass.
def : Pat<(fneg f32:$src), (FNEG32fp_fp $src)>;
def : Pat<(fneg f64:$src), (FNEG64fp_fp $src)>;
def : Pat<(fabs f32:$src), (FABS32fp_fp $src)>;
def : Pat<(fabs f64:$src), (FABS64fp_fp $src)>;
let Predicates = [NotHardFloat040] in {
  def : Pat<(fsqrt f32:$src), (FSQRT32fp_fp $src)>;
  def : Pat<(fsqrt f64:$src), (FSQRT64fp_fp $src)>;
}
let Predicates = [HardFloat040] in {
  def : Pat<(fsqrt f32:$src), (FSSQRT32fp_fp $src)>;
  def : Pat<(fsqrt f64:$src), (FDSQRT64fp_fp $src)>;
}
let isCodeGenOnly = 1, hasSideEffects = 1, Predicates = [HardFloat040] in {
  def STRICT_FSSQRT32 : MxFUnary_FF<MxOp32AddrMode_fpr, "s", "sqrt", 0b1000001>;
  def STRICT_FDSQRT64 : MxFUnary_FF<MxOp64AddrMode_fpr, "d", "sqrt", 0b1000101>;
}
let Predicates = [HardFloat040] in {
  def : Pat<(strict_fsqrt f32:$src), (STRICT_FSSQRT32 $src)>;
  def : Pat<(strict_fsqrt f64:$src), (STRICT_FDSQRT64 $src)>;
}

// Native FPSP uses FABS.X with an indirect memory source. Add the missing
// decoder form while leaving the existing register code-generation records
// unchanged.
class MxFAbsXIndirect
    : MxInst<(outs MxOp32AddrMode_fpr.Op:$dst),
             (ins MxOp32AddrMode_j.Op:$src),
             "fabs.x\t$src, $dst", []> {
  let Defs = [FPS];
  let Uses = [FPC];
  let Predicates = [AtLeastM68881];
  let mayLoad = 1;
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, MxEncAddrMode_j<"src">.EA),
    (descend 0b010, 0b010, (operand "$dst", 3), 0b0011000)
  );
}

def FABSX_EA_j : MxFAbsXIndirect;

// These 68881 operations are not implemented by the M68040/M68060 FPU. They
// are available on a discrete 68881/68882, or with an explicitly selected
// runtime-emulation profile on CPUs that report them as unimplemented.
class MxFExtendedUnary_FF<MxOpBundle Opnd, string mnemonic, bits<7> opmode,
                          Predicate Pred = AtLeastM68881OrFPUEmulation>
    : MxInst<(outs Opnd.Op:$dst), (ins Opnd.Op:$src),
             "f"#mnemonic#".x\t$src, $dst", [(null_frag)]> {
  let Defs = [FPS];
  let Uses = [FPC];
  let Predicates = [Pred];
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, 0b000000),
    (descend 0b0, 0b0, 0b0,
      /*SOURCE SPECIFIER*/ (operand "$src", 3),
      /*DESTINATION*/ (operand "$dst", 3),
      /*OPMODE*/ opmode)
  );
}

multiclass MxFExtendedUnaryOp<string mnemonic, bits<7> opmode,
                              Predicate Pred = AtLeastM68881OrFPUEmulation> {
  def F # !substr(NAME, 1) # "80fp_fp"
      : MxFExtendedUnary_FF<MxOp80AddrMode_fpr, mnemonic, opmode, Pred>;
}

defm FACOS   : MxFExtendedUnaryOp<"acos",   0b0011100>;
defm FASIN   : MxFExtendedUnaryOp<"asin",   0b0001100>;
defm FATAN   : MxFExtendedUnaryOp<"atan",   0b0001010>;
defm FATANH  : MxFExtendedUnaryOp<"atanh",  0b0001101>;
defm FCOS    : MxFExtendedUnaryOp<"cos",    0b0011101>;
defm FCOSH   : MxFExtendedUnaryOp<"cosh",   0b0011001>;
defm FETOX   : MxFExtendedUnaryOp<"etox",   0b0010000>;
defm FETOXM1 : MxFExtendedUnaryOp<"etoxm1", 0b0001000>;
defm FGETEXP : MxFExtendedUnaryOp<"getexp", 0b0011110>;
defm FINT    : MxFExtendedUnaryOp<"int",    0b0000001,
                                  AtLeastM68881OrFPUEmulationOrM68060>;
defm FLOG10  : MxFExtendedUnaryOp<"log10",  0b0010101>;
defm FLOGN   : MxFExtendedUnaryOp<"logn",   0b0010100>;
defm FLOGNP1 : MxFExtendedUnaryOp<"lognp1", 0b0000110>;
defm FSIN    : MxFExtendedUnaryOp<"sin",    0b0001110>;
defm FSINH   : MxFExtendedUnaryOp<"sinh",   0b0000010>;
defm FTAN    : MxFExtendedUnaryOp<"tan",    0b0001111>;
defm FTANH   : MxFExtendedUnaryOp<"tanh",   0b0001001>;

class MxFExtendedBinary_FF<MxOpBundle Opnd, string mnemonic,
                           bits<7> opmode>
    : MxInst<(outs Opnd.Op:$dst), (ins Opnd.Op:$src, Opnd.Op:$opd),
             "f"#mnemonic#".x\t$opd, $dst", [(null_frag)]> {
  let Constraints = "$src = $dst";
  let Defs = [FPS];
  let Uses = [FPC];
  let Predicates = [AtLeastM68881OrFPUEmulation];
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, 0b000000),
    (descend 0b0, 0b0, 0b0,
      /*SOURCE SPECIFIER*/ (operand "$opd", 3),
      /*DESTINATION*/ (operand "$dst", 3),
      /*OPMODE*/ opmode)
  );
}

def FREM80fp_fp
    : MxFExtendedBinary_FF<MxOp80AddrMode_fpr, "rem", 0b0100101>;

// FSCALE takes its integer exponent from a data register and updates the
// selected FP register in place. The FPU extension marks the first-word EA as
// its source and carries the FP destination and FSCALE opmode.
class MxFScale_FF
    : MxInst<(outs MxOp80AddrMode_fpr.Op:$dst),
             (ins MxOp32AddrMode_d.Op:$src),
             "fscale.l\t$src, $dst", [(null_frag)]> {
  let Defs = [FPS];
  let Uses = [FPC];
  let Predicates = [AtLeastM68881OrFPUEmulation];
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, MxMoveSrcOpEnc_d.EA),
    (descend 0b0, 0b1, 0b0, 0b000,
      /*DESTINATION*/ (operand "$dst", 3),
      /*OPMODE*/ 0b0100110),
    MxMoveSrcOpEnc_d.Supplement
  );
}

def FSCALEd_fp : MxFScale_FF;

// Original NeXT assembly uses the unsuffixed Motorola spellings documented
// by its assembler, with the extended format encoded explicitly as `x`.
def : MnemonicAlias<"facosx", "facos.x">;
def : MnemonicAlias<"fasinx", "fasin.x">;
def : MnemonicAlias<"fatanx", "fatan.x">;
def : MnemonicAlias<"fatanhx", "fatanh.x">;
def : MnemonicAlias<"fcosx", "fcos.x">;
def : MnemonicAlias<"fcoshx", "fcosh.x">;
def : MnemonicAlias<"fetoxx", "fetox.x">;
def : MnemonicAlias<"fetoxm1x", "fetoxm1.x">;
def : MnemonicAlias<"fgetexpx", "fgetexp.x">;
def : MnemonicAlias<"fintx", "fint.x">;
def : MnemonicAlias<"fintd", "fint.d">;
def : MnemonicAlias<"flog10x", "flog10.x">;
def : MnemonicAlias<"flognx", "flogn.x">;
def : MnemonicAlias<"flognp1x", "flognp1.x">;
def : MnemonicAlias<"fsinx", "fsin.x">;
def : MnemonicAlias<"fsinhx", "fsinh.x">;
def : MnemonicAlias<"ftanx", "ftan.x">;
def : MnemonicAlias<"ftanhx", "ftanh.x">;
def : MnemonicAlias<"fremx", "frem.x">;
def : MnemonicAlias<"fscalel", "fscale.l">;
def : MnemonicAlias<"fsqrtx", "fsqrt.x">;
def : MnemonicAlias<"fabsx", "fabs.x">;

//===----------------------------------------------------------------------===//
// Binary floating point instruction
//===----------------------------------------------------------------------===//

let Constraints = "$src = $dst" in
class MxFBinary_FF<MxOpBundle Opnd, string rounding,
                   string mnemonic, bits<7> opmode>
    : MxFArithBase_FF<(outs Opnd.Op:$dst), (ins Opnd.Op:$src, Opnd.Op:$opd),
                      "f"#rounding#mnemonic#".x\t$opd, $dst", rounding, [(null_frag)]> {
  let mayRaiseFPException = 1;
  let Inst = (ascend
  (descend 0b1111,
    /*COPROCESSOR ID*/0b001,
    0b000,
    /*MODE+REGISTER*/0b000000),
  (descend 0b0, /* R/M */ 0b0, 0b0,
    /*SOURCE SPECIFIER*/
    (operand "$opd", 3),
    /*DESTINATION*/
    (operand "$dst", 3),
    /*OPMODE*/
    opmode)
  );
}

multiclass MxFBinaryOp<string mnemonic, bits<7> single, bits<7> double,
                      bits<7> extended> {
  foreach rounding = ["", "s", "d"] in {
    defvar opmode = MxFPOpModeSelector<rounding, single, double, extended>.Mode;

    def F # !toupper(rounding) # !substr(NAME, 1) # "80fp_fp"
      : MxFBinary_FF<MxOp80AddrMode_fpr, rounding, mnemonic, opmode>;

    let isCodeGenOnly = 1 in
    foreach size = [32, 64] in
      def F # !toupper(rounding) # !substr(NAME, 1) # size # "fp_fp"
        : MxFBinary_FF<!cast<MxOpBundle>("MxOp"#size#"AddrMode_fpr"),
                        rounding, mnemonic, opmode>;
  }
}

defm FADD : MxFBinaryOp<"add", 0b1100010, 0b1100110, 0b0100010>;
defm FSUB : MxFBinaryOp<"sub", 0b1101000, 0b1101100, 0b0101000>;
defm FMUL : MxFBinaryOp<"mul", 0b1100011, 0b1100111, 0b0100011>;
defm FDIV : MxFBinaryOp<"div", 0b1100000, 0b1100100, 0b0100000>;

def : Pat<(fadd f32:$a, f32:$b), (FSADD32fp_fp $a, $b)>;
def : Pat<(fadd f64:$a, f64:$b), (FDADD64fp_fp $a, $b)>;
def : Pat<(fsub f32:$a, f32:$b), (FSSUB32fp_fp $a, $b)>;
def : Pat<(fsub f64:$a, f64:$b), (FDSUB64fp_fp $a, $b)>;
let isCodeGenOnly = 1, hasSideEffects = 1, Predicates = [HardFloat040] in {
  def STRICT_FSADD32 : MxFBinary_FF<MxOp32AddrMode_fpr, "s", "add", 0b1100010>;
  def STRICT_FDADD64 : MxFBinary_FF<MxOp64AddrMode_fpr, "d", "add", 0b1100110>;
  def STRICT_FSSUB32 : MxFBinary_FF<MxOp32AddrMode_fpr, "s", "sub", 0b1101000>;
  def STRICT_FDSUB64 : MxFBinary_FF<MxOp64AddrMode_fpr, "d", "sub", 0b1101100>;
}
let Predicates = [HardFloat040] in {
  def : Pat<(strict_fadd f32:$a, f32:$b), (STRICT_FSADD32 $a, $b)>;
  def : Pat<(strict_fadd f64:$a, f64:$b), (STRICT_FDADD64 $a, $b)>;
  def : Pat<(strict_fsub f32:$a, f32:$b), (STRICT_FSSUB32 $a, $b)>;
  def : Pat<(strict_fsub f64:$a, f64:$b), (STRICT_FDSUB64 $a, $b)>;
}

// Scalar source-format arithmetic from an EA is kept MC-only. The normal
// register-register arithmetic records above describe result rounding, while
// these records encode the source data format selected by the FPU extension
// word. Do not add patterns here until the corresponding FP semantics are
// modeled for code generation.
def MxFPArithAbsWOp : MxOpBundle<32, MxAbsAddrW, MxCP_AL>;
def MxFPArithAbsLOp : MxOpBundle<32, MxAbsAddrL, MxCP_AL>;

class MxFPArithEA_MC<string mnemonic, string size, bits<3> format,
                     bits<7> opmode, MxOpBundle EAOp,
                     MxEncMemOp EAEnc>
    : MxInst<(outs MxOp32AddrMode_fpr.Op:$dst),
             (ins MxOp32AddrMode_fpr.Op:$srcdst, EAOp.Op:$src),
             "f"#mnemonic#"."#size#"\t$src, $dst", []> {
  let Constraints = "$srcdst = $dst";
  let Defs = [FPS];
  let Uses = [FPC];
  let Predicates = [AtLeastM68881];
  let mayLoad = 1;
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, EAEnc.EA),
    (descend 0b010, format, (operand "$dst", 3), opmode),
    EAEnc.Supplement
  );
}

multiclass MxFPArithEAFormat<string mnemonic, string size,
                            bits<3> format, bits<7> opmode> {
  def _j : MxFPArithEA_MC<mnemonic, size, format, opmode,
                           MxOp32AddrMode_j, MxEncAddrMode_j<"src">>;
  def _o : MxFPArithEA_MC<mnemonic, size, format, opmode,
                           MxOp32AddrMode_o, MxEncAddrMode_o<"src">>;
  def _e : MxFPArithEA_MC<mnemonic, size, format, opmode,
                           MxOp32AddrMode_e, MxEncAddrMode_e<"src">>;
  def _p : MxFPArithEA_MC<mnemonic, size, format, opmode,
                           MxOp32AddrMode_p, MxEncAddrMode_p<"src">>;
  def _f : MxFPArithEA_MC<mnemonic, size, format, opmode,
                           MxOp32AddrMode_f, MxEncAddrMode_f<"src">>;
  def _q : MxFPArithEA_MC<mnemonic, size, format, opmode,
                           MxOp32AddrMode_q, MxEncAddrMode_q<"src">>;
  def _k : MxFPArithEA_MC<mnemonic, size, format, opmode,
                           MxOp32AddrMode_k, MxEncAddrMode_k<"src">>;
  def _absW : MxFPArithEA_MC<mnemonic, size, format, opmode,
                              MxFPArithAbsWOp, MxEncAddrMode_abs<"src">>;
  def _absL : MxFPArithEA_MC<mnemonic, size, format, opmode,
                              MxFPArithAbsLOp,
                              MxEncAddrMode_abs<"src", true>>;
}

multiclass MxFPArithEAOp<string mnemonic, bits<7> opmode> {
  defm _S : MxFPArithEAFormat<mnemonic, "s", 0b001, opmode>;
  defm _D : MxFPArithEAFormat<mnemonic, "d", 0b101, opmode>;
  defm _X : MxFPArithEAFormat<mnemonic, "x", 0b010, opmode>;
}

defm FADD_EA : MxFPArithEAOp<"add", 0b0100010>;
defm FSUB_EA : MxFPArithEAOp<"sub", 0b0101000>;
defm FMUL_EA : MxFPArithEAOp<"mul", 0b0100011>;
defm FDIV_EA : MxFPArithEAOp<"div", 0b0100000>;

// FCMP's destination register is an input and the instruction writes FPSR,
// not an FP data register. Match the existing register form's FPU feature gate.
class MxFCmpEA_MC<string size, bits<3> format, MxOpBundle EAOp,
                  MxEncMemOp EAEnc>
    : MxInst<(outs),
             (ins EAOp.Op:$src, MxOp32AddrMode_fpr.Op:$dst),
             "fcmp."#size#"\t$src, $dst", []> {
  let Predicates = [AtLeastM68881];
  let mayLoad = 1;
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000, EAEnc.EA),
    (descend 0b010, format, (operand "$dst", 3), 0b0111000),
    EAEnc.Supplement
  );
}

multiclass MxFCmpEAFormat<string size, bits<3> format> {
  def _j : MxFCmpEA_MC<size, format, MxOp32AddrMode_j,
                        MxEncAddrMode_j<"src">>;
  def _o : MxFCmpEA_MC<size, format, MxOp32AddrMode_o,
                        MxEncAddrMode_o<"src">>;
  def _e : MxFCmpEA_MC<size, format, MxOp32AddrMode_e,
                        MxEncAddrMode_e<"src">>;
  def _p : MxFCmpEA_MC<size, format, MxOp32AddrMode_p,
                        MxEncAddrMode_p<"src">>;
  def _f : MxFCmpEA_MC<size, format, MxOp32AddrMode_f,
                        MxEncAddrMode_f<"src">>;
  def _q : MxFCmpEA_MC<size, format, MxOp32AddrMode_q,
                        MxEncAddrMode_q<"src">>;
  def _k : MxFCmpEA_MC<size, format, MxOp32AddrMode_k,
                        MxEncAddrMode_k<"src">>;
  def _absW : MxFCmpEA_MC<size, format, MxFPArithAbsWOp,
                           MxEncAddrMode_abs<"src">>;
  def _absL : MxFCmpEA_MC<size, format, MxFPArithAbsLOp,
                           MxEncAddrMode_abs<"src", true>>;
}

multiclass MxFCmpEAOp {
  defm _S : MxFCmpEAFormat<"s", 0b001>;
  defm _D : MxFCmpEAFormat<"d", 0b101>;
  defm _X : MxFCmpEAFormat<"x", 0b010>;
}

defm FCMP_EA : MxFCmpEAOp;

// These MC-only forms carry the single-precision IEEE bit pattern verbatim.
// Keep the operand match class distinct from general Mxi32imm so values wider
// than the 32-bit field cannot be silently truncated by encodeRelocImm<32>.
def MxFPArithImm32Class : AsmOperandClass {
  let Name = "FPArithImm32";
  let PredicateMethod = "isFPImm32";
  let ParserMethod = "parseImm";
  let RenderMethod = "addImmOperands";
}

def MxFPArithImm32 : Operand<i32> {
  let PrintMethod = "printImmediate";
  let ParserMatchClass = MxFPArithImm32Class;
  let OperandType = "OPERAND_IMMEDIATE";
}

class MxFPArithImm32_MC<string mnemonic, bits<7> opmode>
    : MxInst<(outs MxOp32AddrMode_fpr.Op:$dst),
             (ins MxOp32AddrMode_fpr.Op:$srcdst,
                  MxFPArithImm32:$src),
             "f"#mnemonic#".s\t$src, $dst", []> {
  let Constraints = "$srcdst = $dst";
  let Defs = [FPS];
  let Uses = [FPC];
  let Predicates = [AtLeastM68881];
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000,
             MxEncAddrMode_i<"src", 32>.EA),
    (descend 0b010, 0b001, (operand "$dst", 3), opmode),
    MxEncAddrMode_i<"src", 32>.Supplement
  );
}

def FADD_EA_Imm32 : MxFPArithImm32_MC<"add", 0b0100010>;
def FSUB_EA_Imm32 : MxFPArithImm32_MC<"sub", 0b0101000>;
def FMUL_EA_Imm32 : MxFPArithImm32_MC<"mul", 0b0100011>;
def FDIV_EA_Imm32 : MxFPArithImm32_MC<"div", 0b0100000>;

class MxFCmpImm32_MC
    : MxInst<(outs),
             (ins MxFPArithImm32:$src, MxOp32AddrMode_fpr.Op:$dst),
             "fcmp.s\t$src, $dst", []> {
  let Predicates = [AtLeastM68881];
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000,
             MxEncAddrMode_i<"src", 32>.EA),
    (descend 0b010, 0b001, (operand "$dst", 3), 0b0111000),
    MxEncAddrMode_i<"src", 32>.Supplement
  );
}

def FCMP_EA_Imm32 : MxFCmpImm32_MC;

// Byte-integer FCMP still stores the source in a full immediate extension
// word, with the byte in its low eight bits. Keep the operand width checked
// before encoding so constants cannot be silently truncated.
class MxFCmpImm8_MC
    : MxInst<(outs),
             (ins Mxi8imm:$src, MxOp32AddrMode_fpr.Op:$dst),
             "fcmp.b\t$src, $dst", []> {
  let Defs = [FPS];
  let Uses = [FPC];
  let Predicates = [AtLeastM68881];
  let Inst = (ascend
    (descend 0b1111, 0b001, 0b000,
             MxEncAddrMode_i<"src", 8>.EA),
    (descend 0b010, 0b110, (operand "$dst", 3), 0b0111000),
    MxEncAddrMode_i<"src", 8>.Supplement
  );
}

def FCMP_EA_Imm8 : MxFCmpImm8_MC;

// Legacy FPSP suffix spellings for source-format arithmetic and compare.
def : MnemonicAlias<"fmuls", "fmul.s">;
def : MnemonicAlias<"fmuld", "fmul.d">;
def : MnemonicAlias<"fdivs", "fdiv.s">;
def : MnemonicAlias<"fdivd", "fdiv.d">;
def : MnemonicAlias<"fcmps", "fcmp.s">;
def : MnemonicAlias<"fcmpd", "fcmp.d">;


//===----------------------------------------------------------------------===//
// CLR
//===----------------------------------------------------------------------===//

/// ---------------------------------------------------
///  F  E  D  C  B  A  9  8 | 7  6 | 5  4  3 | 2  1  0
/// ---------------------------------------------------
///                         |      | EFFECTIVE ADDRESS
///  0  1  0  0  0  0  1  0 | SIZE |   MODE  |   REG
/// ---------------------------------------------------

let Defs = [CCR] in {

// No pattern, this instead gets used when expanding the MOVI pseudo.
class MxClr_D<MxType TYPE>
    : MxInst<(outs TYPE.ROp:$dst), (ins),
             "clr."#TYPE.Prefix#"\t$dst", []> {
  let Inst = (descend 0b01000010,
    /*SIZE*/!cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
    //MODE without last bit
    0b00,
    //REGISTER prefixed by D/A bit
    (operand "$dst", 4)
  );
}

// Identical to the above, but takes a register input for use in DAG selection
let isCodeGenOnly = 1, Constraints = "$src = $dst" in
class MxClr_DD<MxType TYPE>
    : MxInst<(outs TYPE.ROp:$dst), (ins TYPE.ROp:$src),
             "clr."#TYPE.Prefix#"\t$dst", []> {
  let Inst = (descend 0b01000010,
    /*SIZE*/!cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
    //MODE without last bit
    0b00,
    //REGISTER prefixed by D/A bit
    (operand "$dst", 4)
  );
}

// NOTE: On M68000 specifically, the memory is (pointlessly) read before
// written. This isn't modeled via mayLoad, because the 'store' in the pattern
// is enough to implicitly indicate side effects for all practical purposes.
class MxClr_M<MxType TYPE, MxOpBundle DST, MxEncMemOp DST_ENC>
    : MxInst<(outs), (ins DST.Op:$dst),
             "clr."#TYPE.Prefix#"\t$dst",
             [(store (TYPE.VT 0), DST.Pat:$dst)]> {
  let Inst = (ascend
    (descend 0b01000010,
    /*SIZE*/!cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
    DST_ENC.EA), DST_ENC.Supplement
  );
}

// Mirrors MxCmp_BI for abs.L pattern matching
class MxClr_B<MxType TYPE>
    : MxInst<(outs), (ins MxAL32:$dst),
             "clr."#TYPE.Prefix#"\t$dst",
             [(store (TYPE.VT 0), (i32 (MxWrapper tglobaladdr:$dst)))]> {
  defvar AbsEncoding = MxEncAddrMode_abs<"dst", true>;
  let Inst = (ascend
    (descend 0b01000010,
    /*SIZE*/!cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
    AbsEncoding.EA), AbsEncoding.Supplement
  );
}
} // let Defs = [CCR]

foreach S = [8, 16, 32] in {
  defvar DTYPE = !cast<MxType>("MxType"#S#"d");
  def CLR#S#d : MxClr_D<DTYPE>;
  def CLR#S#dd : MxClr_DD<DTYPE>;
  def CLR#S#b : MxClr_B<DTYPE>;

  defvar MTYPE = !cast<MxType>("MxType"#S);
  def CLR#S#j : MxClr_M<MTYPE, !cast<MxOpBundle>("MxOp"#S#"AddrMode_j"),
                        MxEncAddrMode_j<"dst">>;
  def CLR#S#o : MxClr_M<MTYPE, !cast<MxOpBundle>("MxOp"#S#"AddrMode_o"),
                        MxEncAddrMode_o<"dst">>;
  def CLR#S#e : MxClr_M<MTYPE, !cast<MxOpBundle>("MxOp"#S#"AddrMode_e"),
                        MxEncAddrMode_e<"dst">>;
  def CLR#S#p : MxClr_M<MTYPE, !cast<MxOpBundle>("MxOp"#S#"AddrMode_p"),
                        MxEncAddrMode_p<"dst">>;
  def CLR#S#f : MxClr_M<MTYPE, !cast<MxOpBundle>("MxOp"#S#"AddrMode_f"),
                        MxEncAddrMode_f<"dst">>;
  def CLR#S#q : MxClr_M<MTYPE, !cast<MxOpBundle>("MxOp"#S#"AddrMode_q"),
                        MxEncAddrMode_q<"dst">>;
  def CLR#S#k : MxClr_M<MTYPE, !cast<MxOpBundle>("MxOp"#S#"AddrMode_k"),
                        MxEncAddrMode_k<"dst">>;
}

// Left shift 16 bits lowers to: swap dn -> clr.w dn
def : Pat<(shl i32:$src, (i32 16)),
  (SUBREG_TO_REG (CLR16dd (EXTRACT_SUBREG (SWAP MxDRD32:$src),
  MxSubRegIndex16Lo)), MxSubRegIndex16Lo)>;
