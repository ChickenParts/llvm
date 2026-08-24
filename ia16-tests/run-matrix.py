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

DEFAULT_CPUS = ("8086", "80186", "80286", "80386")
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
    "elf": ("ia16-none-elf", "elf", "elf32-ia16"),
    "omf": ("ia16-pc-msdos", "omf", "omf-i86"),
}
FLOAT_FLAGS = {"default": (), "soft": ("-msoft-float",)}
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
        help="directory containing clang, llvm-objdump, and llvm-nm",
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
        help="remove successful objects and disassemblies after hashing",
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
    for child in ("objects", "logs", "disassembly"):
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
        validate_values("optimization levels", optimizations, set(DEFAULT_OPTIMIZATIONS))
        validate_values("debug levels", debug_levels, set(DEBUG_FLAGS))
        validate_values("object formats", formats, set(FORMAT_CONFIG))
        validate_values("floating-point modes", float_modes, set(FLOAT_FLAGS))

        output = prepare_output(args.out, args.allow_existing)
        bin_dir = args.bin_dir.resolve()
        clang = resolve_tool(bin_dir, "clang")
        objdump = resolve_tool(bin_dir, "llvm-objdump")
        nm = resolve_tool(bin_dir, "llvm-nm")

        tools: dict[str, dict[str, object]] = {}
        for name, path in (
            ("clang", clang),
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
            "schema": 2,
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
            opt_name = optimization[1:] if optimization.startswith("-") else optimization
            cell = "-".join(
                (cpu, model, opt_name, debug, object_format, float_mode)
            )
            object_path = output / "objects" / f"{cell}.o"
            log_path = output / "logs" / f"{cell}.log"
            disassembly_path = output / "disassembly" / f"{cell}.txt"
            command = [
                str(clang),
                f"--target={triple}",
                f"-mcpu={cpu}",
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
                "-c",
                str(source),
                "-o",
                str(object_path),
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
            )
            try:
                compile_result = run_capture(command, args.timeout)
                log_text = command_log(command, compile_result.stdout)
                if compile_result.returncode != 0:
                    result.reason = f"clang exited {compile_result.returncode}"
                elif not object_path.is_file() or object_path.stat().st_size == 0:
                    result.reason = "compiler produced no non-empty object"
                else:
                    header_result = run_capture(
                        [str(objdump), "--file-headers", str(object_path)],
                        args.timeout,
                    )
                    log_text += "\nobject headers:\n" + header_result.stdout
                    if header_result.returncode != 0:
                        result.reason = (
                            "llvm-objdump --file-headers exited "
                            f"{header_result.returncode}"
                        )
                    elif f"file format {expected_format}" not in header_result.stdout:
                        result.reason = f"expected object format {expected_format}"
                    else:
                        nm_result = run_capture([str(nm), str(object_path)], args.timeout)
                        log_text += "\nllvm-nm:\n" + nm_result.stdout
                        if nm_result.returncode != 0:
                            result.reason = f"llvm-nm exited {nm_result.returncode}"
                        else:
                            disassembly_result = run_capture(
                                [str(objdump), "-d", str(object_path)], args.timeout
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
                                result.reason = (
                                    "llvm-objdump produced no disassembly evidence"
                                )
                            elif cpu != "80386" and PRE386_REGISTER.search(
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
                                    "pre-386 output contains 32-bit or FS/GS "
                                    "registers: " + ", ".join(matches)
                                )
                            else:
                                result.status = "passed"
                                result.object_format = expected_format
                                result.bytes = object_path.stat().st_size
                                result.sha256 = file_sha256(object_path)
                                result.disassembly_bytes = (
                                    disassembly_path.stat().st_size
                                )
                                result.disassembly_sha256 = file_sha256(
                                    disassembly_path
                                )
                                if args.discard_objects:
                                    object_path.unlink(missing_ok=True)
                                    disassembly_path.unlink(missing_ok=True)
                log_path.write_text(log_text, encoding="utf-8")
            except subprocess.TimeoutExpired as error:
                result.status = "failed"
                result.reason = f"tool timed out after {args.timeout}s: {error.cmd}"
                partial = error.stdout or ""
                if isinstance(partial, bytes):
                    partial = partial.decode(errors="replace")
                log_path.write_text(command_log(command, partial), encoding="utf-8")
            except OSError as error:
                result.status = "failed"
                result.reason = str(error)
                log_path.write_text(
                    command_log(command, str(error)), encoding="utf-8"
                )
            try:
                result.log_bytes = log_path.stat().st_size
                result.log_sha256 = file_sha256(log_path)
                if result.log_bytes == 0:
                    raise ValueError("retained log is empty")
            except (OSError, ValueError) as error:
                result.status = "failed"
                evidence_error = f"failed to retain log evidence: {error}"
                result.reason = (
                    f"{result.reason}; {evidence_error}"
                    if result.reason
                    else evidence_error
                )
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
