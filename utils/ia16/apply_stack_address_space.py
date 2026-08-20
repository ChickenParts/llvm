#!/usr/bin/env python3
"""Make IA-16 stack objects explicitly near in every memory model."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def replace_once(path: str, old: str, new: str) -> None:
    p = ROOT / path
    text = p.read_text()
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{path}: expected one exact match, found {count}")
    p.write_text(text.replace(old, new, 1))


# AS0 follows the selected data memory model.  Stack storage never does: it is
# addressed through SS with a 16-bit offset.  DataLayout's alloca address-space
# component prevents compact/large models from manufacturing i32 FrameIndex
# nodes while leaving ordinary data pointers far.
for path in (
    "clang/lib/Basic/Targets/X86.h",
    "llvm/lib/TargetParser/TargetDataLayout.cpp",
):
    replace_once(
        path,
        '      DL += "-f32:16:32-f64:16:64-a:0:16-n8:16-S16";' if path.startswith("clang/")
        else '  Ret += "-f32:16:32-f64:16:64-a:0:16-n8:16-S16";',
        '      DL += "-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16";' if path.startswith("clang/")
        else '  Ret += "-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16";',
    )

print("IA-16 alloca address space changed to near-data AS2")
