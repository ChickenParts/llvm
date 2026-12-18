//===- X86IA16FirmwareEmitter.h - IA16 firmware call emission ---*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_X86_X86IA16FIRMWAREEMITTER_H
#define LLVM_LIB_TARGET_X86_X86IA16FIRMWAREEMITTER_H

#include "MCTargetDesc/X86BaseInfo.h"
#include "MCTargetDesc/X86MCTargetDesc.h"
#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/STLFunctionalExtras.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCInstBuilder.h"
#include "llvm/MC/MCStreamer.h"
#include "llvm/Support/ErrorHandling.h"

namespace llvm {

// Emit firmware instructions after scheduling and register allocation. The
// machine pseudo owns all transient register, segment, and stack state.
class X86IA16FirmwareEmitter {
  MCContext &Context;
  MCStreamer &Streamer;
  function_ref<void(const MCInst &)> Emit;

  void op(unsigned Opcode) { Emit(MCInstBuilder(Opcode)); }

  void reg(unsigned Opcode, MCRegister Reg) {
    Emit(MCInstBuilder(Opcode).addReg(Reg));
  }

  void regs(unsigned Opcode, MCRegister Dst, MCRegister Src) {
    Emit(MCInstBuilder(Opcode).addReg(Dst).addReg(Src));
  }

  void branch(unsigned Opcode, const MCSymbol *Target) {
    Emit(MCInstBuilder(Opcode).addExpr(
        MCSymbolRefExpr::create(Target, Context)));
  }

  void branchIf(unsigned Condition, const MCSymbol *Target) {
    Emit(MCInstBuilder(X86::JCC_1)
             .addExpr(MCSymbolRefExpr::create(Target, Context))
             .addImm(Condition));
  }

  void setWord(MCRegister Reg, unsigned Value) {
    Emit(MCInstBuilder(X86::MOV16ri).addReg(Reg).addImm(Value));
  }

  void wordImm(unsigned Opcode, MCRegister Reg, int Value) {
    Emit(MCInstBuilder(Opcode).addReg(Reg).addReg(Reg).addImm(Value));
  }

  static MCInstBuilder mem(MCInstBuilder Insn, MCRegister Base, int Offset,
                           MCRegister Segment = X86::SS) {
    return Insn.addReg(Base).addImm(1).addReg(0).addImm(Offset).addReg(Segment);
  }

  void load(unsigned Opcode, MCRegister Dst, MCRegister Base, int Offset,
            MCRegister Segment = X86::SS) {
    Emit(mem(MCInstBuilder(Opcode).addReg(Dst), Base, Offset, Segment));
  }

  void loadIndexWord(MCRegister Dst, MCRegister Base, int Offset,
                     bool ZeroExtend, MCRegister Segment = X86::SS) {
    if (ZeroExtend)
      load(X86::MOVZX32rm16, getX86SubSuperRegister(Dst, 32), Base, Offset,
           Segment);
    else
      load(X86::MOV16rm, Dst, Base, Offset, Segment);
  }

  void store(unsigned Opcode, MCRegister Base, int Offset, MCRegister Src,
             MCRegister Segment = X86::SS) {
    Emit(mem(MCInstBuilder(Opcode), Base, Offset, Segment).addReg(Src));
  }

  void pushMem(MCRegister Base, int Offset, MCRegister Segment = X86::SS) {
    Emit(mem(MCInstBuilder(X86::PUSH16rmm), Base, Offset, Segment));
  }

  void popMem(MCRegister Base, int Offset) {
    Emit(mem(MCInstBuilder(X86::POP16rmm), Base, Offset));
  }

  void copyFrameField(MCRegister Base, int SrcOffset, MCRegister Dst,
                      int DstOffset, bool DWord) {
    MCRegister Scratch = DWord ? X86::EAX : X86::AX;
    load(DWord ? X86::MOV32rm : X86::MOV16rm, Scratch, Base, SrcOffset);
    store(DWord ? X86::MOV32mr : X86::MOV16mr, Dst, DstOffset, Scratch);
  }

  // Both foreign-stack records begin with SS, SP, the word count, and the
  // packed source pointer. Leave ES addressing the foreign stack.
  void emitForeignStackArguments() {
    MCSymbol *Copy = Context.createTempSymbol();
    MCSymbol *Done = Context.createTempSymbol();
    load(X86::MOV16rm, X86::AX, X86::SI, 0);
    regs(X86::MOV16sr, X86::ES, X86::AX);
    load(X86::MOV16rm, X86::DI, X86::SI, 2);
    load(X86::MOV16rm, X86::BX, X86::SI, 6);
    load(X86::MOV16rm, X86::AX, X86::SI, 8);
    regs(X86::MOV16sr, X86::DS, X86::AX);
    load(X86::MOV16rm, X86::CX, X86::SI, 4);
    branch(X86::JCXZ, Done);
    Streamer.emitLabel(Copy);
    load(X86::MOV16rm, X86::AX, X86::BX, 0, 0);
    store(X86::MOV16mr, X86::DI, 0, X86::AX, X86::ES);
    wordImm(X86::ADD16ri8, X86::BX, 2);
    wordImm(X86::ADD16ri8, X86::DI, 2);
    branch(X86::LOOP, Copy);
    Streamer.emitLabel(Done);
  }

public:
  X86IA16FirmwareEmitter(MCContext &Context, MCStreamer &Streamer,
                         function_ref<void(const MCInst &)> Emit)
      : Context(Context), Streamer(Streamer), Emit(Emit) {}

  void emitSystemOperation(unsigned Opcode, unsigned Immediate) {
    switch (Opcode) {
    case X86::IA16_READ_EFLAGS32:
      op(X86::PUSHF32);
      reg(X86::POP32r, X86::EAX);
      store(X86::MOV32mr, X86::SI, 0, X86::EAX);
      return;
    case X86::IA16_WRITE_EFLAGS32:
      load(X86::MOV32rm, X86::EAX, X86::SI, 0);
      reg(X86::PUSH32r, X86::EAX);
      op(X86::POPF32);
      return;
    case X86::IA16_READ_CR4:
      regs(X86::MOV32rc, X86::EAX, X86::CR4);
      store(X86::MOV32mr, X86::SI, 0, X86::EAX);
      return;
    case X86::IA16_WRITE_CR4:
      load(X86::MOV32rm, X86::EAX, X86::SI, 0);
      regs(X86::MOV32cr, X86::CR4, X86::EAX);
      return;
    case X86::IA16_READ_DR:
    case X86::IA16_WRITE_DR: {
      static constexpr MCPhysReg DebugRegisters[] = {
          X86::DR0, X86::DR1, X86::DR2, X86::DR3, 0, 0, X86::DR6, X86::DR7};
      assert(Immediate < 8 && DebugRegisters[Immediate] &&
             "invalid debug-register number");
      MCRegister Register = DebugRegisters[Immediate];
      if (Opcode == X86::IA16_READ_DR) {
        regs(X86::MOV32rd, X86::EAX, Register);
        store(X86::MOV32mr, X86::SI, 0, X86::EAX);
      } else {
        load(X86::MOV32rm, X86::EAX, X86::SI, 0);
        regs(X86::MOV32dr, Register, X86::EAX);
      }
      return;
    }
    case X86::IA16_CPUID:
      load(X86::MOV32rm, X86::EAX, X86::SI, 0);
      load(X86::MOV32rm, X86::ECX, X86::SI, 4);
      op(X86::CPUID);
      store(X86::MOV32mr, X86::SI, 8, X86::EAX);
      store(X86::MOV32mr, X86::SI, 12, X86::EBX);
      store(X86::MOV32mr, X86::SI, 16, X86::ECX);
      store(X86::MOV32mr, X86::SI, 20, X86::EDX);
      return;
    case X86::IA16_RDTSC:
      op(X86::RDTSC);
      store(X86::MOV32mr, X86::SI, 0, X86::EAX);
      store(X86::MOV32mr, X86::SI, 4, X86::EDX);
      return;
    case X86::IA16_RDMSR:
      load(X86::MOV32rm, X86::ECX, X86::SI, 0);
      op(X86::RDMSR);
      store(X86::MOV32mr, X86::SI, 4, X86::EAX);
      store(X86::MOV32mr, X86::SI, 8, X86::EDX);
      return;
    case X86::IA16_WRMSR:
      load(X86::MOV32rm, X86::ECX, X86::SI, 0);
      load(X86::MOV32rm, X86::EAX, X86::SI, 4);
      load(X86::MOV32rm, X86::EDX, X86::SI, 8);
      op(X86::WRMSR);
      return;
    case X86::IA16_CMPXCHG8B: {
      // AX holds the raw far segment, and DI holds the target offset.
      // The compiler's expected/desired/result record remains in SS:SI.
      static constexpr MCRegister Segments[] = {0, X86::ES, X86::SS, X86::CS};
      MCRegister Segment = Segments[Immediate];
      if (Segment == X86::ES) {
        op(X86::PUSHES16);
        regs(X86::MOV16sr, X86::ES, X86::AX);
      }
      load(X86::MOV32rm, X86::EAX, X86::SI, 0);
      load(X86::MOV32rm, X86::EDX, X86::SI, 4);
      load(X86::MOV32rm, X86::EBX, X86::SI, 8);
      load(X86::MOV32rm, X86::ECX, X86::SI, 12);
      Emit(mem(MCInstBuilder(X86::LCMPXCHG8B), X86::DI, 0, Segment));
      store(X86::MOV32mr, X86::SI, 0, X86::EAX);
      store(X86::MOV32mr, X86::SI, 4, X86::EDX);
      Emit(mem(MCInstBuilder(X86::SETCCm), X86::SI, 16).addImm(X86::COND_E));
      if (Segment == X86::ES)
        op(X86::POPES16);
      return;
    }
    default:
      llvm_unreachable("unexpected IA16 system instruction");
    }
  }

  void emitCompactInterrupt(unsigned Vector, bool Has386, bool ReturnsAX,
                            bool ReturnsFlags) {
    SmallVector<MCRegister, 7> Saved;
    if (Has386) {
      if (!ReturnsAX)
        Saved.push_back(X86::EAX);
      Saved.append({X86::EBX, X86::ECX});
      if (!ReturnsFlags)
        Saved.push_back(X86::EDX);
      Saved.append({X86::EDI, X86::EBP, X86::ESI});
      for (MCRegister Reg : Saved)
        reg(X86::PUSH32r, Reg);
    } else {
      reg(X86::PUSH16r, X86::BP);
    }
    op(X86::PUSHDS16);
    op(X86::PUSHES16);
    if (Has386 && ReturnsAX)
      reg(X86::PUSH32r, X86::EAX);
    if (Has386 && ReturnsFlags)
      reg(X86::PUSH32r, X86::EDX);
    Emit(MCInstBuilder(X86::INT).addImm(Vector));

    if (ReturnsFlags)
      op(X86::PUSHF16);
    if (Has386 && ReturnsAX) {
      regs(X86::MOV16rr, X86::BP, X86::SP);
      // Return the new low words while preserving the saved high halves.
      if (ReturnsFlags) {
        load(X86::MOV16rm, X86::DX, X86::BP, 0, 0);
        store(X86::MOV16mr, X86::BP, 2, X86::DX, 0);
        store(X86::MOV16mr, X86::BP, 6, X86::AX, 0);
        load(X86::LEA16r, X86::SP, X86::BP, 2, 0);
        reg(X86::POP32r, X86::EDX);
      } else {
        store(X86::MOV16mr, X86::BP, 0, X86::AX, 0);
      }
      reg(X86::POP32r, X86::EAX);
    } else if (ReturnsFlags) {
      reg(X86::POP16r, X86::DX);
    }
    op(X86::CLD);
    op(X86::POPES16);
    op(X86::POPDS16);
    if (Has386)
      for (MCRegister Reg : llvm::reverse(Saved))
        reg(X86::POP32r, Reg);
    else
      reg(X86::POP16r, X86::BP);
  }

  void emitFrame32(unsigned Vector, bool IsChain) {
    if (IsChain)
      op(X86::PUSHF16);
    for (MCRegister Reg : {X86::EAX, X86::EBX, X86::ECX, X86::EDX})
      reg(X86::PUSH32r, Reg);
    if (IsChain)
      reg(X86::PUSH32r, X86::ESI);
    reg(X86::PUSH32r, X86::EDI);
    reg(X86::PUSH32r, X86::EBP);
    if (!IsChain)
      reg(X86::PUSH32r, X86::ESI);
    op(X86::PUSHDS16);
    op(X86::PUSHES16);

    MCSymbol *Returned = nullptr;
    if (IsChain) {
      Returned = Context.createTempSymbol();
      MCSymbol *Target = Context.createTempSymbol();
      load(X86::MOV16rm, X86::AX, X86::SI, 26);
      Emit(MCInstBuilder(X86::AND16ri)
               .addReg(X86::AX)
               .addReg(X86::AX)
               .addImm(0xfcff));
      reg(X86::PUSH16r, X86::AX);
      op(X86::POPF16);
      pushMem(X86::SI, 26);
      op(X86::PUSHCS16);
      branch(X86::CALLpcrel16, Target);
      branch(X86::JMP_1, Returned);
      Streamer.emitLabel(Target);
      pushMem(X86::SI, 30);
      pushMem(X86::SI, 28);
      regs(X86::MOV16rr, X86::BP, X86::SI);
    }

    const unsigned Normal[] = {0, 4, 8, 12, 16, 18, 20, 22, 24, 26};
    const unsigned Chain[] = {4, 16, 8, 12, 20, 22, 24, 2, 0, 26};
    const unsigned *Offsets = IsChain ? Chain : Normal;
    MCRegister Base = IsChain ? X86::BP : X86::SI;
    load(X86::MOV32rm, X86::EAX, Base, Offsets[0]);
    load(X86::MOV32rm, X86::EBX, Base, Offsets[1]);
    load(X86::MOV32rm, X86::ECX, Base, Offsets[2]);
    load(X86::MOV32rm, X86::EDX, Base, Offsets[3]);
    loadIndexWord(X86::DI, Base, Offsets[5], !IsChain);
    if (!IsChain)
      loadIndexWord(X86::BP, Base, Offsets[6], /*ZeroExtend=*/true);
    load(X86::MOV16sm, X86::DS, Base, Offsets[7]);
    load(X86::MOV16sm, X86::ES, Base, Offsets[8]);
    loadIndexWord(X86::SI, Base, Offsets[4], !IsChain);
    if (IsChain) {
      load(X86::MOV16rm, X86::BP, Base, Offsets[6]);
      op(X86::LRET16);
      Streamer.emitLabel(Returned);
    } else {
      Emit(MCInstBuilder(X86::INT).addImm(Vector));
    }

    op(X86::PUSHF16);
    op(X86::PUSHES16);
    op(X86::PUSHDS16);
    for (MCRegister Reg : {X86::BP, X86::DI, X86::SI})
      reg(X86::PUSH16r, Reg);
    for (MCRegister Reg : {X86::EDX, X86::ECX, X86::EBX, X86::EAX})
      reg(X86::PUSH32r, Reg);
    regs(X86::MOV16rr, X86::BP, X86::SP);
    load(X86::MOV16rm, X86::SI, X86::BP, IsChain ? 40 : 32);
    for (unsigned I = 0; I != 4; ++I)
      copyFrameField(X86::BP, I * 4, X86::SI, Offsets[I], true);
    for (unsigned I = 4; I != 10; ++I)
      copyFrameField(X86::BP, 16 + (I - 4) * 2, X86::SI, Offsets[I], false);

    load(X86::LEA16r, X86::SP, X86::BP, 28, 0);
    op(X86::POPES16);
    op(X86::POPDS16);
    if (!IsChain)
      reg(X86::POP32r, X86::ESI);
    reg(X86::POP32r, X86::EBP);
    reg(X86::POP32r, X86::EDI);
    if (IsChain)
      reg(X86::POP32r, X86::ESI);
    for (MCRegister Reg : {X86::EDX, X86::ECX, X86::EBX, X86::EAX})
      reg(X86::POP32r, Reg);
    if (IsChain)
      op(X86::POPF16);
    op(X86::CLD);
  }

  void emitFullFrame32(unsigned Vector) {
    static constexpr MCPhysReg Saved[] = {
        X86::EAX, X86::EBX, X86::ECX, X86::EDX, X86::EDI, X86::EBP, X86::ESI};
    for (MCRegister Reg : Saved)
      reg(X86::PUSH32r, Reg);
    for (unsigned Opcode : {X86::PUSHDS16, X86::PUSHES16, X86::PUSHFS16,
                            X86::PUSHGS16})
      op(Opcode);

    // SI addresses the private SS-relative register image. Load ESI last.
    for (auto [Reg, Offset] : {std::pair{X86::EAX, 0}, {X86::EBX, 4},
                               {X86::ECX, 8}, {X86::EDX, 12},
                               {X86::EDI, 20}, {X86::EBP, 24}})
      load(X86::MOV32rm, Reg, X86::SI, Offset);
    for (auto [Reg, Offset] : {std::pair{X86::DS, 28}, {X86::ES, 30},
                               {X86::FS, 32}, {X86::GS, 34}})
      load(X86::MOV16sm, Reg, X86::SI, Offset);
    load(X86::MOV32rm, X86::ESI, X86::SI, 16);
    Emit(MCInstBuilder(X86::INT).addImm(Vector));

    // Capture returned FLAGS before changing them and all seven GPRs before
    // reusing BP and SI. The saved caller SI is above the four saved selectors.
    op(X86::PUSHF16);
    for (unsigned Opcode : {X86::PUSHGS16, X86::PUSHFS16, X86::PUSHES16,
                            X86::PUSHDS16})
      op(Opcode);
    for (MCRegister Reg : {X86::EBP, X86::EDI, X86::ESI, X86::EDX,
                           X86::ECX, X86::EBX, X86::EAX})
      reg(X86::PUSH32r, Reg);
    regs(X86::MOV16rr, X86::BP, X86::SP);
    load(X86::MOV16rm, X86::SI, X86::BP, 38 + 8);
    for (unsigned Offset = 0; Offset < 28; Offset += 4)
      copyFrameField(X86::BP, Offset, X86::SI, Offset, true);
    for (unsigned Offset = 28; Offset < 38; Offset += 2)
      copyFrameField(X86::BP, Offset, X86::SI, Offset, false);
    load(X86::LEA16r, X86::SP, X86::BP, 38, 0);
    for (unsigned Opcode : {X86::POPGS16, X86::POPFS16, X86::POPES16,
                            X86::POPDS16})
      op(Opcode);
    for (MCRegister Reg : llvm::reverse(Saved))
      reg(X86::POP32r, Reg);
    op(X86::CLD);
  }

  void emitForeignStack(bool Has386, bool AXOnly) {
    static constexpr MCPhysReg Saved16[] = {X86::AX, X86::BX, X86::CX, X86::DX,
                                            X86::SI, X86::DI, X86::BP};
    static constexpr MCPhysReg Saved32[] = {
        X86::EAX, X86::EBX, X86::ECX, X86::EDX, X86::ESI, X86::EDI, X86::EBP};
    ArrayRef<MCPhysReg> Saved = Has386 ? ArrayRef(Saved32) : ArrayRef(Saved16);
    unsigned Push = Has386 ? X86::PUSH32r : X86::PUSH16r;
    unsigned Pop = Has386 ? X86::POP32r : X86::POP16r;
    MCSymbol *Returned = Context.createTempSymbol();
    MCSymbol *FloorDone = Context.createTempSymbol();
    op(X86::PUSHF16);
    op(X86::CLI);
    for (MCRegister Reg : Saved)
      reg(Push, Reg);
    op(X86::PUSHDS16);
    op(X86::PUSHES16);
    regs(X86::MOV16rr, X86::BX, X86::SP);
    store(X86::MOV16mr, X86::SI, AXOnly ? 43 : 52, X86::BX);
    Emit(mem(MCInstBuilder(X86::MOV16mi), X86::SI, AXOnly ? 46 : 55)
             .addExpr(MCSymbolRefExpr::create(Returned, Context)));
    regs(X86::MOV16rs, X86::AX, X86::CS);
    store(X86::MOV16mr, X86::SI, AXOnly ? 48 : 57, X86::AX);

    // Publish the safe stack floor before any nested entry can observe it.
    load(X86::MOV16rm, X86::DI, X86::SI, 30);
    load(X86::MOV16rm, X86::AX, X86::SI, 32);
    regs(X86::MOV16rr, X86::CX, X86::DI);
    Emit(MCInstBuilder(X86::OR16rr)
             .addReg(X86::CX)
             .addReg(X86::CX)
             .addReg(X86::AX));
    Emit(MCInstBuilder(X86::JCC_1)
             .addExpr(MCSymbolRefExpr::create(FloorDone, Context))
             .addImm(X86::COND_E));
    regs(X86::MOV16sr, X86::ES, X86::AX);
    regs(X86::MOV16rs, X86::AX, X86::SS);
    store(X86::MOV16mr, X86::DI, 0, X86::AX, X86::ES);
    store(X86::MOV16mr, X86::DI, 2, X86::BX, X86::ES);
    Streamer.emitLabel(FloorDone);

    emitForeignStackArguments();

    load(X86::MOV16rm, X86::DI, X86::SI, 2);
    wordImm(X86::SUB16ri8, X86::DI, 24);
    for (int I = 0; I != 9; ++I) {
      load(X86::MOV16rm, X86::AX, X86::SI, 10 + I * 2);
      store(X86::MOV16mr, X86::DI, I * 2, X86::AX, X86::ES);
    }
    load(X86::LEA16r, X86::AX, X86::SI, 34, 0);
    store(X86::MOV16mr, X86::DI, 18, X86::AX, X86::ES);
    regs(X86::MOV16rs, X86::AX, X86::SS);
    store(X86::MOV16mr, X86::DI, 20, X86::AX, X86::ES);
    load(X86::MOV16rm, X86::AX, X86::SI, 28);
    wordImm(X86::AND16ri, X86::AX, 0x0fd5);
    wordImm(X86::OR16ri8, X86::AX, 2);
    store(X86::MOV16mr, X86::DI, 22, X86::AX, X86::ES);
    load(X86::MOV16rm, X86::DX, X86::SI, 0);
    regs(X86::MOV16sr, X86::SS, X86::DX);
    regs(X86::MOV16rr, X86::SP, X86::DI);
    for (MCRegister Reg : Saved16)
      reg(X86::POP16r, Reg);
    op(X86::POPDS16);
    op(X86::POPES16);
    op(X86::IRET16);

    Streamer.emitLabel(Returned);
    regs(X86::MOV16rr, X86::BP, X86::SP);
    load(X86::MOV16rm, X86::DI, X86::BP, Has386 ? 12 : 8);
    load(X86::MOV16rm, X86::AX, X86::DI, 0);
    regs(X86::MOV16sr, X86::DS, X86::AX);
    load(X86::MOV16rm, X86::SI, X86::DI, 2);
    wordImm(X86::SUB16ri8, X86::SI, AXOnly ? 2 : 20);
    wordImm(X86::ADD16ri8, X86::DI, 10);
    op(X86::PUSHSS16);
    op(X86::POPES16);
    if (!AXOnly)
      setWord(X86::CX, 10);
    op(X86::CLD);
    if (AXOnly)
      Emit(MCInstBuilder(X86::MOVSW).addReg(X86::DI).addReg(X86::SI).addReg(0));
    else
      op(X86::REP_MOVSW_16);
    op(X86::POPES16);
    op(X86::POPDS16);
    for (MCRegister Reg : llvm::reverse(Saved))
      reg(Pop, Reg);
    op(X86::POPF16);
    op(X86::CLD);
  }

  void emitChainIRQOnStack() {
    MCSymbol *Resume = Context.createTempSymbol();

    // The original stack holds all C state. SI points to {segment, top,
    // interrupted-register offset, flags, target IP, target CS}.
    op(X86::PUSHF16);
    op(X86::CLI);
    const MCRegister Saved[] = {X86::AX, X86::BX, X86::CX, X86::DX,
                                X86::SI, X86::DI, X86::BP};
    for (MCRegister R : Saved)
      reg(X86::PUSH16r, R);
    op(X86::PUSHDS16);
    op(X86::PUSHES16);

    load(X86::MOV16rm, X86::DX, X86::SI, 0);
    regs(X86::MOV16sr, X86::ES, X86::DX);
    load(X86::MOV16rm, X86::DI, X86::SI, 2);
    load(X86::MOV16rm, X86::BP, X86::SI, 4);
    regs(X86::MOV16rs, X86::AX, X86::SS);
    store(X86::MOV16mr, X86::DI, -2, X86::AX, X86::ES);
    store(X86::MOV16mr, X86::DI, -4, X86::SP, X86::ES);

    // The ISR's three-word IRET frame sits above two RETF target words
    // and the temporary saved BP and DS. No code runs out of either stack.
    load(X86::MOV16rm, X86::CX, X86::SI, 6);
    wordImm(X86::AND16ri, X86::CX, 0x0cd5);
    wordImm(X86::OR16ri8, X86::CX, 2);
    store(X86::MOV16mr, X86::DI, -6, X86::CX, X86::ES);
    regs(X86::MOV16rs, X86::AX, X86::CS);
    store(X86::MOV16mr, X86::DI, -8, X86::AX, X86::ES);
    MCSymbol *Anchor = Context.createTempSymbol();
    branch(X86::CALLpcrel16, Anchor);
    Streamer.emitLabel(Anchor);
    reg(X86::POP16r, X86::AX);
    Emit(MCInstBuilder(X86::ADD16ri)
             .addReg(X86::AX)
             .addReg(X86::AX)
             .addExpr(MCBinaryExpr::createSub(
                 MCSymbolRefExpr::create(Resume, Context),
                 MCSymbolRefExpr::create(Anchor, Context), Context)));
    store(X86::MOV16mr, X86::DI, -10, X86::AX, X86::ES);
    for (auto [From, To] : {std::pair{10, -12}, {8, -14}}) {
      load(X86::MOV16rm, X86::AX, X86::SI, From);
      store(X86::MOV16mr, X86::DI, To, X86::AX, X86::ES);
    }
    load(X86::MOV16rm, X86::AX, X86::BP, 2);
    store(X86::MOV16mr, X86::DI, -16, X86::AX, X86::ES);
    load(X86::MOV16rm, X86::AX, X86::BP, 16);
    store(X86::MOV16mr, X86::DI, -18, X86::AX, X86::ES);

    // Read the interrupted register image through DS after moving SS. Set
    // live FLAGS after the last arithmetic operation and before loading GPRs.
    regs(X86::MOV16rs, X86::AX, X86::SS);
    regs(X86::MOV16sr, X86::DS, X86::AX);
    wordImm(X86::SUB16ri8, X86::DI, 18);
    reg(X86::PUSH16r, X86::CX);
    op(X86::POPF16);
    regs(X86::MOV16sr, X86::SS, X86::DX);
    regs(X86::MOV16rr, X86::SP, X86::DI);
    load(X86::MOV16rm, X86::AX, X86::BP, 0, X86::DS);
    regs(X86::MOV16sr, X86::ES, X86::AX);
    constexpr MCRegister Input[] = {X86::AX, X86::CX, X86::DX, X86::BX,
                                     X86::SI, X86::DI};
    for (unsigned I = 0; I != std::size(Input); ++I)
      load(X86::MOV16rm, Input[I], X86::BP, 4 + 2 * I, X86::DS);
    reg(X86::POP16r, X86::BP);
    op(X86::POPDS16);
    op(X86::LRET16);

    Streamer.emitLabel(Resume);
    regs(X86::MOV16rr, X86::BX, X86::SP);
    load(X86::MOV16rm, X86::AX, X86::BX, 2);
    load(X86::MOV16rm, X86::DX, X86::BX, 0);
    regs(X86::MOV16sr, X86::SS, X86::AX);
    regs(X86::MOV16rr, X86::SP, X86::DX);
    op(X86::POPES16);
    op(X86::POPDS16);
    for (MCRegister R : reverse(Saved))
      reg(X86::POP16r, R);
    op(X86::POPF16);
  }

  void emitIntrChain32Stack() { emitFirmware32Stack(/*IsFarCall=*/false); }

  void emitFarCall32Stack() { emitFirmware32Stack(/*IsFarCall=*/true); }

  void emitFarCall32OnPMStack(unsigned Count) {
    if (Count > 32739)
      report_fatal_error("IA16 protected far-call argument count is out of range");

    static constexpr MCPhysReg Saved[] = {
        X86::EAX, X86::EBX, X86::ECX, X86::EDX,
        X86::ESI, X86::EDI, X86::EBP};
    constexpr unsigned TargetSS = 0, TargetESP = 2, Words = 6, Target = 10;
    constexpr unsigned UserRegisters = 14, MonitorESP = 18, MonitorSS = 22;
    constexpr unsigned TargetEntryESP = 26, TargetEntrySS = 30;
    constexpr unsigned MetadataMonitorESP = 0, MetadataMonitorSS = 4;
    constexpr unsigned MetadataRecord = 6, MetadataRegisters = 8;
    constexpr unsigned RegisterBytes = 36, OutputBytes = 38;

    MCSymbol *B1Entry = Context.createTempSymbol();
    MCSymbol *ReturnPad = Context.createTempSymbol();
    MCSymbol *B1Return = Context.createTempSymbol();
    MCSymbol *Returned = Context.createTempSymbol();

    // Keep the monitor's complete state on its own stack. The caller record
    // is accessed only through SS:SI until the target stack is established.
    op(X86::PUSHF16);
    op(X86::CLI);
    for (MCRegister Reg : Saved)
      reg(X86::PUSH32r, Reg);
    for (unsigned Opcode : {X86::PUSHDS16, X86::PUSHES16, X86::PUSHFS16,
                            X86::PUSHGS16})
      op(Opcode);
    store(X86::MOV32mr, X86::SI, MonitorESP, X86::ESP);
    regs(X86::MOV16rs, X86::AX, X86::SS);
    store(X86::MOV16mr, X86::SI, MonitorSS, X86::AX);

    // LAR's access-rights result carries the SS descriptor's D/B bit in bit
    // 22. The branch selects SP-based or ESP-based stack addressing below.
    load(X86::MOV16rm, X86::AX, X86::SI, TargetSS);
    regs(X86::LAR32rr, X86::EAX, X86::AX);
    Emit(MCInstBuilder(X86::TEST32ri).addReg(X86::EAX).addImm(0x400000));
    branchIf(X86::COND_NE, B1Entry);

    auto SetOutputFlags = [&] {
      // Preserve arithmetic flags and DF, but enter the target with IF and TF
      // clear. Bit 1 is architecturally fixed to one.
      wordImm(X86::AND16ri, X86::AX, 0x0fd5);
      wordImm(X86::AND16ri, X86::AX, 0xfcff);
      wordImm(X86::OR16ri8, X86::AX, 2);
    };
    auto EmitHiddenFrames = [&](MCRegister StackIndex,
                                MCRegister FlagsIndex) {
      load(X86::MOV16rm, X86::AX, X86::BX, Target);
      store(X86::MOV16mr, StackIndex, 0, X86::AX, X86::ES);
      load(X86::MOV16rm, X86::AX, X86::BX, Target + 2);
      store(X86::MOV16mr, StackIndex, 2, X86::AX, X86::ES);
      load(X86::MOV16rm, X86::AX, FlagsIndex, 0, 0);
      SetOutputFlags();
      store(X86::MOV16mr, StackIndex, 4, X86::AX, X86::ES);
      Emit(mem(MCInstBuilder(X86::MOV16mi), StackIndex, 6, X86::ES)
               .addExpr(MCSymbolRefExpr::create(ReturnPad, Context)));
      regs(X86::MOV16rs, X86::AX, X86::CS);
      store(X86::MOV16mr, StackIndex, 8, X86::AX, X86::ES);
    };
    auto EmitArgumentMetadata16 = [&] {
      load(X86::MOV32rm, X86::EAX, X86::BX, MonitorESP);
      store(X86::MOV32mr, X86::DI, 0, X86::EAX, X86::ES);
      load(X86::MOV16rm, X86::AX, X86::BX, MonitorSS);
      store(X86::MOV16mr, X86::DI, 4, X86::AX, X86::ES);
      store(X86::MOV16mr, X86::DI, MetadataRecord, X86::BX, X86::ES);
      load(X86::MOV32rm, X86::EAX, X86::BX, UserRegisters);
      store(X86::MOV32mr, X86::DI, MetadataRegisters, X86::EAX,
            X86::ES);
    };
    auto EmitArgumentMetadata32 = [&] {
      load(X86::MOV32rm, X86::EAX, X86::BX, MonitorESP);
      store(X86::MOV32mr, X86::EDI, 0, X86::EAX, X86::ES);
      load(X86::MOV16rm, X86::AX, X86::BX, MonitorSS);
      store(X86::MOV16mr, X86::EDI, 4, X86::AX, X86::ES);
      store(X86::MOV16mr, X86::EDI, MetadataRecord, X86::BX, X86::ES);
      load(X86::MOV32rm, X86::EAX, X86::BX, UserRegisters);
      store(X86::MOV32mr, X86::EDI, MetadataRegisters, X86::EAX,
            X86::ES);
    };
    auto EmitTargetEntry16 = [&] {
      load(X86::MOV32rm, X86::EAX, X86::BX, TargetESP);
      wordImm(X86::SUB16ri8, X86::AX, 46);
      store(X86::MOV32mr, X86::BX, TargetEntryESP, X86::EAX);
      load(X86::MOV16rm, X86::AX, X86::BX, TargetSS);
      store(X86::MOV16mr, X86::BX, TargetEntrySS, X86::AX);

      load(X86::MOV16rm, X86::DI, X86::BX, TargetEntryESP);
      load(X86::MOV16rm, X86::AX, X86::BX, UserRegisters + 2);
      regs(X86::MOV16sr, X86::DS, X86::AX);
      load(X86::MOV16rm, X86::SI, X86::BX, UserRegisters);
      setWord(X86::CX, RegisterBytes / 2);
      op(X86::CLD);
      op(X86::REP_MOVSW_16);
      EmitHiddenFrames(X86::DI, X86::SI);
      Emit(mem(MCInstBuilder(X86::LSS32rm).addReg(X86::ESP), X86::BX,
               TargetEntryESP));
    };
    auto EmitTargetEntry32 = [&] {
      load(X86::MOV32rm, X86::EAX, X86::BX, TargetESP);
      Emit(MCInstBuilder(X86::SUB32ri8)
               .addReg(X86::EAX).addReg(X86::EAX).addImm(46));
      store(X86::MOV32mr, X86::BX, TargetEntryESP, X86::EAX);
      load(X86::MOV16rm, X86::AX, X86::BX, TargetSS);
      store(X86::MOV16mr, X86::BX, TargetEntrySS, X86::AX);

      load(X86::MOV32rm, X86::EDI, X86::BX, TargetEntryESP);
      load(X86::MOV16rm, X86::AX, X86::BX, UserRegisters + 2);
      regs(X86::MOV16sr, X86::DS, X86::AX);
      load(X86::MOV16rm, X86::SI, X86::BX, UserRegisters);
      regs(X86::MOVZX32rr16, X86::ESI, X86::SI);
      Emit(MCInstBuilder(X86::MOV32ri)
               .addReg(X86::ECX).addImm(RegisterBytes / 2));
      op(X86::CLD);
      op(X86::REP_MOVSW_32_IA16);
      EmitHiddenFrames(X86::EDI, X86::ESI);
      Emit(mem(MCInstBuilder(X86::LSS32rm).addReg(X86::ESP), X86::BX,
               TargetEntryESP));
    };
    auto EmitTargetRegistersAndIret = [&] {
      for (MCRegister Reg : Saved)
        reg(X86::POP32r, Reg);
      for (unsigned Opcode : {X86::POPDS16, X86::POPES16, X86::POPFS16,
                              X86::POPGS16})
        op(Opcode);
      op(X86::IRET16);
    };

    // B=0: copy words with 16-bit offset arithmetic, so the caller's upper
    // ESP sentinel survives. Metadata follows the fixed-count arguments.
    regs(X86::MOV16rr, X86::BX, X86::SI);
    load(X86::MOV16rm, X86::AX, X86::BX, TargetSS);
    regs(X86::MOV16sr, X86::ES, X86::AX);
    load(X86::MOV16rm, X86::DI, X86::BX, TargetESP);
    if (Count) {
      load(X86::MOV16rm, X86::AX, X86::BX, Words + 2);
      regs(X86::MOV16sr, X86::DS, X86::AX);
      load(X86::MOV16rm, X86::SI, X86::BX, Words);
      setWord(X86::CX, Count);
      op(X86::CLD);
      op(X86::REP_MOVSW_16);
    }
    EmitArgumentMetadata16();
    EmitTargetEntry16();
    EmitTargetRegistersAndIret();

    // B=1: the same layout uses full ESP/ESI/EDI for every stack access.
    Streamer.emitLabel(B1Entry);
    regs(X86::MOV16rr, X86::BX, X86::SI);
    load(X86::MOV16rm, X86::AX, X86::BX, TargetSS);
    regs(X86::MOV16sr, X86::ES, X86::AX);
    load(X86::MOV32rm, X86::EDI, X86::BX, TargetESP);
    if (Count) {
      load(X86::MOV16rm, X86::AX, X86::BX, Words + 2);
      regs(X86::MOV16sr, X86::DS, X86::AX);
      load(X86::MOV16rm, X86::SI, X86::BX, Words);
      regs(X86::MOVZX32rr16, X86::ESI, X86::SI);
      Emit(MCInstBuilder(X86::MOV32ri).addReg(X86::ECX).addImm(Count));
      op(X86::CLD);
      op(X86::REP_MOVSW_32);
    }
    EmitArgumentMetadata32();
    EmitTargetEntry32();
    EmitTargetRegistersAndIret();

    // RETF arrives with SS:ESP at the argument base. Capture FLAGS before
    // disabling interrupts, then save all output state in the free 38-byte
    // region below that base. This layout is also the public register image.
    Streamer.emitLabel(ReturnPad);
    op(X86::PUSHF16);
    op(X86::CLI);
    for (unsigned Opcode : {X86::PUSHGS16, X86::PUSHFS16, X86::PUSHES16,
                            X86::PUSHDS16})
      op(Opcode);
    for (MCRegister Reg : {X86::EBP, X86::EDI, X86::ESI, X86::EDX,
                           X86::ECX, X86::EBX, X86::EAX})
      reg(X86::PUSH32r, Reg);
    regs(X86::MOV16rs, X86::AX, X86::SS);
    regs(X86::LAR32rr, X86::EAX, X86::AX);
    Emit(MCInstBuilder(X86::TEST32ri).addReg(X86::EAX).addImm(0x400000));
    branchIf(X86::COND_NE, B1Return);

    // B=0 return: metadata is addressed through low SP and low BX; the full
    // high ESP value remains untouched until the six-byte LSS load.
    regs(X86::MOV16rr, X86::BX, X86::SP);
    Emit(MCInstBuilder(X86::ADD16ri)
             .addReg(X86::BX).addReg(X86::BX)
             .addImm(OutputBytes + Count * 2));
    op(X86::PUSHSS16);
    op(X86::POPDS16);
    load(X86::MOV16rm, X86::AX, X86::BX,
         MetadataRegisters + 2);
    regs(X86::MOV16sr, X86::ES, X86::AX);
    load(X86::MOV16rm, X86::DI, X86::BX, MetadataRegisters);
    regs(X86::MOV16rr, X86::SI, X86::SP);
    setWord(X86::CX, OutputBytes / 2);
    op(X86::CLD);
    op(X86::REP_MOVSW_16);
    load(X86::MOV16rm, X86::SI, X86::BX, MetadataRecord);
    Emit(mem(MCInstBuilder(X86::LSS32rm).addReg(X86::ESP), X86::BX,
             MetadataMonitorESP));
    branch(X86::JMP_1, Returned);

    // B=1 return: full ESP and EBX locate the SS-relative metadata and output
    // image, including when both are above the first 64KB of the segment.
    Streamer.emitLabel(B1Return);
    regs(X86::MOV32rr, X86::EBX, X86::ESP);
    Emit(MCInstBuilder(X86::ADD32ri)
             .addReg(X86::EBX).addReg(X86::EBX)
             .addImm(OutputBytes + Count * 2));
    op(X86::PUSHSS16);
    op(X86::POPDS16);
    load(X86::MOV16rm, X86::AX, X86::EBX,
         MetadataRegisters + 2);
    regs(X86::MOV16sr, X86::ES, X86::AX);
    load(X86::MOV16rm, X86::DI, X86::EBX, MetadataRegisters);
    regs(X86::MOVZX32rr16, X86::EDI, X86::DI);
    regs(X86::MOV32rr, X86::ESI, X86::ESP);
    Emit(MCInstBuilder(X86::MOV32ri)
             .addReg(X86::ECX).addImm(OutputBytes / 2));
    op(X86::CLD);
    op(X86::REP_MOVSW_32_IA16);
    load(X86::MOV16rm, X86::SI, X86::EBX, MetadataRecord);
    Emit(mem(MCInstBuilder(X86::LSS32rm).addReg(X86::ESP), X86::EBX,
             MetadataMonitorESP));
    branch(X86::JMP_1, Returned);

    Streamer.emitLabel(Returned);
    for (unsigned Opcode : {X86::POPGS16, X86::POPFS16, X86::POPES16,
                            X86::POPDS16})
      op(Opcode);
    for (MCRegister Reg : llvm::reverse(Saved))
      reg(X86::POP32r, Reg);
    op(X86::POPF16);
    op(X86::CLD);
  }

private:
  void emitFirmware32Stack(bool IsFarCall) {
    static constexpr MCPhysReg Saved[] = {
        X86::EAX, X86::EBX, X86::ECX, X86::EDX, X86::ESI, X86::EDI, X86::EBP};
    // The call record and stub patch points match the Clang IA16 stack-call
    // staging record for both IRET and RETF variants.
    constexpr unsigned RegisterImage = 10, InputFlags = 46, Target = 48;
    constexpr unsigned ReturnStub = 52, Continuation = 120;
    constexpr unsigned StubStack = ReturnStub + 59;
    constexpr unsigned UserRegisters = 124;
    constexpr unsigned RegisterBytes = 36;
    const unsigned BootstrapBytes = RegisterBytes + (IsFarCall ? 10 : 12);
    MCSymbol *Returned = Context.createTempSymbol();
    auto CopyRegisterImage = [&] {
      setWord(X86::CX, RegisterBytes / 2 + 1);
      op(X86::CLD);
      op(X86::REP_MOVSW_16);
    };

    op(X86::PUSHF16);
    op(X86::CLI);
    for (MCRegister Reg : Saved)
      reg(X86::PUSH32r, Reg);
    for (unsigned Opcode : {X86::PUSHDS16, X86::PUSHES16, X86::PUSHFS16,
                            X86::PUSHGS16})
      op(Opcode);

    // Bind the executable return record to this invocation's monitor stack
    // and to the continuation in the monitor's current code segment.
    store(X86::MOV32mr, X86::SI, StubStack, X86::ESP);
    Emit(mem(MCInstBuilder(X86::MOV16mi), X86::SI, Continuation)
             .addExpr(MCSymbolRefExpr::create(Returned, Context)));
    regs(X86::MOV16rs, X86::AX, X86::CS);
    store(X86::MOV16mr, X86::SI, Continuation + 2, X86::AX);

    // Access the user's far image inside the pseudo so the copy itself
    // cannot expose segment-register changes to the C caller.
    regs(X86::MOV16rr, X86::BX, X86::SI);
    load(X86::LEA16r, X86::DI, X86::BX, RegisterImage, 0);
    op(X86::PUSHSS16);
    op(X86::POPES16);
    load(X86::MOV16rm, X86::AX, X86::BX, UserRegisters + 2);
    regs(X86::MOV16sr, X86::DS, X86::AX);
    load(X86::MOV16rm, X86::SI, X86::BX, UserRegisters);
    CopyRegisterImage();
    regs(X86::MOV16rr, X86::SI, X86::BX);

    emitForeignStackArguments();
    load(X86::MOV16rm, X86::DI, X86::SI, 2);
    wordImm(X86::SUB16ri8, X86::DI, BootstrapBytes);
    regs(X86::MOV16rr, X86::BX, X86::SI);
    load(X86::LEA16r, X86::SI, X86::BX, RegisterImage, 0);
    op(X86::PUSHSS16);
    op(X86::POPDS16);
    setWord(X86::CX, RegisterBytes / 2);
    op(X86::CLD);
    op(X86::REP_MOVSW_16);
    regs(X86::MOV16rr, X86::SI, X86::BX);

    // DI now follows the full register image. Both operations use a hidden
    // six-byte IRET entry frame to establish input FLAGS. The interrupt
    // variant then exposes its ordinary three-word IRET return frame. The
    // procedure variant exposes only the two-word RETF return frame.
    for (int Offset : {0, 2}) {
      load(X86::MOV16rm, X86::AX, X86::SI, Target + Offset);
      store(X86::MOV16mr, X86::DI, Offset, X86::AX, X86::ES);
    }
    load(X86::MOV16rm, X86::AX, X86::SI, InputFlags);
    wordImm(X86::AND16ri, X86::AX, 0x0fd5);
    wordImm(X86::OR16ri8, X86::AX, 2);
    if (IsFarCall) {
      wordImm(X86::AND16ri, X86::AX, 0xfcff);
      store(X86::MOV16mr, X86::DI, 4, X86::AX, X86::ES);
    } else {
      store(X86::MOV16mr, X86::DI, 10, X86::AX, X86::ES);
      wordImm(X86::AND16ri, X86::AX, 0xfcff);
      store(X86::MOV16mr, X86::DI, 4, X86::AX, X86::ES);
    }
    load(X86::LEA16r, X86::AX, X86::SI, ReturnStub, 0);
    store(X86::MOV16mr, X86::DI, 6, X86::AX, X86::ES);
    regs(X86::MOV16rs, X86::AX, X86::SS);
    store(X86::MOV16mr, X86::DI, 8, X86::AX, X86::ES);

    wordImm(X86::SUB16ri8, X86::DI, RegisterBytes);
    load(X86::MOV16rm, X86::DX, X86::SI, 0);
    regs(X86::MOV16sr, X86::SS, X86::DX);
    regs(X86::MOV16rr, X86::SP, X86::DI);
    for (MCRegister Reg : Saved)
      reg(X86::POP32r, Reg);
    for (unsigned Opcode : {X86::POPDS16, X86::POPES16, X86::POPFS16,
                            X86::POPGS16})
      op(Opcode);
    op(X86::IRET16);

    // The stub restored the monitor's stack and left DI pointing at the
    // record containing the handler's captured state.
    Streamer.emitLabel(Returned);
    regs(X86::MOV16rr, X86::BX, X86::DI);
    load(X86::LEA16r, X86::SI, X86::BX, RegisterImage, 0);
    op(X86::PUSHSS16);
    op(X86::POPDS16);
    load(X86::MOV16rm, X86::AX, X86::BX, UserRegisters + 2);
    regs(X86::MOV16sr, X86::ES, X86::AX);
    load(X86::MOV16rm, X86::DI, X86::BX, UserRegisters);
    CopyRegisterImage();
    for (unsigned Opcode : {X86::POPGS16, X86::POPFS16, X86::POPES16,
                            X86::POPDS16})
      op(Opcode);
    for (MCRegister Reg : llvm::reverse(Saved))
      reg(X86::POP32r, Reg);
    op(X86::POPF16);
    op(X86::CLD);
  }

public:
  void emitRealModeContext32(MCRegister ContextRegister) {
    // Keep the physical 386 registers inside MC emission. IA16 register
    // allocation and machine verification do not expose the GR32 class.
    constexpr unsigned FrameBytes = 42;
    if (ContextRegister != X86::SI)
      regs(X86::MOV16rr, X86::SI, ContextRegister);
    op(X86::CLI);
    load(X86::MOV16rm, X86::DX, X86::SI, FrameBytes + 2);
    load(X86::MOV16rm, X86::DI, X86::SI, FrameBytes);
    regs(X86::MOV16sr, X86::ES, X86::DX);
    wordImm(X86::SUB16ri8, X86::DI, FrameBytes);

    for (unsigned Offset = 0; Offset + 4 <= FrameBytes; Offset += 4) {
      load(X86::MOV32rm, X86::EAX, X86::SI, Offset);
      store(X86::MOV32mr, X86::DI, Offset, X86::EAX, X86::ES);
    }
    load(X86::MOV16rm, X86::AX, X86::SI, FrameBytes - 2);
    store(X86::MOV16mr, X86::DI, FrameBytes - 2, X86::AX, X86::ES);

    regs(X86::MOV16sr, X86::SS, X86::DX);
    regs(X86::MOVZX32rr16, X86::ESP, X86::DI);
    for (MCRegister Reg :
         {X86::EAX, X86::EBX, X86::ECX, X86::EDX, X86::ESI, X86::EDI, X86::EBP})
      reg(X86::POP32r, Reg);
    for (unsigned Opcode : {X86::POPDS16, X86::POPES16, X86::POPFS16,
                            X86::POPGS16})
      op(Opcode);
    op(X86::IRET16);
  }

  void emitRegisterFrame(unsigned Vector, unsigned Variant, unsigned ImageAS,
                         bool Has386) {
    bool FarCall = Variant & 1, ChainCall = Variant & 2;
    bool PushWord = Variant & 4, DirectState = Variant & 8;
    bool LocalTarget = Variant & 16;
    bool DSImage = ImageAS == 0, FarImage = ImageAS == 3;
    MCRegister ImageSegment = FarImage ? X86::ES : DSImage ? 0 : X86::SS;
    // Ordinary INT calls use zero-extended index inputs on 386+, and
    // need to restore the caller's high halves even if the handler changes
    // them. Saved-vector chains and far calls retain their existing ABI.
    const bool Wide = Has386 && !FarCall;
    const unsigned RegisterBytes = Wide ? 4 : 2;
    const unsigned PushReg = Wide ? X86::PUSH32r : X86::PUSH16r;
    const unsigned PopReg = Wide ? X86::POP32r : X86::POP16r;
    auto CallerReg = [&](MCRegister Word) {
      return Wide ? getX86SubSuperRegister(Word, 32) : Word;
    };
    if (ChainCall)
      op(X86::PUSHF16);
    for (MCRegister Reg :
         {X86::AX, X86::BX, X86::CX, X86::DX, X86::DI, X86::BP})
      reg(PushReg, CallerReg(Reg));
    op(X86::PUSHDS16);
    op(X86::PUSHES16);
    reg(PushReg, CallerReg(X86::SI));
    if (PushWord) {
      if (DirectState)
        reg(X86::PUSH16r, X86::AX);
      else
        pushMem(X86::SI, 20);
    }
    if (ChainCall) {
      pushMem(X86::SI, 18);
      reg(X86::POP16r, X86::AX);
      wordImm(X86::AND16ri, X86::AX, 0xfcff);
      reg(X86::PUSH16r, X86::AX);
      op(X86::POPF16);
      pushMem(X86::SI, 18);
    }

    MCSymbol *Returned = nullptr;
    if (FarCall) {
      Returned = Context.createTempSymbol();
      MCSymbol *Target = Context.createTempSymbol();
      op(X86::PUSHCS16);
      branch(X86::CALLpcrel16, Target);
      branch(X86::JMP_1, Returned);
      Streamer.emitLabel(Target);
      pushMem(LocalTarget ? X86::BX : X86::SI, LocalTarget ? 2 : 22);
      pushMem(LocalTarget ? X86::BX : X86::SI, LocalTarget ? 0 : 20);
    }
    if (FarImage)
      regs(X86::MOV16sr, X86::ES, X86::BX);
    load(X86::MOV16rm, X86::AX, X86::SI, 0, ImageSegment);
    load(X86::MOV16rm, X86::BX, X86::SI, 2, ImageSegment);
    load(X86::MOV16rm, X86::CX, X86::SI, 4, ImageSegment);
    load(X86::MOV16rm, X86::DX, X86::SI, 6, ImageSegment);
    loadIndexWord(X86::DI, X86::SI, 10, Wide, ImageSegment);
    loadIndexWord(X86::BP, X86::SI, 12, Wide, ImageSegment);
    if (DSImage || FarImage) {
      // Leave the segment addressing the image usable through the last load.
      load(X86::MOV16sm, DSImage ? X86::ES : X86::DS, X86::SI,
           DSImage ? 16 : 14, ImageSegment);
      pushMem(X86::SI, 8, ImageSegment);
      load(X86::MOV16sm, DSImage ? X86::DS : X86::ES, X86::SI,
           DSImage ? 14 : 16, ImageSegment);
      reg(X86::POP16r, X86::SI);
      if (Wide)
        regs(X86::MOVZX32rr16, X86::ESI, X86::SI);
    } else {
      load(X86::MOV16sm, X86::DS, X86::SI, 14);
      load(X86::MOV16sm, X86::ES, X86::SI, 16);
      loadIndexWord(X86::SI, X86::SI, 8, Wide);
    }
    if (FarCall) {
      op(X86::LRET16);
      Streamer.emitLabel(Returned);
    } else {
      Emit(MCInstBuilder(X86::INT).addImm(Vector));
    }

    op(X86::PUSHF16);
    op(X86::PUSHES16);
    op(X86::PUSHDS16);
    for (MCRegister Reg :
         {X86::BP, X86::DI, X86::SI, X86::DX, X86::CX, X86::BX, X86::AX})
      reg(X86::PUSH16r, Reg);
    unsigned SavedSIOffset = PushWord ? 22 : 20;
    regs(X86::MOV16rr, X86::BP, X86::SP);
    load(X86::MOV16rm, X86::SI, X86::BP, SavedSIOffset);
    op(X86::CLD);
    regs(X86::MOV16rr, X86::DI, X86::SI);
    regs(X86::MOV16rr, X86::SI, X86::BP);
    op(X86::PUSHSS16);
    op(X86::POPDS16);
    if (DSImage || FarImage) {
      const unsigned SavedSegmentOffset =
          DSImage ? RegisterBytes + 2 : 5 * RegisterBytes + 4;
      pushMem(X86::BP, SavedSIOffset + SavedSegmentOffset);
    } else
      op(X86::PUSHSS16);
    op(X86::POPES16);
    setWord(X86::CX, 10);
    op(X86::REP_MOVSW_16);
    if (DirectState)
      load(X86::LEA16r, X86::SP, X86::BP, SavedSIOffset, 0);
    else
      wordImm(X86::ADD16ri8, X86::SP, SavedSIOffset);
    reg(PopReg, CallerReg(X86::SI));
    op(X86::POPES16);
    op(X86::POPDS16);
    for (MCRegister Reg :
         {X86::BP, X86::DI, X86::DX, X86::CX, X86::BX, X86::AX})
      reg(PopReg, CallerReg(Reg));
    if (ChainCall) {
      op(X86::POPF16);
      op(X86::CLD);
    }
  }

  void emitScalarInterrupt(unsigned Vector, bool PushWord) {
    reg(X86::PUSH16r, X86::BP);
    reg(X86::PUSH16r, X86::SI);
    op(X86::PUSHDS16);
    op(X86::PUSHES16);
    if (PushWord)
      pushMem(X86::SI, 10);
    load(X86::MOV16rm, X86::BP, X86::SI, 0);
    load(X86::MOV16sm, X86::DS, X86::SI, 4);
    load(X86::MOV16sm, X86::ES, X86::SI, 6);
    load(X86::MOV16rm, X86::BX, X86::SI, 8);
    load(X86::MOV16rm, X86::SI, X86::SI, 2);
    Emit(MCInstBuilder(X86::INT).addImm(Vector));

    // Record segment and frame-pointer outputs without exposing their
    // temporary values to register allocation. Other outputs remain in GPRs.
    reg(X86::PUSH16r, X86::AX);
    op(X86::PUSHF16);
    op(X86::PUSHES16);
    op(X86::PUSHDS16);
    reg(X86::PUSH16r, X86::BP);
    reg(X86::PUSH16r, X86::SI);
    regs(X86::MOV16rr, X86::BP, X86::SP);
    load(X86::MOV16rm, X86::SI, X86::BP, PushWord ? 18 : 16);
    reg(X86::POP16r, X86::AX);
    for (int Offset : {0, 4, 6, 8})
      popMem(X86::SI, Offset);
    regs(X86::MOV16rr, X86::SI, X86::AX);
    reg(X86::POP16r, X86::AX);
    if (PushWord)
      reg(X86::POP16r, X86::BP);
    op(X86::POPES16);
    op(X86::POPDS16);
    reg(X86::POP16r, X86::BP);
    reg(X86::POP16r, X86::BP);
    op(X86::CLD);
  }
};

} // namespace llvm

#endif
