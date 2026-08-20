#!/usr/bin/env python3
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]


def replace_once(path, pattern, repl, flags=0):
    p = ROOT / path
    text = p.read_text()
    new, n = re.subn(pattern, repl, text, count=1, flags=flags)
    if n != 1:
        raise SystemExit(f"{path}: expected one match, found {n}")
    p.write_text(new)


def fix_omf_overflow():
    path = "llvm/lib/Object/OMFObjectFile.cpp"
    p = ROOT / path
    text = p.read_text()
    # The broken call is the only three-argument MulOverflow in this file.
    pat = re.compile(r"(?P<indent>\s*)if \((?:llvm::)?MulOverflow\((?P<a>[A-Za-z_][A-Za-z0-9_]*),\s*(?P<b>[A-Za-z_][A-Za-z0-9_]*),\s*(?P<out>[A-Za-z_][A-Za-z0-9_]*)\)\)\s*\n(?P<body>\s*return makeError\([^\n]+\);)")
    m = pat.search(text)
    if not m:
        raise SystemExit(f"{path}: unsigned MulOverflow call not found")
    indent = m.group('indent')
    a, b, out = m.group('a'), m.group('b'), m.group('out')
    body = m.group('body')
    replacement = (
        f"{indent}if ({a} != 0 && {b} > std::numeric_limits<uint64_t>::max() / {a})\n"
        f"{body}\n"
        f"{indent}{out} = {a} * {b};"
    )
    text = text[:m.start()] + replacement + text[m.end():]
    if "#include <limits>" not in text:
        # Keep the standard include with the other C++ library headers.
        pos = text.find("\nusing namespace llvm;")
        if pos < 0:
            raise SystemExit(f"{path}: using-namespace anchor not found")
        text = text[:pos] + "\n#include <limits>\n" + text[pos:]
    p.write_text(text)


if __name__ == "__main__":
    fix_omf_overflow()
