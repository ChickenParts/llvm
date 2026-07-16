#!/usr/bin/env python3
"""Confirm the final OMF arithmetic fix, applying it only when needed."""

from pathlib import Path

path = Path(__file__).resolve().parents[2] / "llvm/lib/MC/OMFObjectWriter.cpp"
text = path.read_text()
old = "      Displacement += Asm->getSymbolOffset(*PF.Target);\n"
new = ("      Displacement +=\n"
       "          static_cast<int64_t>(Asm->getSymbolOffset(*PF.Target));\n")
old_count = text.count(old)
new_count = text.count(new)
if old_count == 1 and new_count == 0:
    path.write_text(text.replace(old, new, 1))
elif old_count == 0 and new_count == 1:
    pass
else:
    raise RuntimeError(
        f"unexpected OMF offset forms: old={old_count}, new={new_count}")
print("OMF symbol-offset arithmetic is signed until range validation")
