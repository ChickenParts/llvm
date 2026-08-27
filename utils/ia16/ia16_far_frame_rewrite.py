"""Pure source rewrite for IA-16 far-entry fixed-object offsets."""

from __future__ import annotations

from ia16_far_call_rewrite import replace_once


def patch_frame_lowering(text: str) -> str:
    text = replace_once(
        text,
        '#include "X86InstrBuilder.h"\n#include "X86InstrInfo.h"\n',
        '#include "X86InstrBuilder.h"\n#include "X86IA16CallUtils.h"\n#include "X86InstrInfo.h"\n',
        "X86FrameLowering include",
    )
    text = replace_once(
        text,
        """  // For X86_Far16, the return address is 4 bytes (CS:IP) instead of 2 bytes.
  // Adjust fixed object offsets by an extra 2 bytes to account for the
  // larger return address.
  if (IsIA16 && MF.getFunction().getCallingConv() == CallingConv::X86_Far16 &&
      IsFixed) {
    Offset += 2;  // Extra 2 bytes for CS pushed by CALL FAR
  }
""",
        """  // A far IA-16 entry has a four-byte CS:IP return address instead of a
  // two-byte IP. Code distance follows the function address space and remains
  // independent of argument placement and callee-cleanup conventions.
  if (IsIA16 && isIA16FarFunction(MF.getFunction()) && IsFixed)
    Offset += 2;
""",
        "X86FrameLowering far return-address adjustment",
    )
    return text


def verify_frame_contract(text: str) -> None:
    for needle in (
        '#include "X86IA16CallUtils.h"',
        "isIA16FarFunction(MF.getFunction())",
    ):
        if needle not in text:
            raise RuntimeError(f"patched frame lowering is missing {needle!r}")

    if "getCallingConv() == CallingConv::X86_Far16" in text:
        raise RuntimeError("legacy call-convention-only frame adjustment remains")
