"""Pure source rewrite for IA-16 direct far-call segment relocations."""

from __future__ import annotations

from ia16_far_call_rewrite import replace_once


def patch_mc_lowering(text: str) -> str:
    return replace_once(
        text,
        """  for (const MachineOperand &MO : MI->operands())
    if (auto Op = LowerMachineOperand(MI, MO); Op.isValid())
      OutMI.addOperand(Op);

  bool In64BitMode = AsmPrinter.getSubtarget().is64Bit();
""",
        """  for (const MachineOperand &MO : MI->operands())
    if (auto Op = LowerMachineOperand(MI, MO); Op.isValid())
      OutMI.addOperand(Op);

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
    SmallString<128> SegmentName(TargetSymbol->getName());
    if (SegmentName.back() == '&')
      SegmentName.back() = '!';
    else if (SegmentName.back() != '!')
      SegmentName.push_back('!');
    MCSymbol *SegmentSymbol = Ctx.getOrCreateSymbol(SegmentName);
    const MCExpr *Segment = MCSymbolRefExpr::create(
        SegmentSymbol, X86::S_SEG16, Ctx);
    OutMI.getOperand(1) = MCOperand::createExpr(Segment);
  }

  bool In64BitMode = AsmPrinter.getSubtarget().is64Bit();
""",
        "X86MCInstLower FARCALL16i segment relocation",
    )


def verify_mc_contract(text: str) -> None:
    for needle in (
        "MI->getOpcode() == X86::FARCALL16i",
        "MCSymbol *TargetSymbol = GetSymbolFromOperand(Target)",
        "FARCALL16i target symbol must have a name",
        "SmallString<128> SegmentName(TargetSymbol->getName())",
        "SegmentName.push_back('!')",
        "MCSymbol *SegmentSymbol = Ctx.getOrCreateSymbol(SegmentName)",
        "SegmentSymbol, X86::S_SEG16",
        "FARCALL16i segment operand must be the relocation placeholder",
        "OutMI.getOperand(1) = MCOperand::createExpr(Segment)",
    ):
        if needle not in text:
            raise RuntimeError(f"patched MC lowering is missing {needle!r}")

    if "MCConstantExpr::create(Target.getOffset(), Ctx)" in text:
        raise RuntimeError("segment auxiliary must not inherit the target addend")
    if "ordered R_386_16/R_386_SUB16 pair" not in text:
        raise RuntimeError("patched MC lowering is missing the relocation rationale")
