#!/usr/bin/env python3
"""Repair the staged linker codemod for current LLVM formatting."""

from pathlib import Path

path = Path("utils/ia16/apply_linker_batch1.py")
text = path.read_text()

marker = (
    "# OMFWriter owns segment bytes and can represent uninitialized segment length.\n"
)
start = text.index("replace_once(\n", text.index(marker) + len(marker))
end = text.index("\n\nreplace_once(\n", start)

replacement = r'''regex_once(
    "llvm/include/llvm/MC/OMFWriter.h",
    r"  unsigned addSegment\(StringRef name, StringRef className,\n"
    r"\s+ArrayRef<uint8_t> data,\n"
    r"\s+uint8_t alignment = SEGATTR_PARA,\n"
    r"\s+uint8_t combination = SEGCOMB_PUBLIC\);\n",
    """  unsigned addSegment(StringRef name, StringRef className,
                       ArrayRef<uint8_t> data,
                       uint8_t alignment = SEGATTR_PARA,
                       uint8_t combination = SEGCOMB_PUBLIC);

  /// Add an uninitialized segment. SEGDEF records its logical length, but no
  /// LEDATA records are emitted. This is the OMF representation of BSS.
  unsigned addUninitializedSegment(
      StringRef name, StringRef className, uint32_t length,
      uint8_t alignment = SEGATTR_PARA,
      uint8_t combination = SEGCOMB_PUBLIC);
""",
)'''

text = text[:start] + replacement + text[end:]
path.write_text(text)
