#!/usr/bin/env python3
"""Source contracts for OMF enum coverage in the shared MC layer."""
from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]


class OMFEnumCoverageTests(unittest.TestCase):
    def test_omf_symbols_use_the_generic_mc_symbol_explicitly(self) -> None:
        text = (ROOT / 'llvm/lib/MC/MCContext.cpp').read_text(encoding='utf-8')
        self.assertIn(
            '  case MCContext::IsOMF:\n'
            '  case MCContext::IsSPIRV:\n'
            '    return new (Name, *this) MCSymbol(Name, IsTemporary);',
            text,
        )

    def test_dwarf_comdat_rejects_omf_explicitly(self) -> None:
        text = (ROOT / 'llvm/lib/MC/MCObjectFileInfo.cpp').read_text(
            encoding='utf-8'
        )
        self.assertIn(
            '  case Triple::DXContainer:\n'
            '  case Triple::OMF:\n'
            '  case Triple::UnknownObjectFormat:',
            text,
        )

    def test_private_ia16_selector_is_cast_to_elf_machine_width(self) -> None:
        text = (
            ROOT
            / 'llvm/lib/Target/X86/MCTargetDesc/X86ELFObjectWriter.cpp'
        ).read_text(encoding='utf-8')
        self.assertIn(
            '? static_cast<uint16_t>(ELF::EM_386)',
            text,
        )


if __name__ == '__main__':
    unittest.main()
