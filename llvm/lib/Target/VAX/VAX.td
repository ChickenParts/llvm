//===- VAX.td - Describe the VAX Target Machine --------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
// Target-independent interfaces which we are implementing
//===----------------------------------------------------------------------===//

include "llvm/Target/Target.td"

//===----------------------------------------------------------------------===//
// Register File, Calling Conv, Instruction Descriptions
//===----------------------------------------------------------------------===//

include "VAXSchedule.td"
include "VAXRegisterInfo.td"
include "VAXCallingConv.td"
include "VAXInstrInfo.td"

defm : RemapAllTargetPseudoPointerOperands<GPR>;

def VAXInstrInfo : InstrInfo;

//===----------------------------------------------------------------------===//
// VAX processors supported.
//===----------------------------------------------------------------------===//

def : ProcessorModel<"generic", VAXSchedModel, []>;

def VAXAsmParser : AsmParser {
  let ShouldEmitMatchRegisterName = 1;
  let ShouldEmitMatchRegisterAltName = 1;
}

def VAXInstPrinter : AsmWriter {
  string AsmWriterClassName  = "InstPrinter";
  bit isMCAsmWriter = 1;
}

//===----------------------------------------------------------------------===//
// Declare the target which we are implementing
//===----------------------------------------------------------------------===//

def VAX : Target {
  // Pull in Instruction Info:
  let InstructionSet = VAXInstrInfo;
  let AssemblyParsers = [VAXAsmParser];
  let AssemblyWriters = [VAXInstPrinter];
}
