#!/usr/bin/env python3
"""Apply the final fail-closed IA-16 address-space far-call source slice."""

from __future__ import annotations

import argparse
import hashlib
from pathlib import Path

from ia16_far_call_rewrite import patch_call_lowering, verify_call_contract
from ia16_far_frame_rewrite import patch_frame_lowering, verify_frame_contract
from ia16_far_mc_rewrite import patch_mc_lowering, verify_mc_contract

CALL_LOWERING = Path("llvm/lib/Target/X86/X86ISelLoweringCall.cpp")
FRAME_LOWERING = Path("llvm/lib/Target/X86/X86FrameLowering.cpp")
MC_INST_LOWER = Path("llvm/lib/Target/X86/X86MCInstLower.cpp")

EXPECTED_BLOBS = {
    CALL_LOWERING: "3f8d0f309fd0750706334b910fcc240fe60d777c",
    FRAME_LOWERING: "f09820a2e9e577fd7784a58b69754fcc9c146526",
    MC_INST_LOWER: "374290770c5bf4e9fc3e4021622a84d8c79e0b6b",
}


def git_blob_sha(data: bytes) -> str:
    return hashlib.sha1(f"blob {len(data)}\0".encode("ascii") + data).hexdigest()


def verify_blob(path: Path, expected: str) -> None:
    if not path.is_file():
        raise RuntimeError(f"missing expected source file: {path}")
    actual = git_blob_sha(path.read_bytes())
    if actual != expected:
        raise RuntimeError(
            f"{path}: source blob {actual}, expected {expected}; refusing drift"
        )


def apply(root: Path, check_only: bool = False) -> None:
    paths = {relative: root / relative for relative in EXPECTED_BLOBS}
    call_path = paths[CALL_LOWERING]
    frame_path = paths[FRAME_LOWERING]
    mc_path = paths[MC_INST_LOWER]
    existing_mc_text = (
        mc_path.read_text(encoding="utf-8") if mc_path.is_file() else ""
    )

    already_applied = (
        call_path.is_file()
        and "materializeIA16FarCallTargetInMemory" in call_path.read_text()
        and frame_path.is_file()
        and "isIA16FarFunction(MF.getFunction())" in frame_path.read_text()
        and "FARCALL16i segment operand must be the relocation placeholder"
        in existing_mc_text
    )
    if already_applied:
        verify_call_contract(call_path.read_text(encoding="utf-8"))
        verify_frame_contract(frame_path.read_text(encoding="utf-8"))
        verify_mc_contract(existing_mc_text)
        return

    for relative, expected in EXPECTED_BLOBS.items():
        verify_blob(root / relative, expected)

    call_text = patch_call_lowering(call_path.read_text(encoding="utf-8"))
    frame_text = patch_frame_lowering(frame_path.read_text(encoding="utf-8"))
    mc_text = patch_mc_lowering(mc_path.read_text(encoding="utf-8"))
    verify_call_contract(call_text)
    verify_frame_contract(frame_text)
    verify_mc_contract(mc_text)

    if check_only:
        return

    call_path.write_text(call_text, encoding="utf-8")
    frame_path.write_text(frame_text, encoding="utf-8")
    mc_path.write_text(mc_text, encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, default=Path.cwd())
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    apply(args.root.resolve(), check_only=args.check)


if __name__ == "__main__":
    main()
