#!/usr/bin/env python3
"""Build and execute the IA-16 private-stack runtime oracle.

Unlike the old source-only runner, this driver links the compiled handler and
the real-mode entry/recording-vector assembly into a bootable flat image.  It
keeps every command and artifact in a manifest so a failed lane is
reproducible without relying on a caller's shell state.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from lanes import select_lanes

SP_VALUES = {
    "ordinary": 0x0FFC,
    "odd": 0x0FFD,
    "wrapped-fffe": 0xFFFE,
    "wrapped-ffff": 0xFFFF,
}


class Fixture:
    def __init__(self, out: Path):
        self.root = Path(__file__).resolve().parent
        self.out = out
        self.out.mkdir(parents=True, exist_ok=True)
        self.llvm_root = Path(os.environ.get("LLVM_IA16_ROOT", "/mnt/build/metachicken-build"))
        self.compiler = Path(os.environ.get("COMPILER_PATH", str(self.llvm_root / "bin/clang")))
        self.linker = Path(os.environ.get("LINKER_PATH", str(self.llvm_root / "bin/ld.lld")))
        self.qemu = shutil.which("qemu-system-i386") or "qemu-system-i386"
        self.gdb = shutil.which("gdb") or "gdb"
        self.nasm = shutil.which("nasm") or "nasm"

    def run(self, command: list[str], log: Path, timeout: int = 60) -> subprocess.CompletedProcess[str]:
        log.parent.mkdir(parents=True, exist_ok=True)
        started = time.time()
        try:
            result = subprocess.run(command, text=True, capture_output=True,
                                    timeout=timeout, cwd=self.root)
        except subprocess.TimeoutExpired as error:
            log.write_text(json.dumps({
                "command": command, "timeout": timeout,
                "stdout": error.stdout or "", "stderr": error.stderr or "",
            }, indent=2) + "\n")
            raise RuntimeError(f"timeout after {timeout}s: {' '.join(command)}")
        log.write_text(json.dumps({
            "command": command, "exit_code": result.returncode,
            "duration_seconds": time.time() - started,
            "stdout": result.stdout, "stderr": result.stderr,
        }, indent=2) + "\n")
        if result.returncode:
            raise RuntimeError(f"command failed ({result.returncode}): {' '.join(command)}")
        return result

    def sha256(self, path: Path) -> str:
        return hashlib.sha256(path.read_bytes()).hexdigest()

    def build(self, lane: dict, mode: str, negative: bool = False) -> tuple[Path, dict]:
        opt = lane["optimization"]
        mm = lane["memory_model"]
        sp = lane["stack_pointer_value"]
        stem = f"{opt.lower()}-{mm}-{lane['stack_pointer_name']}-{mode}"
        if negative:
            stem += "-negative"
        build = self.out / "build" / stem
        build.mkdir(parents=True, exist_ok=True)
        source = self.root / ("negative_control.c" if negative else "handler.c")
        resource = self.compiler.parent.parent / "lib/clang/24/include"
        common = [
            str(self.compiler), "--target=ia16-pc-msdos", "-march=8086",
            f"-mmemory-model={mm}", f"-{opt[1:] if opt.startswith('-') else opt}",
            "-ffreestanding", "-fno-builtin", "-fno-pic",
            "-fno-unwind-tables", "-fno-asynchronous-unwind-tables",
            "-nostdinc", "-isystem", str(resource), "-I", str(self.root),
        ]
        c_obj = build / "handler.o"
        asm_obj = build / "start.o"
        image = build / "private-isr.bin"
        c_command = common + ["-c", str(source), "-o", str(c_obj)]
        self.run(c_command, build / "compile-c.json", 120)
        asm_command = common[:]
        asm_command += ["-x", "assembler-with-cpp", f"-DOLD_SP=0x{sp:04x}",
                        f"-DMODE={1 if mode == 'tail' else 0}", "-c",
                        str(self.root / "start.S"), "-o", str(asm_obj)]
        self.run(asm_command, build / "compile-asm.json", 120)
        link_command = [str(self.linker), "-m", "elf_ia16", "--oformat", "binary",
                        "-T", str(self.root / "runtime.ld"), str(c_obj), str(asm_obj),
                        "-o", str(image)]
        self.run(link_command, build / "link.json", 120)
        return image, {
            "optimization": opt, "memory_model": mm,
            "stack_pointer": lane["stack_pointer_name"], "stack_pointer_value": sp,
            "mode": mode, "negative_control": negative,
            "image": str(image), "image_sha256": self.sha256(image),
            "compile_c": c_command, "compile_asm": asm_command,
            "link": link_command,
        }

    def execute(self, image: Path, metadata: dict) -> dict:
        run_dir = Path(metadata["image"]).parent / "run"
        run_dir.mkdir(exist_ok=True)
        debug = run_dir / "debugcon.log"
        disk = run_dir / "private-isr.floppy.img"
        shutil.copyfile(image, disk)
        with disk.open("ab") as stream:
            stream.truncate(1474560)
        qemu_command = [
            self.qemu, "-machine", "isapc", "-cpu", "486", "-m", "2M",
            "-boot", "a", "-drive", f"format=raw,file={disk},if=floppy,readonly=on",
            "-nographic", "-serial", "none", "-monitor", "none", "-display", "none",
            "-no-reboot", "-debugcon", f"file:{debug}",
            "-global", "isa-debugcon.iobase=0xe9",
            "-device", "isa-debug-exit,iobase=0xf4,iosize=0x04",
        ]
        started = time.time()
        expected = "PRIVATE-ISR FAIL" if metadata["negative_control"] else "PRIVATE-ISR PASS"
        try:
            result = subprocess.run(qemu_command, text=True, capture_output=True,
                                    timeout=3, cwd=self.root)
        except subprocess.TimeoutExpired as error:
            raise RuntimeError("QEMU timeout") from error
        output = debug.read_text(errors="replace") if debug.exists() else ""
        marker_ok = expected in output
        unexpected_pass = "PRIVATE-ISR PASS" in output
        expected_exit = 67 if metadata["negative_control"] else 33
        exit_ok = result.returncode == expected_exit
        if metadata["negative_control"]:
            ok = marker_ok and not unexpected_pass and exit_ok
        else:
            ok = marker_ok and exit_ok
        record = {
            **metadata, "qemu": qemu_command, "qemu_exit_code": result.returncode,
            "qemu_duration_seconds": time.time() - started,
            "debugcon": str(debug), "debugcon_text": output,
            "expected_marker": expected, "expected_exit_code": expected_exit,
            "exit_code_ok": exit_ok, "ok": ok,
        }
        (run_dir / "result.json").write_text(json.dumps(record, indent=2) + "\n")
        if not ok:
            raise RuntimeError(f"runtime marker mismatch: {output!r}")
        return record


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--build", action="store_true",
                        help="build before execution (the default path also builds)")
    parser.add_argument("--out", default="./out")
    parser.add_argument("--optimization")
    parser.add_argument("--memory-model")
    parser.add_argument("--stack-pointer")
    parser.add_argument("--mode", choices=("normal", "tail"), default="normal")
    parser.add_argument("--negative-control", action="store_true")
    args = parser.parse_args()
    fixture = Fixture(Path(args.out).resolve())
    lanes = select_lanes(args.optimization, args.memory_model,
                         args.stack_pointer, args.negative_control)
    results = []
    for lane in lanes:
        try:
            image, metadata = fixture.build(lane, args.mode, args.negative_control)
            results.append(fixture.execute(image, metadata))
        except Exception as error:
            results.append({"lane_id": lane["id"], "mode": args.mode,
                            "optimization": lane["optimization"],
                            "memory_model": lane["memory_model"],
                            "stack_pointer": lane["stack_pointer_name"],
                            "negative_control": args.negative_control,
                            "ok": False, "error": str(error)})
    manifest = {
        "workspace": str(fixture.root), "compiler": str(fixture.compiler),
        "linker": str(fixture.linker), "gdb": fixture.gdb,
        "nasm": fixture.nasm, "mode": args.mode,
        "results": results,
        "passed": sum(1 for result in results if result.get("ok")),
        "failed": sum(1 for result in results if not result.get("ok")),
    }
    fixture.out.joinpath("manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(json.dumps({"passed": manifest["passed"], "failed": manifest["failed"],
                      "manifest": str(fixture.out / "manifest.json")}))
    return 0 if manifest["failed"] == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
