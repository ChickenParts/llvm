//===-- X86MCInstLower.cpp - Convert X86 MachineInstr to an MCInst --------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file contains code to lower X86 MachineInstrs to their corresponding
// MCInst records.
//
//===----------------------------------------------------------------------===//

#include "MCTargetDesc/X86ATTInstPrinter.h"
#include "MCTargetDesc/X86BaseInfo.h"
#include "MCTargetDesc/X86EncodingOptimization.h"
#include "MCTargetDesc/X86IA16CPUFloor.h"
#include "MCTargetDesc/X86InstComments.h"
#include "MCTargetDesc/X86MCAsmInfo.h"
#include "MCTargetDesc/X86ShuffleDecode.h"
#include "MCTargetDesc/X86TargetStreamer.h"
#include "X86AsmPrinter.h"
#include "X86IA16FirmwareEmitter.h"
#include "X86MachineFunctionInfo.h"
#include "X86RegisterInfo.h"
#include "X86ShuffleDecodeConstantPool.h"
#include "X86Subtarget.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/STLFunctionalExtras.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/CodeGen/MachineBranchProbabilityInfo.h"
#include "llvm/CodeGen/MachineConstantPool.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineModuleInfoImpls.h"
#include "llvm/CodeGen/MachineOperand.h"
#include "llvm/CodeGen/StackMaps.h"
#include "llvm/CodeGen/WinEHFuncInfo.h"
#include "llvm/IR/DataLayout.h"
#include "llvm/IR/GlobalValue.h"
#include "llvm/IR/Mangler.h"
#include "llvm/IR/Metadata.h"
#include "llvm/MC/MCAsmInfo.h"
#include "llvm/MC/MCCodeEmitter.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCFixup.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCInstBuilder.h"
#include "llvm/MC/MCSection.h"
#include "llvm/MC/MCStreamer.h"
#include "llvm/MC/MCSymbol.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/Target/TargetLoweringObjectFile.h"
#include "llvm/Target/TargetMachine.h"
#include "llvm/Transforms/CFGuard.h"
#include "llvm/Transforms/Instrumentation/AddressSanitizer.h"
#include "llvm/Transforms/Instrumentation/AddressSanitizerCommon.h"
#include <string>

using namespace llvm;

static cl::opt<bool> EnableBranchHint("enable-branch-hint",
                                      cl::desc("Enable branch hint."),
                                      cl::init(false), cl::Hidden);
static cl::opt<unsigned> BranchHintProbabilityThreshold(
    "branch-hint-probability-threshold",
    cl::desc("The probability threshold of enabling branch hint."),
    cl::init(50), cl::Hidden);

namespace {

/// X86MCInstLower - This class is used to lower an MachineInstr into an MCInst.
class X86MCInstLower {
  MCContext &Ctx;
  const MachineFunction &MF;
  const TargetMachine &TM;
  const MCAsmInfo &MAI;
  X86AsmPrinter &AsmPrinter;

public:
  X86MCInstLower(const MachineFunction &MF, X86AsmPrinter &asmprinter);

  MCOperand LowerMachineOperand(const MachineInstr *MI,
                                const MachineOperand &MO) const;
  void Lower(const MachineInstr *MI, MCInst &OutMI) const;

  MCSymbol *GetSymbolFromOperand(const MachineOperand &MO) const;
  MCOperand LowerSymbolOperand(const MachineOperand &MO, MCSymbol *Sym) const;

private:
  MachineModuleInfoMachO &getMachOMMI() const;
};

/// Emit the protected-mode INT caller as one opaque MC sequence. The register
/// image and EFLAGS are saved and restored entirely inside this emitter, so
/// the machine pseudo is an identity on the compiler-visible register state.
class X86IntCall32Emitter {
  function_ref<void(const MCInst &)> Emit;

  void op(unsigned Opcode) { Emit(MCInstBuilder(Opcode)); }

  void reg(unsigned Opcode, MCRegister Reg) {
    Emit(MCInstBuilder(Opcode).addReg(Reg));
  }

  void regs(unsigned Opcode, MCRegister Dst, MCRegister Src) {
    Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src));
  }

  void imm(unsigned Opcode, MCRegister Dst, MCRegister Src, int64_t Value) {
    Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src).addImm(Value));
  }

  static MCInstBuilder mem(MCInstBuilder Insn, MCRegister Base, int Offset,
                           MCRegister Segment) {
    return Insn.addReg(Base)
        .addImm(1)
        .addReg(0)
        .addImm(Offset)
        .addReg(Segment);
  }

  void load(MCRegister Dst, MCRegister Base, int Offset, MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV32rm).addReg(Dst), Base, Offset, Segment));
  }

  void store(MCRegister Base, int Offset, MCRegister Src, MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV32mr), Base, Offset, Segment).addReg(Src));
  }

  void saveSelector(MCRegister Selector) {
    Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::EAX).addImm(0));
    regs(X86::MOV16rs, X86::AX, Selector);
    reg(X86::PUSH32r, X86::EAX);
  }

  void restoreSelector(MCRegister Selector) {
    reg(X86::POP32r, X86::EAX);
    regs(X86::MOV16sr, Selector, X86::AX);
  }

public:
  explicit X86IntCall32Emitter(function_ref<void(const MCInst &)> Emit)
      : Emit(Emit) {}

  void emit(unsigned Vector, MCRegister Record) {
    // The entry snapshot uses 56 bytes: full EFLAGS, PUSHA, the record pointer,
    // and four selector slots. The output snapshot is 36 bytes. No call occurs
    // in the sequence, and the final POPA/POPF restore ESP and full EFLAGS.
    op(X86::PUSHF32);
    op(X86::PUSHA32);
    reg(X86::PUSH32r, Record);
    saveSelector(X86::DS);
    saveSelector(X86::ES);
    saveSelector(X86::FS);
    saveSelector(X86::GS);

    // Merge arithmetic flags from the image over the original control flags.
    load(X86::EDI, X86::ESP, 16, X86::SS);
    load(X86::EAX, X86::EDI, 28, X86::DS);
    load(X86::EDX, X86::ESP, 52, X86::SS);
    imm(X86::AND32ri, X86::EAX, X86::EAX, 0x8d5);
    imm(X86::AND32ri, X86::EDX, X86::EDX,
        static_cast<int32_t>(~0x8d5u));
    Emit(MCInstBuilder(X86::OR32rr)
             .addReg(X86::EDX)
             .addReg(X86::EDX)
             .addReg(X86::EAX));
    reg(X86::PUSH32r, X86::EDX);
    op(X86::POPF32);

    // Load the full input GPR image, using EDI as the base until its own load.
    load(X86::EAX, X86::EDI, 0, X86::DS);
    load(X86::EBX, X86::EDI, 4, X86::DS);
    load(X86::ECX, X86::EDI, 8, X86::DS);
    load(X86::EDX, X86::EDI, 12, X86::DS);
    load(X86::ESI, X86::EDI, 16, X86::DS);
    load(X86::EBP, X86::EDI, 24, X86::DS);
    load(X86::EDI, X86::EDI, 20, X86::DS);
    Emit(MCInstBuilder(X86::INT).addImm(Vector));

    // Snapshot every output immediately after IRET returns from the gate.
    op(X86::PUSHF32);
    op(X86::PUSHA32);
    load(X86::EAX, X86::ESP, 48, X86::SS);
    regs(X86::MOV16sr, X86::DS, X86::AX);
    load(X86::EDI, X86::ESP, 52, X86::SS);
    load(X86::EAX, X86::ESP, 28, X86::SS);
    store(X86::EDI, 0, X86::EAX, X86::DS);
    load(X86::EAX, X86::ESP, 16, X86::SS);
    store(X86::EDI, 4, X86::EAX, X86::DS);
    load(X86::EAX, X86::ESP, 24, X86::SS);
    store(X86::EDI, 8, X86::EAX, X86::DS);
    load(X86::EAX, X86::ESP, 20, X86::SS);
    store(X86::EDI, 12, X86::EAX, X86::DS);
    load(X86::EAX, X86::ESP, 4, X86::SS);
    store(X86::EDI, 16, X86::EAX, X86::DS);
    load(X86::EAX, X86::ESP, 0, X86::SS);
    store(X86::EDI, 20, X86::EAX, X86::DS);
    load(X86::EAX, X86::ESP, 8, X86::SS);
    store(X86::EDI, 24, X86::EAX, X86::DS);
    load(X86::EAX, X86::ESP, 32, X86::SS);
    store(X86::EDI, 28, X86::EAX, X86::DS);

    // Drop the result snapshot, restore selectors, and put back caller state.
    imm(X86::ADD32ri8, X86::ESP, X86::ESP, 36);
    restoreSelector(X86::GS);
    restoreSelector(X86::FS);
    restoreSelector(X86::ES);
    restoreSelector(X86::DS);
    imm(X86::ADD32ri8, X86::ESP, X86::ESP, 4);
    op(X86::POPA32);
    op(X86::POPF32);
  }
};

/// Emit a nonreturning real-mode far-JMP entry. It reads no caller frame: the
/// first 48 bytes below incoming SP are a compiler-owned scratch image, and
/// the C body receives a separate const snapshot on the provider stack.
class X86IA16FarJumpEntry32Emitter {
  function_ref<void(const MCInst &)> Emit;
  MCOperand StackTop;
  MCOperand DataSegment;
  MCOperand StackSegment;

  void op(unsigned Opcode) { Emit(MCInstBuilder(Opcode)); }

  void reg(unsigned Opcode, MCRegister Reg) {
    Emit(MCInstBuilder(Opcode).addReg(Reg));
  }

  void regs(unsigned Opcode, MCRegister Dst, MCRegister Src) {
    Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src));
  }

  void imm(unsigned Opcode, MCRegister Dst, MCRegister Src, int64_t Value) {
    Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src).addImm(Value));
  }

  static MCInstBuilder mem(MCInstBuilder Insn, MCRegister Base, int Offset,
                           MCRegister Segment) {
    return Insn.addReg(Base)
        .addImm(1)
        .addReg(X86::NoRegister)
        .addImm(Offset)
        .addReg(Segment);
  }

  void load16(MCRegister Dst, MCRegister Base, int Offset,
              MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV16rm).addReg(Dst), Base, Offset, Segment));
  }

  void load32(MCRegister Dst, MCRegister Base, int Offset,
              MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV32rm).addReg(Dst), Base, Offset, Segment));
  }

  void store16(MCRegister Base, int Offset, MCRegister Src,
               MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV16mr), Base, Offset, Segment).addReg(Src));
  }

  void store32(MCRegister Base, int Offset, MCRegister Src,
               MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV32mr), Base, Offset, Segment).addReg(Src));
  }

  void mov16Imm(MCRegister Dst, const MCOperand &Value) {
    Emit(MCInstBuilder(X86::MOV16ri).addReg(Dst).addOperand(Value));
  }

  void loadPolicySegment(const MCOperand &Value) {
    if (!Value.isImm() || Value.getImm() != 1)
      report_fatal_error(
          "malformed IA16 far-jump entry segment policy operand");
    regs(X86::MOV16rs, X86::AX, X86::CS);
  }

public:
  X86IA16FarJumpEntry32Emitter(function_ref<void(const MCInst &)> Emit,
                               MCOperand StackTop, MCOperand DataSegment,
                               MCOperand StackSegment)
      : Emit(Emit), StackTop(StackTop), DataSegment(DataSegment),
        StackSegment(StackSegment) {}

  void emit() {
    // Scratch below incoming SP: PUSHFD (4), PUSHA32 (32), then six segment
    // words (12). PUSHA32 captures ESP after PUSHFD; adding four to its low
    // word reconstructs the full incoming ESP without using it as an address.
    op(X86::PUSHF32);
    op(X86::CLI);
    op(X86::PUSHA32);
    op(X86::PUSHDS16);
    op(X86::PUSHES16);
    op(X86::PUSHFS16);
    op(X86::PUSHGS16);
    op(X86::PUSHSS16);
    op(X86::PUSHCS16);
    regs(X86::MOV16rr, X86::BP, X86::SP);

    // Save the incoming stack selector in FS after it is present in scratch.
    // FS then keeps the old SS base while the snapshot is copied to the new
    // provider stack segment.
    load16(X86::AX, X86::BP, 2, X86::SS);
    regs(X86::MOV16sr, X86::FS, X86::AX);

    loadPolicySegment(DataSegment);
    regs(X86::MOV16sr, X86::DS, X86::AX);
    loadPolicySegment(StackSegment);
    regs(X86::MOV16sr, X86::ES, X86::AX);

    // The const snapshot starts 52 bytes below stack_top. A 16-byte synthetic
    // C argument area is below the snapshot, so the body's downward-growing
    // stack cannot overwrite the state before it is read.
    mov16Imm(X86::DI, StackTop);
    imm(X86::SUB16ri, X86::DI, X86::DI, 52);
    for (auto [SourceOffset, DestOffset] :
         {std::pair{40, 0}, std::pair{28, 4}, std::pair{36, 8},
          std::pair{32, 12}, std::pair{16, 16}, std::pair{12, 20},
          std::pair{20, 24}}) {
      load32(X86::EAX, X86::BP, SourceOffset, X86::FS);
      store32(X86::DI, DestOffset, X86::EAX, X86::ES);
    }
    load32(X86::EAX, X86::BP, 24, X86::FS);
    imm(X86::ADD16ri, X86::AX, X86::AX, 4);
    store32(X86::DI, 28, X86::EAX, X86::ES);
    for (auto [SourceOffset, DestOffset] :
         {std::pair{10, 32}, std::pair{8, 34}, std::pair{6, 36},
          std::pair{4, 38}, std::pair{2, 40}, std::pair{0, 42}}) {
      load16(X86::AX, X86::BP, SourceOffset, X86::FS);
      store16(X86::DI, DestOffset, X86::AX, X86::ES);
    }
    load32(X86::EAX, X86::BP, 44, X86::FS);
    store32(X86::DI, 44, X86::EAX, X86::ES);

    // Synthesize the ordinary near C entry layout below the snapshot. The
    // handler is noreturn; this zero return word never resumes the client.
    mov16Imm(X86::AX, MCOperand::createImm(0));
    store16(X86::DI, -16, X86::AX, X86::ES);
    regs(X86::MOV16rr, X86::AX, X86::DI);
    store16(X86::DI, -14, X86::AX, X86::ES);
    regs(X86::MOV16rr, X86::BX, X86::DI);
    imm(X86::SUB16ri, X86::BX, X86::BX, 16);

    // MOV SS and the ESP load must stay adjacent. Only then normalize ES,
    // FS/GS, and DF for ordinary C execution. Incoming EFLAGS was saved first.
    loadPolicySegment(StackSegment);
    regs(X86::MOV16sr, X86::SS, X86::AX);
    Emit(MCInstBuilder(X86::MOVZX32rr16).addReg(X86::ESP).addReg(X86::BX));
    loadPolicySegment(DataSegment);
    regs(X86::MOV16sr, X86::ES, X86::AX);
    mov16Imm(X86::AX, MCOperand::createImm(0));
    regs(X86::MOV16sr, X86::FS, X86::AX);
    regs(X86::MOV16sr, X86::GS, X86::AX);
    op(X86::CLD);
  }
};

/// Keep the mixed-width real-mode foreign entry and return sequence opaque to
/// IA16 register allocation. The C body executes with an ordinary near frame
/// on the linker-owned stack; this emitter captures and restores the foreign
/// 386 GPR image around that body.
class X86IA16FarEntry32Emitter {
  function_ref<void(const MCInst &)> Emit;
  MCOperand StackTop;
  MCOperand Entry;

  void op(unsigned Opcode) { Emit(MCInstBuilder(Opcode)); }

  void reg(unsigned Opcode, MCRegister Reg) {
    Emit(MCInstBuilder(Opcode).addReg(Reg));
  }

  void regs(unsigned Opcode, MCRegister Dst, MCRegister Src) {
    Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src));
  }

  void imm(unsigned Opcode, MCRegister Dst, MCRegister Src, int64_t Value) {
    Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src).addImm(Value));
  }

  static MCInstBuilder mem(MCInstBuilder Insn, MCRegister Base, int Offset,
                           MCRegister Segment) {
    return Insn.addReg(Base)
        .addImm(1)
        .addReg(X86::NoRegister)
        .addImm(Offset)
        .addReg(Segment);
  }

  void load16(MCRegister Dst, MCRegister Base, int Offset,
              MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV16rm).addReg(Dst), Base, Offset, Segment));
  }

  void load32(MCRegister Dst, MCRegister Base, int Offset,
              MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV32rm).addReg(Dst), Base, Offset, Segment));
  }

  void store16(MCRegister Base, int Offset, MCRegister Src,
               MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV16mr), Base, Offset, Segment).addReg(Src));
  }

  void store32(MCRegister Base, int Offset, MCRegister Src,
               MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV32mr), Base, Offset, Segment).addReg(Src));
  }

  void mov16Imm(MCRegister Dst, const MCOperand &Value) {
    Emit(MCInstBuilder(X86::MOV16ri).addReg(Dst).addOperand(Value));
  }

  void saveSelector(MCRegister Selector, int Offset) {
    regs(X86::MOV16rs, X86::AX, Selector);
    store16(X86::DI, Offset, X86::AX, X86::CS);
  }

public:
  X86IA16FarEntry32Emitter(function_ref<void(const MCInst &)> Emit,
                           MCOperand StackTop, MCOperand Entry)
      : Emit(Emit), StackTop(StackTop), Entry(Entry) {}

  void emitPrologue() {
    // PUSHF16 followed by PUSHA32 leaves a contiguous 34-byte image. BP
    // addresses it with SS while DI addresses the public snapshot through CS.
    op(X86::PUSHF16);
    op(X86::CLI);
    op(X86::PUSHA32);
    regs(X86::MOV16rr, X86::BP, X86::SP);
    mov16Imm(X86::DI, StackTop);
    imm(X86::SUB16ri, X86::DI, X86::DI, 52);

    // PUSHA32 order at BP is EDI, ESI, EBP, saved ESP, EBX, EDX, ECX, EAX.
    for (auto [SourceOffset, DestOffset] :
         {std::pair{28, 0}, std::pair{16, 4}, std::pair{24, 8},
          std::pair{20, 12}, std::pair{4, 16}, std::pair{0, 20},
          std::pair{8, 24}}) {
      load32(X86::EAX, X86::BP, SourceOffset, X86::SS);
      store32(X86::DI, DestOffset, X86::EAX, X86::CS);
    }
    load32(X86::EAX, X86::BP, 12, X86::SS);
    store32(X86::DI, 28, X86::EAX, X86::CS);
    load16(X86::AX, X86::BP, 12, X86::SS);
    imm(X86::ADD16ri, X86::AX, X86::AX, 2);
    store16(X86::DI, 28, X86::AX, X86::CS);

    saveSelector(X86::DS, 32);
    saveSelector(X86::ES, 34);
    saveSelector(X86::FS, 36);
    saveSelector(X86::GS, 38);
    saveSelector(X86::SS, 40);
    saveSelector(X86::CS, 42);
    mov16Imm(X86::AX, Entry);
    store16(X86::DI, 44, X86::AX, X86::CS);
    load16(X86::AX, X86::BP, 34, X86::SS);
    store16(X86::DI, 46, X86::AX, X86::CS);
    load16(X86::AX, X86::BP, 36, X86::SS);
    store16(X86::DI, 48, X86::AX, X86::CS);
    load16(X86::AX, X86::BP, 32, X86::SS);
    store16(X86::DI, 50, X86::AX, X86::CS);

    // The state lives immediately below stack_top. Zero-extend its offset to
    // ESP before loading SS so a later protected-mode SS with B=1 is safe.
    op(X86::CLD);
    regs(X86::MOV16rs, X86::AX, X86::CS);
    regs(X86::MOV16sr, X86::DS, X86::AX);
    regs(X86::MOV16sr, X86::ES, X86::AX);
    Emit(MCInstBuilder(X86::MOVZX32rr16).addReg(X86::EBX).addReg(X86::DI));
    regs(X86::MOV16sr, X86::SS, X86::AX);
    regs(X86::MOV32rr, X86::ESP, X86::EBX);
    reg(X86::PUSH16r, X86::DI);
    Emit(MCInstBuilder(X86::PUSH16i8).addImm(0));
  }

  void emitEpilogue(bool Transparent) {
    // Reconstruct the caller's full ESP, then use only 16-bit arithmetic for
    // the real-mode stack offset. The original far return words are untouched.
    op(X86::CLI);
    mov16Imm(X86::BX, StackTop);
    imm(X86::SUB16ri, X86::BX, X86::BX, 52);
    load32(X86::ESP, X86::BX, 28, X86::CS);
    imm(X86::SUB16ri, X86::SP, X86::SP, 34);
    regs(X86::MOV16rr, X86::DX, X86::SP);

    load16(X86::AX, X86::BX, 40, X86::CS);
    regs(X86::MOV16sr, X86::ES, X86::AX);
    regs(X86::MOV16sr, X86::SS, X86::AX);
    regs(X86::MOV16rr, X86::SP, X86::DX);
    regs(X86::MOV16rr, X86::DI, X86::SP);

    // Rebuild the PUSHA32/POPF16 frame on the original stack. POPA ignores
    // its saved ESP slot, so preserve the captured dword there for diagnostics.
    for (auto [SourceOffset, DestOffset] :
         {std::pair{20, 0}, std::pair{16, 4}, std::pair{24, 8},
          std::pair{28, 12}, std::pair{4, 16}, std::pair{12, 20},
          std::pair{8, 24}, std::pair{0, 28}}) {
      load32(X86::EAX, X86::BX, SourceOffset, X86::CS);
      store32(X86::DI, DestOffset, X86::EAX, X86::ES);
    }
    load16(X86::AX, X86::BX, 50, X86::CS);
    if (!Transparent)
      imm(X86::OR16ri, X86::AX, X86::AX, 1);
    store16(X86::DI, 32, X86::AX, X86::ES);
    load16(X86::AX, X86::BX, 46, X86::CS);
    store16(X86::DI, 34, X86::AX, X86::ES);
    load16(X86::AX, X86::BX, 48, X86::CS);
    store16(X86::DI, 36, X86::AX, X86::ES);

    // All remaining snapshot reads use CS explicitly, including after DS/ES
    // have been restored to potentially unrelated caller selectors.
    for (auto [SourceOffset, Selector] :
         {std::pair{32, X86::DS}, std::pair{34, X86::ES},
          std::pair{36, X86::FS}, std::pair{38, X86::GS}}) {
      load16(X86::AX, X86::BX, SourceOffset, X86::CS);
      regs(X86::MOV16sr, Selector, X86::AX);
    }
    op(X86::POPA32);
    op(X86::POPF16);
    op(X86::LRET16);
  }
};

/// Emit a protected-mode interrupt or exception entry which saves its client
/// image on the client stack, switches to provider-owned data and stack
/// segments, and calls the ordinary C body on a private stack. The C body
/// receives a staged, provider-addressable copy of the interrupted state. On
/// normal return, only its documented GPR, exception-EIP, and arithmetic-flag
/// edits are copied to the original client frame before IRETD.
class X86OwnedInterrupt32Emitter {
  function_ref<void(const MCInst &)> Emit;
  MCStreamer &OS;
  MCContext &Ctx;
  const MCExpr *StackTop;
  MCSymbol *Body;
  unsigned DataSelector;
  unsigned StackSelector;
  bool HasErrorCode;
  bool Stack16;
  bool VectorTable;
  bool ResumeFlag;

  void op(unsigned Opcode) { Emit(MCInstBuilder(Opcode)); }

  void reg(unsigned Opcode, MCRegister Reg) {
    Emit(MCInstBuilder(Opcode).addReg(Reg));
  }

  void regs(unsigned Opcode, MCRegister Dst, MCRegister Src) {
    Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src));
  }

  void imm(unsigned Opcode, MCRegister Dst, MCRegister Src, int64_t Value) {
    Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src).addImm(Value));
  }

  static MCInstBuilder mem(MCInstBuilder Insn, MCRegister Base, int Offset,
                           MCRegister Segment) {
    return Insn.addReg(Base)
        .addImm(1)
        .addReg(X86::NoRegister)
        .addImm(Offset)
        .addReg(Segment);
  }

  void load32(MCRegister Dst, MCRegister Base, int Offset,
              MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV32rm).addReg(Dst), Base, Offset, Segment));
  }

  void loadWordZeroExtend(MCRegister Dst, MCRegister Base, int Offset,
                          MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOVZX32rm16).addReg(Dst), Base, Offset,
             Segment));
  }

  void store32(MCRegister Base, int Offset, MCRegister Src,
               MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV32mr), Base, Offset, Segment).addReg(Src));
  }

  void saveSelector(MCRegister Selector) {
    Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::EAX).addImm(0));
    regs(X86::MOV16rs, X86::AX, Selector);
    reg(X86::PUSH32r, X86::EAX);
  }

  void loadAndSetSelector(MCRegister Base, int Offset,
                          MCRegister SegmentBase, MCRegister Segment) {
    loadWordZeroExtend(X86::EAX, Base, Offset, SegmentBase);
    regs(X86::MOV16sr, Segment, X86::AX);
  }

public:
  X86OwnedInterrupt32Emitter(function_ref<void(const MCInst &)> Emit,
                             MCStreamer &OS, MCContext &Ctx,
                             const MCExpr *StackTop, MCSymbol *Body,
                             unsigned DataSelector,
                             unsigned StackSelector, bool HasErrorCode,
                             bool Stack16, bool VectorTable, bool ResumeFlag)
      : Emit(Emit), OS(OS), Ctx(Ctx), StackTop(StackTop), Body(Body),
        DataSelector(DataSelector), StackSelector(StackSelector),
        HasErrorCode(HasErrorCode), Stack16(Stack16), VectorTable(VectorTable),
        ResumeFlag(ResumeFlag) {}

  void emit() {
    if (VectorTable) {
      MCSymbol *Bridge = Ctx.createTempSymbol();
      for (unsigned Vector = 0; Vector != 256; ++Vector) {
        // Emit the near jump explicitly: a textual assembly round trip must
        // not relax the last entries to short jumps and change the stride.
        MCSymbol *Next = Ctx.createTempSymbol();
        OS.emitInt8(0x6a); // push imm8 (sign extended to 32 bits)
        OS.emitInt8(Vector);
        OS.emitInt8(0xe9); // jmp rel32
        OS.emitValue(MCBinaryExpr::createSub(
                         MCSymbolRefExpr::create(Bridge, Ctx),
                         MCSymbolRefExpr::create(Next, Ctx), Ctx),
                     4);
        OS.emitLabel(Next);
      }
      OS.emitLabel(Bridge);
    }
    // This scratch layout is relative to the client's incoming SS. Segment
    // selectors are explicitly zero-extended so the public state has stable
    // 32-bit words even though the saved selectors themselves are 16-bit.
    op(X86::PUSHA32);
    saveSelector(X86::DS);
    saveSelector(X86::ES);
    saveSelector(X86::FS);
    saveSelector(X86::GS);
    saveSelector(X86::SS);
    if (Stack16)
      regs(X86::MOVZX32rr16, X86::EBX, X86::SP);
    else
      regs(X86::MOV32rr, X86::EBX, X86::ESP);
    loadWordZeroExtend(X86::EBP, X86::EBX, 0, X86::SS);
    regs(X86::MOV16sr, X86::FS, X86::BP);

    // FS keeps the original client SS base available while DS, ES, and SS
    // become provider-owned. MOV SS and MOV ESP must remain adjacent.
    Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::EAX).addImm(DataSelector));
    regs(X86::MOV16sr, X86::DS, X86::AX);
    regs(X86::MOV16sr, X86::ES, X86::AX);
    Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::EAX).addImm(StackSelector));
    regs(X86::MOV16sr, X86::SS, X86::AX);
    Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::ESP).addExpr(StackTop));

    // The state record occupies 64 bytes at the top of the provider stack. A
    // separate 16-byte outgoing area keeps the pre-CALL stack aligned while
    // passing the record pointer and, for exceptions, the error code.
    imm(X86::SUB32ri8, X86::ESP, X86::ESP, 64);
    regs(X86::MOV32rr, X86::EDI, X86::ESP);
    for (int Offset = 0; Offset <= 48; Offset += 4) {
      load32(X86::EAX, X86::EBX, Offset, X86::FS);
      if (VectorTable && Offset == 32)
        imm(X86::ADD32ri8, X86::EAX, X86::EAX, 4);
      store32(X86::EDI, Offset, X86::EAX, X86::DS);
    }
    const int ErrorFrameOffset = (HasErrorCode || VectorTable) ? 4 : 0;
    load32(X86::EAX, X86::EBX, 52 + ErrorFrameOffset, X86::FS);
    store32(X86::EDI, 52, X86::EAX, X86::DS);
    loadWordZeroExtend(X86::EAX, X86::EBX, 56 + ErrorFrameOffset, X86::FS);
    store32(X86::EDI, 56, X86::EAX, X86::DS);
    load32(X86::EAX, X86::EBX, 60 + ErrorFrameOffset, X86::FS);
    store32(X86::EDI, 60, X86::EAX, X86::DS);

    // Stage both C arguments while FS still addresses the client's frame. The
    // ordinary i386 ABI places the first argument nearest the return address.
    if (HasErrorCode || VectorTable) {
      imm(X86::SUB32ri8, X86::ESP, X86::ESP, 16);
      store32(X86::ESP, 0, X86::EDI, X86::SS);
      load32(X86::EAX, X86::EBX, 52, X86::FS);
      if (VectorTable)
        imm(X86::AND32ri, X86::EAX, X86::EAX, 255);
      store32(X86::ESP, 4, X86::EAX, X86::SS);
    }

    // The C body uses provider DS/ES/SS only. Null FS/GS and clear DF before
    // entering compiler-generated code.
    Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::EAX).addImm(0));
    regs(X86::MOV16sr, X86::FS, X86::AX);
    regs(X86::MOV16sr, X86::GS, X86::AX);
    op(X86::CLD);

    if (!HasErrorCode && !VectorTable) {
      imm(X86::SUB32ri8, X86::ESP, X86::ESP, 16);
      store32(X86::ESP, 0, X86::EDI, X86::SS);
    }
    Emit(MCInstBuilder(X86::CALLpcrel32)
             .addExpr(MCSymbolRefExpr::create(Body, Ctx)));

    // EBX, EBP, and EDI are callee-saved by the ordinary i386 C ABI. EDI is
    // still the provider record; EBX and EBP identify the original client
    // scratch area and SS selector.
    imm(X86::ADD32ri8, X86::ESP, X86::ESP, 16);
    regs(X86::MOV16sr, X86::FS, X86::BP);
    for (int Offset : {20, 24, 28, 36, 40, 44, 48}) {
      load32(X86::EAX, X86::EDI, Offset, X86::DS);
      store32(X86::EBX, Offset, X86::EAX, X86::FS);
    }

    // The exception state permits a client-CS-relative EIP redirect. The
    // no-error interrupt state continues to preserve its original EIP.
    if (HasErrorCode) {
      load32(X86::EAX, X86::EDI, 52, X86::DS);
      store32(X86::EBX, 56, X86::EAX, X86::FS);
    }

    // Merge the editable arithmetic flags into the original hardware frame;
    // all control and reserved bits remain exactly as captured.
    load32(X86::EAX, X86::EDI, 60, X86::DS);
    imm(X86::AND32ri, X86::EAX, X86::EAX,
        ResumeFlag ? 0x108d5 : 0x8d5);
    load32(X86::EDX, X86::EBX, 60 + ErrorFrameOffset, X86::FS);
    imm(X86::AND32ri, X86::EDX, X86::EDX,
        static_cast<int32_t>(~0x8d5u));
    Emit(MCInstBuilder(X86::OR32rr)
             .addReg(X86::EDX)
             .addReg(X86::EDX)
             .addReg(X86::EAX));
    // RF is otherwise preserved from the captured frame. With the opt-in,
    // including the staged RF bit in EAX permits setting it; the original
    // frame mask still prevents a clear staged bit from clearing RF.
    store32(X86::EBX, 60 + ErrorFrameOffset, X86::EDX, X86::FS);

    // Restore the client selectors only from the guarded original scratch.
    // FS remains the client SS base until it is restored last. MOV SS and
    // MOV ESP are adjacent; skip the five selector words before POPAD.
    loadAndSetSelector(X86::EBX, 16, X86::FS, X86::DS);
    loadAndSetSelector(X86::EBX, 12, X86::FS, X86::ES);
    loadAndSetSelector(X86::EBX, 4, X86::FS, X86::GS);
    loadWordZeroExtend(X86::EDX, X86::EBX, 8, X86::FS);
    loadWordZeroExtend(X86::EAX, X86::EBX, 0, X86::FS);
    if (Stack16) {
      load32(X86::ECX, X86::EBX, 32, X86::FS);
      imm(X86::SUB16ri8, X86::CX, X86::CX, 52);
    }
    regs(X86::MOV16sr, X86::SS, X86::AX);
    regs(X86::MOV32rr, X86::ESP, Stack16 ? X86::ECX : X86::EBX);
    regs(X86::MOV16sr, X86::FS, X86::DX);
    if (Stack16)
      imm(X86::ADD16ri8, X86::SP, X86::SP, 20);
    else
      imm(X86::ADD32ri8, X86::ESP, X86::ESP, 20);
    op(X86::POPA32);
    // The CPU error code or software vector tag follows the saved GPR image.
    // Discard it after POPAD; skipping it before POPAD would shift every GPR.
    if (HasErrorCode || VectorTable) {
      if (Stack16)
        imm(X86::ADD16ri8, X86::SP, X86::SP, 4);
      else
        imm(X86::ADD32ri8, X86::ESP, X86::ESP, 4);
    }
    op(X86::IRET32);

    // The ordinary compiler-generated C function is emitted immediately
    // after this private entry/return sequence.
    OS.emitLabel(Body);
  }
};

} // end anonymous namespace

/// A RAII helper which defines a region of instructions which can't have
/// padding added between them for correctness.
struct NoAutoPaddingScope {
  MCStreamer &OS;
  const bool OldAllowAutoPadding;
  NoAutoPaddingScope(MCStreamer &OS)
      : OS(OS), OldAllowAutoPadding(OS.getAllowAutoPadding()) {
    changeAndComment(false);
  }
  ~NoAutoPaddingScope() { changeAndComment(OldAllowAutoPadding); }
  void changeAndComment(bool b) {
    if (b == OS.getAllowAutoPadding())
      return;
    OS.setAllowAutoPadding(b);
    if (b)
      OS.emitRawComment("autopadding");
    else
      OS.emitRawComment("noautopadding");
  }
};

/// Emit a user-to-kernel interrupt entry using the TSS-selected SS0:ESP0.
/// Unlike the same-CPL entries above, the processor has already saved the
/// complete outer-privilege frame, so this bridge performs no client-stack
/// writes and returns through the original five-dword IRETD frame.
class X86OwnedCPL3Interrupt32Emitter {
  function_ref<void(const MCInst &)> Emit;
  MCStreamer &OS;
  MCContext &Ctx;
  MCSymbol *Body;
  unsigned DataSelector;
  unsigned ExtraSelector;
  unsigned ReturnStack;
  bool HasErrorCode;
  bool VectorTable;
  std::optional<unsigned> DebugPolicy;
  bool V86Frame;
  const MCExpr *MixedFrameStackTop;

  void op(unsigned Opcode) { Emit(MCInstBuilder(Opcode)); }
  void reg(unsigned Opcode, MCRegister Reg) {
    Emit(MCInstBuilder(Opcode).addReg(Reg));
  }
  void regs(unsigned Opcode, MCRegister Dst, MCRegister Src) {
    Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src));
  }
  void imm(unsigned Opcode, MCRegister Dst, MCRegister Src, int64_t Value) {
    Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src).addImm(Value));
  }
  static MCInstBuilder mem(MCInstBuilder Insn, MCRegister Base, int Offset,
                           MCRegister Segment) {
    return Insn.addReg(Base)
        .addImm(1)
        .addReg(X86::NoRegister)
        .addImm(Offset)
        .addReg(Segment);
  }
  void load32(MCRegister Dst, MCRegister Base, int Offset,
              MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV32rm).addReg(Dst), Base, Offset, Segment));
  }
  void loadWordZeroExtend(MCRegister Dst, MCRegister Base, int Offset,
                          MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOVZX32rm16).addReg(Dst), Base, Offset,
             Segment));
  }
  void store32(MCRegister Base, int Offset, MCRegister Src,
               MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV32mr), Base, Offset, Segment).addReg(Src));
  }
  void saveSelector(MCRegister Selector) {
    Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::EAX).addImm(0));
    regs(X86::MOV16rs, X86::AX, Selector);
    reg(X86::PUSH32r, X86::EAX);
  }
  void loadClientSelector(int Offset, MCRegister Selector) {
    loadWordZeroExtend(X86::EAX, X86::ESI, Offset, X86::SS);
    regs(X86::MOV16sr, Selector, X86::AX);
  }

  void branchIfEqual(MCSymbol *Target) {
    Emit(MCInstBuilder(X86::JCC_1)
             .addExpr(MCSymbolRefExpr::create(Target, Ctx))
             .addImm(X86::COND_E));
  }
  void jump(MCSymbol *Target) {
    Emit(MCInstBuilder(X86::JMP_1)
             .addExpr(MCSymbolRefExpr::create(Target, Ctx)));
  }
  void normalizeMixedFrame() {
    MCSymbol *NoError = Ctx.createTempSymbol();
    MCSymbol *Error = Ctx.createTempSymbol();
    MCSymbol *Halt = Ctx.createTempSymbol();
    MCSymbol *Ready = Ctx.createTempSymbol();

    // Inspect untouched ESP without clobbering any client GPR or reading
    // unclassified hardware words. The caller supplied a fixed TSS ESP0.
    op(X86::CLI);
    auto CompareESP = [&](int FrameSize) {
      Emit(MCInstBuilder(X86::CMP32ri)
               .addReg(X86::ESP)
               .addExpr(MCBinaryExpr::createSub(
                   MixedFrameStackTop, MCConstantExpr::create(FrameSize, Ctx),
                   Ctx)));
    };
    CompareESP(V86Frame ? 36 : 20);
    branchIfEqual(NoError);
    CompareESP(V86Frame ? 40 : 24);
    branchIfEqual(Error);
    OS.emitLabel(Halt);
    op(X86::HLT);
    jump(Halt);

    // Put an error-presence tag and error word immediately below EIP for
    // either entry. The no-error case provides a zero placeholder.
    OS.emitLabel(NoError);
    if (V86Frame) {
      Emit(mem(MCInstBuilder(X86::TEST32mi), X86::ESP, 8, X86::SS)
               .addImm(0x20000));
      branchIfEqual(Halt);
    }
    Emit(MCInstBuilder(X86::PUSH32i8).addImm(0));
    Emit(MCInstBuilder(X86::PUSH32i8).addImm(0));
    jump(Ready);
    OS.emitLabel(Error);
    if (V86Frame) {
      Emit(mem(MCInstBuilder(X86::TEST32mi), X86::ESP, 12, X86::SS)
               .addImm(0x20000));
      branchIfEqual(Halt);
    }
    Emit(MCInstBuilder(X86::PUSH32i8).addImm(1));
    OS.emitLabel(Ready);
  }

public:
  X86OwnedCPL3Interrupt32Emitter(function_ref<void(const MCInst &)> Emit,
                                 MCStreamer &OS, MCSymbol *Body,
                                 unsigned DataSelector,
                                 unsigned ExtraSelector,
                                 unsigned ReturnStack, bool HasErrorCode,
                                 bool VectorTable, bool V86Frame,
                                 std::optional<unsigned> DebugPolicy,
                                 const MCExpr *MixedFrameStackTop)
      : Emit(Emit), OS(OS), Ctx(OS.getContext()), Body(Body),
        DataSelector(DataSelector), ExtraSelector(ExtraSelector),
        ReturnStack(ReturnStack), HasErrorCode(HasErrorCode),
        VectorTable(VectorTable), V86Frame(V86Frame),
        DebugPolicy(DebugPolicy), MixedFrameStackTop(MixedFrameStackTop) {}

  void emit() {
    if (VectorTable) {
      MCSymbol *Bridge = Ctx.createTempSymbol();
      for (unsigned Vector = 0; Vector != 256; ++Vector) {
        // Preserve a fixed seven-byte stride for mixed-width IDT builders.
        // The bridge masks the sign-extended immediate back to 0..255.
        MCSymbol *Next = Ctx.createTempSymbol();
        OS.emitInt8(0x6a); // push imm8 (sign extended to 32 bits)
        OS.emitInt8(Vector);
        OS.emitInt8(0xe9); // jmp rel32
        OS.emitValue(MCBinaryExpr::createSub(
                         MCSymbolRefExpr::create(Bridge, Ctx),
                         MCSymbolRefExpr::create(Next, Ctx), Ctx),
                     4);
        OS.emitLabel(Next);
      }
      OS.emitLabel(Bridge);
    }

    // The IRETD frame is EIP, CS, EFLAGS, old ESP, old SS. An exception
    // also pushes an error dword before EIP. A vector-table stub adds its
    // tag below the hardware frame before entering this bridge.
    // Save all client GPRs and selectors on the TSS stack before touching DS
    // or ES; the user stack and its descriptors are never used as scratch.
    if (MixedFrameStackTop)
      normalizeMixedFrame();
    op(X86::PUSHA32);
    if (!MixedFrameStackTop)
      op(X86::CLI);
    if (V86Frame) {
      // V86 selectors are in the hardware frame. Keep the same offsets for
      // the rest of the provider snapshot without saving CPU-cleared values.
      imm(X86::SUB32ri8, X86::ESP, X86::ESP, 16);
    } else {
      saveSelector(X86::DS);
      saveSelector(X86::ES);
      saveSelector(X86::FS);
      saveSelector(X86::GS);
    }
    regs(X86::MOV32rr, X86::ESI, X86::ESP);
    regs(X86::MOV32rr, X86::EBP, X86::ESI);
    imm(X86::ADD32ri8, X86::EBP, X86::EBP,
        MixedFrameStackTop ? 56 : HasErrorCode || VectorTable ? 52 : 48);

    Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::EAX).addImm(DataSelector));
    regs(X86::MOV16sr, X86::DS, X86::AX);
    Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::EAX).addImm(ExtraSelector));
    regs(X86::MOV16sr, X86::ES, X86::AX);

    // The C stack is aligned independently of ESP0's interrupt-frame offset.
    // State and outgoing arguments remain below the private register image.
    Emit(MCInstBuilder(X86::AND32ri)
             .addReg(X86::ESP)
             .addReg(X86::ESP)
             .addImm(static_cast<int32_t>(~15u)));
    imm(X86::SUB32ri8, X86::ESP, X86::ESP, 64);
    regs(X86::MOV32rr, X86::EDI, X86::ESP);

    // State layout matches x86_owned_interrupt32_state_t. SS:ESP identify
    // the user values from the outer-privilege hardware frame; they are
    // descriptive and remain unchanged even if C writes those fields.
    if (DebugPolicy) {
      // Same-CPL hardware leaves only EIP, CS and EFLAGS on the current
      // provider stack. Read the optional outer words only on a CPL3 entry.
      MCSymbol *SameCPL = Ctx.createTempSymbol();
      MCSymbol *HaveStack = Ctx.createTempSymbol();
      loadWordZeroExtend(X86::EBX, X86::EBP, 4, X86::SS);
      Emit(MCInstBuilder(X86::TEST32ri).addReg(X86::EBX).addImm(3));
      Emit(MCInstBuilder(X86::JCC_1)
               .addExpr(MCSymbolRefExpr::create(SameCPL, Ctx))
               .addImm(X86::COND_E));
      loadWordZeroExtend(X86::EAX, X86::EBP, 16, X86::SS);
      load32(X86::EDX, X86::EBP, 12, X86::SS);
      Emit(MCInstBuilder(X86::JMP_1)
               .addExpr(MCSymbolRefExpr::create(HaveStack, Ctx)));
      OS.emitLabel(SameCPL);
      Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::EAX).addImm(0));
      regs(X86::MOV16rs, X86::AX, X86::SS);
      Emit(mem(MCInstBuilder(X86::LEA32r).addReg(X86::EDX), X86::EBP, 12,
               X86::NoRegister));
      OS.emitLabel(HaveStack);
    } else {
      loadWordZeroExtend(X86::EAX, X86::EBP, 16, X86::SS);
      load32(X86::EDX, X86::EBP, 12, X86::SS);
    }
    store32(X86::EDI, 0, X86::EAX, X86::DS);
    for (auto [SourceOffset, DestinationOffset] :
         {std::pair{0, 4}, std::pair{4, 8}, std::pair{8, 12},
          std::pair{12, 16}, std::pair{16, 20}, std::pair{20, 24},
          std::pair{24, 28}}) {
      if (SourceOffset <= 12) {
        // State is GS, FS, ES, DS; the hardware tail is ES, DS, FS, GS.
        static constexpr int V86Offsets[] = {32, 28, 20, 24};
        loadWordZeroExtend(X86::EAX, V86Frame ? X86::EBP : X86::ESI,
                           V86Frame ? V86Offsets[SourceOffset / 4]
                                    : SourceOffset,
                           X86::SS);
      } else
        load32(X86::EAX, X86::ESI, SourceOffset, X86::SS);
      store32(X86::EDI, DestinationOffset, X86::EAX, X86::DS);
    }
    store32(X86::EDI, 32, X86::EDX, X86::DS);
    for (auto [SourceOffset, DestinationOffset] :
         {std::pair{32, 36}, std::pair{36, 40}, std::pair{40, 44},
          std::pair{44, 48}}) {
      load32(X86::EAX, X86::ESI, SourceOffset, X86::SS);
      store32(X86::EDI, DestinationOffset, X86::EAX, X86::DS);
    }
    load32(X86::EAX, X86::EBP, 0, X86::SS);
    store32(X86::EDI, 52, X86::EAX, X86::DS);
    loadWordZeroExtend(X86::EAX, X86::EBP, 4, X86::SS);
    store32(X86::EDI, 56, X86::EAX, X86::DS);
    load32(X86::EAX, X86::EBP, 8, X86::SS);
    store32(X86::EDI, 60, X86::EAX, X86::DS);

    // Null FS/GS, clear DF, and keep IF disabled while executing provider C.
    Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::EAX).addImm(0));
    regs(X86::MOV16sr, X86::FS, X86::AX);
    regs(X86::MOV16sr, X86::GS, X86::AX);
    op(X86::CLD);
    imm(X86::SUB32ri8, X86::ESP, X86::ESP, 16);
    store32(X86::ESP, 0, X86::EDI, X86::SS);
    if (MixedFrameStackTop) {
      load32(X86::EAX, X86::EBP, -8, X86::SS);
      store32(X86::ESP, 4, X86::EAX, X86::SS);
      load32(X86::EAX, X86::EBP, -4, X86::SS);
      store32(X86::ESP, 8, X86::EAX, X86::SS);
    } else if (HasErrorCode) {
      load32(X86::EAX, X86::EBP, -4, X86::SS);
      store32(X86::ESP, 4, X86::EAX, X86::SS);
    } else if (VectorTable) {
      load32(X86::EAX, X86::EBP, -4, X86::SS);
      imm(X86::AND32ri, X86::EAX, X86::EAX, 255);
      store32(X86::ESP, 4, X86::EAX, X86::SS);
    }
    Emit(MCInstBuilder(X86::CALLpcrel32)
             .addExpr(MCSymbolRefExpr::create(Body, Ctx)));
    imm(X86::ADD32ri8, X86::ESP, X86::ESP, 16);

    // Apply the documented GPR and arithmetic-flag edits. Only exception
    // handlers may change the return EIP; the other frame fields stay intact.
    for (auto [StateOffset, SavedOffset] :
         {std::pair{20, 16}, std::pair{24, 20}, std::pair{28, 24},
          std::pair{36, 32}, std::pair{40, 36}, std::pair{44, 40},
          std::pair{48, 44}}) {
      load32(X86::EAX, X86::EDI, StateOffset, X86::DS);
      store32(X86::ESI, SavedOffset, X86::EAX, X86::SS);
    }
    if (HasErrorCode || MixedFrameStackTop) {
      MCSymbol *KeepEIP = nullptr;
      if (MixedFrameStackTop) {
        KeepEIP = Ctx.createTempSymbol();
        load32(X86::EAX, X86::EBP, -8, X86::SS);
        Emit(MCInstBuilder(X86::TEST32rr)
                 .addReg(X86::EAX)
                 .addReg(X86::EAX));
        branchIfEqual(KeepEIP);
      }
      if (V86Frame)
        loadWordZeroExtend(X86::EAX, X86::EDI, 52, X86::DS);
      else
        load32(X86::EAX, X86::EDI, 52, X86::DS);
      store32(X86::EBP, 0, X86::EAX, X86::SS);
      if (KeepEIP)
        OS.emitLabel(KeepEIP);
    }
    load32(X86::EAX, X86::EDI, 60, X86::DS);
    load32(X86::EDX, X86::EBP, 8, X86::SS);
    if (DebugPolicy && (*DebugPolicy & 2)) {
      // TF may be cleared by the staged value but never set by it.
      regs(X86::MOV32rr, X86::ECX, X86::EAX);
      imm(X86::OR32ri, X86::ECX, X86::ECX, static_cast<int32_t>(~0x100u));
      Emit(MCInstBuilder(X86::AND32rr)
               .addReg(X86::EDX)
               .addReg(X86::EDX)
               .addReg(X86::ECX));
    }
    unsigned EditMask = 0x8d5;
    if (DebugPolicy && (*DebugPolicy & 1))
      EditMask |= 0x10000; // Set-only: retain any hardware-saved RF.
    imm(X86::AND32ri, X86::EAX, X86::EAX, EditMask);
    imm(X86::AND32ri, X86::EDX, X86::EDX,
        static_cast<int32_t>(~0x8d5u));
    Emit(MCInstBuilder(X86::OR32rr)
             .addReg(X86::EDX)
             .addReg(X86::EDX)
             .addReg(X86::EAX));
    store32(X86::EBP, 8, X86::EDX, X86::SS);

    // IRETD restores all four V86 data segments directly from the frame.
    if (!V86Frame) {
      loadClientSelector(12, X86::DS);
      loadClientSelector(8, X86::ES);
      loadClientSelector(4, X86::FS);
      loadClientSelector(0, X86::GS);
    }
    if (ReturnStack) {
      // Seed ESP[31:16] for IRETD to an SS.B=0 destination. The provider
      // alias maps the same low 16-bit offsets as this stack's window.
      // The selector save slots are free after the four loads above.
      load32(X86::EAX, X86::EBP, 12, X86::SS);
      imm(X86::AND32ri, X86::EAX, X86::EAX,
          static_cast<int32_t>(0xffff0000u));
      Emit(mem(MCInstBuilder(X86::LEA32r).addReg(X86::EDX), X86::ESI, 16,
               X86::NoRegister));
      imm(X86::AND32ri, X86::EDX, X86::EDX, 0xffff);
      Emit(MCInstBuilder(X86::OR32rr)
               .addReg(X86::EAX)
               .addReg(X86::EAX)
               .addReg(X86::EDX));
      store32(X86::ESI, 0, X86::EAX, X86::SS);
      Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::EAX).addImm(ReturnStack));
      store32(X86::ESI, 4, X86::EAX, X86::SS);
      Emit(mem(MCInstBuilder(X86::LSS32rm).addReg(X86::ESP), X86::ESI, 0,
               X86::SS));
    } else {
      regs(X86::MOV32rr, X86::ESP, X86::ESI);
      imm(X86::ADD32ri8, X86::ESP, X86::ESP, 16);
    }
    op(X86::POPA32);
    if (HasErrorCode || VectorTable || MixedFrameStackTop) {
      // Drop the hardware error word or software vector tag. For the
      // provider alias, preserve the seeded high half by advancing only SP.
      if (ReturnStack)
        imm(X86::ADD16ri8, X86::SP, X86::SP, MixedFrameStackTop ? 8 : 4);
      else
        imm(X86::ADD32ri8, X86::ESP, X86::ESP, MixedFrameStackTop ? 8 : 4);
    }
    op(X86::IRET32);
  }
};

/// Emit a same-CPL protected far-JMP entry with no interrupt or CALL frame.
/// The only incoming memory writes are the 60-byte save below client ESP. The
/// const state copy and synthetic C argument frame live on the provider stack.
class X86OwnedFarJump32Emitter {
  function_ref<void(const MCInst &)> Emit;
  const MCExpr *StackTop;
  unsigned DataSelector;
  unsigned StackSelector;

  void op(unsigned Opcode) { Emit(MCInstBuilder(Opcode)); }

  void reg(unsigned Opcode, MCRegister Reg) {
    Emit(MCInstBuilder(Opcode).addReg(Reg));
  }

  void regs(unsigned Opcode, MCRegister Dst, MCRegister Src) {
    Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src));
  }

  void imm(unsigned Opcode, MCRegister Dst, MCRegister Src, int64_t Value) {
    Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src).addImm(Value));
  }

  static MCInstBuilder mem(MCInstBuilder Insn, MCRegister Base, int Offset,
                           MCRegister Segment) {
    return Insn.addReg(Base)
        .addImm(1)
        .addReg(X86::NoRegister)
        .addImm(Offset)
        .addReg(Segment);
  }

  void load16(MCRegister Dst, MCRegister Base, int Offset,
              MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV16rm).addReg(Dst), Base, Offset, Segment));
  }

  void loadWordZeroExtend(MCRegister Dst, MCRegister Base, int Offset,
                          MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOVZX32rm16).addReg(Dst), Base, Offset,
             Segment));
  }

  void load32(MCRegister Dst, MCRegister Base, int Offset,
              MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV32rm).addReg(Dst), Base, Offset, Segment));
  }

  void store16(MCRegister Base, int Offset, MCRegister Src,
               MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV16mr), Base, Offset, Segment).addReg(Src));
  }

  void store32(MCRegister Base, int Offset, MCRegister Src,
               MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV32mr), Base, Offset, Segment).addReg(Src));
  }

  void saveSelector(MCRegister Selector) {
    regs(X86::MOV16rs, X86::AX, Selector);
    Emit(MCInstBuilder(X86::MOVZX32rr16).addReg(X86::EAX).addReg(X86::AX));
    reg(X86::PUSH32r, X86::EAX);
  }

public:
  X86OwnedFarJump32Emitter(function_ref<void(const MCInst &)> Emit,
                           const MCExpr *StackTop, unsigned DataSelector,
                           unsigned StackSelector)
      : Emit(Emit), StackTop(StackTop), DataSelector(DataSelector),
        StackSelector(StackSelector) {}

  void emit() {
    // PUSHFD records the original flags before CLI. With SS.B=1, the following
    // PUSHAD and six zero-extended selector pushes occupy exactly 60 bytes
    // below incoming ESP. PUSHAD's ESP slot is the value after PUSHFD.
    op(X86::PUSHF32);
    op(X86::CLI);
    op(X86::PUSHA32);
    saveSelector(X86::DS);
    saveSelector(X86::ES);
    saveSelector(X86::FS);
    saveSelector(X86::GS);
    saveSelector(X86::SS);
    saveSelector(X86::CS);
    regs(X86::MOV32rr, X86::EBX, X86::ESP);

    // Preserve access to the old client stack through FS before replacing the
    // provider data and stack selectors.
    loadWordZeroExtend(X86::EAX, X86::EBX, 4, X86::SS);
    regs(X86::MOV16sr, X86::FS, X86::AX);
    Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::EAX).addImm(DataSelector));
    regs(X86::MOV16sr, X86::DS, X86::AX);
    regs(X86::MOV16sr, X86::ES, X86::AX);

    // Load the new ESP before MOV SS so the architectural shadow covers its
    // immediately following stack update. The provider's DS and SS bases are
    // required to match so this record is readable through the C pointer ABI.
    Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::EDI).addExpr(StackTop));
    Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::EAX).addImm(StackSelector));
    regs(X86::MOV16sr, X86::SS, X86::AX);
    regs(X86::MOV32rr, X86::ESP, X86::EDI);

    // Keep the 48-byte state above the active C stack. The conventional
    // 16-byte argument area begins at stack_top-68, with the state pointer in
    // its first argument slot and the fake return word never used.
    imm(X86::SUB32ri8, X86::ESP, X86::ESP, 68);
    regs(X86::MOV32rr, X86::EDI, X86::ESP);
    imm(X86::ADD32ri8, X86::EDI, X86::EDI, 16);
    for (auto [SourceOffset, DestOffset] :
         {std::pair{52, 0}, std::pair{40, 4}, std::pair{48, 8},
          std::pair{44, 12}, std::pair{28, 16}, std::pair{24, 20},
          std::pair{32, 24}}) {
      load32(X86::EAX, X86::EBX, SourceOffset, X86::FS);
      store32(X86::EDI, DestOffset, X86::EAX, X86::DS);
    }
    load32(X86::EAX, X86::EBX, 36, X86::FS);
    imm(X86::ADD32ri8, X86::EAX, X86::EAX, 4);
    store32(X86::EDI, 28, X86::EAX, X86::DS);
    for (auto [SourceOffset, DestOffset] :
         {std::pair{20, 32}, std::pair{16, 34}, std::pair{12, 36},
          std::pair{8, 38}, std::pair{4, 40}, std::pair{0, 42}}) {
      load16(X86::AX, X86::EBX, SourceOffset, X86::FS);
      store16(X86::EDI, DestOffset, X86::AX, X86::DS);
    }
    load32(X86::EAX, X86::EBX, 56, X86::FS);
    store32(X86::EDI, 44, X86::EAX, X86::DS);

    // ESP points at the synthetic near C return slot; the state remains above
    // the initial stack pointer, where ordinary C stack growth cannot clobber.
    // The function type is noreturn and Sema rejects C returns.
    Emit(MCInstBuilder(X86::MOV32mi)
             .addReg(X86::ESP).addImm(1).addReg(X86::NoRegister)
             .addImm(0).addReg(X86::SS).addImm(0));
    store32(X86::ESP, 4, X86::EDI, X86::SS);
    Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::EAX).addImm(0));
    regs(X86::MOV16sr, X86::FS, X86::AX);
    regs(X86::MOV16sr, X86::GS, X86::AX);
    op(X86::CLD);
  }
};

/// Emit a same-CPL protected far-CALL entry with a real RETF continuation.
/// The only client-stack writes are PUSHFD and PUSHAD, exactly 36 bytes below
/// the post-LCALL ESP. The return frame itself is read-only and remains at its
/// original address until LRET32 consumes it.
class X86OwnedFarEntry32Emitter {
  function_ref<void(const MCInst &)> Emit;
  MCStreamer &OS;
  MCContext &Ctx;
  const MCExpr *StackTop;
  MCSymbol *Entry;
  MCSymbol *Body;
  unsigned DataSelector;
  unsigned StackSelector;

  void op(unsigned Opcode) { Emit(MCInstBuilder(Opcode)); }

  void reg(unsigned Opcode, MCRegister Reg) {
    Emit(MCInstBuilder(Opcode).addReg(Reg));
  }

  void regs(unsigned Opcode, MCRegister Dst, MCRegister Src) {
    Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src));
  }

  void imm(unsigned Opcode, MCRegister Dst, MCRegister Src, int64_t Value) {
    Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src).addImm(Value));
  }

  void movImm32(MCRegister Dst, const MCOperand &Value) {
    Emit(MCInstBuilder(X86::MOV32ri).addReg(Dst).addOperand(Value));
  }

  static MCInstBuilder mem(MCInstBuilder Insn, MCRegister Base, int Offset,
                           MCRegister Segment) {
    return Insn.addReg(Base)
        .addImm(1)
        .addReg(X86::NoRegister)
        .addImm(Offset)
        .addReg(Segment);
  }

  void load16(MCRegister Dst, MCRegister Base, int Offset,
              MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV16rm).addReg(Dst), Base, Offset, Segment));
  }

  void load32(MCRegister Dst, MCRegister Base, int Offset,
              MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV32rm).addReg(Dst), Base, Offset, Segment));
  }

  void store16(MCRegister Base, int Offset, MCRegister Src,
               MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV16mr), Base, Offset, Segment).addReg(Src));
  }

  void store32(MCRegister Base, int Offset, MCRegister Src,
               MCRegister Segment) {
    Emit(mem(MCInstBuilder(X86::MOV32mr), Base, Offset, Segment).addReg(Src));
  }

  void saveSelector(MCRegister Selector, int Offset) {
    regs(X86::MOV16rs, X86::AX, Selector);
    store16(X86::EDI, Offset, X86::AX, X86::DS);
  }

public:
  X86OwnedFarEntry32Emitter(function_ref<void(const MCInst &)> Emit,
                            MCStreamer &OS, MCContext &Ctx,
                            const MCExpr *StackTop, MCSymbol *Entry,
                            MCSymbol *Body,
                            unsigned DataSelector, unsigned StackSelector)
      : Emit(Emit), OS(OS), Ctx(Ctx), StackTop(StackTop), Entry(Entry),
        Body(Body),
        DataSelector(DataSelector), StackSelector(StackSelector) {}

  void emit() {
    MCSymbol *ReturnWithIFClear = Ctx.createTempSymbol();

    // LCALL32 leaves EIP at [ESP] and its padded CS at [ESP+4]. PUSHFD then
    // CLI and PUSHAD form the complete 36-byte writable client scratch image.
    op(X86::PUSHF32);
    op(X86::CLI);
    op(X86::PUSHA32);
    regs(X86::MOV32rr, X86::EBX, X86::ESP);

    // Capture the old DS before installing the provider selector. The state
    // record is then writable through provider DS, while every remaining
    // client-stack read explicitly uses the original SS base.
    regs(X86::MOV16rs, X86::AX, X86::DS);
    movImm32(X86::EDX, MCOperand::createImm(DataSelector));
    regs(X86::MOV16sr, X86::DS, X86::DX);
    movImm32(X86::EDI, MCOperand::createExpr(StackTop));
    imm(X86::SUB32ri8, X86::EDI, X86::EDI, 64);
    store16(X86::EDI, 32, X86::AX, X86::DS);

    saveSelector(X86::ES, 34);
    movImm32(X86::EDX, MCOperand::createImm(DataSelector));
    regs(X86::MOV16sr, X86::ES, X86::DX);
    saveSelector(X86::FS, 36);
    saveSelector(X86::GS, 38);
    saveSelector(X86::SS, 40);
    saveSelector(X86::CS, 42);

    // PUSHA32 order at EBX is EDI, ESI, EBP, saved ESP, EBX, EDX, ECX, EAX.
    // The saved ESP is four bytes below the post-LCALL value because PUSHFD
    // ran first.
    for (auto [SourceOffset, DestOffset] :
         {std::pair{28, 0}, std::pair{16, 4}, std::pair{24, 8},
          std::pair{20, 12}, std::pair{4, 16}, std::pair{0, 20},
          std::pair{8, 24}}) {
      load32(X86::EAX, X86::EBX, SourceOffset, X86::SS);
      store32(X86::EDI, DestOffset, X86::EAX, X86::DS);
    }
    load32(X86::EAX, X86::EBX, 12, X86::SS);
    imm(X86::ADD32ri8, X86::EAX, X86::EAX, 4);
    store32(X86::EDI, 28, X86::EAX, X86::DS);
    load32(X86::EAX, X86::EBX, 36, X86::SS);
    store32(X86::EDI, 48, X86::EAX, X86::DS);
    load32(X86::EAX, X86::EBX, 40, X86::SS);
    store32(X86::EDI, 52, X86::EAX, X86::DS);
    load32(X86::EAX, X86::EBX, 32, X86::SS);
    store32(X86::EDI, 56, X86::EAX, X86::DS);

    // EIP names this entry point; return_eip/return_cs are an exact copy of
    // the original padded hardware frame. The entry selector fields are
    // already captured above, and all state fields are read-only to C.
    movImm32(X86::EAX,
             MCOperand::createExpr(MCSymbolRefExpr::create(Entry, Ctx)));
    store32(X86::EDI, 44, X86::EAX, X86::DS);

    // Set the provider stack with MOV SS and MOV ESP adjacent. State occupies
    // [top-64, top-4); the 16-byte C argument area is [top-80, top-64), so
    // normal C stack growth cannot overwrite the snapshot.
    movImm32(X86::EDX, MCOperand::createExpr(StackTop));
    movImm32(X86::EAX, MCOperand::createImm(StackSelector));
    regs(X86::MOV16sr, X86::SS, X86::AX);
    regs(X86::MOV32rr, X86::ESP, X86::EDX);
    imm(X86::SUB32ri8, X86::ESP, X86::ESP, 80);
    movImm32(X86::EAX, MCOperand::createImm(0));
    regs(X86::MOV16sr, X86::FS, X86::AX);
    regs(X86::MOV16sr, X86::GS, X86::AX);
    op(X86::CLD);
    store32(X86::ESP, 0, X86::EDI, X86::SS);
    Emit(MCInstBuilder(X86::CALLpcrel32)
             .addExpr(MCSymbolRefExpr::create(Body, Ctx)));
    imm(X86::ADD32ri8, X86::ESP, X86::ESP, 16);

    // Stage the four client data selectors and SS before changing any
    // provider segment. ESP-based accesses explicitly retain provider SS.
    imm(X86::SUB32ri8, X86::ESP, X86::ESP, 16);
    for (auto [StateOffset, TempOffset] :
         {std::pair{32, 0}, std::pair{34, 2}, std::pair{36, 4},
          std::pair{38, 6}, std::pair{40, 8}}) {
      load16(X86::AX, X86::EDI, StateOffset, X86::DS);
      store16(X86::ESP, TempOffset, X86::AX, X86::SS);
    }
    load32(X86::EAX, X86::EDI, 56, X86::DS);
    Emit(MCInstBuilder(X86::TEST32ri).addReg(X86::EAX).addImm(0x200));

    load16(X86::AX, X86::ESP, 0, X86::SS);
    regs(X86::MOV16sr, X86::DS, X86::AX);
    load16(X86::AX, X86::ESP, 2, X86::SS);
    regs(X86::MOV16sr, X86::ES, X86::AX);
    load16(X86::AX, X86::ESP, 4, X86::SS);
    regs(X86::MOV16sr, X86::FS, X86::AX);
    load16(X86::AX, X86::ESP, 6, X86::SS);
    regs(X86::MOV16sr, X86::GS, X86::AX);

    // Restore the original stack selector and saved scratch pointer as an
    // indivisible pair. POPAD leaves ESP at the saved EFLAGS dword.
    load16(X86::AX, X86::ESP, 8, X86::SS);
    regs(X86::MOV16sr, X86::SS, X86::AX);
    regs(X86::MOV32rr, X86::ESP, X86::EBX);
    op(X86::POPA32);
    Emit(MCInstBuilder(X86::JCC_1)
             .addExpr(MCSymbolRefExpr::create(ReturnWithIFClear, Ctx))
             .addImm(X86::COND_E));

    // POPFD cannot enable IF before the far return without exposing the
    // client frame to an interrupt in the return window. For original IF=1,
    // mask IF in the compiler-owned scratch flags, POPFD, then use STI's
    // one-instruction shadow to make LRET32 the first interruptible boundary.
    reg(X86::PUSH32r, X86::EAX);
    load32(X86::EAX, X86::ESP, 4, X86::SS);
    imm(X86::AND32ri, X86::EAX, X86::EAX,
        static_cast<int32_t>(~0x200u));
    store32(X86::ESP, 4, X86::EAX, X86::SS);
    reg(X86::POP32r, X86::EAX);
    op(X86::POPF32);
    op(X86::STI);
    op(X86::LRET32);

    OS.emitLabel(ReturnWithIFClear);
    op(X86::POPF32);
    op(X86::LRET32);
    OS.emitLabel(Body);
  }
};

namespace {
class IA16DispatchedFarEntryEmitter {
  function_ref<void(const MCInst &, bool)> EmitInstruction;
  bool WidePath = false;

  void Emit(const MCInst &Inst) { EmitInstruction(Inst, WidePath); }
  MCStreamer &Streamer;
  MCContext &Context;
  const MCExpr *Control;
  const MCExpr *Depth;
  const MCExpr *StackTop;
  unsigned Stride;
  bool HasOverflowCode;
  unsigned OverflowCode;

  static constexpr int SavedSP = 40;
  static constexpr int SavedSS = 42;
  static constexpr int RecordSize = 44;

  static MCInstBuilder memory(MCInstBuilder Inst, MCRegister Base,
                             MCOperand Offset, MCRegister Segment) {
    return Inst.addReg(Base).addImm(1).addReg(0).addOperand(Offset)
        .addReg(Segment);
  }

  void op(unsigned Opcode) { Emit(MCInstBuilder(Opcode)); }

  void reg(unsigned Opcode, MCRegister Reg) {
    Emit(MCInstBuilder(Opcode).addReg(Reg));
  }

  void regs(unsigned Opcode, MCRegister Dst, MCRegister Src) {
    Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src));
  }

  void arithmetic(unsigned Opcode, MCRegister Reg, int Value) {
    Emit(MCInstBuilder(Opcode).addReg(Reg).addReg(Reg).addImm(Value));
  }

  void load(unsigned Opcode, MCRegister Dst, MCRegister Base, int Offset,
            MCRegister Segment) {
    Emit(memory(MCInstBuilder(Opcode).addReg(Dst), Base,
                MCOperand::createImm(Offset), Segment));
  }

  void store(unsigned Opcode, MCRegister Base, int Offset, MCRegister Src,
             MCRegister Segment) {
    Emit(memory(MCInstBuilder(Opcode), Base, MCOperand::createImm(Offset),
                Segment).addReg(Src));
  }

  void testByte(unsigned Opcode, const MCExpr *Address, unsigned Value) {
    Emit(memory(MCInstBuilder(Opcode), 0, MCOperand::createExpr(Address),
                X86::CS).addImm(Value));
  }

  void branch(unsigned Opcode, const MCSymbol *Target) {
    Emit(MCInstBuilder(Opcode)
             .addExpr(MCSymbolRefExpr::create(Target, Context)));
  }

  void branchShort(X86::CondCode CC, const MCSymbol *Target) {
    Emit(MCInstBuilder(X86::JCC_1)
             .addExpr(MCSymbolRefExpr::create(Target, Context))
             .addImm(CC));
  }

  void emitBody(bool Wide, const MCSymbol *Handler) {
    static constexpr unsigned LegacyRegs[] = {
        X86::AX, X86::BX, X86::CX, X86::DX, X86::SI, X86::DI, X86::BP};
    static constexpr unsigned WideRegs[] = {
        X86::EAX, X86::EBX, X86::ECX, X86::EDX, X86::ESI, X86::EDI, X86::EBP};
    ArrayRef<unsigned> GPRs = Wide ? ArrayRef(WideRegs) : ArrayRef(LegacyRegs);
    const int Flags = Wide ? 40 : 18;
    const int PublicFlags = Wide ? 36 : 18;

    // Stack the entire register image in public ABI order. The saved ESP
    // dword is private and sits between GS and FLAGS in the foreign frame.
    if (Wide) {
      reg(X86::PUSH32r, X86::ESP);
      op(X86::PUSHGS16);
      op(X86::PUSHFS16);
    }
    op(X86::PUSHES16);
    op(X86::PUSHDS16);
    for (unsigned Reg : llvm::reverse(GPRs))
      reg(Wide ? X86::PUSH32r : X86::PUSH16r, Reg);
    regs(X86::MOV16rr, X86::BP, X86::SP);

    // Allocate the slot with IRQs masked. Its record is above the
    // downward-growing C stack in the provider segment.
    Emit(memory(MCInstBuilder(X86::MOV8rm).addReg(X86::AL), 0,
                MCOperand::createExpr(Depth), X86::CS));
    Emit(MCInstBuilder(X86::MOV8ri).addReg(X86::AH).addImm(0));
    Emit(MCInstBuilder(X86::MOV16ri).addReg(X86::BX).addImm(Stride));
    reg(X86::MUL16r, X86::BX);
    Emit(MCInstBuilder(X86::MOV16ri).addReg(X86::DI).addExpr(StackTop));
    Emit(MCInstBuilder(X86::SUB16rr)
             .addReg(X86::DI).addReg(X86::DI).addReg(X86::AX));
    arithmetic(X86::SUB16ri8, X86::DI, RecordSize);
    testByte(X86::ADD8mi, Depth, 1);

    // Copy from original SS to provider CS. Both ranges are required
    // to fit in their segments. The word path includes FLAGS in the copy.
    regs(X86::MOV16rr, X86::BX, X86::DI);
    regs(X86::MOV16rr, X86::SI, X86::BP);
    regs(X86::MOV16rs, X86::DX, X86::SS);
    regs(X86::MOV16sr, X86::DS, X86::DX);
    regs(X86::MOV16rs, X86::AX, X86::CS);
    regs(X86::MOV16sr, X86::ES, X86::AX);
    Emit(MCInstBuilder(X86::MOV16ri).addReg(X86::CX).addImm(Wide ? 18 : 10));
    op(X86::CLD);
    op(X86::REP_MOVSW_16);
    if (Wide) {
      load(X86::MOV16rm, X86::CX, X86::BP, Flags, 0);
      store(X86::MOV16mr, X86::BX, PublicFlags, X86::CX, X86::ES);
    }
    store(X86::MOV16mr, X86::BX, SavedSP, X86::BP, X86::ES);
    store(X86::MOV16mr, X86::BX, SavedSS, X86::DX, X86::ES);

    regs(X86::MOV16sr, X86::DS, X86::AX);
    if (Wide)
      regs(X86::MOVZX32rr16, X86::EBX, X86::BX);
    regs(X86::MOV16sr, X86::SS, X86::AX);
    if (Wide)
      regs(X86::MOV32rr, X86::ESP, X86::EBX);
    else
      regs(X86::MOV16rr, X86::SP, X86::BX);

    // BP is call-preserved and points to the record on the owned stack.
    regs(X86::MOV16rr, X86::BP, X86::BX);
    reg(X86::PUSH16r, X86::BX);
    branch(X86::CALLpcrel16, Handler);

    op(X86::CLI);
    load(X86::MOV16rm, X86::DI, X86::BP, SavedSP, 0);
    load(X86::MOV16rm, X86::DX, X86::BP, SavedSS, 0);
    regs(X86::MOV16rr, X86::SI, X86::BP);
    regs(X86::MOV16rs, X86::AX, X86::CS);
    regs(X86::MOV16sr, X86::DS, X86::AX);
    regs(X86::MOV16sr, X86::ES, X86::DX);
    Emit(MCInstBuilder(X86::MOV16ri).addReg(X86::CX).addImm(Wide ? 14 : 7));
    op(X86::CLD);
    op(X86::REP_MOVSW_16);
    load(X86::MOV16rm, X86::DI, X86::BP, SavedSP, 0);

    // Propagate each GPR and CF. The foreign segment words, other FLAGS
    // bits and hardware far-return words stay in place.
    load(X86::MOV16rm, X86::CX, X86::BP, PublicFlags, 0);
    arithmetic(X86::AND16ri8, X86::CX, 1);
    load(X86::MOV16rm, X86::AX, X86::DI, Flags, X86::ES);
    arithmetic(X86::AND16ri8, X86::AX, -2);
    Emit(MCInstBuilder(X86::OR16rr)
             .addReg(X86::AX).addReg(X86::AX).addReg(X86::CX));
    store(X86::MOV16mr, X86::DI, Flags, X86::AX, X86::ES);
    testByte(X86::SUB8mi, Depth, 1);

    if (Wide) {
      load(X86::MOV32rm, X86::EAX, X86::DI, 36, X86::ES);
      regs(X86::MOV16rr, X86::AX, X86::DI);
    }
    regs(X86::MOV16sr, X86::SS, X86::DX);
    if (Wide)
      regs(X86::MOV32rr, X86::ESP, X86::EAX);
    else
      regs(X86::MOV16rr, X86::SP, X86::DI);
    for (unsigned Reg : GPRs)
      reg(Wide ? X86::POP32r : X86::POP16r, Reg);
    op(X86::POPDS16);
    op(X86::POPES16);
    if (Wide) {
      op(X86::POPFS16);
      op(X86::POPGS16);
      arithmetic(X86::ADD16ri8, X86::SP, 4);
    }
    op(X86::POPF16);
    op(X86::LRET16);
  }

public:
  IA16DispatchedFarEntryEmitter(
      function_ref<void(const MCInst &, bool)> EmitInstruction,
                               MCStreamer &Streamer, MCContext &Context,
                               const MCExpr *Control, const MCExpr *StackTop,
                               unsigned Stride, bool HasOverflowCode,
                               unsigned OverflowCode)
      : EmitInstruction(EmitInstruction), Streamer(Streamer), Context(Context),
        Control(Control),
        Depth(MCBinaryExpr::createAdd(Control, MCConstantExpr::create(1, Context),
                                      Context)),
        StackTop(StackTop), Stride(Stride), HasOverflowCode(HasOverflowCode),
        OverflowCode(OverflowCode) {}

  void emit(const MCSymbol *Legacy, const MCSymbol *Wide) {
    // External loaders inspect these exact bytes at the symbol.
    Streamer.emitBytes(StringRef("\xeb\x03\x90\x90\x90", 5));
    op(X86::PUSHF16);
    op(X86::CLI);
    MCSymbol *Space = Context.createTempSymbol();
    testByte(X86::CMP8mi, Depth, 4);
    branchShort(X86::COND_B, Space);
    if (HasOverflowCode) {
      // The code is a caller-selected byte in BL. MOV preserves the upper
      // halves of EAX/EBX and does not disturb the saved FLAGS word.
      Emit(MCInstBuilder(X86::MOV16ri).addReg(X86::AX).addImm(0));
      Emit(MCInstBuilder(X86::MOV8ri).addReg(X86::BL).addImm(OverflowCode));
    }
    op(X86::POPF16);
    op(X86::STC);
    op(X86::LRET16);
    Streamer.emitLabel(Space);

    // An 8086 has only short conditional branches. Keep the Jcc target near
    // so the assembler cannot relax this into a 386 instruction.
    testByte(X86::CMP8mi, Control, 0);
    MCSymbol *LegacyPath = Context.createTempSymbol();
    MCSymbol *WidePath = Context.createTempSymbol();
    branchShort(X86::COND_E, LegacyPath);
    branch(X86::JMP_2, WidePath);
    Streamer.emitLabel(LegacyPath);
    emitBody(false, Legacy);
    Streamer.emitLabel(WidePath);
    this->WidePath = true;
    emitBody(true, Wide);
  }
};
} // namespace

void X86AsmPrinter::emitIA16IRQTable() {
  const Function &F = MF->getFunction();
  unsigned Count = 0;
  const MDNode *HandlerMD = F.getMetadata("ia16.irq.handler");
  const Function *Handler =
      HandlerMD && HandlerMD->getNumOperands() == 1
          ? mdconst::dyn_extract_or_null<Function>(HandlerMD->getOperand(0))
          : nullptr;
  if (!Subtarget->isIA16() || !Subtarget->is16Bit() ||
      !TM.getTargetTriple().isOSBinFormatELF() || TM.isPositionIndependent() ||
      !F.hasFnAttribute(Attribute::Naked) || !F.arg_empty() ||
      !F.getReturnType()->isVoidTy() ||
      F.getFnAttribute("ia16-irq-table-count").getValueAsString()
          .getAsInteger(10, Count) ||
      !Count || Count > 256 || !Handler) {
    OutContext.reportError({}, Twine("invalid IA16 IRQ table '") +
                                   F.getName() + "'");
    return;
  }

  NoAutoPaddingScope NoPadding(*OutStreamer);
  auto Emit = [&](const MCInst &Inst) {
    EmitToStreamer(*OutStreamer, Inst);
  };

  // The return location of each three-byte near CALL is the vector index
  // tag. The CALL preserves registers and FLAGS and is 8086-compatible.
  MCSymbol *Common = OutContext.createTempSymbol();
  const auto *Shared = MCSymbolRefExpr::create(Common, OutContext);
  for (unsigned I = 0; I != Count; ++I)
    Emit(MCInstBuilder(X86::CALLpcrel16).addExpr(Shared));

  OutStreamer->emitLabel(Common);
  const MCRegister Saved[] = {X86::BP, X86::DI, X86::SI, X86::BX,
                              X86::DX, X86::CX, X86::AX};
  for (MCRegister R : Saved)
    Emit(MCInstBuilder(X86::PUSH16r).addReg(R));
  Emit(MCInstBuilder(X86::PUSHDS16));
  Emit(MCInstBuilder(X86::PUSHES16));
  Emit(MCInstBuilder(X86::CLD));
  Emit(MCInstBuilder(X86::MOV16rr).addReg(X86::BP).addReg(X86::SP));
  Emit(MCInstBuilder(X86::LEA16r)
           .addReg(X86::AX).addReg(X86::BP).addImm(1).addReg(0)
           .addImm(20).addReg(0));
  Emit(MCInstBuilder(X86::PUSH16r).addReg(X86::AX));
  Emit(MCInstBuilder(X86::PUSH16r).addReg(X86::BP));

  if (Attribute DS = F.getFnAttribute("ia16-irq-table-data"); DS.isValid()) {
    std::string Name = DS.getValueAsString().str();
    X86MCInstLower Lower(*MF, *this);
    const MachineOperand Segment =
        MachineOperand::CreateES(Name.c_str(), X86II::MO_IA16_SEGMENT);
    Emit(MCInstBuilder(X86::MOV16ri)
             .addReg(X86::AX)
             .addOperand(Lower.LowerMachineOperand(nullptr, Segment)));
  } else {
    Emit(MCInstBuilder(X86::MOV16rs).addReg(X86::AX).addReg(X86::CS));
  }
  Emit(MCInstBuilder(X86::MOV16sr).addReg(X86::DS).addReg(X86::AX));
  Emit(MCInstBuilder(X86::MOV16rm)
           .addReg(X86::AX).addReg(X86::BP).addImm(1).addReg(0)
           .addImm(18).addReg(0));
  const auto *FirstReturn = MCBinaryExpr::createAdd(
      MCSymbolRefExpr::create(CurrentFnSym, OutContext),
      MCConstantExpr::create(3, OutContext), OutContext);
  MCSymbol *Anchor = OutContext.createTempSymbol();
  const auto *AnchorExpr = MCSymbolRefExpr::create(Anchor, OutContext);
  Emit(MCInstBuilder(X86::CALLpcrel16).addExpr(AnchorExpr));
  OutStreamer->emitLabel(Anchor);
  Emit(MCInstBuilder(X86::POP16r).addReg(X86::DX));
  Emit(MCInstBuilder(X86::SUB16rr)
           .addReg(X86::AX).addReg(X86::AX).addReg(X86::DX));
  Emit(MCInstBuilder(X86::ADD16ri)
           .addReg(X86::AX)
           .addReg(X86::AX)
           .addExpr(MCBinaryExpr::createSub(AnchorExpr, FirstReturn,
                                           OutContext)));
  Emit(MCInstBuilder(X86::XOR16rr)
           .addReg(X86::DX).addReg(X86::DX).addReg(X86::DX));
  Emit(MCInstBuilder(X86::MOV16ri).addReg(X86::CX).addImm(3));
  Emit(MCInstBuilder(X86::DIV16r).addReg(X86::CX));
  Emit(MCInstBuilder(X86::PUSH16r).addReg(X86::AX));
  Emit(MCInstBuilder(X86::CALLpcrel16).addExpr(MCSymbolRefExpr::create(getSymbol(Handler), OutContext)));

  Emit(MCInstBuilder(X86::ADD16ri8)
           .addReg(X86::SP).addReg(X86::SP).addImm(6));
  Emit(MCInstBuilder(X86::POPES16));
  Emit(MCInstBuilder(X86::POPDS16));
  for (MCRegister R : reverse(Saved))
    Emit(MCInstBuilder(X86::POP16r).addReg(R));
  Emit(MCInstBuilder(X86::ADD16ri8)
           .addReg(X86::SP).addReg(X86::SP).addImm(2));
  Emit(MCInstBuilder(X86::IRET16));
}

void X86AsmPrinter::emitIA16DispatchedFarEntry() {
  const Function &F = MF->getFunction();
  const auto getAttribute = [&](StringRef Name) -> StringRef {
    Attribute A = F.getFnAttribute(Name);
    return A.isValid() ? A.getValueAsString() : StringRef();
  };
  unsigned Stride;
  StringRef Control = getAttribute("ia16-dispatched-far-control");
  StringRef StackTop = getAttribute("ia16-dispatched-far-stack-top");
  StringRef Legacy = getAttribute("ia16-dispatched-far-legacy");
  StringRef Wide = getAttribute("ia16-dispatched-far-wide");
  StringRef OverflowCodeText =
      getAttribute("ia16-dispatched-far-overflow-code");
  unsigned OverflowCode = 0;
  const bool HasOverflowCode = !OverflowCodeText.empty();
  if (HasOverflowCode &&
      (OverflowCodeText.getAsInteger(10, OverflowCode) ||
       OverflowCode > 0xff)) {
    OutContext.reportError({}, "invalid IA16 dispatched far overflow code");
    return;
  }
  if (!Subtarget->isIA16() || !Subtarget->is16Bit() ||
      !TM.getTargetTriple().isOSBinFormatELF() || TM.isPositionIndependent() ||
      !F.hasFnAttribute(Attribute::Naked) || F.arg_size() != 0 ||
      F.isVarArg() || !F.getReturnType()->isVoidTy() ||
      getAttribute("ia16-dispatched-far-stack-stride").getAsInteger(10, Stride) ||
      Stride < 128 || Stride > 0x3fff || Stride % 2 || Control.empty() ||
      StackTop.empty() || Legacy.empty() || Wide.empty() || Legacy == Wide) {
    OutContext.reportError(
        {}, Twine("invalid IA16 dispatched far entry '") + F.getName() + "'");
    return;
  }

  const auto symbol = [&](StringRef Name) -> MCSymbol * {
    if (const auto *GV = F.getParent()->getNamedValue(Name))
      return getSymbol(GV);
    return OutContext.getOrCreateSymbol(Name);
  };
  NoAutoPaddingScope NoPadding(*OutStreamer);
  MCSubtargetInfo WideSTI(getSubtargetInfo());
  WideSTI.setFeatureBits(WideSTI.getFeatureBits() | FeatureBitset({X86::Feature386}));
  auto Emit = [&](const MCInst &Inst, bool WidePath) {
    if (WidePath &&
        getX86IA16CPUFloor(Inst, *Subtarget->getInstrInfo()) ==
            X86IA16CPUFloor::I80386) {
      // These instructions are available only after the runtime guard. They
      // have no relocations, so emit their bytes for 8086 assembly output too.
      SmallString<16> Bytes;
      SmallVector<MCFixup, 1> Fixups;
      CodeEmitter->encodeInstruction(Inst, Bytes, Fixups, WideSTI);
      assert(Fixups.empty() && "unexpected fixup in dispatched 386 instruction");
      OutStreamer->emitBytes(Bytes);
      return;
    }
    MCInst Copy = Inst;
    EmitAndCountInstruction(Copy);
  };
  IA16DispatchedFarEntryEmitter Entry(
      Emit, *OutStreamer, OutContext,
      MCSymbolRefExpr::create(symbol(Control), OutContext),
      MCSymbolRefExpr::create(symbol(StackTop), OutContext), Stride,
      HasOverflowCode, OverflowCode);
  Entry.emit(symbol(Legacy), symbol(Wide));
}

void X86AsmPrinter::emitOwnedFarEntry32() {
  const Function &F = MF->getFunction();
  constexpr StringLiteral EntryName("x86-owned-far-entry32");
  const StringRef StackTopName =
      F.getFnAttribute("x86-owned-far-entry32-stack-top").getValueAsString();
  const StringRef DataSelectorText =
      F.getFnAttribute("x86-owned-far-entry32-data-selector")
          .getValueAsString();
  const StringRef StackSelectorText =
      F.getFnAttribute("x86-owned-far-entry32-stack-selector")
          .getValueAsString();
  auto fail = [&](const Twine &Message) {
    OutContext.reportError(
        {}, Twine("invalid ") + EntryName + " function '" + F.getName() +
                 "': " + Message);
  };
  if (StackTopName.empty() || DataSelectorText.empty() ||
      StackSelectorText.empty()) {
    fail("requires stack-top, data-selector, and stack-selector attributes");
    return;
  }

  const Triple &TT = TM.getTargetTriple();
  if (TT.getArch() != Triple::x86 || !TT.isOSBinFormatELF() ||
      !Subtarget->is32Bit() || Subtarget->is16Bit() || Subtarget->is64Bit() ||
      Subtarget->isIA16()) {
    fail("is supported only for 32-bit x86 ELF targets");
    return;
  }
  if (Subtarget->getStackAlignment() > Align(16) || TM.isPositionIndependent()) {
    fail("requires a static image and a stack alignment no greater than 16 bytes");
    return;
  }
  if (F.getCallingConv() != CallingConv::C ||
      !F.getFunctionType()->getReturnType()->isVoidTy() ||
      F.getFunctionType()->isVarArg() || F.arg_size() != 1 ||
      !F.getArg(0)->getType()->isPointerTy() ||
      cast<PointerType>(F.getArg(0)->getType())->getAddressSpace() != 0 ||
      F.getParent()->getDataLayout().getPointerSizeInBits(0) != 32) {
    fail("requires the C ABI signature void (ptr addrspace(0))");
    return;
  }
  if (F.hasStackProtectorFnAttr() || !F.doesNotThrow() || F.hasUWTable() ||
      F.hasPersonalityFn() || F.hasFnAttribute(Attribute::Naked) ||
      F.hasFnAttribute("interrupt") ||
      F.hasFnAttribute("x86-interrupt-gprs") ||
      F.hasFnAttribute("x86-owned-interrupt32-stack-top") ||
      F.hasFnAttribute("x86-owned-exception32-stack-top") ||
      F.hasFnAttribute("x86-owned-far-jump32-stack-top")) {
    fail("has an unsupported stack, unwind, interrupt, or entry ABI");
    return;
  }

  auto ParseSelector = [](StringRef Text, unsigned &Value) {
    if (Text.empty() ||
        !llvm::all_of(Text, [](char C) { return C >= '0' && C <= '9'; }) ||
        Text.getAsInteger(10, Value))
      return false;
    return Value != 0 && Value <= 0xffff && (Value & 7) == 0;
  };
  unsigned DataSelector = 0;
  unsigned StackSelector = 0;
  if (!ParseSelector(DataSelectorText, DataSelector) ||
      !ParseSelector(StackSelectorText, StackSelector)) {
    fail("requires nonzero ring-0 GDT selectors in unsigned decimal");
    return;
  }

  const GlobalValue *StackTopGV = F.getParent()->getNamedValue(StackTopName);
  if (StackTopGV && !StackTopGV->hasExternalLinkage()) {
    fail("stack-top must be an external linker symbol");
    return;
  }
  for (const BasicBlock &BB : F)
    for (const Instruction &I : BB)
      if (const auto *CB = dyn_cast<CallBase>(&I))
        if (isa<InlineAsm>(CB->getCalledOperand()->stripPointerCasts()) ||
            CB->isTailCall() || CB->hasFnAttr(Attribute::ReturnsTwice)) {
          fail("body contains an unsupported inline-assembly, tail, or returns-twice call");
          return;
        }

  const MCSymbol *StackTopSymbol = StackTopGV
                                       ? getSymbolPreferLocal(*StackTopGV)
                                       : OutContext.getOrCreateSymbol(
                                             StackTopName);
  const MCExpr *StackTopExpr =
      MCSymbolRefExpr::create(StackTopSymbol, OutContext);
  MCSymbol *Body = OutContext.createTempSymbol();
  NoAutoPaddingScope NoPadding(*OutStreamer);
  auto Emit = [&](const MCInst &Inst) {
    MCInst Copy = Inst;
    EmitAndCountInstruction(Copy);
  };
  X86OwnedFarEntry32Emitter Emitter(Emit, *OutStreamer, OutContext,
                                    StackTopExpr, CurrentFnSym, Body,
                                    DataSelector, StackSelector);
  Emitter.emit();
}

void X86AsmPrinter::emitOwnedFarJump32Entry() {
  const Function &F = MF->getFunction();
  constexpr StringLiteral EntryName("x86-owned-far-jump32");
  const StringRef StackTopName =
      F.getFnAttribute("x86-owned-far-jump32-stack-top").getValueAsString();
  const StringRef DataSelectorText =
      F.getFnAttribute("x86-owned-far-jump32-data-selector")
          .getValueAsString();
  const StringRef StackSelectorText =
      F.getFnAttribute("x86-owned-far-jump32-stack-selector")
          .getValueAsString();
  auto fail = [&](const Twine &Message) {
    OutContext.reportError(
        {}, Twine("invalid ") + EntryName + " function '" + F.getName() +
                 "': " + Message);
  };
  if (StackTopName.empty() || DataSelectorText.empty() ||
      StackSelectorText.empty()) {
    fail("requires stack-top, data-selector, and stack-selector attributes");
    return;
  }

  const Triple &TT = TM.getTargetTriple();
  if (TT.getArch() != Triple::x86 || !TT.isOSBinFormatELF() ||
      !Subtarget->is32Bit() || Subtarget->is16Bit() || Subtarget->is64Bit() ||
      Subtarget->isIA16()) {
    fail("is supported only for 32-bit x86 ELF targets");
    return;
  }
  if (Subtarget->getStackAlignment() > Align(16) || TM.isPositionIndependent()) {
    fail("requires a static image and a stack alignment no greater than 16 bytes");
    return;
  }
  if (F.getCallingConv() != CallingConv::C ||
      !F.getFunctionType()->getReturnType()->isVoidTy() ||
      F.getFunctionType()->isVarArg() || F.arg_size() != 1 ||
      !F.hasFnAttribute(Attribute::NoReturn) ||
      !F.getArg(0)->getType()->isPointerTy() ||
      cast<PointerType>(F.getArg(0)->getType())->getAddressSpace() != 0 ||
      F.getParent()->getDataLayout().getPointerSizeInBits(0) != 32) {
    fail("requires noreturn C ABI signature void (ptr addrspace(0))");
    return;
  }
  if (F.hasStackProtectorFnAttr() || !F.doesNotThrow() || F.hasUWTable() ||
      F.hasPersonalityFn() || F.hasFnAttribute(Attribute::Naked) ||
      F.hasFnAttribute("interrupt") ||
      F.hasFnAttribute("x86-interrupt-gprs") ||
      F.hasFnAttribute("x86-owned-interrupt32-stack-top") ||
      F.hasFnAttribute("x86-owned-exception32-stack-top")) {
    fail("has an unsupported stack, unwind, interrupt, or parameter ABI");
    return;
  }

  uint64_t DataSelector = 0, StackSelector = 0;
  auto ParseSelector = [&](StringRef Text, uint64_t &Value) {
    if (Text.getAsInteger(10, Value) || Value == 0 || Value > 0xffff ||
        (Value & 7) != 0)
      return false;
    return true;
  };
  if (!ParseSelector(DataSelectorText, DataSelector) ||
      !ParseSelector(StackSelectorText, StackSelector)) {
    fail("requires nonzero ring-0 GDT selectors in decimal");
    return;
  }
  const GlobalValue *StackTopGV = F.getParent()->getNamedValue(StackTopName);
  if (StackTopGV && !StackTopGV->hasExternalLinkage()) {
    fail("stack-top must be an external linker symbol");
    return;
  }

  for (const BasicBlock &BB : F)
    for (const Instruction &I : BB) {
      if (isa<ReturnInst>(I)) {
        fail("noreturn body contains a return instruction");
        return;
      }
      if (const auto *CB = dyn_cast<CallBase>(&I))
        if (isa<InlineAsm>(CB->getCalledOperand()->stripPointerCasts()) ||
            CB->isTailCall() || CB->hasFnAttr(Attribute::ReturnsTwice)) {
          fail("body contains an unsupported inline-assembly, tail, or returns-twice call");
          return;
        }
    }

  const MCSymbol *StackTopSymbol = StackTopGV
                                       ? getSymbolPreferLocal(*StackTopGV)
                                       : OutContext.getOrCreateSymbol(
                                             StackTopName);
  const MCExpr *StackTopExpr =
      MCSymbolRefExpr::create(StackTopSymbol, OutContext);
  NoAutoPaddingScope NoPadding(*OutStreamer);
  auto Emit = [&](const MCInst &Inst) {
    MCInst Copy = Inst;
    EmitAndCountInstruction(Copy);
  };
  X86OwnedFarJump32Emitter Emitter(Emit, StackTopExpr, DataSelector,
                                   StackSelector);
  Emitter.emit();
}

void X86AsmPrinter::emitOwnedInterrupt32Entry() {
  emitOwnedEntry(/*HasErrorCode=*/false);
}

void X86AsmPrinter::emitOwnedException32Entry() {
  emitOwnedEntry(/*HasErrorCode=*/true);
}

void X86AsmPrinter::emitOwnedCPL3Interrupt32Entry() {
  const Function &F = MF->getFunction();
  bool HasErrorCode = F.hasFnAttribute("x86-owned-cpl3-exception32");
  bool VectorTable =
      F.hasFnAttribute("x86-owned-cpl3-interrupt32-vector-table");
  Attribute MixedStackTopAttr =
      F.getFnAttribute("x86-owned-cpl3-mixed-frame32-stack-top");
  bool MixedFrame = MixedStackTopAttr.isValid();
  bool V86Frame = F.hasFnAttribute("x86-owned-v86-frame32");
  StringRef EntryName = MixedFrame ? "x86-owned-cpl3-mixed-frame32"
                        : HasErrorCode ? "x86-owned-cpl3-exception32"
                                       : "x86-owned-cpl3-interrupt32";
  Attribute DataSelectorAttr =
      F.getFnAttribute("x86-owned-cpl3-interrupt32-data-selector");
  Attribute ExtraSelectorAttr =
      F.getFnAttribute("x86-owned-cpl3-interrupt32-extra-selector");
  Attribute ReturnStackAttr =
      F.getFnAttribute("x86-owned-cpl3-interrupt32-return-stack");
  auto fail = [&](const Twine &Message) {
    OutContext.reportError(
        {}, Twine("invalid ") + EntryName + " function '" + F.getName() +
                 "': " + Message);
  };

  if (!DataSelectorAttr.isStringAttribute() ||
      !ExtraSelectorAttr.isStringAttribute()) {
    fail("requires provider data and extra selectors");
    return;
  }
  if (V86Frame && (VectorTable || ReturnStackAttr.isValid() ||
                   F.hasFnAttribute("x86-owned-mixed-debug32"))) {
    fail("the dedicated V86 gate requires its hardware V86 frame");
    return;
  }
  if (HasErrorCode && VectorTable) {
    fail("vector tables require a no-error interrupt entry");
    return;
  }
  if (MixedFrame &&
      (HasErrorCode || VectorTable || F.hasFnAttribute("x86-owned-mixed-debug32") ||
       (!V86Frame && !ReturnStackAttr.isValid()) ||
       !MixedStackTopAttr.isStringAttribute() ||
       MixedStackTopAttr.getValueAsString().empty())) {
    fail("requires a fixed stack-top symbol and a return-stack alias");
    return;
  }
  std::optional<unsigned> DebugPolicy;
  if (Attribute Policy = F.getFnAttribute("x86-owned-mixed-debug32");
      Policy.isValid()) {
    unsigned Value = 0;
    if (HasErrorCode || VectorTable || ReturnStackAttr.isValid() ||
        !Policy.isStringAttribute() ||
        Policy.getValueAsString().getAsInteger(10, Value) || Value > 3) {
      fail("requires a valid mixed debug policy and 32-bit stacks");
      return;
    }
    DebugPolicy = Value;
  }
  const Triple &TT = TM.getTargetTriple();
  if (TT.getArch() != Triple::x86 || !TT.isOSBinFormatELF() ||
      !Subtarget->is32Bit() || Subtarget->is16Bit() || Subtarget->is64Bit() ||
      Subtarget->isIA16()) {
    fail("is supported only for 32-bit x86 ELF targets");
    return;
  }
  if (Subtarget->getStackAlignment() > Align(16) || TM.isPositionIndependent()) {
    fail("requires a static image and a stack alignment no greater than 16 bytes");
    return;
  }
  const unsigned ArgCount = MixedFrame ? 3 : HasErrorCode || VectorTable ? 2 : 1;
  if (F.getCallingConv() != CallingConv::C ||
      !F.getFunctionType()->getReturnType()->isVoidTy() ||
      F.getFunctionType()->isVarArg() ||
      F.arg_size() != ArgCount ||
      (ArgCount >= 2 &&
       !F.getArg(1)->getType()->isIntegerTy(32)) ||
      (MixedFrame && !F.getArg(2)->getType()->isIntegerTy(32)) ||
      !F.getArg(0)->getType()->isPointerTy() ||
      cast<PointerType>(F.getArg(0)->getType())->getAddressSpace() != 0 ||
      F.getParent()->getDataLayout().getPointerSizeInBits(0) != 32) {
    fail(MixedFrame
             ? "requires the C ABI signature void (ptr addrspace(0), i32, i32)"
         : ArgCount >= 2
             ? "requires the C ABI signature void (ptr addrspace(0), i32)"
             : "requires the C ABI signature void (ptr addrspace(0))");
    return;
  }
  if (F.hasStackProtectorFnAttr()) {
    fail("does not support stack-protector instrumentation");
    return;
  }
  if (!F.doesNotThrow() || F.hasUWTable() || F.hasPersonalityFn()) {
    fail("does not support exceptions or unwind tables");
    return;
  }
  if (F.hasFnAttribute(Attribute::Naked) || F.hasFnAttribute("interrupt") ||
      F.hasFnAttribute("x86-interrupt-gprs") ||
      F.hasParamAttribute(0, Attribute::ByVal) ||
      F.hasParamAttribute(0, Attribute::InAlloca) ||
      F.hasParamAttribute(0, Attribute::InReg) ||
      F.hasParamAttribute(0, Attribute::Nest) ||
      F.hasParamAttribute(0, Attribute::Preallocated) ||
      F.hasParamAttribute(0, Attribute::StructRet) ||
      F.hasParamAttribute(0, Attribute::SwiftAsync) ||
      F.hasParamAttribute(0, Attribute::SwiftSelf) ||
      (ArgCount >= 2 &&
       (F.hasParamAttribute(1, Attribute::InReg) ||
        F.hasParamAttribute(1, Attribute::Nest) ||
        F.hasParamAttribute(1, Attribute::SwiftSelf))) ||
      (MixedFrame && (F.hasParamAttribute(2, Attribute::InReg) ||
                      F.hasParamAttribute(2, Attribute::Nest) ||
                      F.hasParamAttribute(2, Attribute::SwiftSelf)))) {
    fail("has an unsupported interrupt or non-default parameter ABI attribute");
    return;
  }

  auto parseSelector = [](StringRef Text, unsigned &Value) {
    if (Text.empty() ||
        !llvm::all_of(Text, [](char C) { return C >= '0' && C <= '9'; }) ||
        Text.getAsInteger(10, Value))
      return false;
    return Value != 0 && Value <= 0xffff && (Value & 7) == 0;
  };
  unsigned DataSelector = 0;
  unsigned ExtraSelector = 0;
  unsigned ReturnStack = 0;
  if (!parseSelector(DataSelectorAttr.getValueAsString(), DataSelector) ||
      !parseSelector(ExtraSelectorAttr.getValueAsString(), ExtraSelector) ||
      (ReturnStackAttr.isValid() &&
       (!ReturnStackAttr.isStringAttribute() ||
        !parseSelector(ReturnStackAttr.getValueAsString(), ReturnStack)))) {
    fail("requires nonzero ring-0 GDT selectors in unsigned decimal");
    return;
  }

  MCSymbol *Body = OutContext.createTempSymbol();
  NoAutoPaddingScope NoPadding(*OutStreamer);
  auto Emit = [&](const MCInst &Inst) {
    MCInst Copy = Inst;
    EmitAndCountInstruction(Copy);
  };
  X86OwnedCPL3Interrupt32Emitter Emitter(
      Emit, *OutStreamer, Body, DataSelector, ExtraSelector, ReturnStack,
      HasErrorCode, VectorTable, V86Frame, DebugPolicy,
      MixedFrame ? MCSymbolRefExpr::create(
                       OutContext.getOrCreateSymbol(
                           MixedStackTopAttr.getValueAsString()),
                       OutContext)
                 : nullptr);
  Emitter.emit();
  OutStreamer->emitLabel(Body);
}

void X86AsmPrinter::emitOwnedEntry(bool HasErrorCode) {
  const Function &F = MF->getFunction();
  StringRef EntryName = HasErrorCode ? "x86-owned-exception32"
                                     : "x86-owned-interrupt32";
  const bool IsVectorTable =
      F.hasFnAttribute("x86-owned-interrupt32-vector-table");
  const bool HasSecondArgument = HasErrorCode || IsVectorTable;
  std::string StackTopKey = (EntryName + "-stack-top").str();
  std::string DataSelectorKey = (EntryName + "-data-selector").str();
  std::string StackSelectorKey = (EntryName + "-stack-selector").str();
  auto fail = [&](const Twine &Message) {
    OutContext.reportError(
        {}, Twine("invalid ") + EntryName + " function '" + F.getName() +
                 "': " + Message);
  };

  Attribute StackTopAttr = F.getFnAttribute(StackTopKey);
  Attribute DataSelectorAttr = F.getFnAttribute(DataSelectorKey);
  Attribute StackSelectorAttr = F.getFnAttribute(StackSelectorKey);
  if (IsVectorTable &&
      (HasErrorCode || F.hasFnAttribute("x86-owned-interrupt32-stack16"))) {
    fail("vector tables require a 32-bit client stack and no error code");
    return;
  }
  const bool ResumeFlag =
      F.hasFnAttribute("x86-owned-interrupt32-resume-flag");
  if (ResumeFlag &&
      (HasErrorCode || IsVectorTable ||
       F.hasFnAttribute("x86-owned-interrupt32-stack16"))) {
    fail("resume-flag opt-in requires a no-error SS.B=1 interrupt entry");
    return;
  }
  if (!StackTopAttr.isStringAttribute() ||
      !DataSelectorAttr.isStringAttribute() ||
      !StackSelectorAttr.isStringAttribute()) {
    fail("requires stack-top, data-selector, and stack-selector attributes");
    return;
  }

  const Triple &TT = TM.getTargetTriple();
  if (TT.getArch() != Triple::x86 || !TT.isOSBinFormatELF() ||
      !Subtarget->is32Bit() || Subtarget->is16Bit() || Subtarget->is64Bit() ||
      Subtarget->isIA16()) {
    fail("is supported only for 32-bit x86 ELF targets");
    return;
  }
  if (Subtarget->getStackAlignment() > Align(16)) {
    fail("requires a stack alignment no greater than 16 bytes");
    return;
  }
  if (TM.isPositionIndependent()) {
    fail("requires a static, non-PIC code model");
    return;
  }
  if (F.getCallingConv() != CallingConv::C ||
      !F.getFunctionType()->getReturnType()->isVoidTy() ||
      F.getFunctionType()->isVarArg() ||
      F.arg_size() != (HasSecondArgument ? 2u : 1u) ||
      !F.getArg(0)->getType()->isPointerTy() ||
      cast<PointerType>(F.getArg(0)->getType())->getAddressSpace() != 0 ||
      (HasSecondArgument && !F.getArg(1)->getType()->isIntegerTy(32)) ||
      F.getParent()->getDataLayout().getPointerSizeInBits(0) != 32) {
    fail(HasSecondArgument
             ? "requires the C ABI signature void (ptr addrspace(0), i32)"
             : "requires the C ABI signature void (ptr addrspace(0))");
    return;
  }

  if (F.hasStackProtectorFnAttr()) {
    fail("does not support stack-protector instrumentation");
    return;
  }
  if (!F.doesNotThrow() || F.hasUWTable() || F.hasPersonalityFn()) {
    fail("does not support exceptions or unwind tables");
    return;
  }

  auto HasUnsupportedParamABI = [&](unsigned Index) {
    return F.hasParamAttribute(Index, Attribute::ByVal) ||
           F.hasParamAttribute(Index, Attribute::InAlloca) ||
           F.hasParamAttribute(Index, Attribute::InReg) ||
           F.hasParamAttribute(Index, Attribute::Nest) ||
           F.hasParamAttribute(Index, Attribute::Preallocated) ||
           F.hasParamAttribute(Index, Attribute::StructRet) ||
           F.hasParamAttribute(Index, Attribute::SwiftAsync) ||
           F.hasParamAttribute(Index, Attribute::SwiftSelf);
  };
  if (F.hasFnAttribute(Attribute::Naked) || F.hasFnAttribute("interrupt") ||
      F.hasFnAttribute("x86-interrupt-gprs") || HasUnsupportedParamABI(0) ||
      (HasSecondArgument && HasUnsupportedParamABI(1))) {
    fail("has an unsupported interrupt or non-default parameter ABI attribute");
    return;
  }

  StringRef StackTopName = StackTopAttr.getValueAsString();
  auto parseSelector = [](StringRef Text, unsigned &Value) {
    if (Text.empty() ||
        !llvm::all_of(Text, [](char C) { return C >= '0' && C <= '9'; }) ||
        Text.getAsInteger(10, Value))
      return false;
    // Only non-null, ring-0 GDT selectors are supported by this entry.
    return Value != 0 && Value <= 0xffff && (Value & 7) == 0;
  };
  unsigned DataSelector = 0;
  unsigned StackSelector = 0;
  if (StackTopName.empty() ||
      !parseSelector(DataSelectorAttr.getValueAsString(), DataSelector) ||
      !parseSelector(StackSelectorAttr.getValueAsString(), StackSelector)) {
    fail("requires a raw stack symbol and nonzero ring-0 GDT selectors in unsigned decimal");
    return;
  }

  MCSymbol *StackTop = OutContext.getOrCreateSymbol(StackTopName);
  const MCExpr *StackTopExpr =
      MCSymbolRefExpr::create(StackTop, OutContext);
  MCSymbol *Body = OutContext.createTempSymbol();
  NoAutoPaddingScope NoPadding(*OutStreamer);
  auto Emit = [&](const MCInst &Inst) {
    MCInst Copy = Inst;
    EmitAndCountInstruction(Copy);
  };
  X86OwnedInterrupt32Emitter Emitter(Emit, *OutStreamer, OutContext,
                                     StackTopExpr, Body, DataSelector,
                                     StackSelector, HasErrorCode,
                                     F.hasFnAttribute((EntryName + "-stack16").str()),
                                     IsVectorTable, ResumeFlag);
  Emitter.emit();
}

// Emit a minimal sequence of nops spanning NumBytes bytes.
static void emitX86Nops(MCStreamer &OS, unsigned NumBytes,
                        const X86Subtarget *Subtarget);

void X86AsmPrinter::StackMapShadowTracker::count(const MCInst &Inst,
                                                 const MCSubtargetInfo &STI,
                                                 MCCodeEmitter *CodeEmitter) {
  if (InShadow) {
    SmallString<256> Code;
    SmallVector<MCFixup, 4> Fixups;
    CodeEmitter->encodeInstruction(Inst, Code, Fixups, STI);
    CurrentShadowSize += Code.size();
    if (CurrentShadowSize >= RequiredShadowSize)
      InShadow = false; // The shadow is big enough. Stop counting.
  }
}

void X86AsmPrinter::StackMapShadowTracker::emitShadowPadding(
    MCStreamer &OutStreamer, const MCSubtargetInfo &STI) {
  if (InShadow && CurrentShadowSize < RequiredShadowSize) {
    InShadow = false;
    emitX86Nops(OutStreamer, RequiredShadowSize - CurrentShadowSize,
                &MF->getSubtarget<X86Subtarget>());
  }
}

void X86AsmPrinter::EmitAndCountInstruction(MCInst &Inst) {
  // Assembly output does not invoke the code emitter. Enforce the same CPU
  // floor here so that -filetype=asm cannot silently emit illegal instructions.
  if (Subtarget->isIA16()) {
    const auto Floor = getX86IA16CPUFloor(Inst, *Subtarget->getInstrInfo());
    if (!isX86IA16CPUFloorAvailable(Floor, getSubtargetInfo())) {
      OutContext.reportError(Inst.getLoc(), Twine("instruction requires: ") +
                                              getX86IA16CPUFloorName(Floor));
      return;
    }
  }
  OutStreamer->emitInstruction(Inst, getSubtargetInfo());
  SMShadowTracker.count(Inst, getSubtargetInfo(), CodeEmitter.get());
}

X86MCInstLower::X86MCInstLower(const MachineFunction &mf,
                               X86AsmPrinter &asmprinter)
    : Ctx(asmprinter.OutContext), MF(mf), TM(mf.getTarget()),
      MAI(TM.getMCAsmInfo()), AsmPrinter(asmprinter) {}

MachineModuleInfoMachO &X86MCInstLower::getMachOMMI() const {
  return AsmPrinter.MMI->getObjFileInfo<MachineModuleInfoMachO>();
}

/// GetSymbolFromOperand - Lower an MO_GlobalAddress or MO_ExternalSymbol
/// operand to an MCSymbol.
MCSymbol *X86MCInstLower::GetSymbolFromOperand(const MachineOperand &MO) const {
  const Triple &TT = TM.getTargetTriple();
  if (MO.isGlobal() && TT.isOSBinFormatELF())
    return AsmPrinter.getSymbolPreferLocal(*MO.getGlobal());

  const DataLayout &DL = MF.getDataLayout();
  assert((MO.isGlobal() || MO.isSymbol() || MO.isMBB()) &&
         "Isn't a symbol reference");

  MCSymbol *Sym = nullptr;
  SmallString<128> Name;
  StringRef Suffix;

  switch (MO.getTargetFlags()) {
  case X86II::MO_DLLIMPORT:
    // Handle dllimport linkage.
    Name += "__imp_";
    break;
  case X86II::MO_COFFSTUB:
    Name += ".refptr.";
    break;
  case X86II::MO_DARWIN_NONLAZY:
  case X86II::MO_DARWIN_NONLAZY_PIC_BASE:
    Suffix = "$non_lazy_ptr";
    break;
  }

  if (!Suffix.empty())
    Name += DL.getInternalSymbolPrefix();

  if (MO.isGlobal()) {
    const GlobalValue *GV = MO.getGlobal();
    AsmPrinter.getNameWithPrefix(Name, GV);
  } else if (MO.isSymbol()) {
    Mangler::getNameWithPrefix(Name, MO.getSymbolName(), DL);
  } else if (MO.isMBB()) {
    assert(Suffix.empty());
    Sym = MO.getMBB()->getSymbol();
  }

  Name += Suffix;
  if (!Sym)
    Sym = Ctx.getOrCreateSymbol(Name);

  // If the target flags on the operand changes the name of the symbol, do that
  // before we return the symbol.
  switch (MO.getTargetFlags()) {
  default:
    break;
  case X86II::MO_COFFSTUB: {
    MachineModuleInfoCOFF &MMICOFF =
        AsmPrinter.MMI->getObjFileInfo<MachineModuleInfoCOFF>();
    MachineModuleInfoImpl::StubValueTy &StubSym = MMICOFF.getGVStubEntry(Sym);
    if (!StubSym.getPointer()) {
      assert(MO.isGlobal() && "Extern symbol not handled yet");
      StubSym = MachineModuleInfoImpl::StubValueTy(
          AsmPrinter.getSymbol(MO.getGlobal()), true);
    }
    break;
  }
  case X86II::MO_DARWIN_NONLAZY:
  case X86II::MO_DARWIN_NONLAZY_PIC_BASE: {
    MachineModuleInfoImpl::StubValueTy &StubSym =
        getMachOMMI().getGVStubEntry(Sym);
    if (!StubSym.getPointer()) {
      assert(MO.isGlobal() && "Extern symbol not handled yet");
      StubSym = MachineModuleInfoImpl::StubValueTy(
          AsmPrinter.getSymbol(MO.getGlobal()),
          !MO.getGlobal()->hasInternalLinkage());
    }
    break;
  }
  }

  return Sym;
}

MCOperand X86MCInstLower::LowerSymbolOperand(const MachineOperand &MO,
                                             MCSymbol *Sym) const {
  // FIXME: We would like an efficient form for this, so we don't have to do a
  // lot of extra uniquing.
  const MCExpr *Expr = nullptr;
  uint16_t Specifier = X86::S_None;

  switch (MO.getTargetFlags()) {
  default:
    llvm_unreachable("Unknown target flag on GV operand");
  case X86II::MO_NO_FLAG: // No flag.
  // These affect the name of the symbol, not any suffix.
  case X86II::MO_DARWIN_NONLAZY:
  case X86II::MO_DLLIMPORT:
  case X86II::MO_COFFSTUB:
    break;

  case X86II::MO_IA16_OFFSET:
  case X86II::MO_IA16_SEGMENT: {
    const bool IsSegment = MO.getTargetFlags() == X86II::MO_IA16_SEGMENT;
    MCSymbol *SegmentSym = Sym;
    if (Ctx.getTargetTriple().isOSBinFormatELF()) {
      SmallString<128> SegmentName(Sym->getName());
      if (SegmentName.back() == '&')
        SegmentName.back() = '!';
      else if (SegmentName.back() != '!')
        SegmentName.push_back('!');
      SegmentSym = Ctx.getOrCreateSymbol(SegmentName);
      if (!IsSegment)
        Expr = MCBinaryExpr::createSub(
            MCSymbolRefExpr::create(Sym, Ctx),
            MCSymbolRefExpr::create(SegmentSym, Ctx), Ctx);
    }
    if (IsSegment)
      Expr = MCSymbolRefExpr::create(SegmentSym, X86::S_SEG16, Ctx);
    break;
  }
  case X86II::MO_TLVP:
    Specifier = X86::S_TLVP;
    break;
  case X86II::MO_TLVP_PIC_BASE:
    Expr = MCSymbolRefExpr::create(Sym, X86::S_TLVP, Ctx);
    // Subtract the pic base.
    Expr = MCBinaryExpr::createSub(
        Expr, MCSymbolRefExpr::create(MF.getPICBaseSymbol(), Ctx), Ctx);
    break;
  case X86II::MO_SECREL:
    Specifier = uint16_t(X86::S_COFF_SECREL);
    break;
  case X86II::MO_TLSGD:
    Specifier = X86::S_TLSGD;
    break;
  case X86II::MO_TLSLD:
    Specifier = X86::S_TLSLD;
    break;
  case X86II::MO_TLSLDM:
    Specifier = X86::S_TLSLDM;
    break;
  case X86II::MO_GOTTPOFF:
    Specifier = X86::S_GOTTPOFF;
    break;
  case X86II::MO_INDNTPOFF:
    Specifier = X86::S_INDNTPOFF;
    break;
  case X86II::MO_TPOFF:
    Specifier = X86::S_TPOFF;
    break;
  case X86II::MO_DTPOFF:
    Specifier = X86::S_DTPOFF;
    break;
  case X86II::MO_NTPOFF:
    Specifier = X86::S_NTPOFF;
    break;
  case X86II::MO_GOTNTPOFF:
    Specifier = X86::S_GOTNTPOFF;
    break;
  case X86II::MO_GOTPCREL:
    Specifier = X86::S_GOTPCREL;
    break;
  case X86II::MO_GOTPCREL_NORELAX:
    Specifier = X86::S_GOTPCREL_NORELAX;
    break;
  case X86II::MO_GOT:
    Specifier = X86::S_GOT;
    break;
  case X86II::MO_GOTOFF:
    Specifier = X86::S_GOTOFF;
    break;
  case X86II::MO_PLT:
    Specifier = X86::S_PLT;
    break;
  case X86II::MO_ABS8:
    Specifier = X86::S_ABS8;
    break;
  case X86II::MO_PIC_BASE_OFFSET:
  case X86II::MO_DARWIN_NONLAZY_PIC_BASE:
    Expr = MCSymbolRefExpr::create(Sym, Ctx);
    // Subtract the pic base.
    Expr = MCBinaryExpr::createSub(
        Expr, MCSymbolRefExpr::create(MF.getPICBaseSymbol(), Ctx), Ctx);
    if (MO.isJTI()) {
      assert(MAI.doesSetDirectiveSuppressReloc());
      // If .set directive is supported, use it to reduce the number of
      // relocations the assembler will generate for differences between
      // local labels. This is only safe when the symbols are in the same
      // section so we are restricting it to jumptable references.
      MCSymbol *Label = Ctx.createTempSymbol();
      AsmPrinter.OutStreamer->emitAssignment(Label, Expr);
      Expr = MCSymbolRefExpr::create(Label, Ctx);
    }
    break;
  }

  if (!Expr)
    Expr = MCSymbolRefExpr::create(Sym, Specifier, Ctx);

  if (!MO.isJTI() && !MO.isMBB() && MO.getOffset())
    Expr = MCBinaryExpr::createAdd(
        Expr, MCConstantExpr::create(MO.getOffset(), Ctx), Ctx);
  return MCOperand::createExpr(Expr);
}

static unsigned getRetOpcode(const X86Subtarget &Subtarget) {
  return Subtarget.is64Bit() ? X86::RET64 : X86::RET32;
}

MCOperand X86MCInstLower::LowerMachineOperand(const MachineInstr *MI,
                                              const MachineOperand &MO) const {
  switch (MO.getType()) {
  default:
    MI->print(errs());
    llvm_unreachable("unknown operand type");
  case MachineOperand::MO_Register:
    // Ignore all implicit register operands.
    if (MO.isImplicit())
      return MCOperand();
    return MCOperand::createReg(MO.getReg());
  case MachineOperand::MO_Immediate:
    return MCOperand::createImm(MO.getImm());
  case MachineOperand::MO_MachineBasicBlock:
  case MachineOperand::MO_GlobalAddress:
  case MachineOperand::MO_ExternalSymbol:
    return LowerSymbolOperand(MO, GetSymbolFromOperand(MO));
  case MachineOperand::MO_MCSymbol:
    return LowerSymbolOperand(MO, MO.getMCSymbol());
  case MachineOperand::MO_JumpTableIndex:
    return LowerSymbolOperand(MO, AsmPrinter.GetJTISymbol(MO.getIndex()));
  case MachineOperand::MO_ConstantPoolIndex:
    return LowerSymbolOperand(MO, AsmPrinter.GetCPISymbol(MO.getIndex()));
  case MachineOperand::MO_BlockAddress:
    return LowerSymbolOperand(
        MO, AsmPrinter.GetBlockAddressSymbol(MO.getBlockAddress()));
  case MachineOperand::MO_RegisterMask:
    // Ignore call clobbers.
    return MCOperand();
  }
}

// Replace TAILJMP opcodes with their equivalent opcodes that have encoding
// information.
static unsigned convertTailJumpOpcode(unsigned Opcode, bool IsLarge = false) {
  switch (Opcode) {
  case X86::TAILJMPr:
    Opcode = X86::JMP32r;
    break;
  case X86::TAILJMPm:
    Opcode = X86::JMP32m;
    break;
  case X86::TAILJMPr64:
    Opcode = X86::JMP64r;
    break;
  case X86::TAILJMPm64:
    Opcode = X86::JMP64m;
    break;
  case X86::TAILJMPr64_REX:
    Opcode = X86::JMP64r_REX;
    break;
  case X86::TAILJMPm64_REX:
    Opcode = X86::JMP64m_REX;
    break;
  case X86::TAILJMPd:
  case X86::TAILJMPd64:
    Opcode = IsLarge ? X86::JMPABS64i : X86::JMP_1;
    break;
  case X86::TAILJMPd_CC:
  case X86::TAILJMPd64_CC:
    Opcode = X86::JCC_1;
    break;
  }

  return Opcode;
}

void X86MCInstLower::Lower(const MachineInstr *MI, MCInst &OutMI) const {
  OutMI.setOpcode(MI->getOpcode());

  for (const MachineOperand &MO : MI->operands())
    if (auto Op = LowerMachineOperand(MI, MO); Op.isValid())
      OutMI.addOperand(Op);

  // IA16 address-space-2 accesses carry SS explicitly because their address
  // may be based on BX, SI, or DI, whose default segment is DS. Once register
  // allocation has selected BP, the 8086 addressing mode already defaults to
  // SS, so the prefix is redundant. Do this at MC lowering, where the final
  // address registers are known; inline-assembly text does not pass through
  // this memory-operand path.
  if (MF.getSubtarget<X86Subtarget>().isIA16()) {
    int MemRefBegin = X86II::getMemoryOperandIdx(MI->getDesc());
    if (MemRefBegin >= 0 &&
        static_cast<unsigned>(MemRefBegin + X86::AddrNumOperands) <=
            OutMI.getNumOperands()) {
      const MCOperand &Base = OutMI.getOperand(MemRefBegin + X86::AddrBaseReg);
      const MCOperand &Index = OutMI.getOperand(MemRefBegin + X86::AddrIndexReg);
      MCOperand &Segment = OutMI.getOperand(MemRefBegin + X86::AddrSegmentReg);
      bool DefaultsToSS =
          (Base.isReg() && (Base.getReg() == X86::BP ||
                            Base.getReg() == X86::EBP ||
                            Base.getReg() == X86::ESP)) ||
          (Index.isReg() && Index.getReg() == X86::BP);
      if (DefaultsToSS && Segment.isReg() && Segment.getReg() == X86::SS)
        Segment.setReg(X86::NoRegister);
    }
  }

  // FARCALL16i's second immediate is a TableGen placeholder. The ordinary
  // target expression, including its addend, remains in the offset field.
  // Name GNU IA-16's zero-valued `symbol!` segment auxiliary here; the MC
  // encoder expands the offset into the ordered R_386_16/R_386_SUB16 pair.
  if (MI->getOpcode() == X86::FARCALL16i) {
    assert(OutMI.getNumOperands() >= 2 && OutMI.getOperand(1).isImm() &&
           OutMI.getOperand(1).getImm() == 0 &&
           "FARCALL16i segment operand must be the relocation placeholder");
    const MachineOperand &Target = MI->getOperand(0);
    assert((Target.getType() == MachineOperand::MO_GlobalAddress ||
            Target.getType() == MachineOperand::MO_ExternalSymbol) &&
           "FARCALL16i target must name a symbol");

    MCSymbol *TargetSymbol = GetSymbolFromOperand(Target);
    assert(!TargetSymbol->getName().empty() &&
           "FARCALL16i target symbol must have a name");
    MCSymbol *SegmentSymbol = TargetSymbol;
    if (Ctx.getTargetTriple().isOSBinFormatELF()) {
      SmallString<128> SegmentName(TargetSymbol->getName());
      if (SegmentName.back() == '&')
        SegmentName.back() = '!';
      else if (SegmentName.back() != '!')
        SegmentName.push_back('!');
      SegmentSymbol = Ctx.getOrCreateSymbol(SegmentName);
    }
    const MCExpr *Segment = MCSymbolRefExpr::create(
        SegmentSymbol, X86::S_SEG16, Ctx);
    OutMI.getOperand(1) = MCOperand::createExpr(Segment);
  }

  bool In64BitMode = AsmPrinter.getSubtarget().is64Bit();
  bool In16BitMode = AsmPrinter.getSubtarget().is16Bit();
  if (X86::optimizeInstFromVEX3ToVEX2(OutMI, MI->getDesc()) ||
      X86::optimizeShiftRotateWithImmediateOne(OutMI) ||
      X86::optimizeVPCMPWithImmediateOneOrSix(OutMI) ||
      X86::optimizeMOVSX(OutMI) || X86::optimizeINCDEC(OutMI, In64BitMode) ||
      X86::optimizeMOV(OutMI, In64BitMode, In16BitMode) ||
      X86::optimizeToFixedRegisterOrShortImmediateForm(OutMI))
    return;

  // Handle a few special cases to eliminate operand modifiers.
  switch (OutMI.getOpcode()) {
  case X86::LEA64_32r:
  case X86::LEA64r:
  case X86::LEA16r:
  case X86::LEA32r:
    // LEA should have a segment register, but it must be empty.
    assert(OutMI.getNumOperands() == 1 + X86::AddrNumOperands &&
           "Unexpected # of LEA operands");
    assert(OutMI.getOperand(1 + X86::AddrSegmentReg).getReg() == 0 &&
           "LEA has segment specified!");
    break;
  case X86::MULX32Hrr:
  case X86::MULX32Hrm:
  case X86::MULX64Hrr:
  case X86::MULX64Hrm: {
    // Turn into regular MULX by duplicating the destination.
    unsigned NewOpc;
    switch (OutMI.getOpcode()) {
    default: llvm_unreachable("Invalid opcode");
    case X86::MULX32Hrr: NewOpc = X86::MULX32rr; break;
    case X86::MULX32Hrm: NewOpc = X86::MULX32rm; break;
    case X86::MULX64Hrr: NewOpc = X86::MULX64rr; break;
    case X86::MULX64Hrm: NewOpc = X86::MULX64rm; break;
    }
    OutMI.setOpcode(NewOpc);
    // Duplicate the destination.
    MCRegister DestReg = OutMI.getOperand(0).getReg();
    OutMI.insert(OutMI.begin(), MCOperand::createReg(DestReg));
    break;
  }
  // CALL64r, CALL64pcrel32 - These instructions used to have
  // register inputs modeled as normal uses instead of implicit uses.  As such,
  // they we used to truncate off all but the first operand (the callee). This
  // issue seems to have been fixed at some point. This assert verifies that.
  case X86::CALL64r:
  case X86::CALL64pcrel32:
    assert(OutMI.getNumOperands() == 1 && "Unexpected number of operands!");
    break;
  case X86::EH_RETURN:
  case X86::EH_RETURN64: {
    OutMI = MCInst();
    OutMI.setOpcode(getRetOpcode(AsmPrinter.getSubtarget()));
    break;
  }
  case X86::CLEANUPRET: {
    // Replace CLEANUPRET with the appropriate RET.
    OutMI = MCInst();
    OutMI.setOpcode(getRetOpcode(AsmPrinter.getSubtarget()));
    break;
  }
  case X86::CATCHRET: {
    // Replace CATCHRET with the appropriate RET.
    const X86Subtarget &Subtarget = AsmPrinter.getSubtarget();
    unsigned ReturnReg = In64BitMode ? X86::RAX : X86::EAX;
    OutMI = MCInst();
    OutMI.setOpcode(getRetOpcode(Subtarget));
    OutMI.addOperand(MCOperand::createReg(ReturnReg));
    break;
  }
  // TAILJMPd, TAILJMPd64, TailJMPd_cc - Lower to the correct jump
  // instruction.
  case X86::TAILJMPr:
  case X86::TAILJMPr64:
  case X86::TAILJMPr64_REX:
  case X86::TAILJMPd:
    assert(OutMI.getNumOperands() == 1 && "Unexpected number of operands!");
    if (AsmPrinter.getSubtarget().isIA16() &&
        OutMI.getOpcode() == X86::TAILJMPr)
      OutMI.setOpcode(X86::JMP16r);
    else
      OutMI.setOpcode(convertTailJumpOpcode(OutMI.getOpcode()));
    break;
  case X86::TAILJMPd64: {
    assert(OutMI.getNumOperands() == 1 && "Unexpected number of operands!");
    bool IsLarge = TM.getCodeModel() == CodeModel::Large;
    assert((!IsLarge || AsmPrinter.getSubtarget().hasJMPABS()) &&
           "Unexpected TAILJMPd64 in large code model without JMPABS");
    OutMI.setOpcode(convertTailJumpOpcode(OutMI.getOpcode(), IsLarge));
    break;
  }
  case X86::TAILJMPd_CC:
  case X86::TAILJMPd64_CC:
    assert(OutMI.getNumOperands() == 2 && "Unexpected number of operands!");
    OutMI.setOpcode(convertTailJumpOpcode(OutMI.getOpcode()));
    break;
  case X86::TAILJMPm:
  case X86::TAILJMPm64:
  case X86::TAILJMPm64_REX:
    assert(OutMI.getNumOperands() == X86::AddrNumOperands &&
           "Unexpected number of operands!");
    OutMI.setOpcode(convertTailJumpOpcode(OutMI.getOpcode()));
    break;
  case X86::MASKMOVDQU:
  case X86::VMASKMOVDQU:
    if (In64BitMode)
      OutMI.setFlags(X86::IP_HAS_AD_SIZE);
    break;
  case X86::BSF16rm:
  case X86::BSF16rr:
  case X86::BSF32rm:
  case X86::BSF32rr:
  case X86::BSF64rm:
  case X86::BSF64rr: {
    // Add an REP prefix to BSF instructions so that new processors can
    // recognize as TZCNT, which has better performance than BSF.
    // BSF and TZCNT have different interpretations on ZF bit. So make sure
    // it won't be used later.
    const MachineOperand *FlagDef =
        MI->findRegisterDefOperand(X86::EFLAGS, /*TRI=*/nullptr);
    if (!MF.getFunction().hasOptSize() && FlagDef && FlagDef->isDead())
      OutMI.setFlags(X86::IP_HAS_REPEAT);
    break;
  }
  default:
    break;
  }
}

void X86AsmPrinter::LowerTlsAddr(X86MCInstLower &MCInstLowering,
                                 const MachineInstr &MI) {
  NoAutoPaddingScope NoPadScope(*OutStreamer);
  bool Is64Bits = getSubtarget().is64Bit();
  bool Is64BitsLP64 = getSubtarget().isTarget64BitLP64();
  MCContext &Ctx = OutStreamer->getContext();

  X86::Specifier Specifier;
  switch (MI.getOpcode()) {
  case X86::TLS_addr32:
  case X86::TLS_addr64:
  case X86::TLS_addrX32:
    Specifier = X86::S_TLSGD;
    break;
  case X86::TLS_base_addr32:
    Specifier = X86::S_TLSLDM;
    break;
  case X86::TLS_base_addr64:
  case X86::TLS_base_addrX32:
    Specifier = X86::S_TLSLD;
    break;
  case X86::TLS_desc32:
  case X86::TLS_desc64:
    Specifier = X86::S_TLSDESC;
    break;
  default:
    llvm_unreachable("unexpected opcode");
  }

  const MCSymbolRefExpr *Sym = MCSymbolRefExpr::create(
      MCInstLowering.GetSymbolFromOperand(MI.getOperand(3)), Specifier, Ctx);

  // Before binutils 2.41, ld has a bogus TLS relaxation error when the GD/LD
  // code sequence using R_X86_64_GOTPCREL (instead of R_X86_64_GOTPCRELX) is
  // attempted to be relaxed to IE/LE (binutils PR24784). Work around the bug by
  // only using GOT when GOTPCRELX is enabled.
  // TODO Delete the workaround when rustc no longer relies on the hack
  bool UseGot = MMI->getModule()->getRtLibUseGOT() &&
                Ctx.getTargetOptions().X86RelaxRelocations;

  if (Specifier == X86::S_TLSDESC) {
    const MCSymbolRefExpr *Expr = MCSymbolRefExpr::create(
        MCInstLowering.GetSymbolFromOperand(MI.getOperand(3)), X86::S_TLSCALL,
        Ctx);
    EmitAndCountInstruction(
        MCInstBuilder(Is64BitsLP64 ? X86::LEA64r : X86::LEA32r)
            .addReg(Is64BitsLP64 ? X86::RAX : X86::EAX)
            .addReg(Is64Bits ? X86::RIP : X86::EBX)
            .addImm(1)
            .addReg(0)
            .addExpr(Sym)
            .addReg(0));
    EmitAndCountInstruction(
        MCInstBuilder(Is64Bits ? X86::CALL64m : X86::CALL32m)
            .addReg(Is64BitsLP64 ? X86::RAX : X86::EAX)
            .addImm(1)
            .addReg(0)
            .addExpr(Expr)
            .addReg(0));
  } else if (Is64Bits) {
    bool NeedsPadding = Specifier == X86::S_TLSGD;
    if (NeedsPadding && Is64BitsLP64)
      EmitAndCountInstruction(MCInstBuilder(X86::DATA16_PREFIX));
    EmitAndCountInstruction(MCInstBuilder(X86::LEA64r)
                                .addReg(X86::RDI)
                                .addReg(X86::RIP)
                                .addImm(1)
                                .addReg(0)
                                .addExpr(Sym)
                                .addReg(0));
    const MCSymbol *TlsGetAddr = Ctx.getOrCreateSymbol("__tls_get_addr");
    if (NeedsPadding) {
      if (!UseGot)
        EmitAndCountInstruction(MCInstBuilder(X86::DATA16_PREFIX));
      EmitAndCountInstruction(MCInstBuilder(X86::DATA16_PREFIX));
      EmitAndCountInstruction(MCInstBuilder(X86::REX64_PREFIX));
    }
    if (UseGot) {
      const MCExpr *Expr =
          MCSymbolRefExpr::create(TlsGetAddr, X86::S_GOTPCREL, Ctx);
      EmitAndCountInstruction(MCInstBuilder(X86::CALL64m)
                                  .addReg(X86::RIP)
                                  .addImm(1)
                                  .addReg(0)
                                  .addExpr(Expr)
                                  .addReg(0));
    } else {
      EmitAndCountInstruction(
          MCInstBuilder(X86::CALL64pcrel32)
              .addExpr(MCSymbolRefExpr::create(TlsGetAddr, X86::S_PLT, Ctx)));
    }
  } else {
    if (Specifier == X86::S_TLSGD && !UseGot) {
      EmitAndCountInstruction(MCInstBuilder(X86::LEA32r)
                                  .addReg(X86::EAX)
                                  .addReg(0)
                                  .addImm(1)
                                  .addReg(X86::EBX)
                                  .addExpr(Sym)
                                  .addReg(0));
    } else {
      EmitAndCountInstruction(MCInstBuilder(X86::LEA32r)
                                  .addReg(X86::EAX)
                                  .addReg(X86::EBX)
                                  .addImm(1)
                                  .addReg(0)
                                  .addExpr(Sym)
                                  .addReg(0));
    }

    const MCSymbol *TlsGetAddr = Ctx.getOrCreateSymbol("___tls_get_addr");
    if (UseGot) {
      const MCExpr *Expr = MCSymbolRefExpr::create(TlsGetAddr, X86::S_GOT, Ctx);
      EmitAndCountInstruction(MCInstBuilder(X86::CALL32m)
                                  .addReg(X86::EBX)
                                  .addImm(1)
                                  .addReg(0)
                                  .addExpr(Expr)
                                  .addReg(0));
    } else {
      EmitAndCountInstruction(
          MCInstBuilder(X86::CALLpcrel32)
              .addExpr(MCSymbolRefExpr::create(TlsGetAddr, X86::S_PLT, Ctx)));
    }
  }
}

/// Emit the largest nop instruction smaller than or equal to \p NumBytes
/// bytes.  Return the size of nop emitted.
static unsigned emitNop(MCStreamer &OS, unsigned NumBytes,
                        const X86Subtarget *Subtarget) {
  // Determine the longest nop which can be efficiently decoded for the given
  // target cpu.  15-bytes is the longest single NOP instruction, but some
  // platforms can't decode the longest forms efficiently.
  unsigned MaxNopLength = 1;
  if (Subtarget->is64Bit()) {
    // FIXME: We can use NOOPL on 32-bit targets with FeatureNOPL, but the
    // IndexReg/BaseReg below need to be updated.
    if (Subtarget->hasFeature(X86::TuningFast7ByteNOP))
      MaxNopLength = 7;
    else if (Subtarget->hasFeature(X86::TuningFast15ByteNOP))
      MaxNopLength = 15;
    else if (Subtarget->hasFeature(X86::TuningFast11ByteNOP))
      MaxNopLength = 11;
    else
      MaxNopLength = 10;
  } if (Subtarget->is32Bit())
    MaxNopLength = 2;

  // Cap a single nop emission at the profitable value for the target
  NumBytes = std::min(NumBytes, MaxNopLength);

  unsigned NopSize;
  unsigned Opc, BaseReg, ScaleVal, IndexReg, Displacement, SegmentReg;
  IndexReg = Displacement = SegmentReg = 0;
  BaseReg = X86::RAX;
  ScaleVal = 1;
  switch (NumBytes) {
  case 0:
    llvm_unreachable("Zero nops?");
    break;
  case 1:
    NopSize = 1;
    Opc = X86::NOOP;
    break;
  case 2:
    NopSize = 2;
    Opc = X86::XCHG16ar;
    break;
  case 3:
    NopSize = 3;
    Opc = X86::NOOPL;
    break;
  case 4:
    NopSize = 4;
    Opc = X86::NOOPL;
    Displacement = 8;
    break;
  case 5:
    NopSize = 5;
    Opc = X86::NOOPL;
    Displacement = 8;
    IndexReg = X86::RAX;
    break;
  case 6:
    NopSize = 6;
    Opc = X86::NOOPW;
    Displacement = 8;
    IndexReg = X86::RAX;
    break;
  case 7:
    NopSize = 7;
    Opc = X86::NOOPL;
    Displacement = 512;
    break;
  case 8:
    NopSize = 8;
    Opc = X86::NOOPL;
    Displacement = 512;
    IndexReg = X86::RAX;
    break;
  case 9:
    NopSize = 9;
    Opc = X86::NOOPW;
    Displacement = 512;
    IndexReg = X86::RAX;
    break;
  default:
    NopSize = 10;
    Opc = X86::NOOPW;
    Displacement = 512;
    IndexReg = X86::RAX;
    SegmentReg = X86::CS;
    break;
  }

  unsigned NumPrefixes = std::min(NumBytes - NopSize, 5U);
  NopSize += NumPrefixes;
  for (unsigned i = 0; i != NumPrefixes; ++i)
    OS.emitBytes("\x66");

  switch (Opc) {
  default: llvm_unreachable("Unexpected opcode");
  case X86::NOOP:
    OS.emitInstruction(MCInstBuilder(Opc), *Subtarget);
    break;
  case X86::XCHG16ar:
    OS.emitInstruction(MCInstBuilder(Opc).addReg(X86::AX).addReg(X86::AX),
                       *Subtarget);
    break;
  case X86::NOOPL:
  case X86::NOOPW:
    OS.emitInstruction(MCInstBuilder(Opc)
                           .addReg(BaseReg)
                           .addImm(ScaleVal)
                           .addReg(IndexReg)
                           .addImm(Displacement)
                           .addReg(SegmentReg),
                       *Subtarget);
    break;
  }
  assert(NopSize <= NumBytes && "We overemitted?");
  return NopSize;
}

/// Emit the optimal amount of multi-byte nops on X86.
static void emitX86Nops(MCStreamer &OS, unsigned NumBytes,
                        const X86Subtarget *Subtarget) {
  unsigned NopsToEmit = NumBytes;
  (void)NopsToEmit;
  while (NumBytes) {
    NumBytes -= emitNop(OS, NumBytes, Subtarget);
    assert(NopsToEmit >= NumBytes && "Emitted more than I asked for!");
  }
}

void X86AsmPrinter::LowerSTATEPOINT(const MachineInstr &MI,
                                    X86MCInstLower &MCIL) {
  assert(Subtarget->is64Bit() && "Statepoint currently only supports X86-64");

  NoAutoPaddingScope NoPadScope(*OutStreamer);

  StatepointOpers SOpers(&MI);
  if (unsigned PatchBytes = SOpers.getNumPatchBytes()) {
    emitX86Nops(*OutStreamer, PatchBytes, Subtarget);
  } else {
    // Lower call target and choose correct opcode
    const MachineOperand &CallTarget = SOpers.getCallTarget();
    MCOperand CallTargetMCOp;
    unsigned CallOpcode;
    switch (CallTarget.getType()) {
    case MachineOperand::MO_GlobalAddress:
    case MachineOperand::MO_ExternalSymbol:
      CallTargetMCOp = MCIL.LowerSymbolOperand(
          CallTarget, MCIL.GetSymbolFromOperand(CallTarget));
      CallOpcode = X86::CALL64pcrel32;
      // Currently, we only support relative addressing with statepoints.
      // Otherwise, we'll need a scratch register to hold the target
      // address.  You'll fail asserts during load & relocation if this
      // symbol is to far away. (TODO: support non-relative addressing)
      break;
    case MachineOperand::MO_Immediate:
      CallTargetMCOp = MCOperand::createImm(CallTarget.getImm());
      CallOpcode = X86::CALL64pcrel32;
      // Currently, we only support relative addressing with statepoints.
      // Otherwise, we'll need a scratch register to hold the target
      // immediate.  You'll fail asserts during load & relocation if this
      // address is to far away. (TODO: support non-relative addressing)
      break;
    case MachineOperand::MO_Register:
      // FIXME: Add retpoline support and remove this.
      if (Subtarget->useIndirectThunkCalls())
        report_fatal_error("Lowering register statepoints with thunks not "
                           "yet implemented.");
      CallTargetMCOp = MCOperand::createReg(CallTarget.getReg());
      CallOpcode = X86::CALL64r;
      break;
    default:
      llvm_unreachable("Unsupported operand type in statepoint call target");
      break;
    }

    // Emit call
    MCInst CallInst;
    CallInst.setOpcode(CallOpcode);
    CallInst.addOperand(CallTargetMCOp);
    OutStreamer->emitInstruction(CallInst, getSubtargetInfo());
    maybeEmitNopAfterCallForWindowsEH(&MI);
  }

  // Record our statepoint node in the same section used by STACKMAP
  // and PATCHPOINT
  auto &Ctx = OutStreamer->getContext();
  MCSymbol *MILabel = Ctx.createTempSymbol();
  OutStreamer->emitLabel(MILabel);
  SM.recordStatepoint(*MILabel, MI);
}

void X86AsmPrinter::LowerFAULTING_OP(const MachineInstr &FaultingMI,
                                     X86MCInstLower &MCIL) {
  // FAULTING_LOAD_OP <def>, <faltinf type>, <MBB handler>,
  //                  <opcode>, <operands>

  NoAutoPaddingScope NoPadScope(*OutStreamer);

  Register DefRegister = FaultingMI.getOperand(0).getReg();
  FaultMaps::FaultKind FK =
      static_cast<FaultMaps::FaultKind>(FaultingMI.getOperand(1).getImm());
  MCSymbol *HandlerLabel = FaultingMI.getOperand(2).getMBB()->getSymbol();
  unsigned Opcode = FaultingMI.getOperand(3).getImm();
  unsigned OperandsBeginIdx = 4;

  auto &Ctx = OutStreamer->getContext();
  MCSymbol *FaultingLabel = Ctx.createTempSymbol();
  OutStreamer->emitLabel(FaultingLabel);

  assert(FK < FaultMaps::FaultKindMax && "Invalid Faulting Kind!");
  FM.recordFaultingOp(FK, FaultingLabel, HandlerLabel);

  MCInst MI;
  MI.setOpcode(Opcode);

  if (DefRegister != X86::NoRegister)
    MI.addOperand(MCOperand::createReg(DefRegister));

  for (const MachineOperand &MO :
       llvm::drop_begin(FaultingMI.operands(), OperandsBeginIdx))
    if (auto Op = MCIL.LowerMachineOperand(&FaultingMI, MO); Op.isValid())
      MI.addOperand(Op);

  OutStreamer->AddComment("on-fault: " + HandlerLabel->getName());
  OutStreamer->emitInstruction(MI, getSubtargetInfo());
}

void X86AsmPrinter::LowerFENTRY_CALL(const MachineInstr &MI,
                                     X86MCInstLower &MCIL) {
  bool Is64Bits = Subtarget->is64Bit();
  MCContext &Ctx = OutStreamer->getContext();
  MCSymbol *fentry = Ctx.getOrCreateSymbol("__fentry__");
  const MCSymbolRefExpr *Op = MCSymbolRefExpr::create(fentry, Ctx);

  EmitAndCountInstruction(
      MCInstBuilder(Is64Bits ? X86::CALL64pcrel32 : X86::CALLpcrel32)
          .addExpr(Op));
}

void X86AsmPrinter::LowerKCFI_CHECK(const MachineInstr &MI) {
  assert(std::next(MI.getIterator())->isCall() &&
         "KCFI_CHECK not followed by a call instruction");

  // Adjust the offset for patchable-function-prefix. X86InstrInfo::getNop()
  // returns a 1-byte X86::NOOP, which means the offset is the same in
  // bytes.  This assumes that patchable-function-prefix is the same for all
  // functions.
  const MachineFunction &MF = *MI.getMF();
  int64_t PrefixNops = MF.getFunction().getFnAttributeAsParsedInteger(
      "patchable-function-prefix");

  // KCFI allows indirect calls to any location that's preceded by a valid
  // type identifier. To avoid encoding the full constant into an instruction,
  // and thus emitting potential call target gadgets at each indirect call
  // site, load a negated constant to a register and compare that to the
  // expected value at the call target.
  const Register AddrReg = MI.getOperand(0).getReg();
  const uint32_t Type = MI.getOperand(1).getImm();
  // The check is immediately before the call. If the call target is in R10,
  // we can clobber R11 for the check instead.
  unsigned TempReg = AddrReg == X86::R10 ? X86::R11D : X86::R10D;
  EmitAndCountInstruction(
      MCInstBuilder(X86::MOV32ri).addReg(TempReg).addImm(-MaskKCFIType(Type)));
  EmitAndCountInstruction(MCInstBuilder(X86::ADD32rm)
                              .addReg(X86::NoRegister)
                              .addReg(TempReg)
                              .addReg(AddrReg)
                              .addImm(1)
                              .addReg(X86::NoRegister)
                              .addImm(-(PrefixNops + 4))
                              .addReg(X86::NoRegister));

  MCSymbol *Pass = OutContext.createTempSymbol();
  EmitAndCountInstruction(
      MCInstBuilder(X86::JCC_1)
          .addExpr(MCSymbolRefExpr::create(Pass, OutContext))
          .addImm(X86::COND_E));

  MCSymbol *Trap = OutContext.createTempSymbol();
  OutStreamer->emitLabel(Trap);
  EmitAndCountInstruction(MCInstBuilder(X86::TRAP));
  emitKCFITrapEntry(MF, Trap);
  OutStreamer->emitLabel(Pass);
}

void X86AsmPrinter::LowerASAN_CHECK_MEMACCESS(const MachineInstr &MI) {
  // FIXME: Make this work on non-ELF.
  if (!TM.getTargetTriple().isOSBinFormatELF()) {
    report_fatal_error("llvm.asan.check.memaccess only supported on ELF");
    return;
  }

  const auto &Reg = MI.getOperand(0).getReg();
  ASanAccessInfo AccessInfo(MI.getOperand(1).getImm());

  uint64_t ShadowBase;
  int MappingScale;
  bool OrShadowOffset;
  getAddressSanitizerParams(TM.getTargetTriple(), 64, AccessInfo.CompileKernel,
                            &ShadowBase, &MappingScale, &OrShadowOffset);

  StringRef Name = AccessInfo.IsWrite ? "store" : "load";
  StringRef Op = OrShadowOffset ? "or" : "add";
  std::string SymName = ("__asan_check_" + Name + "_" + Op + "_" +
                         Twine(1ULL << AccessInfo.AccessSizeIndex) + "_" +
                         TM.getMCRegisterInfo().getName(Reg.asMCReg()))
                            .str();
  if (OrShadowOffset)
    report_fatal_error(
        "OrShadowOffset is not supported with optimized callbacks");

  EmitAndCountInstruction(
      MCInstBuilder(X86::CALL64pcrel32)
          .addExpr(MCSymbolRefExpr::create(
              OutContext.getOrCreateSymbol(SymName), OutContext)));
}

void X86AsmPrinter::LowerPATCHABLE_OP(const MachineInstr &MI,
                                      X86MCInstLower &MCIL) {
  // PATCHABLE_OP minsize

  NoAutoPaddingScope NoPadScope(*OutStreamer);

  auto NextMI = std::find_if(std::next(MI.getIterator()),
                             MI.getParent()->end().getInstrIterator(),
                             [](auto &II) { return !II.isMetaInstruction(); });

  SmallString<256> Code;
  unsigned MinSize = MI.getOperand(0).getImm();

  if (NextMI != MI.getParent()->end() && !NextMI->isInlineAsm()) {
    // Lower the next MachineInstr to find its byte size.
    // If the next instruction is inline assembly, we skip lowering it for now,
    // and assume we should always generate NOPs.
    MCInst MCI;
    MCIL.Lower(&*NextMI, MCI);

    SmallVector<MCFixup, 4> Fixups;
    CodeEmitter->encodeInstruction(MCI, Code, Fixups, getSubtargetInfo());
  }

  if (Code.size() < MinSize) {
    if (MinSize == 2 && Subtarget->is32Bit() &&
        Subtarget->isTargetWindowsMSVC() &&
        (Subtarget->getCPU().empty() || Subtarget->getCPU() == "pentium3")) {
      // For compatibility reasons, when targetting MSVC, it is important to
      // generate a 'legacy' NOP in the form of a 8B FF MOV EDI, EDI. Some tools
      // rely specifically on this pattern to be able to patch a function.
      // This is only for 32-bit targets, when using /arch:IA32 or /arch:SSE.
      OutStreamer->emitInstruction(
          MCInstBuilder(X86::MOV32rr_REV).addReg(X86::EDI).addReg(X86::EDI),
          *Subtarget);
    } else {
      unsigned NopSize = emitNop(*OutStreamer, MinSize, Subtarget);
      assert(NopSize == MinSize && "Could not implement MinSize!");
      (void)NopSize;
    }
  }
}

// Lower a stackmap of the form:
// <id>, <shadowBytes>, ...
void X86AsmPrinter::LowerSTACKMAP(const MachineInstr &MI) {
  SMShadowTracker.emitShadowPadding(*OutStreamer, getSubtargetInfo());

  auto &Ctx = OutStreamer->getContext();
  MCSymbol *MILabel = Ctx.createTempSymbol();
  OutStreamer->emitLabel(MILabel);

  SM.recordStackMap(*MILabel, MI);
  unsigned NumShadowBytes = MI.getOperand(1).getImm();
  SMShadowTracker.reset(NumShadowBytes);
}

// Lower a patchpoint of the form:
// [<def>], <id>, <numBytes>, <target>, <numArgs>, <cc>, ...
void X86AsmPrinter::LowerPATCHPOINT(const MachineInstr &MI,
                                    X86MCInstLower &MCIL) {
  assert(Subtarget->is64Bit() && "Patchpoint currently only supports X86-64");

  SMShadowTracker.emitShadowPadding(*OutStreamer, getSubtargetInfo());

  NoAutoPaddingScope NoPadScope(*OutStreamer);

  auto &Ctx = OutStreamer->getContext();
  MCSymbol *MILabel = Ctx.createTempSymbol();
  OutStreamer->emitLabel(MILabel);
  SM.recordPatchPoint(*MILabel, MI);

  PatchPointOpers opers(&MI);
  unsigned ScratchIdx = opers.getNextScratchIdx();
  unsigned EncodedBytes = 0;
  const MachineOperand &CalleeMO = opers.getCallTarget();

  // Check for null target. If target is non-null (i.e. is non-zero or is
  // symbolic) then emit a call.
  if (!(CalleeMO.isImm() && !CalleeMO.getImm())) {
    MCOperand CalleeMCOp;
    switch (CalleeMO.getType()) {
    default:
      /// FIXME: Add a verifier check for bad callee types.
      llvm_unreachable("Unrecognized callee operand type.");
    case MachineOperand::MO_Immediate:
      if (CalleeMO.getImm())
        CalleeMCOp = MCOperand::createImm(CalleeMO.getImm());
      break;
    case MachineOperand::MO_ExternalSymbol:
    case MachineOperand::MO_GlobalAddress:
      CalleeMCOp = MCIL.LowerSymbolOperand(CalleeMO,
                                           MCIL.GetSymbolFromOperand(CalleeMO));
      break;
    }

    // Emit MOV to materialize the target address and the CALL to target.
    // This is encoded with 12-13 bytes, depending on which register is used.
    Register ScratchReg = MI.getOperand(ScratchIdx).getReg();
    if (X86II::isX86_64ExtendedReg(ScratchReg))
      EncodedBytes = 13;
    else
      EncodedBytes = 12;

    EmitAndCountInstruction(
        MCInstBuilder(X86::MOV64ri).addReg(ScratchReg).addOperand(CalleeMCOp));
    // FIXME: Add retpoline support and remove this.
    if (Subtarget->useIndirectThunkCalls())
      report_fatal_error(
          "Lowering patchpoint with thunks not yet implemented.");
    EmitAndCountInstruction(MCInstBuilder(X86::CALL64r).addReg(ScratchReg));
  }

  // Emit padding.
  unsigned NumBytes = opers.getNumPatchBytes();
  assert(NumBytes >= EncodedBytes &&
         "Patchpoint can't request size less than the length of a call.");

  emitX86Nops(*OutStreamer, NumBytes - EncodedBytes, Subtarget);
}

void X86AsmPrinter::LowerPATCHABLE_EVENT_CALL(const MachineInstr &MI,
                                              X86MCInstLower &MCIL) {
  assert(Subtarget->is64Bit() && "XRay custom events only supports X86-64");

  NoAutoPaddingScope NoPadScope(*OutStreamer);

  // We want to emit the following pattern, which follows the x86 calling
  // convention to prepare for the trampoline call to be patched in.
  //
  //   .p2align 1, ...
  // .Lxray_event_sled_N:
  //   jmp +N                        // jump across the instrumentation sled
  //   ...                           // set up arguments in register
  //   callq __xray_CustomEvent@plt  // force dependency to symbol
  //   ...
  //   <jump here>
  //
  // After patching, it would look something like:
  //
  //   nopw (2-byte nop)
  //   ...
  //   callq __xrayCustomEvent  // already lowered
  //   ...
  //
  // ---
  // First we emit the label and the jump.
  auto CurSled = OutContext.createTempSymbol("xray_event_sled_", true);
  OutStreamer->AddComment("# XRay Custom Event Log");
  OutStreamer->emitCodeAlignment(Align(2), getSubtargetInfo());
  OutStreamer->emitLabel(CurSled);

  // Use a two-byte `jmp`. This version of JMP takes an 8-bit relative offset as
  // an operand (computed as an offset from the jmp instruction).
  // FIXME: Find another less hacky way do force the relative jump.
  OutStreamer->emitBinaryData("\xeb\x0f");

  // The default C calling convention will place two arguments into %rcx and
  // %rdx -- so we only work with those.
  const Register DestRegs[] = {X86::RDI, X86::RSI};
  bool UsedMask[] = {false, false};
  // Filled out in loop.
  Register SrcRegs[] = {0, 0};

  // Then we put the operands in the %rdi and %rsi registers. We spill the
  // values in the register before we clobber them, and mark them as used in
  // UsedMask. In case the arguments are already in the correct register, we use
  // emit nops appropriately sized to keep the sled the same size in every
  // situation.
  for (unsigned I = 0; I < MI.getNumOperands(); ++I)
    if (auto Op = MCIL.LowerMachineOperand(&MI, MI.getOperand(I));
        Op.isValid()) {
      assert(Op.isReg() && "Only support arguments in registers");
      SrcRegs[I] = getX86SubSuperRegister(Op.getReg(), 64);
      assert(SrcRegs[I].isValid() && "Invalid operand");
      if (SrcRegs[I] != DestRegs[I]) {
        UsedMask[I] = true;
        EmitAndCountInstruction(
            MCInstBuilder(X86::PUSH64r).addReg(DestRegs[I]));
      } else {
        emitX86Nops(*OutStreamer, 4, Subtarget);
      }
    }

  // Now that the register values are stashed, mov arguments into place.
  // FIXME: This doesn't work if one of the later SrcRegs is equal to an
  // earlier DestReg. We will have already overwritten over the register before
  // we can copy from it.
  for (unsigned I = 0; I < MI.getNumOperands(); ++I)
    if (SrcRegs[I] != DestRegs[I])
      EmitAndCountInstruction(
          MCInstBuilder(X86::MOV64rr).addReg(DestRegs[I]).addReg(SrcRegs[I]));

  // We emit a hard dependency on the __xray_CustomEvent symbol, which is the
  // name of the trampoline to be implemented by the XRay runtime.
  auto TSym = OutContext.getOrCreateSymbol("__xray_CustomEvent");
  MachineOperand TOp = MachineOperand::CreateMCSymbol(TSym);
  if (isPositionIndependent())
    TOp.setTargetFlags(X86II::MO_PLT);

  // Emit the call instruction.
  EmitAndCountInstruction(MCInstBuilder(X86::CALL64pcrel32)
                              .addOperand(MCIL.LowerSymbolOperand(TOp, TSym)));

  // Restore caller-saved and used registers.
  for (unsigned I = sizeof UsedMask; I-- > 0;)
    if (UsedMask[I])
      EmitAndCountInstruction(MCInstBuilder(X86::POP64r).addReg(DestRegs[I]));
    else
      emitX86Nops(*OutStreamer, 1, Subtarget);

  OutStreamer->AddComment("xray custom event end.");

  // Record the sled version. Version 0 of this sled was spelled differently, so
  // we let the runtime handle the different offsets we're using. Version 2
  // changed the absolute address to a PC-relative address.
  recordSled(CurSled, MI, SledKind::CUSTOM_EVENT, 2);
}

void X86AsmPrinter::LowerPATCHABLE_TYPED_EVENT_CALL(const MachineInstr &MI,
                                                    X86MCInstLower &MCIL) {
  assert(Subtarget->is64Bit() && "XRay typed events only supports X86-64");

  NoAutoPaddingScope NoPadScope(*OutStreamer);

  // We want to emit the following pattern, which follows the x86 calling
  // convention to prepare for the trampoline call to be patched in.
  //
  //   .p2align 1, ...
  // .Lxray_event_sled_N:
  //   jmp +N                        // jump across the instrumentation sled
  //   ...                           // set up arguments in register
  //   callq __xray_TypedEvent@plt  // force dependency to symbol
  //   ...
  //   <jump here>
  //
  // After patching, it would look something like:
  //
  //   nopw (2-byte nop)
  //   ...
  //   callq __xrayTypedEvent  // already lowered
  //   ...
  //
  // ---
  // First we emit the label and the jump.
  auto CurSled = OutContext.createTempSymbol("xray_typed_event_sled_", true);
  OutStreamer->AddComment("# XRay Typed Event Log");
  OutStreamer->emitCodeAlignment(Align(2), getSubtargetInfo());
  OutStreamer->emitLabel(CurSled);

  // Use a two-byte `jmp`. This version of JMP takes an 8-bit relative offset as
  // an operand (computed as an offset from the jmp instruction).
  // FIXME: Find another less hacky way do force the relative jump.
  OutStreamer->emitBinaryData("\xeb\x14");

  // An x86-64 convention may place three arguments into %rcx, %rdx, and R8,
  // so we'll work with those. Or we may be called via SystemV, in which case
  // we don't have to do any translation.
  const Register DestRegs[] = {X86::RDI, X86::RSI, X86::RDX};
  bool UsedMask[] = {false, false, false};

  // Will fill out src regs in the loop.
  Register SrcRegs[] = {0, 0, 0};

  // Then we put the operands in the SystemV registers. We spill the values in
  // the registers before we clobber them, and mark them as used in UsedMask.
  // In case the arguments are already in the correct register, we emit nops
  // appropriately sized to keep the sled the same size in every situation.
  for (unsigned I = 0; I < MI.getNumOperands(); ++I)
    if (auto Op = MCIL.LowerMachineOperand(&MI, MI.getOperand(I));
        Op.isValid()) {
      // TODO: Is register only support adequate?
      assert(Op.isReg() && "Only supports arguments in registers");
      SrcRegs[I] = getX86SubSuperRegister(Op.getReg(), 64);
      assert(SrcRegs[I].isValid() && "Invalid operand");
      if (SrcRegs[I] != DestRegs[I]) {
        UsedMask[I] = true;
        EmitAndCountInstruction(
            MCInstBuilder(X86::PUSH64r).addReg(DestRegs[I]));
      } else {
        emitX86Nops(*OutStreamer, 4, Subtarget);
      }
    }

  // In the above loop we only stash all of the destination registers or emit
  // nops if the arguments are already in the right place. Doing the actually
  // moving is postponed until after all the registers are stashed so nothing
  // is clobbers. We've already added nops to account for the size of mov and
  // push if the register is in the right place, so we only have to worry about
  // emitting movs.
  // FIXME: This doesn't work if one of the later SrcRegs is equal to an
  // earlier DestReg. We will have already overwritten over the register before
  // we can copy from it.
  for (unsigned I = 0; I < MI.getNumOperands(); ++I)
    if (UsedMask[I])
      EmitAndCountInstruction(
          MCInstBuilder(X86::MOV64rr).addReg(DestRegs[I]).addReg(SrcRegs[I]));

  // We emit a hard dependency on the __xray_TypedEvent symbol, which is the
  // name of the trampoline to be implemented by the XRay runtime.
  auto TSym = OutContext.getOrCreateSymbol("__xray_TypedEvent");
  MachineOperand TOp = MachineOperand::CreateMCSymbol(TSym);
  if (isPositionIndependent())
    TOp.setTargetFlags(X86II::MO_PLT);

  // Emit the call instruction.
  EmitAndCountInstruction(MCInstBuilder(X86::CALL64pcrel32)
                              .addOperand(MCIL.LowerSymbolOperand(TOp, TSym)));

  // Restore caller-saved and used registers.
  for (unsigned I = sizeof UsedMask; I-- > 0;)
    if (UsedMask[I])
      EmitAndCountInstruction(MCInstBuilder(X86::POP64r).addReg(DestRegs[I]));
    else
      emitX86Nops(*OutStreamer, 1, Subtarget);

  OutStreamer->AddComment("xray typed event end.");

  // Record the sled version.
  recordSled(CurSled, MI, SledKind::TYPED_EVENT, 2);
}

void X86AsmPrinter::LowerPATCHABLE_FUNCTION_ENTER(const MachineInstr &MI,
                                                  X86MCInstLower &MCIL) {

  NoAutoPaddingScope NoPadScope(*OutStreamer);

  const Function &F = MF->getFunction();
  if (F.hasFnAttribute("patchable-function-entry")) {
    unsigned Num = F.getFnAttributeAsParsedInteger("patchable-function-entry");
    emitX86Nops(*OutStreamer, Num, Subtarget);
    return;
  }
  // We want to emit the following pattern:
  //
  //   .p2align 1, ...
  // .Lxray_sled_N:
  //   jmp .tmpN
  //   # 9 bytes worth of noops
  //
  // We need the 9 bytes because at runtime, we'd be patching over the full 11
  // bytes with the following pattern:
  //
  //   mov %r10, <function id, 32-bit>   // 6 bytes
  //   call <relative offset, 32-bits>   // 5 bytes
  //
  auto CurSled = OutContext.createTempSymbol("xray_sled_", true);
  OutStreamer->emitCodeAlignment(Align(2), getSubtargetInfo());
  OutStreamer->emitLabel(CurSled);

  // Use a two-byte `jmp`. This version of JMP takes an 8-bit relative offset as
  // an operand (computed as an offset from the jmp instruction).
  // FIXME: Find another less hacky way do force the relative jump.
  OutStreamer->emitBytes("\xeb\x09");
  emitX86Nops(*OutStreamer, 9, Subtarget);
  recordSled(CurSled, MI, SledKind::FUNCTION_ENTER, 2);
}

void X86AsmPrinter::LowerPATCHABLE_RET(const MachineInstr &MI,
                                       X86MCInstLower &MCIL) {
  NoAutoPaddingScope NoPadScope(*OutStreamer);

  // Since PATCHABLE_RET takes the opcode of the return statement as an
  // argument, we use that to emit the correct form of the RET that we want.
  // i.e. when we see this:
  //
  //   PATCHABLE_RET X86::RET ...
  //
  // We should emit the RET followed by sleds.
  //
  //   .p2align 1, ...
  // .Lxray_sled_N:
  //   ret  # or equivalent instruction
  //   # 10 bytes worth of noops
  //
  // This just makes sure that the alignment for the next instruction is 2.
  auto CurSled = OutContext.createTempSymbol("xray_sled_", true);
  OutStreamer->emitCodeAlignment(Align(2), getSubtargetInfo());
  OutStreamer->emitLabel(CurSled);
  unsigned OpCode = MI.getOperand(0).getImm();
  MCInst Ret;
  Ret.setOpcode(OpCode);
  for (auto &MO : drop_begin(MI.operands()))
    if (auto Op = MCIL.LowerMachineOperand(&MI, MO); Op.isValid())
      Ret.addOperand(Op);
  OutStreamer->emitInstruction(Ret, getSubtargetInfo());
  emitX86Nops(*OutStreamer, 10, Subtarget);
  recordSled(CurSled, MI, SledKind::FUNCTION_EXIT, 2);
}

void X86AsmPrinter::LowerPATCHABLE_TAIL_CALL(const MachineInstr &MI,
                                             X86MCInstLower &MCIL) {
  MCInst TC;
  TC.setOpcode(convertTailJumpOpcode(MI.getOperand(0).getImm()));
  // Drop the tail jump opcode.
  auto TCOperands = drop_begin(MI.operands());
  bool IsConditional = TC.getOpcode() == X86::JCC_1;
  MCSymbol *FallthroughLabel;
  if (IsConditional) {
    // Rewrite:
    //   je target
    //
    // To:
    //   jne .fallthrough
    //   .p2align 1, ...
    // .Lxray_sled_N:
    //   SLED_CODE
    //   jmp target
    // .fallthrough:
    FallthroughLabel = OutContext.createTempSymbol();
    EmitToStreamer(
        *OutStreamer,
        MCInstBuilder(X86::JCC_1)
            .addExpr(MCSymbolRefExpr::create(FallthroughLabel, OutContext))
            .addImm(X86::GetOppositeBranchCondition(
                static_cast<X86::CondCode>(MI.getOperand(2).getImm()))));
    TC.setOpcode(X86::JMP_1);
    // Drop the condition code.
    TCOperands = drop_end(TCOperands);
  }

  NoAutoPaddingScope NoPadScope(*OutStreamer);

  // Like PATCHABLE_RET, we have the actual instruction in the operands to this
  // instruction so we lower that particular instruction and its operands.
  // Unlike PATCHABLE_RET though, we put the sled before the JMP, much like how
  // we do it for PATCHABLE_FUNCTION_ENTER. The sled should be very similar to
  // the PATCHABLE_FUNCTION_ENTER case, followed by the lowering of the actual
  // tail call much like how we have it in PATCHABLE_RET.
  auto CurSled = OutContext.createTempSymbol("xray_sled_", true);
  OutStreamer->emitCodeAlignment(Align(2), getSubtargetInfo());
  OutStreamer->emitLabel(CurSled);
  auto Target = OutContext.createTempSymbol();

  // Use a two-byte `jmp`. This version of JMP takes an 8-bit relative offset as
  // an operand (computed as an offset from the jmp instruction).
  // FIXME: Find another less hacky way do force the relative jump.
  OutStreamer->emitBytes("\xeb\x09");
  emitX86Nops(*OutStreamer, 9, Subtarget);
  OutStreamer->emitLabel(Target);
  recordSled(CurSled, MI, SledKind::TAIL_CALL, 2);

  // Before emitting the instruction, add a comment to indicate that this is
  // indeed a tail call.
  OutStreamer->AddComment("TAILCALL");
  for (auto &MO : TCOperands)
    if (auto Op = MCIL.LowerMachineOperand(&MI, MO); Op.isValid())
      TC.addOperand(Op);
  OutStreamer->emitInstruction(TC, getSubtargetInfo());

  if (IsConditional)
    OutStreamer->emitLabel(FallthroughLabel);
}

static unsigned getSrcIdx(const MachineInstr* MI, unsigned SrcIdx) {
  if (X86II::isKMasked(MI->getDesc().TSFlags)) {
    // Skip mask operand.
    ++SrcIdx;
    if (X86II::isKMergeMasked(MI->getDesc().TSFlags)) {
      // Skip passthru operand.
      ++SrcIdx;
    }
  }
  return SrcIdx;
}

static void printDstRegisterName(raw_ostream &CS, const MachineInstr *MI,
                                 unsigned SrcOpIdx) {
  const MachineOperand &DstOp = MI->getOperand(0);
  CS << X86ATTInstPrinter::getRegisterName(DstOp.getReg());

  // Handle AVX512 MASK/MASXZ write mask comments.
  // MASK: zmmX {%kY}
  // MASKZ: zmmX {%kY} {z}
  if (X86II::isKMasked(MI->getDesc().TSFlags)) {
    const MachineOperand &WriteMaskOp = MI->getOperand(SrcOpIdx - 1);
    StringRef Mask = X86ATTInstPrinter::getRegisterName(WriteMaskOp.getReg());
    CS << " {%" << Mask << "}";
    if (!X86II::isKMergeMasked(MI->getDesc().TSFlags)) {
      CS << " {z}";
    }
  }
}

static void printShuffleMask(raw_ostream &CS, StringRef Src1Name,
                             StringRef Src2Name, ArrayRef<int> Mask) {
  // One source operand, fix the mask to print all elements in one span.
  SmallVector<int, 8> ShuffleMask(Mask);
  if (Src1Name == Src2Name)
    for (int i = 0, e = ShuffleMask.size(); i != e; ++i)
      if (ShuffleMask[i] >= e)
        ShuffleMask[i] -= e;

  for (int i = 0, e = ShuffleMask.size(); i != e; ++i) {
    if (i != 0)
      CS << ",";
    if (ShuffleMask[i] == SM_SentinelZero) {
      CS << "zero";
      continue;
    }

    // Otherwise, it must come from src1 or src2.  Print the span of elements
    // that comes from this src.
    bool isSrc1 = ShuffleMask[i] < (int)e;
    CS << (isSrc1 ? Src1Name : Src2Name) << '[';

    bool IsFirst = true;
    while (i != e && ShuffleMask[i] != SM_SentinelZero &&
           (ShuffleMask[i] < (int)e) == isSrc1) {
      if (!IsFirst)
        CS << ',';
      else
        IsFirst = false;
      if (ShuffleMask[i] == SM_SentinelUndef)
        CS << "u";
      else
        CS << ShuffleMask[i] % (int)e;
      ++i;
    }
    CS << ']';
    --i; // For loop increments element #.
  }
}

static std::string getShuffleComment(const MachineInstr *MI, unsigned SrcOp1Idx,
                                     unsigned SrcOp2Idx, ArrayRef<int> Mask) {
  std::string Comment;

  const MachineOperand &SrcOp1 = MI->getOperand(SrcOp1Idx);
  const MachineOperand &SrcOp2 = MI->getOperand(SrcOp2Idx);
  StringRef Src1Name = SrcOp1.isReg()
                           ? X86ATTInstPrinter::getRegisterName(SrcOp1.getReg())
                           : "mem";
  StringRef Src2Name = SrcOp2.isReg()
                           ? X86ATTInstPrinter::getRegisterName(SrcOp2.getReg())
                           : "mem";

  raw_string_ostream CS(Comment);
  printDstRegisterName(CS, MI, SrcOp1Idx);
  CS << " = ";
  printShuffleMask(CS, Src1Name, Src2Name, Mask);

  return Comment;
}

static void printConstant(const APInt &Val, raw_ostream &CS,
                          bool PrintZero = false) {
  if (Val.getBitWidth() <= 64) {
    CS << (PrintZero ? 0ULL : Val.getZExtValue());
  } else {
    // print multi-word constant as (w0,w1)
    CS << "(";
    for (int i = 0, N = Val.getNumWords(); i < N; ++i) {
      if (i > 0)
        CS << ",";
      CS << (PrintZero ? 0ULL : Val.getRawData()[i]);
    }
    CS << ")";
  }
}

static void printConstant(const APFloat &Flt, raw_ostream &CS,
                          bool PrintZero = false) {
  SmallString<32> Str;
  // Force scientific notation to distinguish from integers.
  if (PrintZero)
    APFloat::getZero(Flt.getSemantics()).toString(Str, 0, 0);
  else
    Flt.toString(Str, 0, 0);
  CS << Str;
}

static void printConstant(const Constant *COp, unsigned BitWidth,
                          raw_ostream &CS, bool PrintZero = false) {
  if (isa<UndefValue>(COp)) {
    CS << "u";
  } else if (auto *CI = dyn_cast<ConstantInt>(COp)) {
    if (auto VTy = dyn_cast<FixedVectorType>(CI->getType())) {
      for (unsigned I = 0, E = VTy->getNumElements(); I != E; ++I) {
        if (I != 0)
          CS << ',';
        printConstant(CI->getValue(), CS, PrintZero);
      }
    } else
      printConstant(CI->getValue(), CS, PrintZero);
  } else if (auto *CF = dyn_cast<ConstantFP>(COp)) {
    if (auto VTy = dyn_cast<FixedVectorType>(CF->getType())) {
      unsigned EltBits = VTy->getScalarSizeInBits();
      unsigned E = std::min(BitWidth / EltBits, VTy->getNumElements());
      if ((BitWidth % EltBits) == 0) {
        for (unsigned I = 0; I != E; ++I) {
          if (I != 0)
            CS << ",";
          printConstant(CF->getValueAPF(), CS, PrintZero);
        }
      } else {
        CS << "?";
      }
    } else
      printConstant(CF->getValueAPF(), CS, PrintZero);
  } else if (auto *CDS = dyn_cast<ConstantDataSequential>(COp)) {
    Type *EltTy = CDS->getElementType();
    bool IsInteger = EltTy->isIntegerTy();
    bool IsFP = EltTy->isHalfTy() || EltTy->isFloatTy() || EltTy->isDoubleTy();
    unsigned EltBits = EltTy->getPrimitiveSizeInBits();
    unsigned E = std::min(BitWidth / EltBits, (unsigned)CDS->getNumElements());
    if ((BitWidth % EltBits) == 0) {
      for (unsigned I = 0; I != E; ++I) {
        if (I != 0)
          CS << ",";
        if (IsInteger)
          printConstant(CDS->getElementAsAPInt(I), CS, PrintZero);
        else if (IsFP)
          printConstant(CDS->getElementAsAPFloat(I), CS, PrintZero);
        else
          CS << "?";
      }
    } else {
      CS << "?";
    }
  } else if (auto *CV = dyn_cast<ConstantVector>(COp)) {
    unsigned EltBits = CV->getType()->getScalarSizeInBits();
    unsigned E = std::min(BitWidth / EltBits, CV->getNumOperands());
    if ((BitWidth % EltBits) == 0) {
      for (unsigned I = 0; I != E; ++I) {
        if (I != 0)
          CS << ",";
        printConstant(CV->getOperand(I), EltBits, CS, PrintZero);
      }
    } else {
      CS << "?";
    }
  } else {
    CS << "?";
  }
}

static void printZeroUpperMove(const MachineInstr *MI, MCStreamer &OutStreamer,
                               int SclWidth, int VecWidth,
                               const char *ShuffleComment) {
  unsigned SrcIdx = getSrcIdx(MI, 1);

  std::string Comment;
  raw_string_ostream CS(Comment);
  printDstRegisterName(CS, MI, SrcIdx);
  CS << " = ";

  if (auto *C = X86::getConstantFromPool(*MI, SrcIdx)) {
    CS << "[";
    printConstant(C, SclWidth, CS);
    for (int I = 1, E = VecWidth / SclWidth; I < E; ++I) {
      CS << ",";
      printConstant(C, SclWidth, CS, true);
    }
    CS << "]";
    OutStreamer.AddComment(CS.str());
    return; // early-out
  }

  // We didn't find a constant load, fallback to a shuffle mask decode.
  CS << ShuffleComment;
  OutStreamer.AddComment(CS.str());
}

static void printBroadcast(const MachineInstr *MI, MCStreamer &OutStreamer,
                           int Repeats, int BitWidth) {
  unsigned SrcIdx = getSrcIdx(MI, 1);
  if (auto *C = X86::getConstantFromPool(*MI, SrcIdx)) {
    std::string Comment;
    raw_string_ostream CS(Comment);
    printDstRegisterName(CS, MI, SrcIdx);
    CS << " = [";
    for (int l = 0; l != Repeats; ++l) {
      if (l != 0)
        CS << ",";
      printConstant(C, BitWidth, CS);
    }
    CS << "]";
    OutStreamer.AddComment(CS.str());
  }
}

static void addConstantComment(const MachineInstr *MI, MCStreamer &OutStreamer,
                               unsigned OpNo, int BitWidth, int Repeats = 1) {
  if (auto *C = X86::getConstantFromPool(*MI, OpNo)) {
    std::string Comment;
    raw_string_ostream CS(Comment);
    CS << "[";
    for (int I = 0; I != Repeats; ++I) {
      if (I != 0)
        CS << ",";
      printConstant(C, BitWidth, CS);
    }
    CS << "]";
    OutStreamer.AddComment(CS.str());
  }
}

static bool printExtend(const MachineInstr *MI, MCStreamer &OutStreamer,
                        int SrcEltBits, int DstEltBits, bool IsSext) {
  unsigned SrcIdx = getSrcIdx(MI, 1);
  auto *C = X86::getConstantFromPool(*MI, SrcIdx);
  if (C && C->getType()->getScalarSizeInBits() == unsigned(SrcEltBits)) {
    if (auto *CDS = dyn_cast<ConstantDataSequential>(C)) {
      int NumElts = CDS->getNumElements();
      std::string Comment;
      raw_string_ostream CS(Comment);
      printDstRegisterName(CS, MI, SrcIdx);
      CS << " = [";
      for (int i = 0; i != NumElts; ++i) {
        if (i != 0)
          CS << ",";
        if (CDS->getElementType()->isIntegerTy()) {
          APInt Elt = CDS->getElementAsAPInt(i);
          Elt = IsSext ? Elt.sext(DstEltBits) : Elt.zext(DstEltBits);
          printConstant(Elt, CS);
        } else
          CS << "?";
      }
      CS << "]";
      OutStreamer.AddComment(CS.str());
      return true;
    }
  }

  return false;
}
static void printSignExtend(const MachineInstr *MI, MCStreamer &OutStreamer,
                            int SrcEltBits, int DstEltBits) {
  printExtend(MI, OutStreamer, SrcEltBits, DstEltBits, true);
}
static void printZeroExtend(const MachineInstr *MI, MCStreamer &OutStreamer,
                            int SrcEltBits, int DstEltBits) {
  if (printExtend(MI, OutStreamer, SrcEltBits, DstEltBits, false))
    return;

  // We didn't find a constant load, fallback to a shuffle mask decode.
  std::string Comment;
  raw_string_ostream CS(Comment);
  printDstRegisterName(CS, MI, getSrcIdx(MI, 1));
  CS << " = ";

  SmallVector<int> Mask;
  unsigned Width = X86::getVectorRegisterWidth(MI->getDesc().operands()[0]);
  assert((Width % DstEltBits) == 0 && (DstEltBits % SrcEltBits) == 0 &&
         "Illegal extension ratio");
  DecodeZeroExtendMask(SrcEltBits, DstEltBits, Width / DstEltBits, false, Mask);
  printShuffleMask(CS, "mem", "", Mask);

  OutStreamer.AddComment(CS.str());
}

void X86AsmPrinter::EmitSEHInstruction(const MachineInstr *MI) {
  assert(MF->hasWinCFI() && "SEH_ instruction in function without WinCFI?");
  assert(getSubtarget().isOSWindowsOrUEFI() &&
         "SEH_ instruction Windows and UEFI only");

  // Use the .cv_fpo directives if we're emitting CodeView on 32-bit x86.
  if (EmitFPOData) {
    X86TargetStreamer *XTS =
        static_cast<X86TargetStreamer *>(OutStreamer->getTargetStreamer());
    switch (MI->getOpcode()) {
    case X86::SEH_PushReg:
      XTS->emitFPOPushReg(MI->getOperand(0).getImm());
      break;
    case X86::SEH_StackAlloc:
      XTS->emitFPOStackAlloc(MI->getOperand(0).getImm());
      break;
    case X86::SEH_StackAlign:
      XTS->emitFPOStackAlign(MI->getOperand(0).getImm());
      break;
    case X86::SEH_SetFrame:
      assert(MI->getOperand(1).getImm() == 0 &&
             ".cv_fpo_setframe takes no offset");
      XTS->emitFPOSetFrame(MI->getOperand(0).getImm());
      break;
    case X86::SEH_EndPrologue:
      XTS->emitFPOEndPrologue();
      break;
    case X86::SEH_SaveReg:
    case X86::SEH_SaveXMM:
    case X86::SEH_PushFrame:
    case X86::SEH_Push2Regs:
      llvm_unreachable("SEH_ directive incompatible with FPO");
      break;
    default:
      llvm_unreachable("expected SEH_ instruction");
    }
    return;
  }

  // Otherwise, use the .seh_ directives for all other Windows platforms.
  switch (MI->getOpcode()) {
  case X86::SEH_PushReg:
    OutStreamer->emitWinCFIPushReg(MI->getOperand(0).getImm());
    break;

  case X86::SEH_Push2Regs:
    OutStreamer->emitWinCFIPush2Regs(MI->getOperand(0).getImm(),
                                     MI->getOperand(1).getImm());
    break;

  case X86::SEH_SaveReg:
    OutStreamer->emitWinCFISaveReg(MI->getOperand(0).getImm(),
                                   MI->getOperand(1).getImm());
    break;

  case X86::SEH_SaveXMM:
    OutStreamer->emitWinCFISaveXMM(MI->getOperand(0).getImm(),
                                   MI->getOperand(1).getImm());
    break;

  case X86::SEH_StackAlloc:
    OutStreamer->emitWinCFIAllocStack(MI->getOperand(0).getImm());
    break;

  case X86::SEH_SetFrame:
    OutStreamer->emitWinCFISetFrame(MI->getOperand(0).getImm(),
                                    MI->getOperand(1).getImm());
    break;

  case X86::SEH_PushFrame:
    OutStreamer->emitWinCFIPushFrame(MI->getOperand(0).getImm());
    break;

  case X86::SEH_EndPrologue:
    OutStreamer->emitWinCFIEndProlog();
    break;

  case X86::SEH_BeginEpilogue:
    OutStreamer->emitWinCFIBeginEpilogue();
    break;

  case X86::SEH_EndEpilogue:
    OutStreamer->emitWinCFIEndEpilogue();
    break;

  case X86::SEH_UnwindV2Start:
    OutStreamer->emitWinCFIUnwindV2Start();
    break;

  case X86::SEH_UnwindVersion:
    OutStreamer->emitWinCFIUnwindVersion(MI->getOperand(0).getImm());
    break;

  default:
    llvm_unreachable("expected SEH_ instruction");
  }
}

static void addConstantComments(const MachineInstr *MI,
                                MCStreamer &OutStreamer) {
  switch (MI->getOpcode()) {
  // Lower PSHUFB and VPERMILP normally but add a comment if we can find
  // a constant shuffle mask. We won't be able to do this at the MC layer
  // because the mask isn't an immediate.
  case X86::PSHUFBrm:
  case X86::VPSHUFBrm:
  case X86::VPSHUFBYrm:
  case X86::VPSHUFBZ128rm:
  case X86::VPSHUFBZ128rmk:
  case X86::VPSHUFBZ128rmkz:
  case X86::VPSHUFBZ256rm:
  case X86::VPSHUFBZ256rmk:
  case X86::VPSHUFBZ256rmkz:
  case X86::VPSHUFBZrm:
  case X86::VPSHUFBZrmk:
  case X86::VPSHUFBZrmkz: {
    unsigned SrcIdx = getSrcIdx(MI, 1);
    if (auto *C = X86::getConstantFromPool(*MI, SrcIdx + 1)) {
      unsigned Width = X86::getVectorRegisterWidth(MI->getDesc().operands()[0]);
      SmallVector<int, 64> Mask;
      DecodePSHUFBMask(C, Width, Mask);
      if (!Mask.empty())
        OutStreamer.AddComment(getShuffleComment(MI, SrcIdx, SrcIdx, Mask));
    }
    break;
  }

  case X86::VPERMILPSrm:
  case X86::VPERMILPSYrm:
  case X86::VPERMILPSZ128rm:
  case X86::VPERMILPSZ128rmk:
  case X86::VPERMILPSZ128rmkz:
  case X86::VPERMILPSZ256rm:
  case X86::VPERMILPSZ256rmk:
  case X86::VPERMILPSZ256rmkz:
  case X86::VPERMILPSZrm:
  case X86::VPERMILPSZrmk:
  case X86::VPERMILPSZrmkz: {
    unsigned SrcIdx = getSrcIdx(MI, 1);
    if (auto *C = X86::getConstantFromPool(*MI, SrcIdx + 1)) {
      unsigned Width = X86::getVectorRegisterWidth(MI->getDesc().operands()[0]);
      SmallVector<int, 16> Mask;
      DecodeVPERMILPMask(C, 32, Width, Mask);
      if (!Mask.empty())
        OutStreamer.AddComment(getShuffleComment(MI, SrcIdx, SrcIdx, Mask));
    }
    break;
  }
  case X86::VPERMILPDrm:
  case X86::VPERMILPDYrm:
  case X86::VPERMILPDZ128rm:
  case X86::VPERMILPDZ128rmk:
  case X86::VPERMILPDZ128rmkz:
  case X86::VPERMILPDZ256rm:
  case X86::VPERMILPDZ256rmk:
  case X86::VPERMILPDZ256rmkz:
  case X86::VPERMILPDZrm:
  case X86::VPERMILPDZrmk:
  case X86::VPERMILPDZrmkz: {
    unsigned SrcIdx = getSrcIdx(MI, 1);
    if (auto *C = X86::getConstantFromPool(*MI, SrcIdx + 1)) {
      unsigned Width = X86::getVectorRegisterWidth(MI->getDesc().operands()[0]);
      SmallVector<int, 16> Mask;
      DecodeVPERMILPMask(C, 64, Width, Mask);
      if (!Mask.empty())
        OutStreamer.AddComment(getShuffleComment(MI, SrcIdx, SrcIdx, Mask));
    }
    break;
  }

  case X86::VPERMIL2PDrm:
  case X86::VPERMIL2PSrm:
  case X86::VPERMIL2PDYrm:
  case X86::VPERMIL2PSYrm: {
    assert(MI->getNumOperands() >= (3 + X86::AddrNumOperands + 1) &&
           "Unexpected number of operands!");

    const MachineOperand &CtrlOp = MI->getOperand(MI->getNumOperands() - 1);
    if (!CtrlOp.isImm())
      break;

    unsigned ElSize;
    switch (MI->getOpcode()) {
    default: llvm_unreachable("Invalid opcode");
    case X86::VPERMIL2PSrm: case X86::VPERMIL2PSYrm: ElSize = 32; break;
    case X86::VPERMIL2PDrm: case X86::VPERMIL2PDYrm: ElSize = 64; break;
    }

    if (auto *C = X86::getConstantFromPool(*MI, 3)) {
      unsigned Width = X86::getVectorRegisterWidth(MI->getDesc().operands()[0]);
      SmallVector<int, 16> Mask;
      DecodeVPERMIL2PMask(C, (unsigned)CtrlOp.getImm(), ElSize, Width, Mask);
      if (!Mask.empty())
        OutStreamer.AddComment(getShuffleComment(MI, 1, 2, Mask));
    }
    break;
  }

  case X86::VPPERMrrm: {
    if (auto *C = X86::getConstantFromPool(*MI, 3)) {
      unsigned Width = X86::getVectorRegisterWidth(MI->getDesc().operands()[0]);
      SmallVector<int, 16> Mask;
      DecodeVPPERMMask(C, Width, Mask);
      if (!Mask.empty())
        OutStreamer.AddComment(getShuffleComment(MI, 1, 2, Mask));
    }
    break;
  }

  case X86::MMX_MOVQ64rm: {
    if (auto *C = X86::getConstantFromPool(*MI, 1)) {
      std::string Comment;
      raw_string_ostream CS(Comment);
      const MachineOperand &DstOp = MI->getOperand(0);
      CS << X86ATTInstPrinter::getRegisterName(DstOp.getReg()) << " = ";
      if (auto *CF = dyn_cast<ConstantFP>(C)) {
        CS << "0x" << toString(CF->getValueAPF().bitcastToAPInt(), 16, false);
        OutStreamer.AddComment(CS.str());
      }
    }
    break;
  }

  case X86::GF2P8AFFINEQBrmi:
  case X86::VGF2P8AFFINEQBrmi:
  case X86::VGF2P8AFFINEQBYrmi:
  case X86::VGF2P8AFFINEQBZrmi:
  case X86::VGF2P8AFFINEQBZ128rmi:
  case X86::VGF2P8AFFINEQBZ256rmi: {
    // TODO: Add predicate handling with test coverage.
    unsigned SrcIdx = getSrcIdx(MI, 1);
    unsigned Width = X86::getVectorRegisterWidth(MI->getDesc().operands()[0]);
    addConstantComment(MI, OutStreamer, SrcIdx + 1, Width);
    break;
  }

  case X86::VGF2P8AFFINEQBZ128rmbi:
  case X86::VGF2P8AFFINEQBZ256rmbi:
  case X86::VGF2P8AFFINEQBZrmbi: {
    unsigned SrcIdx = getSrcIdx(MI, 1);
    unsigned Width = X86::getVectorRegisterWidth(MI->getDesc().operands()[0]);
    addConstantComment(MI, OutStreamer, SrcIdx + 1, 64, Width / 64);
    break;
  }

#define INSTR_CASE(Prefix, Instr, Suffix, Postfix)                             \
  case X86::Prefix##Instr##Suffix##rm##Postfix:

#define CASE_AVX512_ARITH_RM(Instr)                                            \
  INSTR_CASE(V, Instr, Z128, )                                                 \
  INSTR_CASE(V, Instr, Z128, k)                                                \
  INSTR_CASE(V, Instr, Z128, kz)                                               \
  INSTR_CASE(V, Instr, Z256, )                                                 \
  INSTR_CASE(V, Instr, Z256, k)                                                \
  INSTR_CASE(V, Instr, Z256, kz)                                               \
  INSTR_CASE(V, Instr, Z, )                                                    \
  INSTR_CASE(V, Instr, Z, k)                                                   \
  INSTR_CASE(V, Instr, Z, kz)

#define CASE_ARITH_RM(Instr)                                                   \
  INSTR_CASE(, Instr, , )   /* SSE */                                          \
  INSTR_CASE(V, Instr, , )  /* AVX-128 */                                      \
  INSTR_CASE(V, Instr, Y, ) /* AVX-256 */                                      \
  INSTR_CASE(V, Instr, Z128, )                                                 \
  INSTR_CASE(V, Instr, Z128, k)                                                \
  INSTR_CASE(V, Instr, Z128, kz)                                               \
  INSTR_CASE(V, Instr, Z256, )                                                 \
  INSTR_CASE(V, Instr, Z256, k)                                                \
  INSTR_CASE(V, Instr, Z256, kz)                                               \
  INSTR_CASE(V, Instr, Z, )                                                    \
  INSTR_CASE(V, Instr, Z, k)                                                   \
  INSTR_CASE(V, Instr, Z, kz)

    // TODO: Add additional instructions when useful.
    CASE_ARITH_RM(PADDB)
    CASE_ARITH_RM(PADDW)
    CASE_ARITH_RM(PADDD)
    CASE_ARITH_RM(PADDQ)
    CASE_ARITH_RM(PMADDUBSW)
    CASE_ARITH_RM(PMADDWD)
    CASE_ARITH_RM(PMULDQ)
    CASE_ARITH_RM(PMULUDQ)
    CASE_ARITH_RM(PMULLD)
    CASE_AVX512_ARITH_RM(PMULLQ)
    CASE_ARITH_RM(PMULLW)
    CASE_ARITH_RM(PMULHW)
    CASE_ARITH_RM(PMULHUW)
    CASE_ARITH_RM(PMULHRSW) {
      unsigned SrcIdx = getSrcIdx(MI, 1);
      unsigned VectorWidth =
          X86::getVectorRegisterWidth(MI->getDesc().operands()[0]);
      addConstantComment(MI, OutStreamer, SrcIdx + 1, VectorWidth);
      break;
    }

#define MASK_AVX512_CASE(Instr)                                                \
  case Instr:                                                                  \
  case Instr##k:                                                               \
  case Instr##kz:

  case X86::MOVSDrm:
  case X86::VMOVSDrm:
  MASK_AVX512_CASE(X86::VMOVSDZrm)
  case X86::MOVSDrm_alt:
  case X86::VMOVSDrm_alt:
  case X86::VMOVSDZrm_alt:
  case X86::MOVQI2PQIrm:
  case X86::VMOVQI2PQIrm:
  case X86::VMOVQI2PQIZrm:
    printZeroUpperMove(MI, OutStreamer, 64, 128, "mem[0],zero");
    break;

  MASK_AVX512_CASE(X86::VMOVSHZrm)
  case X86::VMOVSHZrm_alt:
    printZeroUpperMove(MI, OutStreamer, 16, 128,
                       "mem[0],zero,zero,zero,zero,zero,zero,zero");
    break;

  case X86::MOVSSrm:
  case X86::VMOVSSrm:
  MASK_AVX512_CASE(X86::VMOVSSZrm)
  case X86::MOVSSrm_alt:
  case X86::VMOVSSrm_alt:
  case X86::VMOVSSZrm_alt:
  case X86::MOVDI2PDIrm:
  case X86::VMOVDI2PDIrm:
  case X86::VMOVDI2PDIZrm:
    printZeroUpperMove(MI, OutStreamer, 32, 128, "mem[0],zero,zero,zero");
    break;

#define MOV_CASE(Prefix, Suffix)                                               \
  case X86::Prefix##MOVAPD##Suffix##rm:                                        \
  case X86::Prefix##MOVAPS##Suffix##rm:                                        \
  case X86::Prefix##MOVUPD##Suffix##rm:                                        \
  case X86::Prefix##MOVUPS##Suffix##rm:                                        \
  case X86::Prefix##MOVDQA##Suffix##rm:                                        \
  case X86::Prefix##MOVDQU##Suffix##rm:

#define MOV_AVX512_CASE(Suffix, Postfix)                                       \
  case X86::VMOVDQA64##Suffix##rm##Postfix:                                    \
  case X86::VMOVDQA32##Suffix##rm##Postfix:                                    \
  case X86::VMOVDQU64##Suffix##rm##Postfix:                                    \
  case X86::VMOVDQU32##Suffix##rm##Postfix:                                    \
  case X86::VMOVDQU16##Suffix##rm##Postfix:                                    \
  case X86::VMOVDQU8##Suffix##rm##Postfix:                                     \
  case X86::VMOVAPS##Suffix##rm##Postfix:                                      \
  case X86::VMOVAPD##Suffix##rm##Postfix:                                      \
  case X86::VMOVUPS##Suffix##rm##Postfix:                                      \
  case X86::VMOVUPD##Suffix##rm##Postfix:

#define CASE_128_MOV_RM()                                                      \
  MOV_CASE(, )   /* SSE */                                                     \
  MOV_CASE(V, )  /* AVX-128 */                                                 \
  MOV_AVX512_CASE(Z128, )                                                      \
  MOV_AVX512_CASE(Z128, k)                                                     \
  MOV_AVX512_CASE(Z128, kz)

#define CASE_256_MOV_RM()                                                      \
  MOV_CASE(V, Y) /* AVX-256 */                                                 \
  MOV_AVX512_CASE(Z256, )                                                      \
  MOV_AVX512_CASE(Z256, k)                                                     \
  MOV_AVX512_CASE(Z256, kz)                                                    \

#define CASE_512_MOV_RM()                                                      \
  MOV_AVX512_CASE(Z, )                                                         \
  MOV_AVX512_CASE(Z, k)                                                        \
  MOV_AVX512_CASE(Z, kz)                                                       \

    // For loads from a constant pool to a vector register, print the constant
    // loaded.
    CASE_128_MOV_RM()
    printBroadcast(MI, OutStreamer, 1, 128);
    break;
    CASE_256_MOV_RM()
    printBroadcast(MI, OutStreamer, 1, 256);
    break;
    CASE_512_MOV_RM()
    printBroadcast(MI, OutStreamer, 1, 512);
    break;
  case X86::VBROADCASTF128rm:
  case X86::VBROADCASTI128rm:
  MASK_AVX512_CASE(X86::VBROADCASTF32X4Z256rm)
  MASK_AVX512_CASE(X86::VBROADCASTF64X2Z256rm)
  MASK_AVX512_CASE(X86::VBROADCASTI32X4Z256rm)
  MASK_AVX512_CASE(X86::VBROADCASTI64X2Z256rm)
    printBroadcast(MI, OutStreamer, 2, 128);
    break;
  MASK_AVX512_CASE(X86::VBROADCASTF32X4Zrm)
  MASK_AVX512_CASE(X86::VBROADCASTF64X2Zrm)
  MASK_AVX512_CASE(X86::VBROADCASTI32X4Zrm)
  MASK_AVX512_CASE(X86::VBROADCASTI64X2Zrm)
    printBroadcast(MI, OutStreamer, 4, 128);
    break;
  MASK_AVX512_CASE(X86::VBROADCASTF32X8Zrm)
  MASK_AVX512_CASE(X86::VBROADCASTF64X4Zrm)
  MASK_AVX512_CASE(X86::VBROADCASTI32X8Zrm)
  MASK_AVX512_CASE(X86::VBROADCASTI64X4Zrm)
    printBroadcast(MI, OutStreamer, 2, 256);
    break;

  // For broadcast loads from a constant pool to a vector register, repeatedly
  // print the constant loaded.
  case X86::MOVDDUPrm:
  case X86::VMOVDDUPrm:
  MASK_AVX512_CASE(X86::VMOVDDUPZ128rm)
  case X86::VPBROADCASTQrm:
  MASK_AVX512_CASE(X86::VPBROADCASTQZ128rm)
    printBroadcast(MI, OutStreamer, 2, 64);
    break;
  case X86::VBROADCASTSDYrm:
  MASK_AVX512_CASE(X86::VBROADCASTSDZ256rm)
  case X86::VPBROADCASTQYrm:
  MASK_AVX512_CASE(X86::VPBROADCASTQZ256rm)
    printBroadcast(MI, OutStreamer, 4, 64);
    break;
  MASK_AVX512_CASE(X86::VBROADCASTSDZrm)
  MASK_AVX512_CASE(X86::VPBROADCASTQZrm)
    printBroadcast(MI, OutStreamer, 8, 64);
    break;
  case X86::VBROADCASTSSrm:
  MASK_AVX512_CASE(X86::VBROADCASTSSZ128rm)
  case X86::VPBROADCASTDrm:
  MASK_AVX512_CASE(X86::VPBROADCASTDZ128rm)
    printBroadcast(MI, OutStreamer, 4, 32);
    break;
  case X86::VBROADCASTSSYrm:
    MASK_AVX512_CASE(X86::VBROADCASTSSZ256rm)
  case X86::VPBROADCASTDYrm:
  MASK_AVX512_CASE(X86::VPBROADCASTDZ256rm)
    printBroadcast(MI, OutStreamer, 8, 32);
    break;
  MASK_AVX512_CASE(X86::VBROADCASTSSZrm)
  MASK_AVX512_CASE(X86::VPBROADCASTDZrm)
    printBroadcast(MI, OutStreamer, 16, 32);
    break;
  case X86::VPBROADCASTWrm:
  MASK_AVX512_CASE(X86::VPBROADCASTWZ128rm)
    printBroadcast(MI, OutStreamer, 8, 16);
    break;
  case X86::VPBROADCASTWYrm:
  MASK_AVX512_CASE(X86::VPBROADCASTWZ256rm)
    printBroadcast(MI, OutStreamer, 16, 16);
    break;
  MASK_AVX512_CASE(X86::VPBROADCASTWZrm)
    printBroadcast(MI, OutStreamer, 32, 16);
    break;
  case X86::VPBROADCASTBrm:
  MASK_AVX512_CASE(X86::VPBROADCASTBZ128rm)
    printBroadcast(MI, OutStreamer, 16, 8);
    break;
  case X86::VPBROADCASTBYrm:
  MASK_AVX512_CASE(X86::VPBROADCASTBZ256rm)
    printBroadcast(MI, OutStreamer, 32, 8);
    break;
  MASK_AVX512_CASE(X86::VPBROADCASTBZrm)
    printBroadcast(MI, OutStreamer, 64, 8);
    break;

#define MOVX_CASE(Prefix, Ext, Type, Suffix, Postfix)                          \
  case X86::Prefix##PMOV##Ext##Type##Suffix##rm##Postfix:

#define CASE_MOVX_RM(Ext, Type)                                                \
  MOVX_CASE(, Ext, Type, , )                                                   \
  MOVX_CASE(V, Ext, Type, , )                                                  \
  MOVX_CASE(V, Ext, Type, Y, )                                                 \
  MOVX_CASE(V, Ext, Type, Z128, )                                              \
  MOVX_CASE(V, Ext, Type, Z128, k )                                            \
  MOVX_CASE(V, Ext, Type, Z128, kz )                                           \
  MOVX_CASE(V, Ext, Type, Z256, )                                              \
  MOVX_CASE(V, Ext, Type, Z256, k )                                            \
  MOVX_CASE(V, Ext, Type, Z256, kz )                                           \
  MOVX_CASE(V, Ext, Type, Z, )                                                 \
  MOVX_CASE(V, Ext, Type, Z, k )                                               \
  MOVX_CASE(V, Ext, Type, Z, kz )

    CASE_MOVX_RM(SX, BD)
    printSignExtend(MI, OutStreamer, 8, 32);
    break;
    CASE_MOVX_RM(SX, BQ)
    printSignExtend(MI, OutStreamer, 8, 64);
    break;
    CASE_MOVX_RM(SX, BW)
    printSignExtend(MI, OutStreamer, 8, 16);
    break;
    CASE_MOVX_RM(SX, DQ)
    printSignExtend(MI, OutStreamer, 32, 64);
    break;
    CASE_MOVX_RM(SX, WD)
    printSignExtend(MI, OutStreamer, 16, 32);
    break;
    CASE_MOVX_RM(SX, WQ)
    printSignExtend(MI, OutStreamer, 16, 64);
    break;

    CASE_MOVX_RM(ZX, BD)
    printZeroExtend(MI, OutStreamer, 8, 32);
    break;
    CASE_MOVX_RM(ZX, BQ)
    printZeroExtend(MI, OutStreamer, 8, 64);
    break;
    CASE_MOVX_RM(ZX, BW)
    printZeroExtend(MI, OutStreamer, 8, 16);
    break;
    CASE_MOVX_RM(ZX, DQ)
    printZeroExtend(MI, OutStreamer, 32, 64);
    break;
    CASE_MOVX_RM(ZX, WD)
    printZeroExtend(MI, OutStreamer, 16, 32);
    break;
    CASE_MOVX_RM(ZX, WQ)
    printZeroExtend(MI, OutStreamer, 16, 64);
    break;
  }
}

// Does the given operand refer to a DLLIMPORT function?
bool isImportedFunction(const MachineOperand &MO) {
  return MO.isGlobal() && (MO.getTargetFlags() == X86II::MO_DLLIMPORT);
}

// Is the given instruction a call to a CFGuard function?
bool isCallToCFGuardFunction(const MachineInstr *MI) {
  assert(MI->getOpcode() == X86::TAILJMPm64_REX ||
         MI->getOpcode() == X86::CALL64m);
  const MachineOperand &MO = MI->getOperand(3);
  return MO.isGlobal() && (MO.getTargetFlags() == X86II::MO_NO_FLAG) &&
         isCFGuardFunction(MO.getGlobal());
}

// Does the containing block for the given instruction contain any jump table
// info (indicating that the block is a dispatch for a jump table)?
bool hasJumpTableInfoInBlock(const llvm::MachineInstr *MI) {
  const MachineBasicBlock &MBB = *MI->getParent();
  for (auto I = MBB.instr_rbegin(), E = MBB.instr_rend(); I != E; ++I)
    if (I->isJumpTableDebugInfo())
      return true;

  return false;
}

void X86AsmPrinter::emitInstruction(const MachineInstr *MI) {
  // FIXME: Enable feature predicate checks once all the test pass.
  // X86_MC::verifyInstructionPredicates(MI->getOpcode(),
  //                                     Subtarget->getFeatureBits());

  X86MCInstLower MCInstLowering(*MF, *this);
  const X86RegisterInfo *RI =
      MF->getSubtarget<X86Subtarget>().getRegisterInfo();

  if (MI->getOpcode() == X86::OR64rm) {
    for (auto &Opd : MI->operands()) {
      if (Opd.isSymbol() && StringRef(Opd.getSymbolName()) ==
                                "swift_async_extendedFramePointerFlags") {
        ShouldEmitWeakSwiftAsyncExtendedFramePointerFlags = true;
      }
    }
  }

  // Add comments for values loaded from constant pool.
  if (OutStreamer->isVerboseAsm())
    addConstantComments(MI, *OutStreamer);

  // Add a comment about EVEX compression
  if (TM.Options.MCOptions.ShowMCEncoding) {
    if (MI->getAsmPrinterFlags() & X86::AC_EVEX_2_LEGACY)
      OutStreamer->AddComment("EVEX TO LEGACY Compression ", false);
    else if (MI->getAsmPrinterFlags() & X86::AC_EVEX_2_VEX)
      OutStreamer->AddComment("EVEX TO VEX Compression ", false);
    else if (MI->getAsmPrinterFlags() & X86::AC_EVEX_2_EVEX)
      OutStreamer->AddComment("EVEX TO EVEX Compression ", false);
  }

  // We use this to suppress NOP padding for Windows EH.
  bool IsTailJump = false;

  switch (MI->getOpcode()) {
  case X86::ENTER_V86: {
    auto Emit = [&](MCInst Inst) { EmitAndCountInstruction(Inst); };
    auto Load = [&](unsigned Offset, MCRegister Dst, bool Word) {
      Emit(MCInstBuilder(Word ? X86::MOVZX32rm16 : X86::MOV32rm)
               .addReg(Dst).addReg(X86::EBP).addImm(1).addReg(0)
               .addImm(Offset).addReg(X86::DS));
    };
    auto Push = [&] { Emit(MCInstBuilder(X86::PUSH32r).addReg(X86::EAX)); };
    Emit(MCInstBuilder(X86::CLI));
    Emit(MCInstBuilder(X86::MOV32rr).addReg(X86::EBP)
             .addReg(MI->getOperand(0).getReg()));
    // Push GS, FS, DS, ES, SS, and SP before the three primary IRET words.
    for (unsigned Offset : {34u, 32u, 28u, 30u, 52u, 48u}) {
      Load(Offset, X86::EAX, true);
      Push();
    }
    Load(44, X86::EAX, false);
    // Arithmetic flags, TF, IF, DF, and caller-selected IOPL.
    Emit(MCInstBuilder(X86::AND32ri).addReg(X86::EAX).addReg(X86::EAX)
             .addImm(0x3fd5));
    Emit(MCInstBuilder(X86::OR32ri).addReg(X86::EAX).addReg(X86::EAX)
             .addImm(0x20002));
    Push();
    Load(40, X86::EAX, true);
    Push();
    Load(36, X86::EAX, true);
    Push();
    for (auto [Offset, Reg] :
         {std::pair{0u, X86::EAX}, {4u, X86::EBX}, {8u, X86::ECX},
          {12u, X86::EDX}, {16u, X86::ESI}, {20u, X86::EDI},
          {24u, X86::EBP}})
      Load(Offset, Reg, false);
    Emit(MCInstBuilder(X86::IRET32));
    return;
  }
  case X86::X86_WRITE_CR0:
  case X86::X86_WRITE_CR3:
  case X86::X86_WRITE_CR4: {
    unsigned Opcode = MI->getOpcode();
    MCRegister CR = Opcode == X86::X86_WRITE_CR0 ? X86::CR0
                    : Opcode == X86::X86_WRITE_CR3 ? X86::CR3 : X86::CR4;
    EmitAndCountInstruction(
        MCInstBuilder(X86::MOV32cr).addReg(CR).addReg(MI->getOperand(0).getReg()));
    return;
  }
  case X86::X86_INVLPG:
  case X86::X86_LGDT:
  case X86::X86_LIDT:
  case X86::X86_SGDT:
  case X86::X86_SIDT: {
    unsigned Opc;
    switch (MI->getOpcode()) {
    case X86::X86_INVLPG: Opc = X86::INVLPG; break;
    case X86::X86_LGDT: Opc = X86::LGDT32m; break;
    case X86::X86_LIDT: Opc = X86::LIDT32m; break;
    case X86::X86_SGDT: Opc = X86::SGDT32m; break;
    case X86::X86_SIDT: Opc = X86::SIDT32m; break;
    default: llvm_unreachable("unexpected system address operation");
    }
    EmitAndCountInstruction(MCInstBuilder(Opc)
                                .addReg(MI->getOperand(0).getReg())
                                .addImm(1).addReg(0).addImm(0).addReg(0));
    return;
  }
  case X86::X86_LMSW:
  case X86::X86_SMSW:
    EmitAndCountInstruction(
        MCInstBuilder(MI->getOpcode() == X86::X86_LMSW ? X86::LMSW16r
                                                       : X86::SMSW16r)
            .addReg(MI->getOperand(0).getReg()));
    return;
  case X86::X86_READ_CR2:
  case X86::X86_READ_CR3:
  case X86::X86_READ_CR0:
  case X86::X86_READ_CR4: {
    Register Dst = MI->getOperand(0).getReg();
    unsigned Opcode = MI->getOpcode();
    MCRegister ControlReg = Opcode == X86::X86_READ_CR0 ? X86::CR0
                            : Opcode == X86::X86_READ_CR2 ? X86::CR2
                            : Opcode == X86::X86_READ_CR3 ? X86::CR3 : X86::CR4;
    EmitAndCountInstruction(
        MCInstBuilder(X86::MOV32rc).addReg(Dst).addReg(ControlReg));
    return;
  }
  case X86::X86_READ_DS:
  case X86::X86_READ_ES:
  case X86::X86_READ_SS: {
    Register Dst = MI->getOperand(0).getReg();
    Register Segment = MI->getOpcode() == X86::X86_READ_DS ? X86::DS
                       : MI->getOpcode() == X86::X86_READ_ES ? X86::ES
                                                             : X86::SS;
    EmitAndCountInstruction(
        MCInstBuilder(X86::MOV16rs).addReg(Dst).addReg(Segment));
    return;
  }
  case X86::X86_STORE_ES8:
  case X86::X86_STORE_ES16:
  case X86::X86_STORE_ES32: {
    if (MI->getNumExplicitOperands() != 4)
      report_fatal_error("malformed selector-relative ES store pseudo");

    // Keep this operation as one MachineInstr through scheduling and register
    // allocation. Emitting the sequence here prevents compiler-inserted
    // instructions or spills from observing the temporary ES value.
    NoAutoPaddingScope NoPadding(*OutStreamer);
    const Register OldES = MI->getOperand(0).getReg();
    const Register Selector = MI->getOperand(1).getReg();
    const Register Offset = MI->getOperand(2).getReg();
    const Register Value = MI->getOperand(3).getReg();
    EmitAndCountInstruction(
        MCInstBuilder(X86::MOV16rs).addReg(OldES).addReg(X86::ES));
    EmitAndCountInstruction(
        MCInstBuilder(X86::MOV16sr).addReg(X86::ES).addReg(Selector));

    const unsigned StoreOpcode =
        MI->getOpcode() == X86::X86_STORE_ES8  ? X86::MOV8mr
        : MI->getOpcode() == X86::X86_STORE_ES16 ? X86::MOV16mr
                                                 : X86::MOV32mr;
    EmitAndCountInstruction(MCInstBuilder(StoreOpcode)
                                .addReg(Offset)
                                .addImm(1)
                                .addReg(0)
                                .addImm(0)
                                .addReg(X86::ES)
                                .addReg(Value));
    EmitAndCountInstruction(
        MCInstBuilder(X86::MOV16sr).addReg(X86::ES).addReg(OldES));
    return;
  }
  case X86::X86_INTCALL32: {
    NoAutoPaddingScope NoPadding(*OutStreamer);
    auto Emit = [&](const MCInst &Inst) {
      MCInst Copy = Inst;
      EmitAndCountInstruction(Copy);
    };
    X86IntCall32Emitter Emitter(Emit);
    Emitter.emit(MI->getOperand(0).getImm(),
                 MI->getOperand(1).getReg().asMCReg());
    return;
  }
  case X86::IA16_READ_EFLAGS32:
  case X86::IA16_WRITE_EFLAGS32:
  case X86::IA16_READ_CR4:
  case X86::IA16_WRITE_CR4:
  case X86::IA16_READ_DR:
  case X86::IA16_WRITE_DR:
  case X86::IA16_CPUID:
  case X86::IA16_RDTSC:
  case X86::IA16_RDMSR:
  case X86::IA16_WRMSR:
  case X86::IA16_CMPXCHG8B: {
    auto EmitSystemInstruction = [&](MCInst Inst) {
      EmitAndCountInstruction(Inst);
    };
    X86IA16FirmwareEmitter Emitter(OutContext, *OutStreamer,
                                   EmitSystemInstruction);
    unsigned Opcode = MI->getOpcode();
    unsigned Immediate =
        Opcode == X86::IA16_CMPXCHG8B || Opcode == X86::IA16_READ_DR ||
                Opcode == X86::IA16_WRITE_DR
            ? MI->getOperand(0).getImm()
            : 0;
    Emitter.emitSystemOperation(Opcode, Immediate);
    return;
  }
  case X86::IA16_FIRMWARE_AX16:
  case X86::IA16_FIRMWARE_FLAGS16:
  case X86::IA16_FIRMWARE_AXBX16:
  case X86::IA16_FIRMWARE_AX32:
  case X86::IA16_FIRMWARE_FLAGS32:
  case X86::IA16_FIRMWARE_AXBX32:
  case X86::IA16_FIRMWARE_FRAME32:
  case X86::IA16_FIRMWARE_FOREIGN_STACK:
  case X86::IA16_CHAIN_IRQ_ON_STACK:
  case X86::IA16_FIRMWARE_INTRCHAIN32_STACK:
  case X86::IA16_FIRMWARE_FARCALL32_STACK:
  case X86::IA16_FIRMWARE_FARCALL32_PM_STACK:
  case X86::IA16_REALMODE_CONTEXT_TRANSFER32:
  case X86::IA16_FIRMWARE_REGISTER_FRAME:
  case X86::IA16_FIRMWARE_REGISTER_FRAME_AX:
  case X86::IA16_FIRMWARE_REGISTER_FRAME_BX:
  case X86::IA16_FIRMWARE_REGISTER_FRAME_AXBX:
  case X86::IA16_FIRMWARE_SCALAR_INT: {
    auto EmitFirmwareInstruction = [&](MCInst Inst) {
      EmitAndCountInstruction(Inst);
    };
    X86IA16FirmwareEmitter Emitter(OutContext, *OutStreamer,
                                   EmitFirmwareInstruction);
    auto Imm = [&](unsigned I) { return MI->getOperand(I).getImm(); };
    switch (MI->getOpcode()) {
    case X86::IA16_FIRMWARE_AX16:
    case X86::IA16_FIRMWARE_FLAGS16:
    case X86::IA16_FIRMWARE_AXBX16:
    case X86::IA16_FIRMWARE_AX32:
    case X86::IA16_FIRMWARE_FLAGS32:
    case X86::IA16_FIRMWARE_AXBX32: {
      unsigned Opcode = MI->getOpcode();
      bool Has386 = Opcode == X86::IA16_FIRMWARE_AX32 ||
                    Opcode == X86::IA16_FIRMWARE_FLAGS32 ||
                    Opcode == X86::IA16_FIRMWARE_AXBX32;
      bool ReturnsFlags = Opcode == X86::IA16_FIRMWARE_FLAGS16 ||
                          Opcode == X86::IA16_FIRMWARE_FLAGS32;
      bool ReturnsAX = Opcode != X86::IA16_FIRMWARE_AXBX16 &&
                       Opcode != X86::IA16_FIRMWARE_AXBX32;
      Emitter.emitCompactInterrupt(Imm(0), Has386, ReturnsAX, ReturnsFlags);
      break;
    }
    case X86::IA16_FIRMWARE_FRAME32:
      if (Imm(1) == 2)
        Emitter.emitFullFrame32(Imm(0));
      else
        Emitter.emitFrame32(Imm(0), Imm(1));
      break;
    case X86::IA16_FIRMWARE_FOREIGN_STACK:
      Emitter.emitForeignStack(Subtarget->hasISA386(), Imm(0));
      break;
    case X86::IA16_CHAIN_IRQ_ON_STACK:
      Emitter.emitChainIRQOnStack();
      break;
    case X86::IA16_FIRMWARE_INTRCHAIN32_STACK:
      Emitter.emitIntrChain32Stack();
      break;
    case X86::IA16_FIRMWARE_FARCALL32_STACK:
      Emitter.emitFarCall32Stack();
      break;
    case X86::IA16_FIRMWARE_FARCALL32_PM_STACK:
      Emitter.emitFarCall32OnPMStack(Imm(0));
      break;
    case X86::IA16_REALMODE_CONTEXT_TRANSFER32:
      Emitter.emitRealModeContext32(MI->getOperand(0).getReg());
      break;
    case X86::IA16_FIRMWARE_SCALAR_INT:
      Emitter.emitScalarInterrupt(Imm(0), Imm(1));
      break;
    default:
      Emitter.emitRegisterFrame(Imm(0), Imm(1), Imm(2), Subtarget->hasISA386());
      break;
    }
    return;
  }
  case X86::IA16_FAR_ENTRY32_PROLOGUE:
  case X86::IA16_FAR_ENTRY32_EPILOGUE:
  case X86::IA16_FAR_ENTRY32_TRANSPARENT_EPILOGUE: {
    NoAutoPaddingScope NoPadding(*OutStreamer);
    auto Emit = [&](const MCInst &Inst) {
      MCInst Copy = Inst;
      EmitAndCountInstruction(Copy);
    };
    auto LowerSymbol = [&](unsigned OperandIndex) {
      const MachineOperand &MO = MI->getOperand(OperandIndex);
      if (!MO.isGlobal() && !MO.isSymbol())
        report_fatal_error("malformed IA16 far entry32 symbol operand");
      return MCInstLowering.LowerSymbolOperand(
          MO, MCInstLowering.GetSymbolFromOperand(MO));
    };
    const unsigned ExpectedOperands =
        MI->getOpcode() == X86::IA16_FAR_ENTRY32_PROLOGUE ? 2 : 1;
    if (MI->getNumExplicitOperands() != ExpectedOperands)
      report_fatal_error("malformed IA16 far entry32 pseudo operands");
    X86IA16FarEntry32Emitter Emitter(
        Emit, LowerSymbol(0),
        MI->getOpcode() == X86::IA16_FAR_ENTRY32_PROLOGUE
            ? LowerSymbol(1)
            : MCOperand());
    if (MI->getOpcode() == X86::IA16_FAR_ENTRY32_PROLOGUE)
      Emitter.emitPrologue();
    else
      Emitter.emitEpilogue(
          MI->getOpcode() == X86::IA16_FAR_ENTRY32_TRANSPARENT_EPILOGUE);
    return;
  }
  case X86::IA16_FAR_JUMP_ENTRY32_PROLOGUE: {
    NoAutoPaddingScope NoPadding(*OutStreamer);
    auto Emit = [&](const MCInst &Inst) {
      MCInst Copy = Inst;
      EmitAndCountInstruction(Copy);
    };
    auto LowerOperand = [&](unsigned OperandIndex) {
      const MachineOperand &MO = MI->getOperand(OperandIndex);
      if (MO.isImm())
        return MCOperand::createImm(MO.getImm());
      if (!MO.isGlobal() && !MO.isSymbol())
        report_fatal_error("malformed IA16 far-jump entry operand");
      return MCInstLowering.LowerSymbolOperand(
          MO, MCInstLowering.GetSymbolFromOperand(MO));
    };
    if (MI->getNumExplicitOperands() != 3)
      report_fatal_error("malformed IA16 far-jump entry pseudo operands");
    X86IA16FarJumpEntry32Emitter Emitter(
        Emit, LowerOperand(0), LowerOperand(1), LowerOperand(2));
    Emitter.emit();
    return;
  }
  case X86::IA16_MODE_SWITCH: {
    // Keep the transition as one machine instruction until emission so no
    // scheduling, spill or relaxation can separate CR0 from the far jump.
    Register Ptr = MI->getOperand(0).getReg();
    bool Enter = MI->getOperand(1).getImm();
    MCSymbol *Target = OutContext.createTempSymbol();
    EmitAndCountInstruction(MCInstBuilder(X86::MOV16mi)
        .addReg(Ptr).addImm(1).addReg(0).addImm(0).addReg(X86::SS)
        .addExpr(MCSymbolRefExpr::create(Target, OutContext)));
    EmitAndCountInstruction(MCInstBuilder(X86::MOV32rc)
        .addReg(X86::EAX).addReg(X86::CR0));
    EmitAndCountInstruction(MCInstBuilder(Enter ? X86::OR32ri8 : X86::AND32ri8)
        .addReg(X86::EAX).addReg(X86::EAX).addImm(Enter ? 1 : -2));
    EmitAndCountInstruction(MCInstBuilder(X86::MOV32cr)
        .addReg(X86::CR0).addReg(X86::EAX));
    EmitAndCountInstruction(MCInstBuilder(X86::FARJMP16m)
        .addReg(Ptr).addImm(1).addReg(0).addImm(0).addReg(X86::SS));
    OutStreamer->emitLabel(Target);
    for (auto [Offset, Seg] : {std::pair{4, X86::DS}, std::pair{6, X86::ES},
                               std::pair{8, X86::SS}}) {
      EmitAndCountInstruction(MCInstBuilder(X86::MOV16rm)
          .addReg(X86::AX).addReg(Ptr).addImm(1).addReg(0).addImm(Offset)
          .addReg(X86::SS));
      EmitAndCountInstruction(MCInstBuilder(X86::MOV16sr)
          .addReg(Seg).addReg(X86::AX));
    }
    return;
  }
  case X86::MOVZX16rr8_PSEUDO: {
    const MCRegister Dst = MI->getOperand(0).getReg();
    const MCRegister Src = MI->getOperand(1).getReg();
    const MCRegister Low = getX86SubSuperRegister(Dst, 8);
    const MCRegister High = getX86SubSuperRegister(Dst, 8, true);
    // Read the source first; it can be the destination's high byte.
    if (Src != Low)
      EmitAndCountInstruction(MCInstBuilder(X86::MOV8rr).addReg(Low).addReg(Src));
    EmitAndCountInstruction(MCInstBuilder(X86::MOV8ri).addReg(High).addImm(0));
    return;
  }
  case X86::IA16_SEGMENT_MEM32: {
    static constexpr MCPhysReg Segments[] = {X86::DS, X86::ES, X86::FS,
                                            X86::GS, X86::SS};
    static constexpr unsigned Loads[] = {0, X86::MOV8rm, X86::MOV16rm, 0,
                                         X86::MOV32rm};
    static constexpr unsigned Stores[] = {0, X86::MOV8mr, X86::MOV16mr, 0,
                                          X86::MOV32mr};
    static constexpr MCPhysReg DataRegs[] = {0, X86::DL, X86::DX, 0, X86::EDX};
    unsigned Segment = MI->getOperand(1).getImm();
    unsigned Size = MI->getOperand(2).getImm();
    unsigned Store = MI->getOperand(3).getImm();
    if (Segment >= std::size(Segments) || Size >= std::size(Loads) ||
        !Loads[Size] || Store > 1)
      report_fatal_error("invalid IA16 segment memory operands");
    const Register Frame = MI->getOperand(0).getReg();
    const MCRegister Data = DataRegs[Size];
    const MCRegister Seg = Segments[Segment];
    NoAutoPaddingScope NoPadding(*OutStreamer);
    auto Reg = [&](unsigned Opcode, MCRegister Reg) {
      EmitAndCountInstruction(MCInstBuilder(Opcode).addReg(Reg));
    };
    auto Load = [&](unsigned Opcode, MCRegister Dest, MCRegister Base,
                    unsigned Offset, MCRegister Seg) {
      EmitAndCountInstruction(MCInstBuilder(Opcode)
                                  .addReg(Dest).addReg(Base).addImm(1).addReg(0)
                                  .addImm(Offset).addReg(Seg));
    };
    auto Save = [&](unsigned Opcode, MCRegister Src, MCRegister Base,
                    unsigned Offset, MCRegister Seg) {
      EmitAndCountInstruction(MCInstBuilder(Opcode)
                                  .addReg(Base).addImm(1).addReg(0)
                                  .addImm(Offset).addReg(Seg).addReg(Src));
    };

    // Save the full GPRs even when the surrounding IA16 function only models
    // word registers. Only the access based on EAX uses a 32-bit address.
    Reg(X86::PUSH32r, X86::EAX);
    Reg(X86::PUSH32r, X86::EDX);
    Load(X86::MOV32rm, X86::EAX, Frame, 0, X86::SS);
    if (Store) {
      Load(Loads[Size], Data, Frame, 4, X86::SS);
      Save(Stores[Size], Data, X86::EAX, 0, Seg);
    } else {
      Load(Loads[Size], Data, X86::EAX, 0, Seg);
      Save(Stores[Size], Data, Frame, 4, X86::SS);
    }
    Reg(X86::POP32r, X86::EDX);
    Reg(X86::POP32r, X86::EAX);
    return;
  }
  case X86::IA16_PM_MEMMOVE32: {
    const unsigned Operands = MI->getNumExplicitOperands();
    if (Operands != 1 && Operands != 7)
      report_fatal_error("malformed IA16 protected-mode memmove32 pseudo");
    NoAutoPaddingScope NoPadding(*OutStreamer);
    const Register Ptr = MI->getOperand(0).getReg();
    MCSymbol *Backward = OutContext.createTempSymbol();
    MCSymbol *Done = OutContext.createTempSymbol();

    auto Emit = [&](const MCInst &Inst) {
      MCInst Copy = Inst;
      EmitAndCountInstruction(Copy);
    };
    auto Load = [&](unsigned Opcode, Register Dst, int Offset) {
      Emit(MCInstBuilder(Opcode)
               .addReg(Dst)
               .addReg(X86::BX)
               .addImm(1)
               .addReg(0)
               .addImm(Offset)
               .addReg(X86::SS));
    };
    auto Reg = [&](unsigned Opcode, Register Dst, Register Src) {
      Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src));
    };
    auto Branch = [&](unsigned Condition, const MCSymbol *Target) {
      Emit(MCInstBuilder(X86::JCC_1)
               .addExpr(MCSymbolRefExpr::create(Target, OutContext))
               .addImm(Condition));
    };
    auto Jump = [&](const MCSymbol *Target) {
      Emit(MCInstBuilder(X86::JMP_1)
               .addExpr(MCSymbolRefExpr::create(Target, OutContext)));
    };
    auto EmitCopy = [&](bool IsBackward) {
      // All source values are staged before borrowing DS and ES. Pack the
      // original selectors into EBX until the shared restoration point.
      Reg(X86::MOV16rs, X86::BX, X86::DS);
      Emit(MCInstBuilder(X86::SHL32ri)
               .addReg(X86::EBX).addReg(X86::EBX).addImm(16));
      Reg(X86::MOV16rs, X86::BX, X86::ES);
      Reg(X86::MOV16sr, X86::DS, X86::DX);
      Reg(X86::MOV16sr, X86::ES, X86::AX);

      if (IsBackward) {
        // A zero count must not underflow the end pointers. Copy the tail
        // bytes first, then align to the first byte of each descending dword.
        Emit(MCInstBuilder(X86::TEST32rr)
                 .addReg(X86::ECX).addReg(X86::ECX));
        Branch(X86::COND_E, Done);
        Reg(X86::MOV32rr, X86::EAX, X86::ECX);
        Emit(MCInstBuilder(X86::DEC32r)
                 .addReg(X86::EAX).addReg(X86::EAX));
        Emit(MCInstBuilder(X86::ADD32rr)
                 .addReg(X86::ESI).addReg(X86::ESI).addReg(X86::EAX));
        Emit(MCInstBuilder(X86::ADD32rr)
                 .addReg(X86::EDI).addReg(X86::EDI).addReg(X86::EAX));
        Emit(MCInstBuilder(X86::INC32r)
                 .addReg(X86::EAX).addReg(X86::EAX));
        Emit(MCInstBuilder(X86::AND32ri8)
                 .addReg(X86::EAX).addReg(X86::EAX).addImm(3));
        Reg(X86::MOV32rr, X86::EDX, X86::ECX);
        Emit(MCInstBuilder(X86::SHR32ri)
                 .addReg(X86::EDX).addReg(X86::EDX).addImm(2));
        Emit(MCInstBuilder(X86::STD));
        Reg(X86::MOV32rr, X86::ECX, X86::EAX);
        Emit(MCInstBuilder(X86::REP_MOVSB_32));
        Emit(MCInstBuilder(X86::TEST32rr)
                 .addReg(X86::EDX).addReg(X86::EDX));
        Branch(X86::COND_E, Done);
        Emit(MCInstBuilder(X86::SUB32ri8)
                 .addReg(X86::ESI).addReg(X86::ESI).addImm(3));
        Emit(MCInstBuilder(X86::SUB32ri8)
                 .addReg(X86::EDI).addReg(X86::EDI).addImm(3));
        Reg(X86::MOV32rr, X86::ECX, X86::EDX);
        Emit(MCInstBuilder(X86::REP_MOVSD_32));
        return;
      }

      Reg(X86::MOV32rr, X86::EAX, X86::ECX);
      Emit(MCInstBuilder(X86::AND32ri8)
               .addReg(X86::EAX).addReg(X86::EAX).addImm(3));
      Emit(MCInstBuilder(X86::SHR32ri)
               .addReg(X86::ECX).addReg(X86::ECX).addImm(2));
      Emit(MCInstBuilder(X86::CLD));
      Emit(MCInstBuilder(X86::REP_MOVSD_32));
      Reg(X86::MOV32rr, X86::ECX, X86::EAX);
      Emit(MCInstBuilder(X86::REP_MOVSB_32));
    };

    if (Operands == 1) {
      // The record is SS-relative. Copy its address to BX because the pointer
      // may otherwise be overwritten while loading the full-width offsets.
      if (Ptr != X86::BX)
        Reg(X86::MOV16rr, X86::BX, Ptr);
      Load(X86::MOV16rm, X86::AX, 0);   // destination selector
      Load(X86::MOV32rm, X86::EDI, 2);  // destination offset
      Load(X86::MOV16rm, X86::DX, 6);   // source selector
      Load(X86::MOV32rm, X86::ESI, 8);  // source offset
      Load(X86::MOV32rm, X86::ECX, 12); // byte count
      Load(X86::MOV8rm, X86::BL, 16);   // backward direction
    }
    Emit(MCInstBuilder(X86::PUSHF32));
    Emit(MCInstBuilder(X86::TEST8rr)
             .addReg(X86::BL).addReg(X86::BL));
    Branch(X86::COND_NE, Backward);
    EmitCopy(/*IsBackward=*/false);
    Jump(Done);
    OutStreamer->emitLabel(Backward);
    EmitCopy(/*IsBackward=*/true);
    OutStreamer->emitLabel(Done);
    Reg(X86::MOV16sr, X86::ES, X86::BX);
    Emit(MCInstBuilder(X86::SHR32ri)
             .addReg(X86::EBX).addReg(X86::EBX).addImm(16));
    Reg(X86::MOV16sr, X86::DS, X86::BX);
    Emit(MCInstBuilder(X86::POPF32));
    Emit(MCInstBuilder(X86::CLD));
    return;
  }
  case TargetOpcode::DBG_VALUE:
    llvm_unreachable("Should be handled target independently");

  case X86::EH_RETURN:
  case X86::EH_RETURN64: {
    // Lower these as normal, but add some comments.
    Register Reg = MI->getOperand(0).getReg();
    OutStreamer->AddComment(StringRef("eh_return, addr: %") +
                            X86ATTInstPrinter::getRegisterName(Reg));
    break;
  }
  case X86::CLEANUPRET: {
    // Lower these as normal, but add some comments.
    OutStreamer->AddComment("CLEANUPRET");
    break;
  }

  case X86::CATCHRET: {
    // Lower these as normal, but add some comments.
    OutStreamer->AddComment("CATCHRET");
    break;
  }

  case X86::ENDBR32:
  case X86::ENDBR64: {
    // CurrentPatchableFunctionEntrySym can be CurrentFnBegin only for
    // -fpatchable-function-entry=N,0. The entry MBB is guaranteed to be
    // non-empty. If MI is the initial ENDBR, place the
    // __patchable_function_entries label after ENDBR.
    if (CurrentPatchableFunctionEntrySym &&
        CurrentPatchableFunctionEntrySym == CurrentFnBegin &&
        MI == &MF->front().front()) {
      MCInst Inst;
      MCInstLowering.Lower(MI, Inst);
      EmitAndCountInstruction(Inst);
      CurrentPatchableFunctionEntrySym = createTempSymbol("patch");
      OutStreamer->emitLabel(CurrentPatchableFunctionEntrySym);
      return;
    }
    break;
  }

  case X86::CALLpcrel16:
    if (Subtarget->isIA16() &&
        MI->getOperand(0).getTargetFlags() == X86II::MO_IA16_CHECKED_CALL) {
      MCSymbol *Target = getSymbol(MI->getOperand(0).getGlobal());
      OutStreamer->emitIntValue(0xe8, 1);
      MCSymbol *Field = OutContext.createTempSymbol();
      OutStreamer->emitLabel(Field);
      OutStreamer->emitRelocDirective(*MCSymbolRefExpr::create(Field, OutContext),
                                      "R_386_IA16_PCREL16_CHECKED",
                                      MCSymbolRefExpr::create(Target, OutContext));
      OutStreamer->emitIntValue(0xfffe, 2);
      return;
    }
    break;
  case X86::TAILJMPd:
    if (Subtarget->isIA16() &&
        MI->getOperand(0).getTargetFlags() == X86II::MO_IA16_CHECKED_TAIL) {
      MCSymbol *Target = getSymbol(MI->getOperand(0).getGlobal());
      OutStreamer->emitIntValue(0xe9, 1);
      MCSymbol *Field = OutContext.createTempSymbol();
      OutStreamer->emitLabel(Field);
      const MCExpr *FieldExpr = MCSymbolRefExpr::create(Field, OutContext);
      const MCExpr *TargetExpr = MCSymbolRefExpr::create(Target, OutContext);
      OutStreamer->emitRelocDirective(*FieldExpr, "R_386_IA16_PCREL16_CHECKED",
                                      TargetExpr);
      OutStreamer->emitIntValue(0xfffe, 2);
      return;
    }
    if (EnableImportCallOptimization)
      report_fatal_error("Unexpected TAILJMP instruction was emitted when "
                         "import call optimization was enabled");
    OutStreamer->AddComment("TAILCALL");
    IsTailJump = true;
    break;
  case X86::TAILJMPd64:
    if (IndCSPrefix && MI->hasRegisterImplicitUseOperand(X86::R11))
      EmitAndCountInstruction(MCInstBuilder(X86::CS_PREFIX));

    if (EnableImportCallOptimization && isImportedFunction(MI->getOperand(0))) {
      emitLabelAndRecordForImportCallOptimization(
          IMAGE_RETPOLINE_AMD64_IMPORT_BR);
    }

    // Lower this as normal, but add a comment.
    OutStreamer->AddComment("TAILCALL");
    IsTailJump = true;
    break;

  case X86::TAILJMPr:
  case X86::TAILJMPm:
  case X86::TAILJMPd_CC:
  case X86::TAILJMPr64:
  case X86::TAILJMPm64:
  case X86::TAILJMPd64_CC:
    if (EnableImportCallOptimization)
      report_fatal_error("Unexpected TAILJMP instruction was emitted when "
                         "import call optimization was enabled");

    // Lower these as normal, but add some comments.
    OutStreamer->AddComment("TAILCALL");
    IsTailJump = true;
    break;

  case X86::TAILJMPm64_REX:
    if (EnableImportCallOptimization && isCallToCFGuardFunction(MI)) {
      emitLabelAndRecordForImportCallOptimization(
          IMAGE_RETPOLINE_AMD64_CFG_BR_REX);
    }

    OutStreamer->AddComment("TAILCALL");
    IsTailJump = true;
    break;

  case X86::TAILJMPr64_REX: {
    if (EnableImportCallOptimization) {
      assert(MI->getOperand(0).getReg() == X86::RAX &&
             "Indirect tail calls with impcall enabled must go through RAX (as "
             "enforced by TCRETURNImpCallri64)");
      emitLabelAndRecordForImportCallOptimization(
          IMAGE_RETPOLINE_AMD64_INDIR_BR);
    }

    OutStreamer->AddComment("TAILCALL");
    IsTailJump = true;
    break;
  }

  case X86::JMP64r:
    if (EnableImportCallOptimization && hasJumpTableInfoInBlock(MI)) {
      uint16_t EncodedReg =
          this->getSubtarget().getRegisterInfo()->getEncodingValue(
              MI->getOperand(0).getReg().asMCReg());
      emitLabelAndRecordForImportCallOptimization(
          (ImportCallKind)(IMAGE_RETPOLINE_AMD64_SWITCHTABLE_FIRST +
                           EncodedReg));
    }
    break;

  case X86::JMP16r:
  case X86::JMP16m:
  case X86::JMP32r:
  case X86::JMP32m:
  case X86::JMP64m:
    if (EnableImportCallOptimization && hasJumpTableInfoInBlock(MI))
      report_fatal_error(
          "Unexpected JMP instruction was emitted for a jump-table when import "
          "call optimization was enabled");
    break;

  case X86::TLS_addr32:
  case X86::TLS_addr64:
  case X86::TLS_addrX32:
  case X86::TLS_base_addr32:
  case X86::TLS_base_addr64:
  case X86::TLS_base_addrX32:
  case X86::TLS_desc32:
  case X86::TLS_desc64:
    return LowerTlsAddr(MCInstLowering, *MI);

  case X86::MOVPC32r: {
    // This is a pseudo op for a two instruction sequence with a label, which
    // looks like:
    //     call "L1$pb"
    // "L1$pb":
    //     popl %esi

    // Emit the call.
    MCSymbol *PICBase = MF->getPICBaseSymbol();
    // FIXME: We would like an efficient form for this, so we don't have to do a
    // lot of extra uniquing.
    EmitAndCountInstruction(
        MCInstBuilder(X86::CALLpcrel32)
            .addExpr(MCSymbolRefExpr::create(PICBase, OutContext)));

    const X86FrameLowering *FrameLowering =
        MF->getSubtarget<X86Subtarget>().getFrameLowering();
    bool hasFP = FrameLowering->hasFP(*MF);

    // TODO: This is needed only if we require precise CFA.
    bool HasActiveDwarfFrame = OutStreamer->getNumFrameInfos() &&
                               !OutStreamer->getDwarfFrameInfos().back().End;

    int stackGrowth = -RI->getSlotSize();

    if (HasActiveDwarfFrame && !hasFP) {
      OutStreamer->emitCFIAdjustCfaOffset(-stackGrowth);
      MF->getInfo<X86MachineFunctionInfo>()->setHasCFIAdjustCfa(true);
    }

    // Emit the label.
    OutStreamer->emitLabel(PICBase);

    // popl $reg
    EmitAndCountInstruction(
        MCInstBuilder(X86::POP32r).addReg(MI->getOperand(0).getReg()));

    if (HasActiveDwarfFrame && !hasFP) {
      OutStreamer->emitCFIAdjustCfaOffset(stackGrowth);
    }
    return;
  }

  case X86::ADD32ri: {
    // Lower the MO_GOT_ABSOLUTE_ADDRESS form of ADD32ri.
    if (MI->getOperand(2).getTargetFlags() != X86II::MO_GOT_ABSOLUTE_ADDRESS)
      break;

    // Okay, we have something like:
    //  EAX = ADD32ri EAX, MO_GOT_ABSOLUTE_ADDRESS(@MYGLOBAL)

    // For this, we want to print something like:
    //   MYGLOBAL + (. - PICBASE)
    // However, we can't generate a ".", so just emit a new label here and refer
    // to it.
    MCSymbol *DotSym = OutContext.createTempSymbol();
    OutStreamer->emitLabel(DotSym);

    // Now that we have emitted the label, lower the complex operand expression.
    MCSymbol *OpSym = MCInstLowering.GetSymbolFromOperand(MI->getOperand(2));

    const MCExpr *DotExpr = MCSymbolRefExpr::create(DotSym, OutContext);
    const MCExpr *PICBase =
        MCSymbolRefExpr::create(MF->getPICBaseSymbol(), OutContext);
    DotExpr = MCBinaryExpr::createSub(DotExpr, PICBase, OutContext);

    DotExpr = MCBinaryExpr::createAdd(
        MCSymbolRefExpr::create(OpSym, OutContext), DotExpr, OutContext);

    EmitAndCountInstruction(MCInstBuilder(X86::ADD32ri)
                                .addReg(MI->getOperand(0).getReg())
                                .addReg(MI->getOperand(1).getReg())
                                .addExpr(DotExpr));
    return;
  }
  case TargetOpcode::STATEPOINT:
    return LowerSTATEPOINT(*MI, MCInstLowering);

  case TargetOpcode::FAULTING_OP:
    return LowerFAULTING_OP(*MI, MCInstLowering);

  case TargetOpcode::FENTRY_CALL:
    return LowerFENTRY_CALL(*MI, MCInstLowering);

  case TargetOpcode::PATCHABLE_OP:
    return LowerPATCHABLE_OP(*MI, MCInstLowering);

  case TargetOpcode::STACKMAP:
    return LowerSTACKMAP(*MI);

  case TargetOpcode::PATCHPOINT:
    return LowerPATCHPOINT(*MI, MCInstLowering);

  case TargetOpcode::PATCHABLE_FUNCTION_ENTER:
    return LowerPATCHABLE_FUNCTION_ENTER(*MI, MCInstLowering);

  case TargetOpcode::PATCHABLE_RET:
    return LowerPATCHABLE_RET(*MI, MCInstLowering);

  case TargetOpcode::PATCHABLE_TAIL_CALL:
    return LowerPATCHABLE_TAIL_CALL(*MI, MCInstLowering);

  case TargetOpcode::PATCHABLE_EVENT_CALL:
    return LowerPATCHABLE_EVENT_CALL(*MI, MCInstLowering);

  case TargetOpcode::PATCHABLE_TYPED_EVENT_CALL:
    return LowerPATCHABLE_TYPED_EVENT_CALL(*MI, MCInstLowering);

  case X86::MORESTACK_RET:
    EmitAndCountInstruction(MCInstBuilder(getRetOpcode(*Subtarget)));
    return;

  case X86::KCFI_CHECK:
    return LowerKCFI_CHECK(*MI);

  case X86::ASAN_CHECK_MEMACCESS:
    return LowerASAN_CHECK_MEMACCESS(*MI);

  case X86::MORESTACK_RET_RESTORE_R10:
    // Return, then restore R10.
    EmitAndCountInstruction(MCInstBuilder(getRetOpcode(*Subtarget)));
    EmitAndCountInstruction(
        MCInstBuilder(X86::MOV64rr).addReg(X86::R10).addReg(X86::RAX));
    return;

  case X86::SEH_PushReg:
  case X86::SEH_Push2Regs:
  case X86::SEH_SaveReg:
  case X86::SEH_SaveXMM:
  case X86::SEH_StackAlloc:
  case X86::SEH_StackAlign:
  case X86::SEH_SetFrame:
  case X86::SEH_PushFrame:
  case X86::SEH_EndPrologue:
  case X86::SEH_EndEpilogue:
  case X86::SEH_UnwindV2Start:
  case X86::SEH_UnwindVersion:
    EmitSEHInstruction(MI);
    return;

  case X86::SEH_SplitChainedAtEndOfBlock:
    assert(!SplitChainedAtEndOfBlock &&
           "Duplicate SEH_SplitChainedAtEndOfBlock in a current block");
    SplitChainedAtEndOfBlock = true;
    return;

  case X86::SEH_SplitChained:
    assert(MF->hasWinCFI() && "SEH_ instruction in function without WinCFI?");
    OutStreamer->emitWinCFISplitChained();
    return;

  case X86::SEH_BeginEpilogue: {
    assert(MF->hasWinCFI() && "SEH_ instruction in function without WinCFI?");
    EmitSEHInstruction(MI);
    return;
  }
  case X86::UBSAN_UD1:
    EmitAndCountInstruction(MCInstBuilder(X86::UD1Lm)
                                .addReg(X86::EAX)
                                .addReg(X86::EAX)
                                .addImm(1)
                                .addReg(X86::NoRegister)
                                .addImm(MI->getOperand(0).getImm())
                                .addReg(X86::NoRegister));
    return;
  case X86::CALL64pcrel32:
    if (IndCSPrefix && MI->hasRegisterImplicitUseOperand(X86::R11))
      EmitAndCountInstruction(MCInstBuilder(X86::CS_PREFIX));

    if (EnableImportCallOptimization && isImportedFunction(MI->getOperand(0))) {
      emitLabelAndRecordForImportCallOptimization(
          IMAGE_RETPOLINE_AMD64_IMPORT_CALL);

      MCInst TmpInst;
      MCInstLowering.Lower(MI, TmpInst);

      // For Import Call Optimization to work, we need a the call instruction
      // with a rex prefix, and a 5-byte nop after the call instruction.
      EmitAndCountInstruction(MCInstBuilder(X86::REX64_PREFIX));
      emitCallInstruction(TmpInst);
      emitNop(*OutStreamer, 5, Subtarget);
      maybeEmitNopAfterCallForWindowsEH(MI);
      return;
    }

    break;

  case X86::CALL64r:
    if (EnableImportCallOptimization) {
      assert(MI->getOperand(0).getReg() == X86::RAX &&
             "Indirect calls with impcall enabled must go through RAX (as "
             "enforced by CALL64r_ImpCall)");

      emitLabelAndRecordForImportCallOptimization(
          IMAGE_RETPOLINE_AMD64_INDIR_CALL);
      MCInst TmpInst;
      MCInstLowering.Lower(MI, TmpInst);
      emitCallInstruction(TmpInst);

      // For Import Call Optimization to work, we need a 3-byte nop after the
      // call instruction.
      emitNop(*OutStreamer, 3, Subtarget);
      maybeEmitNopAfterCallForWindowsEH(MI);
      return;
    }
    break;

  case X86::CALL64m:
    if (EnableImportCallOptimization && isCallToCFGuardFunction(MI)) {
      emitLabelAndRecordForImportCallOptimization(
          IMAGE_RETPOLINE_AMD64_CFG_CALL);
    }
    break;

  case X86::JCC_1:
    // Two instruction prefixes (2EH for branch not-taken and 3EH for branch
    // taken) are used as branch hints. Here we add branch taken prefix for
    // jump instruction with higher probability than threshold.
    if (getSubtarget().hasBranchHint() && EnableBranchHint) {
      const MachineBranchProbabilityInfo *MBPI =
          &getAnalysis<MachineBranchProbabilityInfoWrapperPass>().getMBPI();
      MachineBasicBlock *DestBB = MI->getOperand(0).getMBB();
      BranchProbability EdgeProb =
          MBPI->getEdgeProbability(MI->getParent(), DestBB);
      BranchProbability Threshold(BranchHintProbabilityThreshold, 100);
      if (EdgeProb > Threshold)
        EmitAndCountInstruction(MCInstBuilder(X86::DS_PREFIX));
    }
    break;

  case X86::JCC_SELF:
    MCSymbol *Sym = OutContext.createTempSymbol();
    OutStreamer->emitLabel(Sym);
    EmitAndCountInstruction(
        MCInstBuilder(X86::JCC_1)
            .addExpr(MCSymbolRefExpr::create(Sym, OutContext))
            .addImm(MI->getOperand(0).getImm()));
    return;
  }

  MCInst TmpInst;
  MCInstLowering.Lower(MI, TmpInst);

  if (Subtarget->isIA16() && !Subtarget->hasISA386() &&
      MF->getFunction().hasMinSize() &&
      (TmpInst.getOpcode() == X86::JCC_1 || TmpInst.getOpcode() == X86::JMP_1))
    TmpInst.setFlags(TmpInst.getFlags() | X86::IP_IA16_JUMP_ISLAND);

  if (MI->isCall()) {
    emitCallInstruction(TmpInst);
    // Since tail calls transfer control without leaving a stack frame, there is
    // never a need for NOP padding tail calls.
    if (!IsTailJump)
      maybeEmitNopAfterCallForWindowsEH(MI);
    return;
  }

  EmitAndCountInstruction(TmpInst);
}

void X86AsmPrinter::emitInlineAsmEnd(const MCSubtargetInfo &StartInfo,
                                     const MCSubtargetInfo *EndInfo,
                                     const MachineInstr *MI) {
  if (MI) {
    // If unwinding inline asm ends on a call, wineh may require insertion of
    // a nop.
    unsigned ExtraInfo = MI->getOperand(InlineAsm::MIOp_ExtraInfo).getImm();
    if (ExtraInfo & InlineAsm::Extra_MayUnwind)
      maybeEmitNopAfterCallForWindowsEH(MI);
  }
}

void X86AsmPrinter::emitCallInstruction(const llvm::MCInst &MCI) {
  // Stackmap shadows cannot include branch targets, so we can count the bytes
  // in a call towards the shadow, but must ensure that the no thread returns
  // in to the stackmap shadow.  The only way to achieve this is if the call
  // is at the end of the shadow.

  // Count then size of the call towards the shadow
  SMShadowTracker.count(MCI, getSubtargetInfo(), CodeEmitter.get());
  // Then flush the shadow so that we fill with nops before the call, not
  // after it.
  SMShadowTracker.emitShadowPadding(*OutStreamer, getSubtargetInfo());
  // Then emit the call
  OutStreamer->emitInstruction(MCI, getSubtargetInfo());
}

// Determines whether a NOP is required after a CALL, so that Windows EH
// IP2State tables have the correct information.
//
// On most Windows platforms (AMD64, ARM64, ARM32, IA64, but *not* x86-32),
// exception handling works by looking up instruction pointers in lookup
// tables. These lookup tables are stored in .xdata sections in executables.
// One element of the lookup tables are the "IP2State" tables (Instruction
// Pointer to State).
//
// If a function has any instructions that require cleanup during exception
// unwinding, then it will have an IP2State table. Each entry in the IP2State
// table describes a range of bytes in the function's instruction stream, and
// associates an "EH state number" with that range of instructions. A value of
// -1 means "the null state", which does not require any code to execute.
// A value other than -1 is an index into the State table.
//
// The entries in the IP2State table contain byte offsets within the instruction
// stream of the function. The Windows ABI requires that these offsets are
// aligned to instruction boundaries; they are not permitted to point to a byte
// that is not the first byte of an instruction.
//
// Unfortunately, CALL instructions present a problem during unwinding. CALL
// instructions push the address of the instruction after the CALL instruction,
// so that execution can resume after the CALL. If the CALL is the last
// instruction within an IP2State region, then the return address (on the stack)
// points to the *next* IP2State region. This means that the unwinder will
// use the wrong cleanup funclet during unwinding.
//
// To fix this problem, the Windows AMD64 ABI requires that CALL instructions
// are never placed at the end of an IP2State region. Stated equivalently, the
// end of a CALL instruction cannot be aligned to an IP2State boundary.  If a
// CALL instruction would occur at the end of an IP2State region, then the
// compiler must insert a NOP instruction after the CALL. The NOP instruction
// is placed in the same EH region as the CALL instruction, so that the return
// address points to the NOP and the unwinder will locate the correct region.
//
// NOP padding is only necessary on Windows AMD64 targets. On ARM64 and ARM32,
// instructions have a fixed size so the unwinder knows how to "back up" by
// one instruction.
//
// Interaction with Import Call Optimization (ICO):
//
// Import Call Optimization (ICO) is a compiler + OS feature on Windows which
// improves the performance and security of DLL imports. ICO relies on using a
// specific CALL idiom that can be replaced by the OS DLL loader. This removes
// a load and indirect CALL and replaces it with a single direct CALL.
//
// To achieve this, ICO also inserts NOPs after the CALL instruction. If the
// end of the CALL is aligned with an EH state transition, we *also* insert
// a single-byte NOP.  **Both forms of NOPs must be preserved.**  They cannot
// be combined into a single larger NOP; nor can the second NOP be removed.
//
// This is necessary because, if ICO is active and the call site is modified
// by the loader, the loader will end up overwriting the NOPs that were inserted
// for ICO. That means that those NOPs cannot be used for the correct
// termination of the exception handling region (the IP2State transition),
// so we still need an additional NOP instruction.  The NOPs cannot be combined
// into a longer NOP (which is ordinarily desirable) because then ICO would
// split one instruction, producing a malformed instruction after the ICO call.
void X86AsmPrinter::maybeEmitNopAfterCallForWindowsEH(const MachineInstr *MI) {
  // We only need to insert NOPs after CALLs when targeting Windows on AMD64.
  // (Don't let the name fool you: Itanium refers to table-based exception
  // handling, not the Itanium architecture.)
  if (MAI.getExceptionHandlingType() != ExceptionHandling::WinEH ||
      MAI.getWinEHEncodingType() != WinEH::EncodingType::Itanium) {
    return;
  }

  bool HasEHPersonality = MF->getWinEHFuncInfo() != nullptr;

  // Set up MBB iterator, initially positioned on the same MBB as MI.
  MachineFunction::const_iterator MFI(MI->getParent());
  MachineFunction::const_iterator MFE(MF->end());

  // Set up instruction iterator, positioned immediately *after* MI.
  MachineBasicBlock::const_iterator MBBI(MI);
  MachineBasicBlock::const_iterator MBBE = MI->getParent()->end();
  ++MBBI; // Step over MI

  // This loop iterates MBBs
  for (;;) {
    // This loop iterates instructions
    for (; MBBI != MBBE; ++MBBI) {
      // Check the instruction that follows this CALL.
      const MachineInstr &NextMI = *MBBI;

      // If there is an EH_LABEL after this CALL, then there is an EH state
      // transition after this CALL. This is exactly the situation which
      // requires NOP padding.
      if (NextMI.isEHLabel()) {
        if (HasEHPersonality) {
          EmitAndCountInstruction(MCInstBuilder(X86::NOOP));
          return;
        }
        // We actually want to continue, in case there is an SEH_BeginEpilogue
        // instruction after the EH_LABEL. In some situations, IR is produced
        // that contains EH_LABEL pseudo-instructions, even when we are not
        // generating IP2State tables. We still need to insert a NOP before
        // SEH_BeginEpilogue in that case.
        continue;
      }

      // Somewhat similarly, if the CALL is the last instruction before the
      // SEH prologue, then we also need a NOP. This is necessary because the
      // Windows stack unwinder will not invoke a function's exception handler
      // if the instruction pointer is in the function prologue or epilogue.
      //
      // We always emit a NOP before SEH_BeginEpilogue, even if there is no
      // personality function (unwind info) for this frame. This is the same
      // behavior as MSVC.
      if (NextMI.getOpcode() == X86::SEH_BeginEpilogue) {
        EmitAndCountInstruction(MCInstBuilder(X86::NOOP));
        return;
      }

      if (!NextMI.isPseudo() && !NextMI.isMetaInstruction()) {
        // We found a real instruction. During the CALL, the return IP will
        // point to this instruction. Since this instruction has the same EH
        // state as the call itself (because there is no intervening EH_LABEL),
        // the IP2State table will be accurate; there is no need to insert a
        // NOP.
        return;
      }

      // The next instruction is a pseudo-op. Ignore it and keep searching.
      // Because these instructions do not generate any machine code, they
      // cannot prevent the IP2State table from pointing at the wrong
      // instruction during a CALL.
    }

    // We've reached the end of this MBB. Find the next MBB in program order.
    // MBB order should be finalized by this point, so falling across MBBs is
    // expected.
    ++MFI;
    if (MFI == MFE) {
      // No more blocks; we've reached the end of the function. This should
      // only happen with no-return functions, but double-check to be sure.
      if (HasEHPersonality) {
        // If the CALL has no successors, then it is a noreturn function.
        // Insert an INT3 instead of a NOP. This accomplishes the same purpose,
        // but is more clear to read. Also, analysis tools will understand
        // that they should not continue disassembling after the CALL (unless
        // there are other branches to that label).
        if (MI->getParent()->succ_empty())
          EmitAndCountInstruction(MCInstBuilder(X86::INT3));
        else
          EmitAndCountInstruction(MCInstBuilder(X86::NOOP));
      }
      return;
    }

    // Set up iterator to scan the next basic block.
    const MachineBasicBlock *NextMBB = &*MFI;
    MBBI = NextMBB->instr_begin();
    MBBE = NextMBB->instr_end();
  }
}

void X86AsmPrinter::emitLabelAndRecordForImportCallOptimization(
    ImportCallKind Kind) {
  assert(EnableImportCallOptimization);

  MCSymbol *CallSiteSymbol = MMI->getContext().createNamedTempSymbol("impcall");
  OutStreamer->emitLabel(CallSiteSymbol);

  SectionToImportedFunctionCalls[OutStreamer->getCurrentSectionOnly()]
      .push_back({CallSiteSymbol, Kind});
}
