#!/usr/bin/env python3
"""Normalize readable transformer sources after decompression.

The completion tranches were authored independently. Earlier tranches may
rewrite the exact context later transformers originally matched. Keep the
small, intentional compatibility rewrites here so the implementation scripts
remain readable and deterministic while CI exercises their combined order.
"""
from pathlib import Path


def replace_required(text: str, old: str, new: str, label: str) -> str:
    # Check the old form first. Some replacements deliberately reduce a larger
    # context block to a stable substring, so `new in text` can also be true
    # while the old block still needs to be rewritten.
    count = text.count(old)
    if count == 1:
        return text.replace(old, new, 1)
    if count == 0 and new in text:
        return text
    raise RuntimeError(
        f"normalizer: {label}: expected one source match, found {count}"
    )


path = Path("utils/ia16/complete_images_impl.py")
source = path.read_text(encoding="utf-8")

# Preserve the backslash in DriverUtils.cpp's C++ string literal. The original
# generated Python source interpreted \n while constructing replace_once's old
# and new strings.
source = replace_required(
    source,
    'rom omf\\n";\n',
    'rom omf\\\\n";\n',
    "DriverUtils C++ newline escape",
)

# complete_matrix.py replaces Arch/IA16.cpp wholesale and retains the actual
# assignment but not the original explanatory comment. Match the stable
# assignment rather than a comment owned by the previous file version.
source = replace_required(
    source,
    "  // Image base 0 for DOS (MZ header sits before the load image; the\n"
    "  // loader places the image right after the header at segment:0000).\n"
    "  defaultImageBase = 0;",
    "  defaultImageBase = 0;",
    "IA16 default image base context",
)

path.write_text(source, encoding="utf-8")
print("materialized IA-16 transformers normalized")
