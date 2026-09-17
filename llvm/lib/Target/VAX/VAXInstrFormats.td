//===- VAXInstrFormats.td - VAX Instruction Formats ----*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
// Real VAX (variable length). Operands are encoded as VAX operand
// specifiers appended after the opcode byte(s); TableGen models the
// opcode prefix here and C++ (MCCodeEmitter) appends the specifiers.
// Sizes below are the *minimum* encoding sizes (opcode only); the
// streamer grows fragments as specifiers are emitted.
//===----------------------------------------------------------------------===//

// Base: variable-length VAX instruction. Opcode is 1 byte for most
// instructions, 2 bytes for extended (0xFD/0xFE prefix) ones.
class VAXInst<dag outs, dag ins, string asmstr, list<dag> pattern>
    : Instruction {
  let Namespace = "VAX";
  let DecoderNamespace = "VAX";
  dag OutOperandList = outs;
  dag InOperandList = ins;
  let AsmString = asmstr;
  let Pattern = pattern;
  // Variable length: TableGen size is a floor; emitter appends specifiers.
  let Size = 1;
  let CodeSize = 1;
}

// 1-byte opcode, no operands (RET=0x04, NOP=0x01, HALT=0x00).
class VAX1Op<dag outs, dag ins, string asmstr, list<dag> pattern,
             bits<8> opcode>
    : VAXInst<outs, ins, asmstr, pattern> {
  field bits<8> Op;
  let Op = opcode;
}

// 1-byte opcode + VAX operand specifiers (most integer instructions).
// NumOps is informational for the emitter/disassembler comments.
class VAXOp<dag outs, dag ins, string asmstr, list<dag> pattern,
            bits<8> opcode>
    : VAXInst<outs, ins, asmstr, pattern> {
  field bits<8> Op;
  let Op = opcode;
}

// Branch: 1-byte opcode + 1-byte signed PC-relative displacement.
class VAXBranch<dag outs, dag ins, string asmstr, list<dag> pattern,
                bits<8> opcode>
    : VAXInst<outs, ins, asmstr, pattern> {
  field bits<8> Op;
  let Op = opcode;
  let Size = 2;
  let CodeSize = 2;
  let isBranch = 1;
}

// Pseudo (expands to real VAX or removed before emission).
class VAXPseudo<dag outs, dag ins, string asmstr, list<dag> pattern>
    : VAXInst<outs, ins, asmstr, pattern> {
  let isPseudo = 1;
  let Size = 0;
  let CodeSize = 0;
}
