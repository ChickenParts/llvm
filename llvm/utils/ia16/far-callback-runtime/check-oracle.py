#!/usr/bin/env python3
"""Check that the callback's register oracle rejects one mutated output."""

from pathlib import Path
import os
import resource
import subprocess

resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
root = Path(__file__).resolve().parent
os.chdir(root)

runs = Path(os.environ.get("IA16_RUNS", str(root / "runs"))).resolve()
result_file = runs / "negative" / "result.txt"
image = runs / "negative" / "runtime.img"
if not result_file.exists() or not image.exists():
    raise SystemExit("run-runtime.sh must build the negative control first")

qemu = os.environ.get("QEMU_BIN", "qemu-system-i386")
command = [
    "timeout",
    "15",
    qemu,
    "-display",
    "none",
    "-monitor",
    "none",
    "-serial",
    "none",
    "-no-reboot",
    "-boot",
    "a",
    "-nic",
    "none",
    "-device",
    "isa-debug-exit,iobase=0xf4,iosize=0x04",
    "-drive",
    f"file={image},format=raw,if=floppy",
]
completed = subprocess.run(command, capture_output=True, text=True)
(image.parent / "qemu-recheck.log").write_text(
    completed.stdout + completed.stderr
)
if completed.returncode != 67:
    text = result_file.read_text()
    raise SystemExit(
        f"negative oracle did not report register failure: initial={text!r}, "
        f"recheck_exit={completed.returncode}"
    )

print("negative-control oracle: qemu_exit=67 (unexpected BX edit detected)")
