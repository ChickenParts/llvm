#!/usr/bin/env python3
"""Compile a freestanding IA-16 corpus across the release acceptance matrix."""
from __future__ import annotations

import argparse
import csv
import hashlib
import itertools
import json
import os
import platform
import re
import shlex
import subprocess
import sys
import time
from dataclasses import asdict, dataclass
from pathlib import Path

DEFAULT_CPUS = ("8086", "80186", "80286", "80386", "80486")
DEFAULT_MODELS = ("tiny", "small", "medium", "compact", "large")
DEFAULT_OPTIMIZATIONS = ("-O0", "-O1", "-O2", "-O3", "-Os", "-Oz")
DEFAULT_DEBUG_LEVELS = ("none", "line", "full")
DEFAULT_FORMATS = ("elf", "omf")
DEFAULT_FLOAT_MODES = ("default", "soft")

POINTER_SIZES = {
    "tiny": (2, 2),
    "small": (2, 2),
    "medium": (2, 4),
    "compact": (4, 2),
    "large": (4, 4),
}
DEBUG_FLAGS = {"none": (), "line": ("-gline-tables-only",), "full": ("-g",)}
FORMAT_CONFIG = {
    "elf": ("ia16-none-elf", "elf", "elf32-i386"),
    "omf": ("ia16-pc-msdos", "omf", "omf-i86"),
}
FLOAT_FLAGS = {"default": (), "soft": ("-msoft-float",)}
PRE386_CPUS = frozenset(("8086", "80186", "80286", "v20", "v30"))
PRE386_REGISTER = re.compile(
    r"(^|[\s,(])(%?e(ax|bx|cx|dx|si|di|bp|sp)|%?(fs|gs))([\s,)]|$)",
    re.IGNORECASE | re.MULTILINE,
)


@dataclass
class CellResult:
    cell: str
    cpu: str
    model: str
    optimization: str
    debug: str
    format: str
    float_mode: str
    status: str
    object_format: str = ""
    bytes: int = 0
    sha256: str = ""
    seconds: float = 0.0
    log: str = ""
    log_bytes: int = 0
    log_sha256: str = ""
    disassembly: str = ""
    disassembly_bytes: int = 0
    disassembly_sha256: str = ""
    assembly: str = ""
    assembly_bytes: int = 0
    assembly_sha256: str = ""
    cpu_audit: str = ""
    cpu_audit_bytes: int = 0
    cpu_audit_sha256: str = ""
    reason: str = ""


def env_words(name: str, defaults: tuple[str, ...]) -> tuple[str, ...]:
    raw = os.environ.get(name)
    if raw is None or not raw.strip():
        return defaults
    values = tuple(shlex.split(raw))
    if not values:
        raise ValueError(f"{name} produced an empty matrix dimension")
    return values


def env_bool(name: str, default: bool) -> bool:
    raw = os.environ.get(name)
    if raw is None:
        return default
    normalized = raw.strip().lower()
    if normalized in {"1", "true", "yes", "on"}:
        return True
    if normalized in {"0", "false", "no", "off"}:
        return False
    raise ValueError(f"{name} must be 0/1, true/false, yes/no, or on/off")


def file_sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def resolve_tool(bin_dir: Path, name: str) -> Path:
    candidates = [bin_dir / name]
    if os.name == "nt":
        candidates.insert(0, bin_dir / f"{name}.exe")
    else:
        candidates.append(bin_dir / f"{name}.exe")
    for candidate in candidates:
        if candidate.is_file() and (os.name == "nt" or os.access(candidate, os.X_OK)):
            return candidate.resolve()
    raise FileNotFoundError(f"{name} is missing or non-executable under {bin_dir}")


def run_capture(command: list[str], timeout: int) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        command,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        check=False,
        timeout=timeout,
    )


def validate_values(name: str, values: tuple[str, ...], allowed: set[str]) -> None:
    invalid = sorted(set(values) - allowed)
    if invalid:
        raise ValueError(f"unsupported {name}: {', '.join(invalid)}")


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    script = Path(__file__).resolve()
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "bin_dir",
        nargs="?",
        type=Path,
        default=Path(os.environ.get("LLVM_BIN_DIR", "build/bin")),
        help="directory containing clang, llvm-mc, llvm-objdump, and llvm-nm",
    )
    parser.add_argument(
        "--source",
        type=Path,
        default=Path(
            os.environ.get("IA16_MATRIX_SOURCE", script.with_name("matrix-smoke.c"))
        ),
    )
    parser.add_argument(
        "--out",
        type=Path,
        default=Path(os.environ.get("IA16_MATRIX_OUT", "ia16-matrix-results")),
    )
    parser.add_argument(
        "--allow-existing",
        action="store_true",
        default=env_bool("IA16_MATRIX_ALLOW_EXISTING", False),
        help="reuse a non-empty output directory (development only)",
    )
    parser.add_argument(
        "--discard-objects",
        action="store_true",
        default=not env_bool("IA16_MATRIX_KEEP_OBJECTS", True),
        help="remove successful object, disassembly, and assembly files after hashing",
    )
    parser.add_argument(
        "--timeout",
        type=int,
        default=int(os.environ.get("IA16_MATRIX_CELL_TIMEOUT", "120")),
        help="per-tool invocation timeout in seconds",
    )
    args = parser.parse_args(argv)
    if args.timeout < 1:
        parser.error("--timeout must be positive")
    return args


def prepare_output(path: Path, allow_existing: bool) -> Path:
    output = path.resolve()
    if output.exists() and not output.is_dir():
        raise NotADirectoryError(f"output path is not a directory: {output}")
    if output.is_dir() and not allow_existing:
        entries = list(output.iterdir())
        if entries:
            names = ", ".join(entry.name for entry in sorted(entries)[:8])
            raise FileExistsError(
                f"output directory is not empty: {output} ({names}); "
                "remove it or pass --allow-existing for development"
            )
    for child in ("objects", "logs", "disassembly", "assembly", "cpu-audit"):
        (output / child).mkdir(parents=True, exist_ok=True)
    return output


def command_log(command: list[str], output: str) -> str:
    return f"command: {shlex.join(command)}\n\n{output}"


def main(argv: list[str] | None = None) -> int:
    try:
        args = parse_args(argv)
        source = args.source.resolve()
        if not source.is_file():
            raise FileNotFoundError(f"matrix source does not exist: {source}")

        cpus = env_words("IA16_MATRIX_CPUS", DEFAULT_CPUS)
        models = env_words("IA16_MATRIX_MODELS", DEFAULT_MODELS)
        optimizations = env_words("IA16_MATRIX_OPT_LEVELS", DEFAULT_OPTIMIZATIONS)
        debug_levels = env_words("IA16_MATRIX_DEBUG_LEVELS", DEFAULT_DEBUG_LEVELS)
        formats = env_words("IA16_MATRIX_FORMATS", DEFAULT_FORMATS)
        float_modes = env_words("IA16_MATRIX_FLOAT_MODES", DEFAULT_FLOAT_MODES)

        validate_values("CPU values", cpus, set(DEFAULT_CPUS))
        validate_values("memory models", models, set(POINTER_SIZES))
        validate_values(
            "optimization levels", optimizations, set(DEFAULT_OPTIMIZATIONS)
        )
        validate_values("debug levels", debug_levels, set(DEBUG_FLAGS))
        validate_values("object formats", formats, set(FORMAT_CONFIG))
        validate_values("floating-point modes", float_modes, set(FLOAT_FLAGS))

        output = prepare_output(args.out, args.allow_existing)
        bin_dir = args.bin_dir.resolve()
        clang = resolve_tool(bin_dir, "clang")
        llvm_mc = resolve_tool(bin_dir, "llvm-mc")
        objdump = resolve_tool(bin_dir, "llvm-objdump")
        nm = resolve_tool(bin_dir, "llvm-nm")

        tools: dict[str, dict[str, object]] = {}
        for name, path in (
            ("clang", clang),
            ("llvm-mc", llvm_mc),
            ("llvm-objdump", objdump),
            ("llvm-nm", nm),
        ):
            version = run_capture([str(path), "--version"], args.timeout)
            if version.returncode != 0:
                raise RuntimeError(
                    f"{name} --version exited {version.returncode}: {version.stdout}"
                )
            tools[name] = {
                "path": str(path),
                "sha256": file_sha256(path),
                "version": version.stdout.strip(),
            }

        dimensions = {
            "cpus": cpus,
            "models": models,
            "optimizations": optimizations,
            "debug_levels": debug_levels,
            "formats": formats,
            "float_modes": float_modes,
        }
        cells = list(
            itertools.product(
                cpus,
                models,
                optimizations,
                debug_levels,
                formats,
                float_modes,
            )
        )
        provenance = {
            "schema": 3,
            "argv": sys.argv if argv is None else [str(Path(__file__)), *argv],
            "platform": platform.platform(),
            "machine": platform.machine(),
            "python": sys.version,
            "source": str(source),
            "source_sha256": file_sha256(source),
            "output": str(output),
            "dimensions": dimensions,
            "cell_count": len(cells),
            "timeout_seconds": args.timeout,
            "discard_objects": args.discard_objects,
            "tools": tools,
        }
        (output / "provenance.json").write_text(
            json.dumps(provenance, indent=2) + "\n", encoding="utf-8"
        )

        results: list[CellResult] = []
        failures: list[CellResult] = []
        for index, (
            cpu,
            model,
            optimization,
            debug,
            object_format,
            float_mode,
        ) in enumerate(cells, 1):
            data_pointer_size, code_pointer_size = POINTER_SIZES[model]
            triple, format_flag, expected_format = FORMAT_CONFIG[object_format]
            opt_name = (
                optimization[1:] if optimization.startswith("-") else optimization
            )
            cell = "-".join(
                (cpu, model, opt_name, debug, object_format, float_mode)
            )
            object_path = output / "objects" / f"{cell}.o"
            log_path = output / "logs" / f"{cell}.log"
            disassembly_path = output / "disassembly" / f"{cell}.txt"
            assembly_path = output / "assembly" / f"{cell}.s"
            cpu_audit_path = output / "cpu-audit" / f"{cell}.log"
            driver_flags = [
                f"--target={triple}",
                f"-march={cpu}",
                f"-mmemory-model={model}",
                f"-fobject-format={format_flag}",
                optimization,
                *DEBUG_FLAGS[debug],
                *FLOAT_FLAGS[float_mode],
                "-std=c11",
                "-ffreestanding",
                "-fno-builtin",
                "-fno-stack-protector",
                "-fno-ident",
                "-Werror",
                f"-DEXPECT_DATA_PTR_SIZE={data_pointer_size}",
                f"-DEXPECT_CODE_PTR_SIZE={code_pointer_size}",
            ]
            object_command = [
                str(clang),
                *driver_flags,
                "-c",
                str(source),
                "-o",
                str(object_path),
            ]
            assembly_command = [
                str(clang),
                *driver_flags,
                "-S",
                str(source),
                "-o",
                str(assembly_path),
            ]
            audit_command = [
                str(llvm_mc),
                f"-triple={triple}",
                f"-mcpu={cpu}",
                "-filetype=null",
                str(assembly_path),
            ]
            started = time.monotonic()
            result = CellResult(
                cell,
                cpu,
                model,
                optimization,
                debug,
                object_format,
                float_mode,
                "failed",
                log=str(log_path),
                disassembly=str(disassembly_path),
                assembly=str(assembly_path),
                cpu_audit=str(cpu_audit_path),
            )
            log_sections: list[str] = []
            audit_sections: list[str] = []
            active_command = object_command
            active_heading = "object compile"
            active_is_audit = False

            def run_step(
                step_command: list[str], heading: str, *, audit: bool = False
            ) -> subprocess.CompletedProcess[str]:
                nonlocal active_command, active_heading, active_is_audit
                active_command = step_command
                active_heading = heading
                active_is_audit = audit
                completed = run_capture(step_command, args.timeout)
                entry = f"{heading}:\n{command_log(step_command, completed.stdout)}"
                log_sections.append(entry)
                if audit:
                    audit_sections.append(entry)
                return completed

            try:
                compile_result = run_step(object_command, "object compile")
                if compile_result.returncode != 0:
                    result.reason = (
                        "clang object compile exited "
                        f"{compile_result.returncode}"
                    )
                elif not object_path.is_file() or object_path.stat().st_size == 0:
                    result.reason = "compiler produced no non-empty object"

                if not result.reason:
                    header_result = run_step(
                        [str(objdump), "--file-headers", str(object_path)],
                        "object headers",
                    )
                    if header_result.returncode != 0:
                        result.reason = (
                            "llvm-objdump --file-headers exited "
                            f"{header_result.returncode}"
                        )
                    elif f"file format {expected_format}" not in header_result.stdout:
                        result.reason = f"expected object format {expected_format}"

                if not result.reason:
                    nm_result = run_step(
                        [str(nm), str(object_path)], "symbol table"
                    )
                    if nm_result.returncode != 0:
                        result.reason = f"llvm-nm exited {nm_result.returncode}"

                if not result.reason:
                    disassembly_result = run_step(
                        [str(objdump), "-d", "--triple=ia16", f"--mcpu={cpu}",
                         str(object_path)], "disassembly"
                    )
                    disassembly_path.write_text(
                        disassembly_result.stdout, encoding="utf-8"
                    )
                    if disassembly_result.returncode != 0:
                        result.reason = (
                            "llvm-objdump -d exited "
                            f"{disassembly_result.returncode}"
                        )
                    elif disassembly_path.stat().st_size == 0:
                        result.reason = "llvm-objdump produced no disassembly evidence"
                    elif cpu in PRE386_CPUS and PRE386_REGISTER.search(
                        disassembly_result.stdout
                    ):
                        matches = sorted(
                            {
                                match.group(2)
                                for match in PRE386_REGISTER.finditer(
                                    disassembly_result.stdout
                                )
                            }
                        )
                        result.reason = (
                            "pre-386 output contains 32-bit or FS/GS registers: "
                            + ", ".join(matches)
                        )

                if not result.reason:
                    assembly_result = run_step(
                        assembly_command, "assembly emission", audit=True
                    )
                    if assembly_result.returncode != 0:
                        result.reason = (
                            "clang assembly emission exited "
                            f"{assembly_result.returncode}"
                        )
                    elif (
                        not assembly_path.is_file()
                        or assembly_path.stat().st_size == 0
                    ):
                        result.reason = (
                            "compiler produced no non-empty assembly audit input"
                        )

                if not result.reason:
                    audit_result = run_step(
                        audit_command, "CPU-floor reassembly", audit=True
                    )
                    if audit_result.returncode != 0:
                        result.reason = (
                            "llvm-mc CPU-floor audit exited "
                            f"{audit_result.returncode}"
                        )
            except subprocess.TimeoutExpired as error:
                result.reason = f"tool timed out after {args.timeout}s: {error.cmd}"
                partial = error.stdout or ""
                if isinstance(partial, bytes):
                    partial = partial.decode(errors="replace")
                entry = (
                    f"{active_heading} (timed out):\n"
                    f"{command_log(active_command, partial)}"
                )
                log_sections.append(entry)
                if active_is_audit:
                    audit_sections.append(entry)
            except OSError as error:
                result.reason = str(error)
                entry = (
                    f"{active_heading} (operating-system error):\n"
                    f"{command_log(active_command, str(error))}"
                )
                log_sections.append(entry)
                if active_is_audit:
                    audit_sections.append(entry)

            try:
                if audit_sections:
                    cpu_audit_path.write_text(
                        "\n\n".join(audit_sections) + "\n", encoding="utf-8"
                    )
                log_path.write_text(
                    "\n\n".join(log_sections) + "\n", encoding="utf-8"
                )
            except OSError as error:
                evidence_error = f"failed to retain command evidence: {error}"
                result.reason = (
                    f"{result.reason}; {evidence_error}"
                    if result.reason
                    else evidence_error
                )

            try:
                result.log_bytes = log_path.stat().st_size
                result.log_sha256 = file_sha256(log_path)
                if result.log_bytes == 0:
                    raise ValueError("retained log is empty")
            except (OSError, ValueError) as error:
                evidence_error = f"failed to retain log evidence: {error}"
                result.reason = (
                    f"{result.reason}; {evidence_error}"
                    if result.reason
                    else evidence_error
                )

            if not result.reason:
                try:
                    result.object_format = expected_format
                    result.bytes = object_path.stat().st_size
                    result.sha256 = file_sha256(object_path)
                    result.disassembly_bytes = disassembly_path.stat().st_size
                    result.disassembly_sha256 = file_sha256(disassembly_path)
                    result.assembly_bytes = assembly_path.stat().st_size
                    result.assembly_sha256 = file_sha256(assembly_path)
                    result.cpu_audit_bytes = cpu_audit_path.stat().st_size
                    result.cpu_audit_sha256 = file_sha256(cpu_audit_path)
                    if min(
                        result.bytes,
                        result.disassembly_bytes,
                        result.assembly_bytes,
                        result.cpu_audit_bytes,
                    ) <= 0:
                        raise ValueError("retained matrix artifact is empty")
                    result.status = "passed"
                except (OSError, ValueError) as error:
                    result.reason = f"failed to retain matrix evidence: {error}"

            if result.status == "passed" and args.discard_objects:
                object_path.unlink(missing_ok=True)
                disassembly_path.unlink(missing_ok=True)
                assembly_path.unlink(missing_ok=True)

            result.seconds = round(time.monotonic() - started, 3)
            results.append(result)
            if result.status != "passed":
                failures.append(result)
                print(
                    f"FAIL {cell}: {result.reason} (see {log_path})",
                    file=sys.stderr,
                )
            if index == 1 or index == len(cells) or index % 25 == 0:
                print(
                    f"matrix progress: {index}/{len(cells)} cells, "
                    f"{index - len(failures)} passed, {len(failures)} failed"
                )

        manifest_fields = list(CellResult.__dataclass_fields__)
        with (output / "manifest.tsv").open(
            "w", encoding="utf-8", newline=""
        ) as stream:
            writer = csv.DictWriter(
                stream, fieldnames=manifest_fields, delimiter="\t"
            )
            writer.writeheader()
            for result in results:
                writer.writerow(asdict(result))
        (output / "failures.json").write_text(
            json.dumps([asdict(result) for result in failures], indent=2) + "\n",
            encoding="utf-8",
        )
        summary = {
            "total": len(results),
            "passed": len(results) - len(failures),
            "failed": len(failures),
            "manifest": str(output / "manifest.tsv"),
            "failures": str(output / "failures.json"),
            "provenance": str(output / "provenance.json"),
        }
        (output / "summary.json").write_text(
            json.dumps(summary, indent=2) + "\n", encoding="utf-8"
        )
        print("IA-16 compiler matrix")
        for key, value in summary.items():
            print(f"{key}={value}")
        return int(bool(failures))
    except (
        FileExistsError,
        FileNotFoundError,
        NotADirectoryError,
        ValueError,
        RuntimeError,
    ) as error:
        print(f"error: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
