//===-- M68kInstrMoves.td - MOVES instruction definitions -----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

// MOVES uses the supervisor data function code registers to access alternate
// address spaces. The instruction is privileged at runtime; this target has no
// MC instruction property for supervisor privilege. It was introduced on the
// M68010 and does not modify the condition codes.
class MxMOVES_EA_D<MxType TYPE, MxOpBundle EA, MxEncMemOp SRC_ENC>
    : MxInst<(outs TYPE.ROp:$dst), (ins EA.Op:$src),
             "moves."#TYPE.Prefix#"\t$src, $dst", []>,
      Requires<[AtLeastM68010]> {
  let Uses = [SFC];
  let mayLoad = 1;
  let Inst = (ascend
    (descend 0b00001110,
             !cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
             SRC_ENC.EA),
    (descend 0b0, (operand "$dst", 3), 0b0, 0b00000000000),
    SRC_ENC.Supplement
  );
}

class MxMOVES_D_EA<MxType TYPE, MxOpBundle EA, MxEncMemOp DST_ENC>
    : MxInst<(outs), (ins TYPE.ROp:$src, EA.Op:$dst),
             "moves."#TYPE.Prefix#"\t$src, $dst", []>,
      Requires<[AtLeastM68010]> {
  let Uses = [DFC];
  let mayStore = 1;
  let Inst = (ascend
    (descend 0b00001110,
             !cast<MxEncSize>("MxEncSize"#TYPE.Size).Value,
             DST_ENC.EA),
    (descend 0b0, (operand "$src", 3), 0b1, 0b00000000000),
    DST_ENC.Supplement
  );
}

foreach AM = MxMoveDstAMs in {
  foreach TYPE = [MxType8d, MxType16d, MxType32d] in {
    def MOVES#TYPE.Size#AM#d
        : MxMOVES_EA_D<TYPE,
                       !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#AM),
                       !cast<MxEncMemOp>("MxMoveSrcOpEnc_"#AM)>;
    def MOVES#TYPE.Size#d#AM
        : MxMOVES_D_EA<TYPE,
                       !cast<MxOpBundle>("MxOp"#TYPE.Size#"AddrMode_"#AM),
                       !cast<MxEncMemOp>("MxMoveDstOpEnc_"#AM)>;
  }
}
