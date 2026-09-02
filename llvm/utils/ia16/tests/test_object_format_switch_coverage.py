#!/usr/bin/env python3
"""Require explicit OMF handling in shared object-format switches."""
from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]

EXPECTED = {
    'clang/lib/CodeGen/BackendUtil.cpp':
        '  case Triple::Wasm:\n  case Triple::OMF:\n  case Triple::DXContainer:',
    'clang/lib/CodeGen/CodeGenModule.cpp':
        '  case llvm::Triple::DXContainer:\n  case llvm::Triple::OMF:\n  case llvm::Triple::GOFF:',
    'clang/lib/CodeGen/CGObjCMac.cpp':
        '  case llvm::Triple::Wasm:\n  case llvm::Triple::OMF:\n  case llvm::Triple::GOFF:',
    'llvm/lib/Transforms/Instrumentation/AddressSanitizer.cpp':
        '  case Triple::Wasm:\n  case Triple::OMF:\n  case Triple::GOFF:',
    'llvm/lib/Target/ARM/AsmParser/ARMAsmParser.cpp':
        '  case MCContext::IsGOFF:\n  case MCContext::IsOMF:\n  case MCContext::IsSPIRV:',
    'lldb/source/Plugins/Process/gdb-remote/GDBRemoteCommunicationClient.cpp':
        '        case llvm::Triple::GOFF:\n        case llvm::Triple::OMF:\n        case llvm::Triple::SPIRV:',
}


class ObjectFormatSwitchCoverageTests(unittest.TestCase):
    def test_omf_is_handled_explicitly(self) -> None:
        for relative, snippet in EXPECTED.items():
            with self.subTest(path=relative):
                text = (ROOT / relative).read_text(encoding='utf-8')
                self.assertIn(snippet, text)


if __name__ == '__main__':
    unittest.main()
