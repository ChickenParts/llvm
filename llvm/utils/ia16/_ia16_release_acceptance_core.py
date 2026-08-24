#!/usr/bin/env python3
"""Run every IA-16 release gate against one clean, pinned checkout."""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import hashlib
import json
import os
import re
import shlex
import subprocess
import sys
import tarfile
import time
import traceback
from pathlib import Path
from typing import Any

MATRIX = {
    "cpus": ["8086", "80186", "80286", "80386", "80486"],
    "models": ["tiny", "small", "medium", "compact", "large"],
    "optimizations": ["-O0", "-O1", "-O2", "-O3", "-Os", "-Oz"],
    "debug_levels": ["none", "line", "full"],
    "formats": ["elf", "omf"],
    "float_modes": ["default", "soft"],
}
MATRIX_CELLS = 1
for _dimension in MATRIX.values():
    MATRIX_CELLS *= len(_dimension)


def source_root() -> Path:
    here = Path(__file__).resolve()
    for path in (*here.parents, Path.cwd(), *Path.cwd().parents):
        if (path / "llvm/CMakeLists.txt").is_file():
            return path.resolve()
    return Path.cwd().resolve()


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def json_object(path: Path) -> tuple[dict[str, Any] | None, str]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return None, str(error)
    return (value, "") if isinstance(value, dict) else (None, "not a JSON object")


def within(path: Path, parent: Path) -> bool:
    try:
        return os.path.commonpath((str(path.resolve()), str(parent.resolve()))) == str(
            parent.resolve()
        )
    except ValueError:
        return False


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    source = source_root()
    stamp = dt.datetime.now().strftime("%Y%m%d-%H%M%S")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-dir", type=Path, default=source)
    parser.add_argument(
        "--build-dir",
        type=Path,
        default=source.parent / f"{source.name}-build-ia16-acceptance",
    )
    parser.add_argument(
        "--report-dir",
        type=Path,
        default=source.parent / "ia16-release-results" / stamp,
    )
    parser.add_argument("--expected-head")
    parser.add_argument("--expected-branch")
    parser.add_argument("--allow-unpinned", action="store_true")
    parser.add_argument("--allow-dirty", action="store_true")
    parser.add_argument("--jobs", type=int, default=max(1, min(os.cpu_count() or 1, 8)))
    parser.add_argument(
        "--build-type",
        choices=("Release", "RelWithDebInfo", "Debug"),
        default="Release",
    )
    parser.add_argument("--configure", action="store_true")
    parser.add_argument("--skip-configure", action="store_true")
    parser.add_argument("--skip-build", action="store_true")
    parser.add_argument("--require-cold-build", action="store_true")
    parser.add_argument("--broad", action="store_true")
    parser.add_argument("--external", action="store_true")
    parser.add_argument("--require-external", action="store_true")
    parser.add_argument("--property-cases", type=int, default=1_000_000)
    parser.add_argument("--matrix-timeout", type=int, default=120)
    parser.add_argument(
        "--harness-script",
        type=Path,
        default=source / "llvm/utils/ia16/run-acceptance.py",
        help=argparse.SUPPRESS,
    )
    parser.add_argument(
        "--matrix-script",
        type=Path,
        default=source / "ia16-tests/run-matrix.py",
        help=argparse.SUPPRESS,
    )
    args = parser.parse_args(argv)

    if args.jobs < 1 or args.property_cases < 0 or args.matrix_timeout < 1:
        parser.error("invalid jobs, property-case count, or matrix timeout")
    if args.configure and args.skip_configure:
        parser.error("--configure and --skip-configure are mutually exclusive")
    if args.require_cold_build and (args.skip_configure or args.skip_build):
        parser.error("--require-cold-build cannot reuse a configure or build")
    if bool(args.expected_head) != bool(args.expected_branch):
        parser.error("--expected-head and --expected-branch must be paired")
    if not args.expected_head and not args.allow_unpinned:
        parser.error("pin both branch and full commit SHA for a release run")
    if args.expected_head:
        if not re.fullmatch(r"[0-9a-fA-F]{40}", args.expected_head):
            parser.error("--expected-head must be a full 40-digit SHA")
        args.expected_head = args.expected_head.lower()
    if args.require_external:
        args.external = True
    return args


class Run:
    def __init__(self, args: argparse.Namespace):
        self.args = args
        self.source = args.source_dir.resolve()
        self.build = args.build_dir.resolve()
        self.output = args.report_dir.resolve()
        self.harness = args.harness_script.resolve()
        self.matrix_runner = args.matrix_script.resolve()
        self.logs = self.output / "logs"
        self.failed = False
        self.checks: list[dict[str, str]] = []
        self.steps: list[dict[str, Any]] = []
        self.checkouts: dict[str, dict[str, str]] = {}
        self.harness_manifest: dict[str, Any] | None = None
        self.matrix_summary: dict[str, Any] | None = None
        self.matrix_provenance: dict[str, Any] | None = None

        if not (self.source / "llvm/CMakeLists.txt").is_file():
            raise FileNotFoundError(f"not an LLVM checkout: {self.source}")
        if within(self.output, self.source):
            raise ValueError("the report directory must be outside the source checkout")
        if self.output.exists():
            if not self.output.is_dir():
                raise NotADirectoryError(str(self.output))
            entries = sorted(self.output.iterdir())
            if entries:
                raise FileExistsError(
                    f"report directory is not empty: {self.output} "
                    f"({', '.join(path.name for path in entries[:8])})"
                )
        self.logs.mkdir(parents=True, exist_ok=True)

    def capture(self, *command: str) -> str:
        try:
            result = subprocess.run(
                command,
                cwd=self.source,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                check=False,
            )
        except OSError:
            return ""
        return result.stdout.strip() if result.returncode == 0 else ""

    def snapshot(self) -> dict[str, str]:
        return {
            "head": self.capture("git", "rev-parse", "HEAD").lower(),
            "branch": self.capture("git", "branch", "--show-current"),
            "status": self.capture("git", "status", "--porcelain=v1"),
        }

    def check(self, name: str, passed: bool, note: str) -> bool:
        self.checks.append(
            {"name": name, "status": "passed" if passed else "failed", "note": note}
        )
        self.failed |= not passed
        print(f"{'PASS' if passed else 'FAIL'} {name}: {note}")
        return passed

    def command(
        self, name: str, command: list[str], env: dict[str, str] | None = None
    ) -> dict[str, Any]:
        log = self.logs / f"{len(self.steps) + 1:02d}-{'-'.join(name.lower().split())}.log"
        started = time.monotonic()
        returncode: int | None
        note = ""
        merged = os.environ.copy()
        merged.update(env or {})
        with log.open("w", encoding="utf-8", errors="replace") as stream:
            stream.write(f"cwd: {self.source}\ncommand: {shlex.join(command)}\n\n")
            stream.flush()
            try:
                result = subprocess.run(
                    command,
                    cwd=self.source,
                    env=merged,
                    text=True,
                    stdout=stream,
                    stderr=subprocess.STDOUT,
                    check=False,
                )
                returncode = result.returncode
            except OSError as error:
                returncode = None
                note = str(error)
                stream.write(f"\n{error}\n")
        step = {
            "name": name,
            "status": "passed" if returncode == 0 else "failed",
            "command": command,
            "log": str(log.relative_to(self.output)),
            "seconds": round(time.monotonic() - started, 3),
            "returncode": returncode,
            "note": note,
        }
        self.steps.append(step)
        self.failed |= returncode != 0
        print(f"{step['status'].upper():6} {name}")
        return step

    def validate_checkout(self) -> bool:
        initial = self.snapshot()
        self.checkouts["initial"] = initial
        valid = self.check("Git checkout", bool(initial["head"]), initial["head"] or "unknown")
        if self.args.expected_head:
            valid &= self.check(
                "expected commit",
                initial["head"] == self.args.expected_head,
                f"actual={initial['head']}; expected={self.args.expected_head}",
            )
            valid &= self.check(
                "expected branch",
                initial["branch"] == self.args.expected_branch,
                f"actual={initial['branch']}; expected={self.args.expected_branch}",
            )
        else:
            self.check("unpinned development run", True, "explicitly allowed")
        valid &= self.check(
            "clean checkout",
            not initial["status"] or self.args.allow_dirty,
            initial["status"] or "clean",
        )
        valid &= self.check("baseline harness present", self.harness.is_file(), str(self.harness))
        valid &= self.check(
            "matrix runner present", self.matrix_runner.is_file(), str(self.matrix_runner)
        )
        return bool(valid)

    def harness_command(self) -> list[str]:
        command = [
            sys.executable,
            str(self.harness),
            "--source-dir",
            str(self.source),
            "--build-dir",
            str(self.build),
            "--report-dir",
            str(self.output / "harness"),
            "--jobs",
            str(self.args.jobs),
            "--build-type",
            self.args.build_type,
            "--property-cases",
            str(self.args.property_cases),
        ]
        if self.args.expected_head:
            command += [
                "--expected-head",
                self.args.expected_head,
                "--expected-branch",
                self.args.expected_branch,
            ]
        else:
            command.append("--allow-unpinned")
        for enabled, flag in (
            (self.args.configure, "--configure"),
            (self.args.skip_configure, "--skip-configure"),
            (self.args.skip_build, "--skip-build"),
            (self.args.require_cold_build, "--require-cold-build"),
            (self.args.broad, "--broad"),
            (self.args.external, "--external"),
            (self.args.require_external, "--require-external"),
            (self.args.allow_dirty, "--allow-dirty"),
        ):
            if enabled:
                command.append(flag)
        return command

    def verify_harness(self, step: dict[str, Any]) -> None:
        manifest, error = json_object(self.output / "harness/manifest.json")
        self.harness_manifest = manifest
        notes = [error] if error else []
        valid = step["returncode"] == 0 and manifest is not None
        expected = {
            "status": "passed",
            "git_head": self.checkouts["initial"]["head"],
            "git_branch": self.checkouts["initial"]["branch"],
        }
        if self.args.expected_head:
            expected |= {
                "expected_head": self.args.expected_head,
                "expected_branch": self.args.expected_branch,
            }
        if manifest:
            for key, value in expected.items():
                if manifest.get(key) != value:
                    valid = False
                    notes.append(f"{key}={manifest.get(key)!r}, expected {value!r}")
            if self.args.require_external and manifest.get("scope") != "full":
                valid = False
                notes.append(
                    f"scope={manifest.get('scope')!r}, expected 'full'"
                )

        archive = self.output / "harness.tar.gz"
        checksum = self.output / "harness.tar.gz.sha256"
        try:
            fields = checksum.read_text(encoding="utf-8").split()
            expected_hash, filename = fields[0].lower(), fields[-1]
            archive_valid = (
                filename == archive.name
                and re.fullmatch(r"[0-9a-f]{64}", expected_hash) is not None
                and sha256(archive) == expected_hash
            )
            with tarfile.open(archive, "r:gz") as input_archive:
                archive_valid &= "harness/manifest.json" in input_archive.getnames()
        except (OSError, IndexError, tarfile.TarError) as exception:
            archive_valid = False
            notes.append(str(exception))
        valid &= archive_valid
        if not archive_valid:
            notes.append("harness archive or checksum is invalid")
        self.check(
            "baseline harness evidence",
            valid,
            "manifest and archive verified" if valid else "; ".join(notes),
        )

    def matrix_command(self) -> tuple[list[str], dict[str, str]]:
        command = [
            sys.executable,
            str(self.matrix_runner),
            str(self.build / "bin"),
            "--out",
            str(self.output / "compiler-matrix"),
            "--timeout",
            str(self.args.matrix_timeout),
        ]
        environment = {
            "IA16_MATRIX_SOURCE": str(
                self.source / "ia16-tests/matrix-smoke.c"
            ),
            "IA16_MATRIX_OUT": str(self.output / "compiler-matrix"),
            "IA16_MATRIX_CPUS": " ".join(MATRIX["cpus"]),
            "IA16_MATRIX_MODELS": " ".join(MATRIX["models"]),
            "IA16_MATRIX_OPT_LEVELS": " ".join(MATRIX["optimizations"]),
            "IA16_MATRIX_DEBUG_LEVELS": " ".join(MATRIX["debug_levels"]),
            "IA16_MATRIX_FORMATS": " ".join(MATRIX["formats"]),
            "IA16_MATRIX_FLOAT_MODES": " ".join(MATRIX["float_modes"]),
            "IA16_MATRIX_KEEP_OBJECTS": "1",
            "IA16_MATRIX_ALLOW_EXISTING": "0",
        }
        return command, environment

    def verify_matrix(self, step: dict[str, Any]) -> None:
        directory = self.output / "compiler-matrix"
        summary, summary_error = json_object(directory / "summary.json")
        provenance, provenance_error = json_object(directory / "provenance.json")
        self.matrix_summary, self.matrix_provenance = summary, provenance
        notes = [note for note in (summary_error, provenance_error) if note]
        valid = step["returncode"] == 0 and summary is not None and provenance is not None

        for key, expected in (
            ("total", MATRIX_CELLS),
            ("passed", MATRIX_CELLS),
            ("failed", 0),
        ):
            if not summary or summary.get(key) != expected:
                valid = False
                notes.append(f"{key}={summary.get(key) if summary else None}, expected {expected}")
        if not provenance or provenance.get("cell_count") != MATRIX_CELLS:
            valid = False
            notes.append("wrong provenance cell count")
        if not provenance or provenance.get("dimensions") != MATRIX:
            valid = False
            notes.append("matrix dimensions are not the release dimensions")

        corpus = self.source / "ia16-tests/matrix-smoke.c"
        if (
            not provenance
            or provenance.get("source") != str(corpus.resolve())
            or provenance.get("source_sha256") != sha256(corpus)
        ):
            valid = False
            notes.append("matrix corpus provenance does not match the checkout")
        tools = provenance.get("tools") if provenance else None
        for tool in ("clang", "llvm-objdump", "llvm-nm"):
            digest = tools.get(tool, {}).get("sha256", "") if isinstance(tools, dict) else ""
            if re.fullmatch(r"[0-9a-f]{64}", str(digest)) is None:
                valid = False
                notes.append(f"invalid {tool} provenance")

        try:
            failures = json.loads((directory / "failures.json").read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exception:
            failures = None
            notes.append(str(exception))
        if failures != []:
            valid = False
            notes.append("failures.json is not empty")

        try:
            with (directory / "manifest.tsv").open(
                "r", encoding="utf-8", newline=""
            ) as stream:
                rows = list(csv.DictReader(stream, delimiter="\t"))
        except (OSError, csv.Error) as exception:
            rows = []
            notes.append(str(exception))
        cells = [row.get("cell", "") for row in rows]
        if (
            len(rows) != MATRIX_CELLS
            or len(set(cells)) != MATRIX_CELLS
            or any(row.get("status") != "passed" for row in rows)
        ):
            valid = False
            notes.append(f"matrix manifest is not {MATRIX_CELLS} unique passing rows")

        self.check(
            "full compiler matrix",
            valid,
            f"{MATRIX_CELLS}/{MATRIX_CELLS} cells passed" if valid else "; ".join(notes),
        )

    def unchanged(self, name: str) -> bool:
        snapshot = self.snapshot()
        self.checkouts[name] = snapshot
        valid = snapshot == self.checkouts["initial"]
        return self.check(
            f"checkout unchanged after {name}",
            valid,
            "unchanged" if valid else f"{snapshot!r}",
        )

    def artifact_hashes(self) -> list[dict[str, Any]]:
        paths = (
            Path(__file__).resolve(),
            self.harness,
            self.matrix_runner,
            self.output / "harness/manifest.json",
            self.output / "harness/provenance.json",
            self.output / "harness.tar.gz",
            self.output / "harness.tar.gz.sha256",
            self.output / "compiler-matrix/summary.json",
            self.output / "compiler-matrix/provenance.json",
            self.output / "compiler-matrix/manifest.tsv",
            self.output / "compiler-matrix/failures.json",
        )
        result = []
        for path in paths:
            try:
                result.append(
                    {"path": str(path), "bytes": path.stat().st_size, "sha256": sha256(path)}
                )
            except OSError as error:
                result.append({"path": str(path), "error": str(error)})
        return result

    def finish(self) -> None:
        status = "failed" if self.failed else "passed"
        manifest = {
            "schema": 1,
            "status": status,
            "scope": self.harness_manifest.get("scope", "unknown")
            if self.harness_manifest
            else "unknown",
            "generated_at_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
            "expected_head": self.args.expected_head,
            "expected_branch": self.args.expected_branch,
            "source": str(self.source),
            "build": str(self.build),
            "report": str(self.output),
            "matrix_cell_count": MATRIX_CELLS,
            "checkouts": self.checkouts,
            "checks": self.checks,
            "steps": self.steps,
            "harness": self.harness_manifest,
            "compiler_matrix": {
                "summary": self.matrix_summary,
                "provenance": self.matrix_provenance,
            },
            "artifacts": self.artifact_hashes(),
        }
        (self.output / "release-manifest.json").write_text(
            json.dumps(manifest, indent=2) + "\n", encoding="utf-8"
        )

        rows = "\n".join(
            f"| {check['name']} | {check['status']} | "
            f"{check['note'].replace('|', chr(92) + '|')} |"
            for check in self.checks
        )
        summary = (
            "# IA-16 release acceptance\n\n"
            f"Combined result: **{status.upper()}**  \n"
            f"Commit: `{self.checkouts.get('initial', {}).get('head', 'unknown')}`  \n"
            f"Branch: `{self.checkouts.get('initial', {}).get('branch', 'unknown')}`  \n"
            f"Compiler matrix: **{MATRIX_CELLS} cells**\n\n"
            "| Check | Status | Note |\n|---|:---:|---|\n"
            f"{rows}\n"
        )
        (self.output / "RELEASE_ACCEPTANCE_SUMMARY.md").write_text(
            summary, encoding="utf-8"
        )
        (self.output / "summary.md").write_text(summary, encoding="utf-8")

        archive = self.output.parent / f"{self.output.name}.tar.gz"
        with tarfile.open(archive, "w:gz") as output:
            output.add(self.output, arcname=self.output.name)
        digest = sha256(archive)
        checksum = archive.with_name(f"{archive.name}.sha256")
        checksum.write_text(f"{digest}  {archive.name}\n", encoding="utf-8")
        print(f"report={self.output}\narchive={archive}\nchecksum={checksum}\nsha256={digest}")

    def execute(self) -> int:
        try:
            if self.validate_checkout():
                harness_step = self.command(
                    "baseline acceptance harness", self.harness_command()
                )
                self.verify_harness(harness_step)
                if self.unchanged("harness"):
                    command, environment = self.matrix_command()
                    matrix_step = self.command(
                        "full compiler matrix", command, environment
                    )
                    self.verify_matrix(matrix_step)
                else:
                    self.check("full compiler matrix", False, "checkout changed")
                self.unchanged("matrix")
            else:
                self.check("release execution", False, "initial validation failed")
        except KeyboardInterrupt:
            self.check("release completion", False, "interrupted")
        except Exception as error:
            (self.logs / "wrapper-exception.log").write_text(
                "".join(traceback.format_exception(error)), encoding="utf-8"
            )
            self.check("release wrapper", False, str(error))
        finally:
            if "matrix" not in self.checkouts:
                self.checkouts["matrix"] = self.snapshot()
            self.finish()
        return int(self.failed)


def main(argv: list[str] | None = None) -> int:
    try:
        return Run(parse_args(argv)).execute()
    except (FileExistsError, FileNotFoundError, NotADirectoryError, ValueError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
