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

  // FARCALL16i's second immediate is a TableGen placeholder. Pair the offset
  // symbol with the corresponding GNU IA-16 segment relocation before MC
  // encoding; leaving the literal zero here would silently emit 0000:offset.
  if (MI->getOpcode() == X86::FARCALL16i) {
    assert(OutMI.getNumOperands() >= 2 && OutMI.getOperand(1).isImm() &&
           OutMI.getOperand(1).getImm() == 0 &&
           "FARCALL16i segment operand must be the relocation placeholder");
    const MachineOperand &Target = MI->getOperand(0);
    assert((Target.getType() == MachineOperand::MO_GlobalAddress ||
            Target.getType() == MachineOperand::MO_ExternalSymbol) &&
           "FARCALL16i target must name a symbol");

    const MCExpr *Segment = MCSymbolRefExpr::create(
        GetSymbolFromOperand(Target), X86::S_SEG16, Ctx);
    if (Target.getOffset())
      Segment = MCBinaryExpr::createAdd(
          Segment, MCConstantExpr::create(Target.getOffset(), Ctx), Ctx);
    OutMI.getOperand(1) = MCOperand::createExpr(Segment);
  }

  bool In64BitMode = AsmPrinter.getSubtarget().is64Bit();
""",
        "X86MCInstLower FARCALL16i segment relocation",
    )


def verify_mc_contract(text: str) -> None:
    for needle in (
        "MI->getOpcode() == X86::FARCALL16i",
        "X86::S_SEG16",
        "FARCALL16i segment operand must be the relocation placeholder",
        "MCConstantExpr::create(Target.getOffset(), Ctx)",
        "OutMI.getOperand(1) = MCOperand::createExpr(Segment)",
    ):
        if needle not in text:
            raise RuntimeError(f"patched MC lowering is missing {needle!r}")

    if "leaving the literal zero here would silently emit 0000:offset" not in text:
        raise RuntimeError("patched MC lowering is missing the direct-call rationale")
