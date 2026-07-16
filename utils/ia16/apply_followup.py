#!/usr/bin/env python3
"""Apply the final OMF arithmetic follow-up directly on the work branch."""

from pathlib import Path

path = Path(__file__).resolve().parents[2] / "llvm/lib/MC/OMFObjectWriter.cpp"
text = path.read_text()
old = "      Displacement += Asm->getSymbolOffset(*PF.Target);\n"
new = ("      Displacement +=\n"
       "          static_cast<int64_t>(Asm->getSymbolOffset(*PF.Target));\n")
count = text.count(old)
if count != 1:
    raise RuntimeError(f"expected one OMF symbol-offset addition, found {count}")
path.write_text(text.replace(old, new, 1))
print("OMF symbol-offset arithmetic kept signed until validation")
