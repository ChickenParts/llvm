#!/usr/bin/env python3
"""Make the staged linker codemod tolerate the repository's current formatting."""

# This helper is committed only long enough to apply the fixes directly to the
# work branch; the validated source commit removes it.

from pathlib import Path

path = Path("utils/ia16/apply_linker_batch1.py")
text = path.read_text()

replacements = (
    (
        "                        ArrayRef<uint8_t> data,",
        "                       ArrayRef<uint8_t> data,",
    ),
    (
        "                        uint8_t alignment = SEGATTR_PARA,",
        "                       uint8_t alignment = SEGATTR_PARA,",
    ),
    (
        "                        uint8_t combination = SEGCOMB_PUBLIC);",
        "                       uint8_t combination = SEGCOMB_PUBLIC);",
    ),
)

for old, new in replacements:
    count = text.count(old)
    if count != 2:
        raise SystemExit(f"expected two staged indentation spellings, found {count}: {old!r}")
    text = text.replace(old, new)

path.write_text(text)
