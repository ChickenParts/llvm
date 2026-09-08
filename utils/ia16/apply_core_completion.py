#!/usr/bin/env python3
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]

def read(p): return (ROOT / p).read_text()
def write(p, s):
    path = ROOT / p
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(s)
def replace_once(p, old, new):
    s = read(p)
    n = s.count(old)
    if n != 1:
        raise RuntimeError(f"{p}: expected one match, found {n}")
    write(p, s.replace(old, new, 1))
def regex_once(p, pattern, repl):
    s = read(p)
    out, n = re.subn(pattern, repl, s, count=1, flags=re.S)
    if n != 1:
        raise RuntimeError(f"{p}: expected one regex match, found {n}")
    write(p, out)

# Keep Clang and LLVM's data layouts identical and add the huge model.
replace_once(
    "llvm/lib/TargetParser/TargetDataLayout.cpp",
    '''  // ABIName encodes the IA-16 memory model: tiny, small, medium, compact, large.
  // Default (empty or "small"/"tiny") uses near (16-bit) pointers for both
  // data (p) and code (p1).
  bool FarData = (ABIName == "compact" || ABIName == "large");
  bool FarCode = (ABIName == "medium" || ABIName == "large");

  std::string Ret = "e-m:e";
  Ret += FarData ? "-p:32:32" : "-p:16:16";
  Ret += FarCode ? "-p1:32:32" : "-p1:16:16";
  Ret += "-p2:16:16-p3:32:32-p4:32:32-p5:16:16-p6:32:32";
''',
    '''  // ABIName encodes the IA-16 memory model: tiny, small, medium, compact,
  // large, or huge. Far and huge pointers are 16:16 values stored on a
  // two-byte boundary, matching Clang's ABI description.
  bool FarData =
      ABIName == "compact" || ABIName == "large" || ABIName == "huge";
  bool FarCode =
      ABIName == "medium" || ABIName == "large" || ABIName == "huge";

  std::string Ret = "e-m:e";
  Ret += FarData ? "-p:32:16" : "-p:16:16";
  Ret += FarCode ? "-p1:32:16" : "-p1:16:16";
  Ret += "-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16";
''')
replace_once(
    "clang/include/clang/Basic/TargetOptions.h",
    '''  /// If given, the IA-16 segmented memory model (tiny, small, medium,
  /// compact, large).
''',
    '''  /// If given, the IA-16 segmented memory model (tiny, small, medium,
  /// compact, large, huge).
''')
replace_once(
    "clang/include/clang/Options/Options.td",
    '''  HelpText<"Select IA-16 segmented memory model (tiny, small, medium, compact, large)">,
  Values<"tiny,small,medium,compact,large">,
''',
    '''  HelpText<"Select IA-16 segmented memory model (tiny, small, medium, compact, large, huge)">,
  Values<"tiny,small,medium,compact,large,huge">,
''')

# Add a default huge-data address-space map.
replace_once(
    "clang/lib/Basic/Targets/X86.h",
    '''static const unsigned IA16FarDataAddrSpaceMap[] = {
    3, // Default -> AS3 (far data)
    0, // opencl_global
    0, // opencl_local
    0, // opencl_constant
    0, // opencl_private
    0, // opencl_generic
    0, // opencl_global_device
    0, // opencl_global_host
    0, // cuda_device
    0, // cuda_constant
    0, // cuda_shared
    0, // sycl_global
    0, // sycl_global_device
    0, // sycl_global_host
    0, // sycl_local
    0, // sycl_private
    0, // ptr32_sptr
    0, // ptr32_uptr
    0, // ptr64
    0, // hlsl_groupshared
    0, // hlsl_constant
    0, // hlsl_private
    0, // hlsl_device
    0, // hlsl_input
    0, // hlsl_push_constant
    0, // wasm_funcref
};
''',
    '''static const unsigned IA16FarDataAddrSpaceMap[] = {
    3, // Default -> AS3 (far data)
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
};

// Huge model: default data pointers use AS4. The backend represents AS4 as a
// normalized 20-bit linear real-mode address in a 32-bit value.
static const unsigned IA16HugeDataAddrSpaceMap[] = {
    4, // Default -> AS4 (huge data)
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
};
''')
regex_once(
    "clang/lib/Basic/Targets/X86.h",
    r'''    // Select address space map based on -mmemory-model= flag\..*?    // Build per-model DataLayout string\.\n''',
    '''    // Select the default data address space for the memory model.
    IA16MemModel = Opts.IA16MemoryModel;
    if (IA16MemModel.empty())
      IA16MemModel = "small";
    StringRef MemModel = IA16MemModel;
    bool HugeData = MemModel == "huge";
    bool FarData = MemModel == "compact" || MemModel == "large" || HugeData;
    if (HugeData) {
      AddrSpaceMap = &IA16HugeDataAddrSpaceMap;
      UseAddrSpaceMapMangling = true;
    } else if (FarData) {
      AddrSpaceMap = &IA16FarDataAddrSpaceMap;
      UseAddrSpaceMapMangling = true;
    } else {
      AddrSpaceMap = &IA16NearDataAddrSpaceMap;
    }
    if (FarData) {
      PointerWidth = 32;
      PointerAlign = 16;
      SizeType = UnsignedLong;
      PtrDiffType = SignedLong;
      IntPtrType = SignedLong;
    }

    // Build per-model DataLayout string.
''')
replace_once(
    "clang/lib/Basic/Targets/X86.h",
    '''    //   tiny/small: p:16:16, p1:16:16 (near data, near code)
    //   medium:     p:16:16, p1:32:32 (near data, far code)
    //   compact:    p:32:32, p1:16:16 (far data, near code)
    //   large:      p:32:32, p1:32:32 (far data, far code)
    {
      bool FarData = (IA16MemModel == "compact" || IA16MemModel == "large");
      bool FarCode = (IA16MemModel == "medium" || IA16MemModel == "large");
''',
    '''    //   tiny/small: p:16:16, p1:16:16 (near data, near code)
    //   medium:     p:16:16, p1:32:16 (near data, far code)
    //   compact:    p:32:16, p1:16:16 (far data, near code)
    //   large/huge: p:32:16, p1:32:16 (wide data, far code)
    {
      bool FarData = IA16MemModel == "compact" || IA16MemModel == "large" ||
                     IA16MemModel == "huge";
      bool FarCode = IA16MemModel == "medium" || IA16MemModel == "large" ||
                     IA16MemModel == "huge";
''')

# Validate the memory-model spelling in the driver rather than silently falling
# back to small in the target-info macro definitions.
replace_once(
    "clang/lib/Driver/ToolChains/Clang.cpp",
    '''  case llvm::Triple::ia16:
    // Forward -mmemory-model= to cc1 for IA-16 targets.
    if (const Arg *A = Args.getLastArg(options::OPT_mmemory_model_EQ))
      A->render(Args, CmdArgs);
    break;
''',
    '''  case llvm::Triple::ia16:
    if (const Arg *A = Args.getLastArg(options::OPT_mmemory_model_EQ)) {
      StringRef Model = A->getValue();
      if (!llvm::StringSwitch<bool>(Model)
               .Cases("tiny", "small", "medium", true)
               .Cases("compact", "large", "huge", true)
               .Default(false))
        D.Diag(diag::err_drv_unsupported_option_argument)
            << A->getSpelling() << Model;
      else
        A->render(Args, CmdArgs);
    }
    break;
''')
replace_once(
    "clang/lib/Basic/Targets/X86.cpp",
    '''  } else if (MemModel == "large") {
    Builder.defineMacro("__LARGE__");
    FarCode = true;
    FarData = true;
  } else {
    // Unknown model, default to small
    Builder.defineMacro("__SMALL__");
  }
''',
    '''  } else if (MemModel == "large") {
    Builder.defineMacro("__LARGE__");
    FarCode = true;
    FarData = true;
  } else if (MemModel == "huge") {
    Builder.defineMacro("__HUGE__");
    Builder.defineMacro("__HUGE_DATA__");
    FarCode = true;
    FarData = true;
  } else {
    llvm_unreachable("invalid IA-16 memory model");
  }
''')

# Define lossless 32-bit and high-byte relocations.
write("llvm/include/llvm/BinaryFormat/ELFRelocs/IA16.def", '''#ifndef ELF_RELOC
#error "ELF_RELOC must be defined"
#endif

ELF_RELOC(R_IA16_NONE,        0)
ELF_RELOC(R_IA16_16,          1)
ELF_RELOC(R_IA16_SEG16,       2)
ELF_RELOC(R_IA16_OFF16,       3)
ELF_RELOC(R_IA16_PC16,        4)
ELF_RELOC(R_IA16_8,           5)
ELF_RELOC(R_IA16_PC8,         6)
ELF_RELOC(R_IA16_SEGRELATIVE, 7)
ELF_RELOC(R_IA16_32,          8)
ELF_RELOC(R_IA16_PC32,        9)
ELF_RELOC(R_IA16_HI8,        10)
''')
replace_once(
    "llvm/lib/Target/X86/MCTargetDesc/X86ELFObjectWriter.cpp",
    '''    case RT64_32:
    case RT64_32S:
      // In small model, 32-bit relocations can be truncated to 16-bit.
      // These arise from data tables, switch jump tables, and debug info.
      return IsPCRel ? ELF::R_IA16_PC16 : ELF::R_IA16_16;
''',
    '''    case RT64_32:
    case RT64_32S:
      // Preserve the complete field. Truncating these relocations corrupts far
      // and huge pointer constants, debug addresses, and 32-bit data tables.
      return IsPCRel ? ELF::R_IA16_PC32 : ELF::R_IA16_32;
''')

write("lld/ELF/Arch/IA16.cpp", r'''//===- IA16.cpp -----------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "OutputSections.h"
#include "Symbols.h"
#include "Target.h"
#include "llvm/BinaryFormat/ELF.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/MathExtras.h"

using namespace llvm;
using namespace llvm::object;
using namespace llvm::support::endian;
using namespace llvm::ELF;
using namespace lld;
using namespace lld::elf;

namespace {
class IA16 final : public TargetInfo {
public:
  IA16(Ctx &ctx);
  RelExpr getRelExpr(RelType type, const Symbol &s,
                     const uint8_t *loc) const override;
  int64_t getImplicitAddend(const uint8_t *buf, RelType type) const override;
  void relocate(uint8_t *loc, const Relocation &rel,
                uint64_t val) const override;

private:
  bool encodeFar(const uint8_t *loc, const Relocation &rel, uint64_t linear,
                 uint16_t &segment, uint16_t &offset) const;
};
} // namespace

IA16::IA16(Ctx &ctx) : TargetInfo(ctx) {
  trapInstr = {0xcc, 0xcc, 0xcc, 0xcc};
  symbolicRel = R_IA16_16;
  defaultMaxPageSize = 1;
  defaultCommonPageSize = 1;
  defaultImageBase = 0;
}

RelExpr IA16::getRelExpr(RelType type, const Symbol &s,
                         const uint8_t *loc) const {
  switch (type) {
  case R_IA16_16:
  case R_IA16_SEG16:
  case R_IA16_OFF16:
  case R_IA16_SEGRELATIVE:
  case R_IA16_8:
  case R_IA16_32:
  case R_IA16_HI8:
    return R_ABS;
  case R_IA16_PC8:
  case R_IA16_PC16:
  case R_IA16_PC32:
    return R_PC;
  default:
    Err(ctx) << getErrorLoc(ctx, loc) << "unknown relocation (" << type
             << ") against symbol " << &s;
    return R_NONE;
  }
}

int64_t IA16::getImplicitAddend(const uint8_t *buf, RelType type) const {
  switch (type) {
  case R_IA16_16:
  case R_IA16_PC16:
  case R_IA16_SEG16:
  case R_IA16_OFF16:
  case R_IA16_SEGRELATIVE:
    return SignExtend64<16>(read16le(buf));
  case R_IA16_8:
  case R_IA16_PC8:
    return SignExtend64<8>(*buf);
  case R_IA16_HI8:
    return uint64_t(*buf) << 8;
  case R_IA16_32:
  case R_IA16_PC32:
    return SignExtend64<32>(read32le(buf));
  default:
    return 0;
  }
}

bool IA16::encodeFar(const uint8_t *loc, const Relocation &rel,
                     uint64_t linear, uint16_t &segment,
                     uint16_t &offset) const {
  constexpr uint64_t MaxRealModeLinear = 0x10ffef;
  if (linear > MaxRealModeLinear) {
    Err(ctx) << getErrorLoc(ctx, loc) << "relocation " << rel.type
             << " resolves outside the 16:16 real-mode address range";
    segment = offset = 0;
    return false;
  }
  if (linear <= 0xfffff) {
    segment = linear >> 4;
    offset = linear & 0xf;
  } else {
    segment = 0xffff;
    offset = linear - 0xffff0;
  }
  return true;
}

void IA16::relocate(uint8_t *loc, const Relocation &rel, uint64_t val) const {
  switch (rel.type) {
  case R_IA16_16:
  case R_IA16_PC16:
    checkIntUInt(ctx, loc, val, 16, rel);
    write16le(loc, val);
    return;
  case R_IA16_SEG16:
  case R_IA16_OFF16: {
    uint16_t segment, offset;
    if (!encodeFar(loc, rel, val, segment, offset))
      return;
    write16le(loc, rel.type == R_IA16_SEG16 ? segment : offset);
    return;
  }
  case R_IA16_SEGRELATIVE: {
    uint64_t base = 0;
    if (auto *d = dyn_cast_or_null<Defined>(rel.sym))
      if (OutputSection *os = d->getOutputSection())
        base = alignDown(os->addr, uint64_t(16));
    if (val < base) {
      Err(ctx) << getErrorLoc(ctx, loc)
               << "segment-relative relocation precedes its segment base";
      return;
    }
    uint64_t offset = val - base;
    checkIntUInt(ctx, loc, offset, 16, rel);
    write16le(loc, offset);
    return;
  }
  case R_IA16_8:
  case R_IA16_PC8:
    checkIntUInt(ctx, loc, val, 8, rel);
    *loc = val;
    return;
  case R_IA16_HI8:
    checkIntUInt(ctx, loc, val, 16, rel);
    *loc = val >> 8;
    return;
  case R_IA16_32:
  case R_IA16_PC32:
    checkIntUInt(ctx, loc, val, 32, rel);
    write32le(loc, val);
    return;
  default:
    Err(ctx) << getErrorLoc(ctx, loc) << "unrecognized relocation " << rel.type;
  }
}

void elf::setIA16TargetInfo(Ctx &ctx) { ctx.target.reset(new IA16(ctx)); }
''')

# Make OMF an explicit generic-symbol object format and remove switch warnings.
replace_once(
    "llvm/lib/MC/MCContext.cpp",
    '''  case MCContext::IsDXContainer:
    break;
  case MCContext::IsSPIRV:
''',
    '''  case MCContext::IsDXContainer:
    break;
  case MCContext::IsOMF:
    return new (Name, *this) MCSymbol(Name, IsTemporary);
  case MCContext::IsSPIRV:
''')
replace_once(
    "llvm/lib/MC/MCObjectFileInfo.cpp",
    '''  case Triple::DXContainer:
  case Triple::UnknownObjectFormat:
''',
    '''  case Triple::DXContainer:
  case Triple::OMF:
  case Triple::UnknownObjectFormat:
''')

# Expand far/huge memcpy and memmove correctly. A memmove uses an explicit
# temporary so overlap is correct even when two segment:offset encodings alias.
write("llvm/lib/Target/X86/X86ExpandCrossASMemcpy.cpp", r'''//===- X86ExpandCrossASMemcpy.cpp - Expand segmented memory transfers -----===//
//
// Expand IA-16 memcpy/memmove involving far or huge pointers before DAG
// lowering. Generic libcalls cannot pass segmented pointers on this target.
//
//===----------------------------------------------------------------------===//

#include "X86.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/IRBuilder.h"
#include "llvm/IR/IntrinsicInst.h"
#include "llvm/Pass.h"
#include "llvm/TargetParser/Triple.h"

using namespace llvm;

namespace {
class X86ExpandCrossASMemcpy : public FunctionPass {
public:
  static char ID;
  X86ExpandCrossASMemcpy() : FunctionPass(ID) {}

  bool runOnFunction(Function &F) override {
    if (F.getParent()->getTargetTriple().getArch() != Triple::ia16)
      return false;

    SmallVector<MemTransferInst *, 4> Work;
    for (BasicBlock &BB : F)
      for (Instruction &I : BB)
        if (auto *MTI = dyn_cast<MemTransferInst>(&I)) {
          unsigned SrcAS = MTI->getSourceAddressSpace();
          unsigned DstAS = MTI->getDestAddressSpace();
          auto IsSegmented = [](unsigned AS) {
            return AS == 3 || AS == 4 || AS == 6;
          };
          if (IsSegmented(SrcAS) || IsSegmented(DstAS))
            Work.push_back(MTI);
        }

    for (MemTransferInst *MTI : Work)
      expand(MTI);
    return !Work.empty();
  }

private:
  static void setVolatile(Instruction *I, bool Volatile) {
    if (auto *L = dyn_cast<LoadInst>(I))
      L->setVolatile(Volatile);
    else
      cast<StoreInst>(I)->setVolatile(Volatile);
  }

  static void expand(MemTransferInst *MTI) {
    IRBuilder<> B(MTI);
    Value *Dst = MTI->getDest();
    Value *Src = MTI->getSource();
    Value *Len = MTI->getLength();
    bool Volatile = MTI->isVolatile();
    bool IsMove = isa<MemMoveInst>(MTI);

    Value *Temp = nullptr;
    if (IsMove)
      Temp = B.CreateAlloca(B.getInt8Ty(), Len, "ia16.memmove.tmp");

    Function *F = MTI->getFunction();
    BasicBlock *Pre = MTI->getParent();
    BasicBlock *Exit = Pre->splitBasicBlock(MTI, "ia16.mem.done");
    BasicBlock *LoadLoop = BasicBlock::Create(F->getContext(),
        IsMove ? "ia16.memmove.load" : "ia16.memcpy.loop", F, Exit);
    BasicBlock *StoreLoop = IsMove
        ? BasicBlock::Create(F->getContext(), "ia16.memmove.store", F, Exit)
        : nullptr;

    Pre->getTerminator()->eraseFromParent();
    B.SetInsertPoint(Pre);
    Value *Empty = B.CreateICmpEQ(Len, ConstantInt::get(Len->getType(), 0));
    B.CreateCondBr(Empty, Exit, LoadLoop);

    B.SetInsertPoint(LoadLoop);
    PHINode *I = B.CreatePHI(Len->getType(), 2, "ia16.mem.index");
    I->addIncoming(ConstantInt::get(Len->getType(), 0), Pre);
    Value *SP = B.CreateInBoundsGEP(B.getInt8Ty(), Src, I);
    Value *DP = B.CreateInBoundsGEP(B.getInt8Ty(), IsMove ? Temp : Dst, I);
    LoadInst *Byte = B.CreateLoad(B.getInt8Ty(), SP);
    StoreInst *Put = B.CreateStore(Byte, DP);
    setVolatile(Byte, Volatile);
    setVolatile(Put, Volatile);
    Value *Next = B.CreateAdd(I, ConstantInt::get(Len->getType(), 1));
    I->addIncoming(Next, LoadLoop);
    Value *Done = B.CreateICmpEQ(Next, Len);
    B.CreateCondBr(Done, IsMove ? StoreLoop : Exit, LoadLoop);

    if (IsMove) {
      B.SetInsertPoint(StoreLoop);
      PHINode *J = B.CreatePHI(Len->getType(), 2, "ia16.memmove.index");
      J->addIncoming(ConstantInt::get(Len->getType(), 0), LoadLoop);
      Value *TP = B.CreateInBoundsGEP(B.getInt8Ty(), Temp, J);
      Value *Out = B.CreateInBoundsGEP(B.getInt8Ty(), Dst, J);
      LoadInst *Byte2 = B.CreateLoad(B.getInt8Ty(), TP);
      StoreInst *Put2 = B.CreateStore(Byte2, Out);
      setVolatile(Byte2, Volatile);
      setVolatile(Put2, Volatile);
      Value *Next2 = B.CreateAdd(J, ConstantInt::get(Len->getType(), 1));
      J->addIncoming(Next2, StoreLoop);
      Value *Done2 = B.CreateICmpEQ(Next2, Len);
      B.CreateCondBr(Done2, Exit, StoreLoop);
    }

    MTI->eraseFromParent();
  }
};

char X86ExpandCrossASMemcpy::ID = 0;
} // namespace

FunctionPass *llvm::createX86ExpandCrossASMemcpyPass() {
  return new X86ExpandCrossASMemcpy();
}
''')

# Tests.
replace_once(
    "clang/test/Driver/ia16-memory-model.c",
    '''// RUN: %clang -target ia16-unknown-elf -mmemory-model=large -dM -E %s | FileCheck --check-prefix=LARGE %s
''',
    '''// RUN: %clang -target ia16-unknown-elf -mmemory-model=large -dM -E %s | FileCheck --check-prefix=LARGE %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=huge -dM -E %s | FileCheck --check-prefix=HUGE %s
// RUN: not %clang -target ia16-unknown-elf -mmemory-model=invalid -fsyntax-only %s 2>&1 | FileCheck --check-prefix=INVALID %s
''')
replace_once(
    "clang/test/Driver/ia16-memory-model.c",
    '''// RUN: %clang -target ia16-unknown-elf -mmemory-model=large -fsyntax-only -DCHECK_PTR_SIZE=4 %s
''',
    '''// RUN: %clang -target ia16-unknown-elf -mmemory-model=large -fsyntax-only -DCHECK_PTR_SIZE=4 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=huge -fsyntax-only -DCHECK_PTR_SIZE=4 %s
''')
replace_once(
    "clang/test/Driver/ia16-memory-model.c",
    '''// Default should be small model
''',
    '''// HUGE: #define __FAR_CODE__ 1
// HUGE: #define __FAR_DATA__ 1
// HUGE: #define __HUGE__ 1
// HUGE: #define __HUGE_DATA__ 1
// INVALID: error: unsupported argument 'invalid' to option '-mmemory-model='

// Default should be small model
''')
replace_once(
    "llvm/test/MC/X86/ia16-relocs.s",
    '''// 16-bit PC-relative relocation
callw baz
''',
    '''// 16-bit PC-relative relocation
callw baz

// A 32-bit field must retain a full-width relocation.
.long quux
''')
replace_once(
    "llvm/test/MC/X86/ia16-relocs.s",
    '''// CHECK:     R_IA16_PC16 baz
''',
    '''// CHECK:     R_IA16_PC16 baz
// CHECK:     R_IA16_32 quux
''')

write("lld/test/ELF/ia16-relocations.test", r'''# REQUIRES: x86
# RUN: split-file %s %t
# RUN: yaml2obj %t/relocs.yaml -o %t.o
# RUN: ld.lld -m elf_ia16 --oformat binary -T %t/script.ld %t.o -o %t.bin
# RUN: od -An -v -t x1 -N 14 %t.bin | FileCheck %s
# CHECK: 34 12 05 00 45 23 01 00 23 00 00 00 00 00

#--- script.ld
SECTIONS {
  . = 0;
  .data : { *(.data) }
  . = 0x12345;
  .target : { *(.target) }
}

#--- relocs.yaml
--- !ELF
FileHeader:
  Class: ELFCLASS32
  Data: ELFDATA2LSB
  Type: ET_REL
  Machine: EM_IA16
Sections:
  - Name: .data
    Type: SHT_PROGBITS
    Flags: [ SHF_ALLOC, SHF_WRITE ]
    Content: '0000000000000000000000000000'
  - Name: .rel.data
    Type: SHT_REL
    Info: .data
    Relocations:
      - Offset: 0
        Symbol: target
        Type: R_IA16_SEG16
      - Offset: 2
        Symbol: target
        Type: R_IA16_OFF16
      - Offset: 4
        Symbol: target
        Type: R_IA16_32
      - Offset: 8
        Symbol: target
        Type: R_IA16_HI8
      - Offset: 9
        Symbol: target
        Type: R_IA16_SEGRELATIVE
  - Name: .target
    Type: SHT_PROGBITS
    Flags: [ SHF_ALLOC ]
    Content: '00'
Symbols:
  - Name: target
    Type: STT_OBJECT
    Section: .target
...
''')

write("llvm/test/CodeGen/X86/ia16/segmented-memmove.ll", r'''; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O1 < %s | FileCheck %s

; A segmented memmove must not be converted to a forward-only memcpy or an
; unavailable flat-pointer libcall. The IR expansion copies through a temporary,
; so the resulting function has two byte-copy loops.

declare void @llvm.memmove.p3.p0.i16(ptr addrspace(3), ptr, i16, i1 immarg)

define void @move_to_far(ptr addrspace(3) %dst, ptr %src, i16 %n) {
; CHECK-LABEL: move_to_far:
; CHECK-NOT: memmove
; CHECK: movb
; CHECK: movb
; CHECK: retw
  call void @llvm.memmove.p3.p0.i16(ptr addrspace(3) %dst, ptr %src, i16 %n, i1 false)
  ret void
}
''')

print("core completion transformations applied")
