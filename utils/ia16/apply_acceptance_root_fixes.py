#!/usr/bin/env python3
"""Apply acceptance-reported IA-16 root fixes to an exact LLVM checkout.

This is intentionally drift-detecting: every source replacement must match
exactly once. It is used by a one-shot repository workflow and can also be run
locally from the repository root.
"""
from __future__ import annotations

from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]


def read(path: str) -> str:
    return (ROOT / path).read_text()


def write(path: str, text: str) -> None:
    p = ROOT / path
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text)


def replace_once(path: str, old: str, new: str) -> None:
    text = read(path)
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{path}: expected one literal match, found {count}")
    write(path, text.replace(old, new, 1))


def regex_once(path: str, pattern: str, replacement: str) -> None:
    text = read(path)
    result, count = re.subn(pattern, replacement, text, count=1, flags=re.S)
    if count != 1:
        raise RuntimeError(f"{path}: expected one regex match, found {count}")
    write(path, result)


def append_once(path: str, marker: str, text: str) -> None:
    current = read(path)
    if marker in current:
        return
    if not current.endswith("\n"):
        current += "\n"
    write(path, current + text)


# RC-1: the three-argument MathExtras MulOverflow overload is signed-only.
replace_once(
    "llvm/lib/Object/OMFObjectFile.cpp",
    """      uint64_t product = 0;
      if (llvm::MulOverflow(*first, *second, product))
        return makeError("COMDEF size overflows 64 bits");
      symbol.size = product;
""",
    """      if (*second != 0 &&
          *first > std::numeric_limits<uint64_t>::max() / *second)
        return makeError("COMDEF size overflows 64 bits");
      symbol.size = *first * *second;
""",
)
text = read("llvm/lib/Object/OMFObjectFile.cpp")
if "MulOverflow" not in text:
    text = text.replace('#include "llvm/Support/MathExtras.h"\n', "")
    write("llvm/lib/Object/OMFObjectFile.cpp", text)

# RC-6: make the CPU-generation predicates visible to the asm matcher.
replace_once(
    "llvm/lib/Target/X86/X86InstrPredicates.td",
    """def Has186 : Predicate<"Subtarget->has186()">;
def No186  : Predicate<"!Subtarget->has186()">;
def Has386 : Predicate<"Subtarget->has386()">;
def No386  : Predicate<"!Subtarget->has386()">;
""",
    """def Has186 : Predicate<"Subtarget->has186()">,
  AssemblerPredicate<(all_of Feature186), "80186 or later">;
def No186 : Predicate<"!Subtarget->has186()">,
  AssemblerPredicate<(all_of (not Feature186)), "8086/8088">;
def Has386 : Predicate<"Subtarget->has386()">,
  AssemblerPredicate<(all_of Feature386), "80386 or later">;
def No386 : Predicate<"!Subtarget->has386()">,
  AssemblerPredicate<(all_of (not Feature386)), "pre-80386">;
""",
)

# RC-4: fail closed for impossible byte subregister requests.
replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    """  // Use a callee-saved register as the base pointer.  These registers must
  // not conflict with any ABI requirements.  For example, in 32-bit mode PIC
  // requires GOT in the EBX register before function calls via PLT GOT pointer.
  bool IsIA16 = TT.getArch() == Triple::ia16;
  if (Is64Bit) {
""",
    """  // Use a callee-saved register as the base pointer.  These registers must
  // not conflict with any ABI requirements.  For example, in 32-bit mode PIC
  // requires GOT in the EBX register before function calls via PLT GOT pointer.
  if (Is64Bit) {
""",
)
regex_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    r"""  // In 16-bit mode, only AX/BX/CX/DX have 8-bit sub-registers\.
  // The tablegen tables may not map GR16→GR16_ABCD for sub_8bit/sub_8bit_hi
  // because SI/DI/BP/SP lack these\. Return GR16_ABCD explicitly\.
  if \(IsIA16 && \(Idx == X86::sub_8bit \|\| Idx == X86::sub_8bit_hi\) &&
      X86::GR16RegClass\.hasSubClassEq\(RC\)\)
    return &X86::GR16_ABCDRegClass;

  // Forward to TableGen's default version\. If it returns null, fall back
  // gracefully for 16-bit mode to avoid crashes\.
  const TargetRegisterClass \*Result =
      X86GenRegisterInfo::getSubClassWithSubReg\(RC, Idx\);
  if \(!Result && IsIA16\)
    return RC;  // Return the original class rather than crashing
  return Result;
""",
    """  // In 16-bit mode, only AX/BX/CX/DX have encodable byte
  // subregisters. Intersect the incoming class instead of widening it, and
  // fail closed when no legal byte-capable subclass exists.
  if (IsIA16 && (Idx == X86::sub_8bit || Idx == X86::sub_8bit_hi))
    return getCommonSubClass(RC, &X86::GR16_ABCDRegClass);

  return X86GenRegisterInfo::getSubClassWithSubReg(RC, Idx);
""",
)
replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    """  // For IA-16, constrain to GR16_ABCD when sub_8bit access is needed.
  if (IsIA16 && (SubIdx == X86::sub_8bit || SubIdx == X86::sub_8bit_hi)) {
    if (X86::GR16RegClass.hasSubClassEq(A))
      A = &X86::GR16_ABCDRegClass;
  }
""",
    """  // For IA-16, intersect with the byte-capable registers. Never widen a
  // narrower incoming constraint and never fabricate a match.
  if (IsIA16 && (SubIdx == X86::sub_8bit || SubIdx == X86::sub_8bit_hi)) {
    A = getCommonSubClass(A, &X86::GR16_ABCDRegClass);
    if (!A)
      return nullptr;
  }
""",
)
replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    """  if (RC == &X86::GR8_NOREXRegClass)
    return RC;

  // Keep using non-rex2 register class when APX feature (EGPR/NDD/NF) is not
""",
    """  if (RC == &X86::GR8_NOREXRegClass)
    return RC;

  // IA-16 byte-capable word classes must not inflate back to unrestricted
  // GR16, which would reintroduce SI/DI/BP/SP as apparent byte registers.
  if (IsIA16 && X86::GR16_ABCDRegClass.hasSubClassEq(RC))
    return RC;

  // Keep using non-rex2 register class when APX feature (EGPR/NDD/NF) is not
""",
)
replace_once(
    "llvm/lib/Target/X86/X86TargetMachine.cpp",
    """void X86PassConfig::addMachineSSAOptimization() {
  addPass(createX86DomainReassignmentLegacyPass());
  // In 16-bit mode, MachineCSE crashes on INSERT_SUBREG sub_8bit because
  // SI/DI/BP/SP lack sub_8bit sub-registers. The tablegen register info
  // is shared across modes and incorrectly advertises sub_8bit for all
  // GR16 registers. Skip MachineCSE until the sub-register model is fixed.
  if (getTM<X86TargetMachine>().getTargetTriple().getArch() == Triple::ia16)
    disablePass(&MachineCSELegacyID);
  TargetPassConfig::addMachineSSAOptimization();
}
""",
    """void X86PassConfig::addMachineSSAOptimization() {
  addPass(createX86DomainReassignmentLegacyPass());
  TargetPassConfig::addMachineSSAOptimization();
}
""",
)

# RC-2/RC-5: use the GNU IA-16 ELF convention (EM_386 plus the established
# R_386 extensions), and preserve genuine 32-bit fields.
append_once(
    "llvm/include/llvm/BinaryFormat/ELFRelocs/i386.def",
    "R_386_SEG16",
    """ELF_RELOC(R_386_SEG16,          45)
ELF_RELOC(R_386_SUB16,          46)
ELF_RELOC(R_386_SUB32,          47)
ELF_RELOC(R_386_SEGRELATIVE,    48)
""",
)
replace_once(
    "llvm/lib/Target/X86/MCTargetDesc/X86MCTargetDesc.h",
    """createX86ELFObjectWriter(bool IsELF64, uint8_t OSABI, uint16_t EMachine);
""",
    """createX86ELFObjectWriter(bool IsELF64, uint8_t OSABI, uint16_t EMachine,
                         bool IsIA16 = false);
""",
)
replace_once(
    "llvm/lib/Target/X86/MCTargetDesc/X86ELFObjectWriter.cpp",
    """class X86ELFObjectWriter : public MCELFObjectTargetWriter {
public:
  X86ELFObjectWriter(bool IsELF64, uint8_t OSABI, uint16_t EMachine);
""",
    """class X86ELFObjectWriter : public MCELFObjectTargetWriter {
  bool IsIA16;

public:
  X86ELFObjectWriter(bool IsELF64, uint8_t OSABI, uint16_t EMachine,
                     bool IsIA16);
""",
)
regex_once(
    "llvm/lib/Target/X86/MCTargetDesc/X86ELFObjectWriter.cpp",
    r"""X86ELFObjectWriter::X86ELFObjectWriter\(bool IsELF64, uint8_t OSABI,
\s+uint16_t EMachine\)
    : MCELFObjectTargetWriter\(IsELF64, OSABI, EMachine,
                              // i386, IAMCU, and IA-16 use Rel instead of RelA\.
                              /\*HasRelocationAddend\*/
                              \(EMachine != ELF::EM_386\) &&
                                  \(EMachine != ELF::EM_IAMCU\) &&
                                  \(EMachine != ELF::EM_IA16\)\) \{\}
""",
    """X86ELFObjectWriter::X86ELFObjectWriter(bool IsELF64, uint8_t OSABI,
                                             uint16_t EMachine, bool IsIA16)
    : MCELFObjectTargetWriter(IsELF64, OSABI, EMachine,
                              // i386, IAMCU, and IA-16 use Rel instead of RelA.
                              /*HasRelocationAddend*/
                              (EMachine != ELF::EM_386) &&
                                  (EMachine != ELF::EM_IAMCU) &&
                                  (EMachine != ELF::EM_IA16)),
      IsIA16(IsIA16) {}
""",
)
replace_once(
    "llvm/lib/Target/X86/MCTargetDesc/X86ELFObjectWriter.cpp",
    """  // IA-16 relocations.
  if (getEMachine() == ELF::EM_IA16) {
    // Check for segment relocation specifier first.
    switch (Specifier) {
    case X86::S_SEG16:
      return ELF::R_IA16_SEG16;
    default:
      break;
    }
    switch (Type) {
    case RT64_NONE:
      return ELF::R_IA16_NONE;
    case RT64_16:
      return IsPCRel ? ELF::R_IA16_PC16 : ELF::R_IA16_16;
    case RT64_8:
      return IsPCRel ? ELF::R_IA16_PC8 : ELF::R_IA16_8;
    case RT64_32:
    case RT64_32S:
      // In small model, 32-bit relocations can be truncated to 16-bit.
      // These arise from data tables, switch jump tables, and debug info.
      return IsPCRel ? ELF::R_IA16_PC16 : ELF::R_IA16_16;
    case RT64_64:
      reportError(Fixup.getLoc(), "unsupported 64-bit relocation for IA-16");
      return ELF::R_IA16_NONE;
    }
  }

""",
    """  // GNU IA-16 ELF uses the ordinary ELF32/i386 identity plus the
  // established R_386_SEG16 extension. Keep an explicit target-mode bit
  // because e_machine alone cannot distinguish IA-16 from conventional i386.
  if (IsIA16) {
    if (Specifier == X86::S_SEG16) {
      if (Type != RT64_16 || IsPCRel)
        reportError(Fixup.getLoc(),
                    "R_386_SEG16 requires an absolute 16-bit field");
      return ELF::R_386_SEG16;
    }
    if (Specifier != X86::S_None)
      reportError(Fixup.getLoc(),
                  "unsupported symbol modifier for IA-16 ELF relocation");

    switch (Type) {
    case RT64_NONE:
      return ELF::R_386_NONE;
    case RT64_8:
      return IsPCRel ? ELF::R_386_PC8 : ELF::R_386_8;
    case RT64_16:
      return IsPCRel ? ELF::R_386_PC16 : ELF::R_386_16;
    case RT64_32:
    case RT64_32S:
      return IsPCRel ? ELF::R_386_PC32 : ELF::R_386_32;
    case RT64_64:
      reportError(Fixup.getLoc(),
                  "64-bit relocations are unsupported for IA-16 ELF");
      return ELF::R_386_NONE;
    }
    llvm_unreachable("invalid IA-16 ELF relocation size");
  }

""",
)
replace_once(
    "llvm/lib/Target/X86/MCTargetDesc/X86ELFObjectWriter.cpp",
    """std::unique_ptr<MCObjectTargetWriter>
llvm::createX86ELFObjectWriter(bool IsELF64, uint8_t OSABI, uint16_t EMachine) {
  return std::make_unique<X86ELFObjectWriter>(IsELF64, OSABI, EMachine);
}
""",
    """std::unique_ptr<MCObjectTargetWriter>
llvm::createX86ELFObjectWriter(bool IsELF64, uint8_t OSABI,
                               uint16_t EMachine, bool IsIA16) {
  return std::make_unique<X86ELFObjectWriter>(IsELF64, OSABI, EMachine,
                                              IsIA16);
}
""",
)
replace_once(
    "llvm/lib/Target/X86/MCTargetDesc/X86AsmBackend.cpp",
    """    return createX86ELFObjectWriter(/*IsELF64*/ false, OSABI, ELF::EM_IA16);
""",
    """    return createX86ELFObjectWriter(/*IsELF64*/ false, OSABI, ELF::EM_386,
                                    /*IsIA16=*/true);
""",
)

# OMF generic four-byte data is a 32-bit offset, not inherently a 16:16 pointer.
replace_once(
    "llvm/lib/Target/X86/MCTargetDesc/X86OMFObjectWriter.cpp",
    """    case FK_Data_4:
      // 16:16 far pointer (4 bytes: offset16 + segment16)
      return FIXLOC_POINTER;
""",
    """    case FK_Data_4:
      return FIXLOC_OFFSET32;
""",
)

# Explicit IA-16 LLD emulation now produces and consumes EM_386 objects while
# retaining the IA-16 relocation semantics.
replace_once(
    "lld/ELF/Driver.cpp",
    """          .Case("elf_ia16", {ELF32LEKind, EM_IA16})
""",
    """          .Case("elf_ia16", {ELF32LEKind, EM_386})
""",
)
replace_once(
    "lld/ELF/Target.cpp",
    """  case EM_386:
  case EM_IAMCU:
    return setX86TargetInfo(ctx);
""",
    """  case EM_386:
    // GNU IA-16 ELF uses EM_386. The explicit emulation distinguishes it
    // from a conventional i386 link.
    if (ctx.arg.emulation == "elf_ia16")
      return setIA16TargetInfo(ctx);
    return setX86TargetInfo(ctx);
  case EM_IAMCU:
    return setX86TargetInfo(ctx);
""",
)
text = read("lld/ELF/Arch/IA16.cpp")
for old, new in {
    "R_IA16_16": "R_386_16",
    "R_IA16_SEG16": "R_386_SEG16",
    "R_IA16_SEGRELATIVE": "R_386_SEGRELATIVE",
    "R_IA16_8": "R_386_8",
    "R_IA16_PC16": "R_386_PC16",
    "R_IA16_PC8": "R_386_PC8",
}.items():
    text = text.replace(old, new)
text = text.replace(
    """  case R_386_SEGRELATIVE:
  case R_386_8:
    return R_ABS;
""",
    """  case R_386_SEGRELATIVE:
  case R_386_32:
  case R_386_8:
    return R_ABS;
""",
)
text = text.replace(
    """  case R_386_PC16:
  case R_386_PC8:
    return R_PC;
""",
    """  case R_386_PC32:
  case R_386_PC16:
  case R_386_PC8:
    return R_PC;
""",
)
text = text.replace(
    """  case R_386_8:
  case R_386_PC8:
    return SignExtend64<8>(*buf);
""",
    """  case R_386_32:
  case R_386_PC32:
    return SignExtend64<32>(read32le(buf));
  case R_386_8:
  case R_386_PC8:
    return SignExtend64<8>(*buf);
""",
)
text = text.replace(
    """  case R_386_16:
  case R_386_PC16:
    checkIntUInt(ctx, loc, val, 16, rel);
    write16le(loc, val);
    break;
""",
    """  case R_386_32:
  case R_386_PC32:
    checkIntUInt(ctx, loc, val, 32, rel);
    write32le(loc, val);
    break;
  case R_386_16:
  case R_386_PC16:
    checkIntUInt(ctx, loc, val, 16, rel);
    write16le(loc, val);
    break;
""",
)
write("lld/ELF/Arch/IA16.cpp", text)

write(
    "llvm/test/MC/X86/ia16-cpu-186.s",
    r"""# RUN: not llvm-mc -triple ia16-none-elf -mcpu=8086 -filetype=null %s 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: llvm-mc -triple ia16-none-elf -mcpu=80186 -filetype=obj %s -o /dev/null

# ERR-COUNT-6: error: instruction requires: 80186 or later

pushw $7
enter $8, $0
leave
pusha
popa
imulw $3, %ax, %bx
""",
)
write(
    "llvm/test/MC/X86/ia16-cpu-386.s",
    r"""# RUN: not llvm-mc -triple ia16-none-elf -mcpu=80286 -filetype=null %s 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: llvm-mc -triple ia16-none-elf -mcpu=80386 -filetype=obj %s -o /dev/null

# ERR-COUNT-4: error: instruction requires: 80386 or later

movl %eax, %ebx
pushl %eax
shldw $1, %ax, %bx
movzwl %ax, %eax
""",
)
write(
    "llvm/test/CodeGen/X86/ia16/machine-cse-byte-subregs.ll",
    r"""; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs < %s -o /dev/null

; Exercise repeated byte extraction through MachineCSE and the real register
; allocator. SI/DI/BP/SP must never be treated as encodable byte registers.

define i16 @repeated_low_bytes(i16 %x, i16 %y, ptr %p) {
entry:
  %x8 = trunc i16 %x to i8
  %y8 = trunc i16 %y to i8
  %a = add i8 %x8, %y8
  store volatile i8 %a, ptr %p
  %b = add i8 %x8, %y8
  %bz = zext i8 %b to i16
  ret i16 %bz
}
""",
)
write(
    "llvm/test/MC/X86/ia16-elf-relocations.s",
    r"""# RUN: llvm-mc -triple ia16-none-elf -filetype=obj %s -o %t.o
# RUN: llvm-readobj -h -r %t.o | FileCheck %s
# RUN: llvm-objcopy %t.o %t.copy.o
# RUN: llvm-readobj -r %t.copy.o | FileCheck %s --check-prefix=RELOCS

# CHECK: Machine: EM_386
# CHECK: R_386_32 target 0x0
# CHECK: R_386_16 target 0x0
# RELOCS: R_386_32 target 0x0
# RELOCS: R_386_16 target 0x0

.data
.globl target
target:
  .word 0
linear:
  .long target
offset:
  .word target
""",
)
write(
    "llvm/unittests/Object/OMFObjectFileTest.cpp",
    r"""//===- OMFObjectFileTest.cpp -------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Object/OMF.h"
#include "llvm/Support/MemoryBuffer.h"
#include "gtest/gtest.h"

using namespace llvm;
using namespace llvm::object::omf;

namespace {
static void appendRecord(SmallVectorImpl<char> &B, uint8_t Type,
                         ArrayRef<uint8_t> Content) {
  uint16_t Length = Content.size() + 1;
  B.push_back(Type);
  B.push_back(Length & 0xff);
  B.push_back(Length >> 8);
  for (uint8_t Byte : Content)
    B.push_back(Byte);
  B.push_back(0); // Disabled checksum is valid classic OMF.
}

TEST(OMFObjectFileTest, RejectsFarCommunalSizeOverflow) {
  SmallVector<char, 64> Bytes;
  const uint8_t Header[] = {1, 'x'};
  appendRecord(Bytes, THEADR, Header);
  const uint8_t Communal[] = {
      1, 'x', 0, 0x61, 0x88, 0xff, 0xff, 0xff, 0xff,
      0x88, 0xff, 0xff, 0xff, 0xff};
  appendRecord(Bytes, COMDEF, Communal);
  const uint8_t End[] = {0};
  appendRecord(Bytes, MODEND, End);

  MemoryBufferRef Buffer(StringRef(Bytes.data(), Bytes.size()), "overflow.omf");
  auto Obj = OMFObjectFile::create(Buffer);
  ASSERT_FALSE(Obj);
  EXPECT_EQ(toString(Obj.takeError()), "COMDEF size overflows 64 bits");
}
} // namespace
""",
)
cmake_path = "llvm/unittests/Object/CMakeLists.txt"
cmake = read(cmake_path)
if "OMFObjectFileTest.cpp" not in cmake:
    marker = "  ObjectFileTest.cpp\n"
    if marker not in cmake:
        raise RuntimeError(f"{cmake_path}: ObjectFileTest.cpp marker not found")
    write(cmake_path, cmake.replace(marker, marker + "  OMFObjectFileTest.cpp\n", 1))

write(
    "llvm/docs/IA16AcceptanceFixes.md",
    """# IA-16 acceptance-reported fixes

This branch addresses the root causes reported while testing
`agent/ia16-acceptance-candidate` at
`5ee44175915dddfb3c8560554af4b67060ca925c`.

- COMDEF far-communal multiplication uses an explicit unsigned overflow check.
- IA-16 assembler predicates enforce 80186 and 80386 instruction floors.
- Byte-subregister class queries fail closed and MachineCSE is re-enabled.
- IA-16 ELF output uses the GNU-compatible `EM_386` identity and `R_386_*`
  relocation numbers.
- Genuine four-byte fields use `R_386_32`; OMF generic four-byte offsets use
  `FIXLOC_OFFSET32` rather than being misidentified as 16:16 pointers.

The old private `EM_IA16` reader definitions remain temporarily for inspection
of already-produced objects, but new objects must not emit them.
""",
)

checks = {
    "llvm/lib/Object/OMFObjectFile.cpp": [
        "std::numeric_limits<uint64_t>::max() / *second",
    ],
    "llvm/lib/Target/X86/X86RegisterInfo.cpp": [
        "return getCommonSubClass(RC, &X86::GR16_ABCDRegClass);",
    ],
    "llvm/lib/Target/X86/MCTargetDesc/X86ELFObjectWriter.cpp": [
        "return IsPCRel ? ELF::R_386_PC32 : ELF::R_386_32;",
    ],
    "llvm/lib/Target/X86/MCTargetDesc/X86OMFObjectWriter.cpp": [
        "return FIXLOC_OFFSET32;",
    ],
}
for path, needles in checks.items():
    content = read(path)
    for needle in needles:
        if needle not in content:
            raise RuntimeError(f"{path}: postcondition missing: {needle}")

print("IA-16 acceptance root fixes applied successfully")
