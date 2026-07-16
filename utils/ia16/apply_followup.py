#!/usr/bin/env python3
"""Apply direct follow-up fixes to the IA-16 work branch."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def replace_once(rel: str, old: str, new: str) -> None:
    path = ROOT / rel
    text = path.read_text()
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{rel}: expected one exact match, found {count}")
    path.write_text(text.replace(old, new, 1))


# An IA-16 i64 result uses BX as its most-significant word. BX is otherwise
# callee-saved, so return lowering must not restore an old BX over the result.
replace_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    '''  bool ShouldDisableCalleeSavedRegister =
      shouldDisableRetRegFromCSR(CallConv) ||
      MF.getFunction().hasFnAttribute("no_caller_saved_registers");
''',
    '''  bool ShouldDisableCalleeSavedRegister =
      Subtarget.is16Bit() || shouldDisableRetRegFromCSR(CallConv) ||
      MF.getFunction().hasFnAttribute("no_caller_saved_registers");
''',
)

# GR16 pressure accounting is an IA-16 property. Preserve the pre-existing
# behavior for 32-bit and 64-bit x86 subtargets that happen to query GR16.
replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    '''  case X86::GR16RegClassID:
    // Seven architectural GPRs excluding SP, minus BP when used as the
    // mandatory IA-16 frame pointer.
    return 7 - FPDiff;
''',
    '''  case X86::GR16RegClassID:
    // Seven architectural GPRs excluding SP, minus BP when used as the
    // mandatory IA-16 frame pointer. Other x86 modes retain the generic
    // no-target-specific-limit behavior.
    return IsIA16 ? 7 - FPDiff : 0;
''',
)

# Avoid relying on a nonexistent errCount(Ctx &) helper. Report the alignment
# error only after address encoding itself succeeds.
replace_once(
    "lld/ELF/Writer.cpp",
    '''  uint16_t unusedStackOffset;
  if (!encodeMZAddress(ctx, stackBase, "MZ stack", hdr.initSS,
                       unusedStackOffset) || unusedStackOffset != 0) {
    if (!errCount(ctx))
      ErrAlways(ctx) << "MZ stack base is not paragraph aligned";
    return;
  }
''',
    '''  uint16_t unusedStackOffset;
  if (!encodeMZAddress(ctx, stackBase, "MZ stack", hdr.initSS,
                       unusedStackOffset))
    return;
  if (unusedStackOffset != 0) {
    ErrAlways(ctx) << "MZ stack base is not paragraph aligned";
    return;
  }
''',
)

# Keep OMF displacement arithmetic wide until it has been checked. A 16-bit
# OMF field can encode signed addends and unsigned offsets, i.e. -32768..65535.
replace_once(
    "llvm/include/llvm/MC/OMFWriter.h",
    '''  int16_t displacement;    // Target displacement
''',
    '''  int32_t displacement;    // Target displacement before 16-bit encoding
''',
)

replace_once(
    "llvm/lib/MC/OMFObjectWriter.cpp",
    '''    if (!isInt<16>(PF.Addend)) {
      Asm->getContext().reportError({},
          "OMF fixup displacement exceeds 16 bits");
      continue;
    }

    omf::WriterFixup WF;
    WF.segIndex = SegIt->second;
    WF.dataOffset = static_cast<uint16_t>(DataOff);
    WF.locationType = PF.LocationType;
    WF.selfRelative = PF.SelfRelative;
    WF.displacement = static_cast<int16_t>(PF.Addend);

    if (PF.Target && PF.Target->isUndefined()) {
      WF.targetMethod = omf::FIXTGT_EXTIDX;
      WF.targetIndex = ExtIndex.lookup(PF.Target);
    } else if (PF.Target && PF.Target->isDefined()) {
      // Target resolves to a segment within this object.  Use the target
      // symbol's containing segment; add the symbol's offset to the
      // displacement so the linker patches to the correct spot.
      auto It = SecToSeg.find(&PF.Target->getSection());
      if (It == SecToSeg.end())
        continue;
      WF.targetMethod = omf::FIXTGT_SEGIDX;
      WF.targetIndex = It->second;
      WF.displacement = static_cast<int16_t>(
          PF.Addend + Asm->getSymbolOffset(*PF.Target));
    } else {
      // Section-relative fixup: target is the source segment.
      WF.targetMethod = omf::FIXTGT_SEGIDX;
      WF.targetIndex = SegIt->second;
    }

    W.addFixup(WF);
''',
    '''    omf::WriterFixup WF;
    WF.segIndex = SegIt->second;
    WF.dataOffset = static_cast<uint16_t>(DataOff);
    WF.locationType = PF.LocationType;
    WF.selfRelative = PF.SelfRelative;

    int64_t Displacement = PF.Addend;
    if (PF.Target && PF.Target->isUndefined()) {
      WF.targetMethod = omf::FIXTGT_EXTIDX;
      WF.targetIndex = ExtIndex.lookup(PF.Target);
    } else if (PF.Target && PF.Target->isDefined()) {
      // Target resolves to a segment within this object. Use the target
      // symbol's containing segment and retain the full offset until checked.
      auto It = SecToSeg.find(&PF.Target->getSection());
      if (It == SecToSeg.end())
        continue;
      WF.targetMethod = omf::FIXTGT_SEGIDX;
      WF.targetIndex = It->second;
      Displacement += Asm->getSymbolOffset(*PF.Target);
    } else {
      // Section-relative fixup: target is the source segment.
      WF.targetMethod = omf::FIXTGT_SEGIDX;
      WF.targetIndex = SegIt->second;
    }

    if (Displacement < -32768 || Displacement > 65535) {
      Asm->getContext().reportError({},
          "OMF fixup displacement exceeds the 16-bit field");
      continue;
    }
    WF.displacement = static_cast<int32_t>(Displacement);
    W.addFixup(WF);
''',
)

replace_once(
    "llvm/lib/MC/OMFWriter.cpp",
    '''  for (const auto &seg : segments) {
    if (seg.length > 0x10000)
''',
    '''  for (const auto &Fix : fixups)
    if (Fix.displacement < -32768 || Fix.displacement > 65535)
      return make_error<StringError>(
          "OMF fixup displacement exceeds the 16-bit field",
          inconvertibleErrorCode());

  for (const auto &seg : segments) {
    if (seg.length > 0x10000)
''',
)

# The constant-return case must prove that BX is not restored after receiving
# the most-significant result word.
replace_once(
    "llvm/test/CodeGen/X86/ia16/i64-return.ll",
    '''; CHECK-DAG: movw $4, %bx
; CHECK: retw
''',
    '''; CHECK-DAG: movw $4, %bx
; CHECK-NOT: popw %bx
; CHECK: retw
''',
)

print("IA-16 direct follow-up fixes applied")
