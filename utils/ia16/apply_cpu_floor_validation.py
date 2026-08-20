#!/usr/bin/env python3
"""Complete IA-16 assembler CPU-floor validation."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def replace_once(path: str, old: str, new: str) -> None:
    p = ROOT / path
    text = p.read_text()
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{path}: expected one exact match, found {count}")
    p.write_text(text.replace(old, new, 1))


def write(path: str, text: str) -> None:
    p = ROOT / path
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text)


replace_once(
    "llvm/lib/Target/X86/X86.td",
    '''def Feature186 : SubtargetFeature<"isa-186", "HasISA186", "true",
                                  "80186+ instructions (PUSH imm, ENTER/LEAVE, etc.)">;
def Feature386 : SubtargetFeature<"isa-386", "HasISA386", "true",
                                  "80386+ instructions (SETcc, MOVZX, SHLD/SHRD, etc.)",
                                  [Feature186]>;
''',
    '''def Feature186 : SubtargetFeature<"isa-186", "HasISA186", "true",
                                  "80186+ instructions (PUSH imm, ENTER/LEAVE, etc.)">;
def Feature286 : SubtargetFeature<"isa-286", "HasISA286", "true",
                                  "80286+ protected-mode instructions",
                                  [Feature186]>;
def Feature386 : SubtargetFeature<"isa-386", "HasISA386", "true",
                                  "80386+ instructions (SETcc, MOVZX, SHLD/SHRD, etc.)",
                                  [Feature286]>;
''')

replace_once(
    "llvm/lib/Target/X86/X86.td",
    '''// 80286: adds protected mode instructions (LGDT, LIDT, etc.).
def : Proc<"80286",            [Feature186],
                               [TuningSlowUAMem16]>;
''',
    '''// 80286: adds protected mode instructions (LGDT, LIDT, etc.).
def : Proc<"80286",            [Feature286],
                               [TuningSlowUAMem16]>;
''')

replace_once(
    "llvm/lib/Target/X86/X86InstrPredicates.td",
    '''def No186 : Predicate<"!Subtarget->hasISA186()">,
  AssemblerPredicate<(all_of (not Feature186)), "8086/8088">;
def Has386 : Predicate<"Subtarget->hasISA386()">,
''',
    '''def No186 : Predicate<"!Subtarget->hasISA186()">,
  AssemblerPredicate<(all_of (not Feature186)), "8086/8088">;
def Has286 : Predicate<"Subtarget->hasISA286()">,
  AssemblerPredicate<(all_of Feature286), "80286 or later">;
def No286 : Predicate<"!Subtarget->hasISA286()">,
  AssemblerPredicate<(all_of (not Feature286)), "pre-80286">;
def Has386 : Predicate<"Subtarget->hasISA386()">,
''')

replace_once(
    "llvm/lib/Target/X86/AsmParser/X86AsmParser.cpp",
    '''  unsigned Opcode = Inst.getOpcode();
  uint64_t TSFlags = MII.get(Opcode).TSFlags;
  if (isVFCMADDCPH(Opcode) || isVFCMADDCSH(Opcode) || isVFMADDCPH(Opcode) ||
''',
    '''  unsigned Opcode = Inst.getOpcode();
  uint64_t TSFlags = MII.get(Opcode).TSFlags;

  if (is16BitMode()) {
    const bool Has186 = getSTI().hasFeature(X86::Feature186);
    const bool Has286 = getSTI().hasFeature(X86::Feature286);
    const bool Has386 = getSTI().hasFeature(X86::Feature386);
    const unsigned OpMap = TSFlags & X86II::OpMapMask;
    const unsigned BaseOpcode = X86II::getBaseOpcodeFor(TSFlags);

    auto Requires = [&](StringRef Generation) {
      return Error(Ops[0]->getStartLoc(),
                   Twine("instruction requires: ") + Generation);
    };

    // A 32-bit operand or address-size encoding is intrinsically 80386+ even
    // when the mnemonic also has a 16-bit spelling.
    if (!Has386 &&
        (((TSFlags & X86II::OpSizeMask) == X86II::OpSize32) ||
         ((TSFlags & X86II::AdSizeMask) == X86II::AdSize32)))
      return Requires("80386 or later");

    if (OpMap == X86II::OB) {
      // 80186 additions in the one-byte opcode map.  C0/C1 with an immediate
      // count of one are allowed through because processInstruction rewrites
      // them to the 8086 D0/D1 encoding.
      bool Is186Opcode =
          (BaseOpcode >= 0x60 && BaseOpcode <= 0x62) ||
          (BaseOpcode >= 0x68 && BaseOpcode <= 0x6f) ||
          BaseOpcode == 0xc8 || BaseOpcode == 0xc9;
      if ((BaseOpcode == 0xc0 || BaseOpcode == 0xc1) && !Has186) {
        bool HasNonOneImmediate = false;
        for (unsigned I = 0; I != Inst.getNumOperands(); ++I)
          if (Inst.getOperand(I).isImm() && Inst.getOperand(I).getImm() != 1)
            HasNonOneImmediate = true;
        if (HasNonOneImmediate)
          return Requires("80186 or later");
      } else if (Is186Opcode && !Has186) {
        return Requires("80186 or later");
      }

      // ARPL and the 80286 protected-mode instruction family are the only
      // generation boundary in the one-byte map.
      if (BaseOpcode == 0x63 && !Has286)
        return Requires("80286 or later");

      // FS/GS override prefixes were introduced with the 80386.
      if ((BaseOpcode == 0x64 || BaseOpcode == 0x65) && !Has386)
        return Requires("80386 or later");
    }

    if (OpMap == X86II::TB && !Has386) {
      // 80286 two-byte protected-mode encodings occupy 0F 00 through 0F 06.
      // Every other two-byte opcode needs at least an 80386.
      bool Is286Opcode = BaseOpcode <= 0x06;
      if (!Is286Opcode)
        return Requires("80386 or later");
      if (!Has286)
        return Requires("80286 or later");
    }

    // Segment operands can carry FS/GS without a standalone prefix MCInst.
    // Control and debug registers are also 80386 architectural state.
    if (!Has386) {
      for (unsigned I = 0; I != Inst.getNumOperands(); ++I) {
        const MCOperand &MO = Inst.getOperand(I);
        if (!MO.isReg())
          continue;
        MCRegister Reg = MO.getReg();
        if (Reg == X86::FS || Reg == X86::GS ||
            X86MCRegisterClasses[X86::DEBUG_REGRegClassID].contains(Reg) ||
            X86MCRegisterClasses[X86::CONTROL_REGRegClassID].contains(Reg))
          return Requires("80386 or later");
      }
    }
  }

  if (isVFCMADDCPH(Opcode) || isVFCMADDCSH(Opcode) || isVFMADDCPH(Opcode) ||
''')

write(
    "llvm/test/MC/X86/ia16-cpu-floor-186.s",
    '''# RUN: not llvm-mc -triple ia16-none-elf -mcpu=8086 -filetype=null %s 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: llvm-mc -triple ia16-none-elf -mcpu=80186 -filetype=obj %s -o /dev/null

# ERR-COUNT-9: error: instruction requires: 80186 or later

pushw $7
enter $8, $0
leave
pusha
popa
imulw $3, %ax, %bx
shlw $4, %ax
insb
outsb
''')

write(
    "llvm/test/MC/X86/ia16-cpu-floor-286.s",
    '''# RUN: not llvm-mc -triple ia16-none-elf -mcpu=80186 -filetype=null %s 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: llvm-mc -triple ia16-none-elf -mcpu=80286 -filetype=obj %s -o /dev/null

# ERR-COUNT-2: error: instruction requires: 80286 or later

arplw %ax, %bx
clts
''')

write(
    "llvm/test/MC/X86/ia16-cpu-floor-386.s",
    '''# RUN: not llvm-mc -triple ia16-none-elf -mcpu=80286 -filetype=null %s 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: llvm-mc -triple ia16-none-elf -mcpu=i386 -filetype=obj %s -o /dev/null

# ERR-COUNT-9: error: instruction requires: 80386 or later

movl %eax, %ebx
pushl %eax
shldw $1, %ax, %bx
movzwl %ax, %eax
bsfw %ax, %bx
movzbw %al, %bx
pushw %fs
movw %ax, %gs
jecxz .Ldone
.Ldone:
''')

print("IA-16 CPU-floor validation applied")
