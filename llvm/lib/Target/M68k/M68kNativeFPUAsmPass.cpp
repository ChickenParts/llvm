//===-- M68kNativeFPUAsmPass.cpp - Native FPU inline asm fixups ------------===
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "M68k.h"
#include "M68kInstrBuilder.h"
#include "M68kInstrInfo.h"
#include "M68kSubtarget.h"
#include "llvm/CodeGen/MachineFunctionPass.h"
#include "llvm/CodeGen/MachineInstrBuilder.h"
#include "llvm/CodeGen/MachineRegisterInfo.h"
#include "llvm/CodeGen/TargetOpcodes.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/IR/InlineAsm.h"
#include "llvm/IR/Instructions.h"
#include "llvm/Support/Alignment.h"
#include "llvm/Support/Compiler.h"
#include "llvm/Support/Debug.h"

using namespace llvm;

#define DEBUG_TYPE "m68k-native-fpu-asm"

namespace {
class M68kNativeFPUAsm final : public MachineFunctionPass {
public:
  static char ID;

  M68kNativeFPUAsm() : MachineFunctionPass(ID) {}

  StringRef getPassName() const override {
    return "M68k native FPU inline assembly fixups";
  }

  void getAnalysisUsage(AnalysisUsage &AU) const override {
    AU.setPreservesCFG();
    MachineFunctionPass::getAnalysisUsage(AU);
  }

  bool runOnMachineFunction(MachineFunction &MF) override;

private:
  bool fixInlineAsm(MachineInstr &MI, MachineFunction &MF,
                    const M68kSubtarget &STI);
  bool materializeArithmetic(MachineInstr &MI, MachineFunction &MF,
                             const M68kSubtarget &STI);
};
} // namespace

char M68kNativeFPUAsm::ID = 0;

INITIALIZE_PASS(M68kNativeFPUAsm, DEBUG_TYPE,
                "M68k native FPU inline assembly fixups", false, false)

FunctionPass *llvm::createM68kNativeFPUAsmPass() {
  return new M68kNativeFPUAsm();
}

PreservedAnalyses M68kNativeFPUAsmPass::run(
    MachineFunction &MF, MachineFunctionAnalysisManager &) {
  M68kNativeFPUAsm LegacyPass;
  if (!LegacyPass.runOnMachineFunction(MF))
    return PreservedAnalyses::all();
  return getMachineFunctionPassPreservedAnalyses().preserveSet<CFGAnalyses>();
}

static bool containsRegister(StringRef Asm, StringRef RegName) {
  for (size_t Pos = Asm.find(RegName); Pos != StringRef::npos;
       Pos = Asm.find(RegName, Pos + RegName.size())) {
    const bool LeftBoundary =
        Pos == 0 || (!isAlnum(Asm[Pos - 1]) && Asm[Pos - 1] != '_');
    const size_t End = Pos + RegName.size();
    const bool RightBoundary =
        End == Asm.size() || (!isAlnum(Asm[End]) && Asm[End] != '_');
    if (LeftBoundary && RightBoundary)
      return true;
  }
  return false;
}

static bool getNonvolatileFrameStore(const MachineInstr &MI, Register Reg,
                                     bool IsDouble, int &FI,
                                     int64_t &Offset) {
  const unsigned Opcode = IsDouble ? M68k::FMOVE64fp_p : M68k::FMOVE32fp_p;
  if (MI.getOpcode() != Opcode || MI.getNumOperands() < 3 ||
      !MI.getOperand(0).isImm() || !MI.getOperand(1).isFI() ||
      !MI.getOperand(2).isReg() || MI.getOperand(2).getReg() != Reg ||
      MI.memoperands_empty())
    return false;

  for (const MachineMemOperand *MMO : MI.memoperands())
    if (MMO->isVolatile() || MMO->isAtomic())
      return false;

  FI = MI.getOperand(1).getIndex();
  Offset = MI.getOperand(0).getImm();
  return true;
}

static MachineInstrBuilder addWordFrameReference(
    MachineInstrBuilder MIB, MachineFunction &MF, int FI, int64_t Offset,
    MachineMemOperand::Flags Flags, const MMOMetadata &Metadata = MMOMetadata()) {
  const MachineFrameInfo &MFI = MF.getFrameInfo();
  const Align Alignment = commonAlignment(MFI.getObjectAlign(FI), Offset);
  MachineMemOperand *MMO = MF.getMachineMemOperand(
      MachinePointerInfo::getFixedStack(MF, FI, Offset), Flags, 4, Alignment,
      Metadata);
  return MIB.addImm(Offset).addFrameIndex(FI).addMemOperand(MMO);
}

static MachineInstrBuilder addWordFrameReference(
    MachineInstrBuilder MIB, int FI, int64_t Offset,
    MachineMemOperand *MMO) {
  return MIB.addImm(Offset).addFrameIndex(FI).addMemOperand(MMO);
}

static bool replaceFPFrameStoreWithTypedCopy(MachineInstr &StoreMI,
                                             MachineFunction &MF,
                                             const TargetInstrInfo &TII,
                                             int TypedFI, Register FPValue,
                                             unsigned Bytes, DebugLoc DL) {
  int DestFI;
  int64_t DestOffset;
  if (!getNonvolatileFrameStore(StoreMI, FPValue, Bytes == 8, DestFI,
                                DestOffset) ||
      DestOffset < 0 || DestFI == TypedFI)
    return false;

  MachineFrameInfo &MFI = MF.getFrameInfo();
  const int64_t ObjectSize = MFI.getObjectSize(DestFI);
  if (ObjectSize < 0 || ObjectSize < Bytes ||
      DestOffset > ObjectSize - Bytes || StoreMI.memoperands().size() != 1)
    return false;

  MachineMemOperand *DestMMO = StoreMI.memoperands().front();
  if (!DestMMO->getSize().isPrecise() ||
      DestMMO->getSize() != static_cast<uint64_t>(Bytes) ||
      !DestMMO->isStore() || DestMMO->getRanges() ||
      DestMMO->getOffset() != DestOffset)
    return false;
  if (const PseudoSourceValue *PSV = DestMMO->getPseudoValue()) {
    const auto *FixedStack = dyn_cast<FixedStackPseudoSourceValue>(PSV);
    if (!FixedStack || FixedStack->getFrameIndex() != DestFI)
      return false;
  } else if (!isa_and_nonnull<AllocaInst>(DestMMO->getValue())) {
    return false;
  }

  MachineBasicBlock &MBB = *StoreMI.getParent();
  MachineBasicBlock::iterator Insert = StoreMI.getIterator();

  // The typed materialization is a private, correctly rounded byte image of
  // FPValue. Copy its big-endian words to this exact stack destination at the
  // original store position, avoiding another FMOVE and preserving FPSR.
  for (unsigned Offset = 0; Offset != Bytes; Offset += 4) {
    Register Word = MF.getRegInfo().createVirtualRegister(&M68k::XR32RegClass);
    auto Load = BuildMI(MBB, Insert, DL, TII.get(M68k::MOVM32mp_P), Word);
    addWordFrameReference(Load, MF, TypedFI, Offset,
                          MachineMemOperand::MOLoad);

    auto Store = BuildMI(MBB, Insert, DL, TII.get(M68k::MOVM32pm_P));
    MachineMemOperand *WordMMO =
        MF.getMachineMemOperand(DestMMO, Offset, /*Size=*/4);
    addWordFrameReference(Store, DestFI, DestOffset + Offset, WordMMO)
        .addReg(Word);
  }

  StoreMI.eraseFromParent();
  return true;
}

bool M68kNativeFPUAsm::runOnMachineFunction(MachineFunction &MF) {
  const auto &STI = MF.getSubtarget<M68kSubtarget>();
  if (!STI.usesNativeFPU())
    return false;

  bool Changed = false;
  for (MachineBasicBlock &MBB : MF) {
    for (auto I = MBB.begin(); I != MBB.end();) {
      MachineInstr &MI = *I;
      if (MI.isInlineAsm()) {
        Changed |= fixInlineAsm(MI, MF, STI);
        // fixInlineAsm can replace following frame-index stores. Recompute
        // the next iterator from the surviving inline asm rather than using a
        // pre-incremented iterator that may have been erased.
        I = std::next(MI.getIterator());
      } else {
        // At -O0, stack expansion of raw argument bitcasts may leave an
        // unused FP reload from a compiler temporary. Such a reload can
        // incorrectly signal and quiet an sNaN even though its value and
        // FPSR result are dead. Remove only nonvolatile temporary reloads in
        // functions whose strict inputs were explicitly prepared as raw bits.
        if (STI.usesHardFloatABI() &&
            MF.getFunction().hasFnAttribute("m68k-raw-fp-bits") &&
            (MI.getOpcode() == M68k::FMOVE32pfp ||
             MI.getOpcode() == M68k::FMOVE64pfp) &&
            MI.getOperand(0).isReg() &&
            MI.getOperand(0).getReg().isVirtual() &&
            MF.getRegInfo().use_nodbg_empty(MI.getOperand(0).getReg()) &&
            !MI.memoperands_empty() &&
            llvm::all_of(MI.memoperands(), [](const MachineMemOperand *MMO) {
              return !MMO->isVolatile() && !MMO->isAtomic();
            })) {
          bool Temporary = false, DeadFPS = false;
          for (const MachineOperand &MO : MI.operands()) {
            if (MO.isFI() && !MF.getFrameInfo().isFixedObjectIndex(MO.getIndex()))
              Temporary = true;
            if (MO.isReg() && MO.isDef() && MO.getReg() == M68k::FPS &&
                MO.isDead())
              DeadFPS = true;
          }
          if (Temporary && DeadFPS) {
            I = MI.eraseFromParent();
            Changed = true;
            continue;
          }
        }
        if (MI.getOpcode() == M68k::FPROUND64to32) {
          MachineRegisterInfo &MRI = MF.getRegInfo();
          const TargetInstrInfo &TII = *STI.getInstrInfo();
          const DebugLoc DL = MI.getDebugLoc();
          const Register Result = MI.getOperand(0).getReg();
          const Register Input = MI.getOperand(1).getReg();
          int FI = MF.getFrameInfo().CreateStackObject(4, Align(4), false);
          auto Store = BuildMI(MBB, I, DL, TII.get(M68k::FMOVE_F64_TO_S32));
          M68k::addFrameReference(Store, FI).addReg(Input);
          Register SavedFPSR = MRI.createVirtualRegister(&M68k::DR32RegClass);
          BuildMI(MBB, I, DL, TII.get(M68k::FMOVE32d_fpcs), SavedFPSR)
              .addReg(M68k::FPS);
          auto Load = BuildMI(MBB, I, DL, TII.get(M68k::FMOVE32pfp), Result);
          M68k::addFrameReference(Load, FI);
          BuildMI(MBB, I, DL, TII.get(M68k::FMOVE32fpcs_d), M68k::FPS)
              .addReg(SavedFPSR);
          I = MI.eraseFromParent();
          Changed = true;
          continue;
        }
        Changed |= materializeArithmetic(MI, MF, STI);
        ++I;
      }
    }
  }
  return Changed;
}

bool M68kNativeFPUAsm::materializeArithmetic(MachineInstr &MI,
                                            MachineFunction &MF,
                                            const M68kSubtarget &STI) {
  // Rounded register operations narrow the significand but retain the wider
  // exponent range. Materialize every result at its declared memory width
  // before it can feed another operation or escape through the ABI.
  bool IsDouble;
  switch (MI.getOpcode()) {
  case M68k::FSADD32fp_fp:
  case M68k::FSSUB32fp_fp:
  case M68k::FSSQRT32fp_fp:
  case M68k::STRICT_FSADD32:
  case M68k::STRICT_FSSUB32:
  case M68k::STRICT_FSSQRT32:
  case M68k::FMOVE_SI32_TO_F32:
    IsDouble = false;
    break;
  case M68k::FDADD64fp_fp:
  case M68k::FDSUB64fp_fp:
  case M68k::FDSQRT64fp_fp:
  case M68k::STRICT_FDADD64:
  case M68k::STRICT_FDSUB64:
  case M68k::STRICT_FDSQRT64:
  case M68k::FMOVE_SI32_TO_F64:
    IsDouble = true;
    break;
  default:
    return false;
  }
  MachineRegisterInfo &MRI = MF.getRegInfo();
  MachineOperand &Def = MI.getOperand(0);
  Register Result = Def.getReg();
  Register Raw = MRI.createVirtualRegister(MRI.getRegClass(Result));
  Def.setReg(Raw);
  const TargetInstrInfo &TII = *STI.getInstrInfo();
  MachineBasicBlock &MBB = *MI.getParent();
  auto Insert = std::next(MI.getIterator());
  const DebugLoc DL = MI.getDebugLoc();
  int FI =
      MF.getFrameInfo().CreateStackObject(IsDouble ? 8 : 4, Align(4), false);
  auto Store = BuildMI(MBB, Insert, DL,
                       TII.get(IsDouble ? M68k::FMOVE64fp_p : M68k::FMOVE32fp_p));
  M68k::addFrameReference(Store, FI).addReg(Raw);
  Register SavedFPSR = MRI.createVirtualRegister(&M68k::DR32RegClass);
  BuildMI(MBB, Insert, DL, TII.get(M68k::FMOVE32d_fpcs), SavedFPSR)
      .addReg(M68k::FPS);
  auto Load = BuildMI(MBB, Insert, DL,
                      TII.get(IsDouble ? M68k::FMOVE64pfp : M68k::FMOVE32pfp),
                      Result);
  M68k::addFrameReference(Load, FI);
  BuildMI(MBB, Insert, DL, TII.get(M68k::FMOVE32fpcs_d), M68k::FPS)
      .addReg(SavedFPSR);
  return true;
}

bool M68kNativeFPUAsm::fixInlineAsm(MachineInstr &MI, MachineFunction &MF,
                                  const M68kSubtarget &STI) {
  MachineRegisterInfo &MRI = MF.getRegInfo();
  MachineBasicBlock &MBB = *MI.getParent();
  const TargetInstrInfo &TII = *STI.getInstrInfo();
  const DebugLoc DL = MI.getDebugLoc();

  StringRef Asm = MI.getOperand(InlineAsm::MIOp_AsmString).getSymbolName();
  const std::string LowerAsm = Asm.lower();
  Asm = LowerAsm;

  bool HasFPS = containsRegister(Asm, "fps") || containsRegister(Asm, "fpsr");
  bool HasFPC = containsRegister(Asm, "fpc") || containsRegister(Asm, "fpcr");
  bool HasFPURegister = false;
  struct FPOutputInfo {
    unsigned OperandNo;
    Register Reg;
    const TargetRegisterClass *RC;
    unsigned TiedUseOperandNo;
  };
  SmallVector<FPOutputInfo, 4> FPOutputs;

  // Inline-asm's operand list alternates a Flag immediate with the operands
  // described by that flag. The flag carries the class chosen by constraint
  // lowering, so use it to identify a declared float/double output.
  for (unsigned OpNo = InlineAsm::MIOp_FirstOperand;
       OpNo < MI.getNumOperands();) {
    if (!MI.getOperand(OpNo).isImm())
      break;
    InlineAsm::Flag Flag(MI.getOperand(OpNo++).getImm());
    for (unsigned N = 0; N != Flag.getNumOperandRegisters() &&
                         OpNo < MI.getNumOperands();
         ++N, ++OpNo) {
      MachineOperand &MO = MI.getOperand(OpNo);
      if (!MO.isReg() || !MO.getReg())
        continue;
      Register Reg = MO.getReg();
      if (Reg.isPhysical())
        continue;
      const TargetRegisterClass *RC = MRI.getRegClass(Reg);
      if (M68k::FPDR32RegClass.hasSubClassEq(RC) ||
          M68k::FPDR64RegClass.hasSubClassEq(RC)) {
        HasFPURegister = true;
        if (MO.isDef() && (Flag.isRegDefKind() ||
                           Flag.isRegDefEarlyClobberKind())) {
          unsigned TiedUseOperandNo = MI.getNumOperands();
          if (MO.isTied())
            TiedUseOperandNo = MI.findTiedOperandIdx(OpNo);
          FPOutputs.push_back({OpNo, Reg, RC, TiedUseOperandNo});
        }
      }
    }
  }

  bool Changed = false;
  auto AddImplicitReg = [&](Register Reg, bool IsDef) {
    for (const MachineOperand &MO : MI.operands())
      if (MO.isReg() && MO.isImplicit() && MO.getReg() == Reg &&
          MO.isDef() == IsDef)
        return;
    MI.addOperand(MF, MachineOperand::CreateReg(Reg, IsDef, /*isImp=*/true));
    Changed = true;
  };

  // A register-valued FP asm result is held in the 80-bit physical register
  // file. Materialize the type promised by its "=f" output constraint here,
  // before a later FPSR read can observe flags from excess precision.
  auto Insert = std::next(MI.getIterator());
  for (const FPOutputInfo &Output : FPOutputs) {
    const bool IsDouble = M68k::FPDR64RegClass.hasSubClassEq(Output.RC);
    Register RawResult = MRI.createVirtualRegister(Output.RC);
    MachineOperand &DefMO = MI.getOperand(Output.OperandNo);
    if (Output.TiedUseOperandNo != MI.getNumOperands()) {
      MachineOperand &UseMO = MI.getOperand(Output.TiedUseOperandNo);
      // SelectionDAG lowering may seed tied output vregs with copies from
      // their inputs. The typed materialization below becomes the sole
      // definition of each output vreg, so redirect the tied use to the
      // original input and remove that seed. Search the whole contiguous COPY
      // setup: with multiple tied outputs, earlier seed copies are not
      // immediately adjacent to the inline asm. MRI's unique-def lookup is
      // not usable here because the inline asm is itself a second def until
      // this fixup rewrites it.
      Register TiedReg = UseMO.getReg();
      Register TiedInput = TiedReg;
      for (MachineInstr *Seed = MI.getPrevNode(); Seed && Seed->isCopy();) {
        MachineInstr *Prev = Seed->getPrevNode();
        if (Seed->getNumOperands() == 2 && Seed->getOperand(0).isReg() &&
            Seed->getOperand(0).isDef() &&
            Seed->getOperand(0).getReg() == TiedReg &&
            Seed->getOperand(1).isReg()) {
          TiedInput = Seed->getOperand(1).getReg();
          Seed->eraseFromParent();
          break;
        }
        Seed = Prev;
      }

      UseMO.setReg(TiedInput);
    }
    DefMO.setReg(RawResult);
    Register FPOutput = Output.Reg;
    const unsigned Bytes = IsDouble ? 8 : 4;
    const unsigned StoreOpc = IsDouble ? M68k::FMOVE64fp_p : M68k::FMOVE32fp_p;
    const unsigned LoadOpc = IsDouble ? M68k::FMOVE64pfp : M68k::FMOVE32pfp;
    const int FI = MF.getFrameInfo().CreateStackObject(Bytes, Align(4), false);
    auto Store = BuildMI(MBB, Insert, DL, TII.get(StoreOpc));
    M68k::addFrameReference(Store, FI).addReg(RawResult);

    // FDMOVE.x/FSMOVE.x on a 68040/68060 round the significand but keep the
    // extended exponent range. The C float/double boundary also requires the
    // corresponding IEEE exponent range, which is imposed by a typed memory
    // move. Save the store's FPSR result before reloading the rounded value:
    // FMOVE clears the current-exception byte at the start of each
    // instruction, and the following status read must observe the store's
    // rounding/overflow result.
    Register SavedFPSR = MRI.createVirtualRegister(&M68k::DR32RegClass);
    BuildMI(MBB, Insert, DL, TII.get(M68k::FMOVE32d_fpcs), SavedFPSR)
        .addReg(M68k::FPS);
    auto Load = BuildMI(MBB, Insert, DL, TII.get(LoadOpc), FPOutput);
    M68k::addFrameReference(Load, FI);
    BuildMI(MBB, Insert, DL, TII.get(M68k::FMOVE32fpcs_d), M68k::FPS)
        .addReg(SavedFPSR);

    SmallVector<MachineInstr *, 4> FPFrameStores;
    for (MachineInstr &Use : MRI.use_nodbg_instructions(FPOutput)) {
      int DestFI;
      int64_t DestOffset;
      if (getNonvolatileFrameStore(Use, FPOutput, IsDouble, DestFI,
                                   DestOffset))
        FPFrameStores.push_back(&Use);
    }
    for (MachineInstr *Store : FPFrameStores)
      Changed |= replaceFPFrameStoreWithTypedCopy(*Store, MF, TII, FI,
                                                  FPOutput, Bytes,
                                                  Store->getDebugLoc());

    HasFPS = true;
    HasFPC = true;
    Changed = true;
  }

  // Inline assembly has no target instruction descriptor. Add control/status
  // dependencies so scheduling preserves FPCR writes, FPU operations, and
  // FPSR observations. Both sides are modeled for explicit register transfers
  // because assembly templates may read and write the same register.
  if (HasFPURegister) {
    AddImplicitReg(M68k::FPS, /*IsDef=*/false);
    AddImplicitReg(M68k::FPS, /*IsDef=*/true);
    AddImplicitReg(M68k::FPC, /*IsDef=*/false);
  }
  if (HasFPS) {
    AddImplicitReg(M68k::FPS, /*IsDef=*/false);
    AddImplicitReg(M68k::FPS, /*IsDef=*/true);
  }
  if (HasFPC) {
    AddImplicitReg(M68k::FPC, /*IsDef=*/false);
    AddImplicitReg(M68k::FPC, /*IsDef=*/true);
  }

  return Changed;
}
