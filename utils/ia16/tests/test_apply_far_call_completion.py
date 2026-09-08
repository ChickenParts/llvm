#!/usr/bin/env python3
"""Unit tests for the fail-closed IA-16 far-call codemod."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

MODULE_DIR = Path(__file__).resolve().parents[1]
if str(MODULE_DIR) not in sys.path:
    sys.path.insert(0, str(MODULE_DIR))

from ia16_far_call_rewrite import patch_call_lowering, verify_call_contract
from ia16_far_frame_rewrite import patch_frame_lowering, verify_frame_contract
from ia16_far_mc_rewrite import patch_mc_lowering, verify_mc_contract

CALL_FIXTURE = '''#include "X86FrameLowering.h"\n#include "X86ISelLowering.h"\n\nstatic void errorUnsupported(SelectionDAG &DAG, const SDLoc &dl,\n                             const char *Msg) {\n  MachineFunction &MF = DAG.getMachineFunction();\n  DAG.getContext()->diagnose(\n      DiagnosticInfoUnsupported(MF.getFunction(), Msg, dl.getDebugLoc()));\n}\n\n  const auto *CB                        = CLI.CB;\n\n  MachineFunction &MF = DAG.getMachineFunction();\n\n  } else if (Callee->getOpcode() == ISD::GlobalAddress ||\n             Callee->getOpcode() == ISD::ExternalSymbol) {\n    // Lower direct calls to global addresses and external symbols. Setting\n    // ForCall to true here has the effect of removing WrapperRIP when possible\n    // to allow direct calls to be selected without first materializing the\n    // address into a register.\n    Callee = LowerGlobalOrExternal(Callee, DAG, /*ForCall=*/true, &IsImpCall);\n\n  // Build a sequence of copy-to-reg nodes chained together with token chain\n  // and glue operands which copy the outgoing args into registers.\n  SDValue InGlue;\n\n  } else if (CallConv == CallingConv::X86_Far16) {\n    Chain = DAG.getNode(X86ISD::FARCALL, dl, NodeTys, Ops);\n  } else {\n'''


MC_FIXTURE = '''void X86MCInstLower::Lower(const MachineInstr *MI, MCInst &OutMI) const {\n  OutMI.setOpcode(MI->getOpcode());\n\n  for (const MachineOperand &MO : MI->operands())\n    if (auto Op = LowerMachineOperand(MI, MO); Op.isValid())\n      OutMI.addOperand(Op);\n\n  bool In64BitMode = AsmPrinter.getSubtarget().is64Bit();\n'''

FRAME_FIXTURE = '''#include "X86InstrBuilder.h"\n#include "X86InstrInfo.h"\n\n  // For X86_Far16, the return address is 4 bytes (CS:IP) instead of 2 bytes.\n  // Adjust fixed object offsets by an extra 2 bytes to account for the\n  // larger return address.\n  if (IsIA16 && MF.getFunction().getCallingConv() == CallingConv::X86_Far16 &&\n      IsFixed) {\n    Offset += 2;  // Extra 2 bytes for CS pushed by CALL FAR\n  }\n'''


class FarCallCodemodTests(unittest.TestCase):
    def test_rewrites_and_verifies_contract(self) -> None:
        call_text = patch_call_lowering(CALL_FIXTURE)
        frame_text = patch_frame_lowering(FRAME_FIXTURE)
        mc_text = patch_mc_lowering(MC_FIXTURE)
        verify_call_contract(call_text)
        verify_frame_contract(frame_text)
        verify_mc_contract(mc_text)
        self.assertIn("SegmentName.push_back('!')", mc_text)
        self.assertNotIn("MCConstantExpr::create(Target.getOffset(), Ctx)", mc_text)

    def test_legacy_near_pointer_far_calls_are_materialized(self) -> None:
        call_text = patch_call_lowering(CALL_FIXTURE)
        self.assertIn(
            "DAG.getCopyFromReg(DAG.getEntryNode(), DL, X86::CS, MVT::i16)",
            call_text,
        )
        self.assertIn(
            "DAG.getNode(ISD::BUILD_PAIR, DL, MVT::i32, Callee, CS)",
            call_text,
        )
        self.assertIn(
            "const bool NeedsFarCallMemory = IsIndirectFarCall;", call_text
        )
        self.assertIn(
            "IA-16 far-call target must be an i16 near pointer or i32 far pointer",
            call_text,
        )

    def test_rejects_missing_legacy_direct_far_override(self) -> None:
        call_text = patch_call_lowering(CALL_FIXTURE)
        broken = call_text.replace(
            "if (CLI.CallConv == CallingConv::X86_Far16)\n    return true;\n",
            "",
        )
        with self.assertRaisesRegex(RuntimeError, "X86_Far16"):
            verify_call_contract(broken)

    def test_is_idempotent(self) -> None:
        call_text = patch_call_lowering(CALL_FIXTURE)
        frame_text = patch_frame_lowering(FRAME_FIXTURE)
        mc_text = patch_mc_lowering(MC_FIXTURE)
        self.assertEqual(patch_call_lowering(call_text), call_text)
        self.assertEqual(patch_frame_lowering(frame_text), frame_text)
        self.assertEqual(patch_mc_lowering(mc_text), mc_text)

    def test_rejects_anchor_drift(self) -> None:
        with self.assertRaisesRegex(RuntimeError, "expected one patch anchor"):
            patch_call_lowering(CALL_FIXTURE.replace("LowerGlobalOrExternal", "drift"))
        with self.assertRaisesRegex(RuntimeError, "expected one patch anchor"):
            patch_frame_lowering(FRAME_FIXTURE.replace("X86_Far16", "drift"))
        with self.assertRaisesRegex(RuntimeError, "expected one patch anchor"):
            patch_mc_lowering(MC_FIXTURE.replace("bool In64BitMode", "drift"))

    def test_rejects_legacy_indirect_far_type_gate(self) -> None:
        call_text = patch_call_lowering(CALL_FIXTURE)
        broken = call_text.replace(
            "const bool NeedsFarCallMemory = IsIndirectFarCall;",
            "const bool NeedsFarCallMemory =\n"
            "      IsIndirectFarCall && Callee.getValueType() == MVT::i32;",
        )
        with self.assertRaisesRegex(RuntimeError, "remain unmaterialized"):
            verify_call_contract(broken)


if __name__ == "__main__":
    unittest.main()
