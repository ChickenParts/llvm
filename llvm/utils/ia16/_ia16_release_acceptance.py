#!/usr/bin/env python3
"""Strict IA-16 release-acceptance evidence verification."""
from __future__ import annotations

import csv
import itertools
import json
import math
import os
import re
import subprocess
import sys
import tarfile
from pathlib import Path, PurePosixPath
from typing import Any

_MODULE_DIR = Path(__file__).resolve().parent
if str(_MODULE_DIR) not in sys.path:
    sys.path.insert(0, str(_MODULE_DIR))

import _ia16_release_acceptance_core as core

MATRIX = core.MATRIX
MATRIX_CELLS = core.MATRIX_CELLS
OBJECT_FORMATS = {"elf": "elf32-ia16", "omf": "omf-i86"}
MATRIX_FIELDS = (
    "cell",
    "cpu",
    "model",
    "optimization",
    "debug",
    "format",
    "float_mode",
    "status",
    "object_format",
    "bytes",
    "sha256",
    "seconds",
    "log",
    "log_bytes",
    "log_sha256",
    "disassembly_bytes",
    "disassembly_sha256",
    "reason",
)
REQUIRED_MATRIX_FIELDS = frozenset(MATRIX_FIELDS)


def _normalized_path(path: str | Path) -> str:
    return os.path.normcase(os.path.realpath(os.fspath(path)))


def _resolve_tool(bin_dir: Path, name: str) -> Path:
    candidates = [bin_dir / name]
    if os.name == "nt":
        candidates.insert(0, bin_dir / f"{name}.exe")
    else:
        candidates.append(bin_dir / f"{name}.exe")
    for candidate in candidates:
        if candidate.is_file() and (os.name == "nt" or os.access(candidate, os.X_OK)):
            return candidate.resolve()
    raise FileNotFoundError(f"{name} is missing or non-executable under {bin_dir}")


def _expected_rows() -> dict[str, dict[str, str]]:
    rows: dict[str, dict[str, str]] = {}
    for cpu, model, optimization, debug, object_format, float_mode in itertools.product(
        MATRIX["cpus"],
        MATRIX["models"],
        MATRIX["optimizations"],
        MATRIX["debug_levels"],
        MATRIX["formats"],
        MATRIX["float_modes"],
    ):
        opt_name = optimization[1:] if optimization.startswith("-") else optimization
        cell = "-".join((cpu, model, opt_name, debug, object_format, float_mode))
        rows[cell] = {
            "cell": cell,
            "cpu": cpu,
            "model": model,
            "optimization": optimization,
            "debug": debug,
            "format": object_format,
            "float_mode": float_mode,
            "status": "passed",
            "object_format": OBJECT_FORMATS[object_format],
            "reason": "",
        }
    return rows


def _regular_tar_member(
    archive: tarfile.TarFile, name: str, notes: list[str]
) -> bytes | None:
    matches = [member for member in archive.getmembers() if member.name == name]
    if len(matches) != 1:
        notes.append(f"archive contains {len(matches)} copies of {name}")
        return None
    member = matches[0]
    if not member.isfile():
        notes.append(f"archive member is not a regular file: {name}")
        return None
    stream = archive.extractfile(member)
    if stream is None:
        notes.append(f"archive member is unreadable: {name}")
        return None
    return stream.read()


class Run(core.Run):
    """Run the existing gates while validating every claimed evidence artifact."""

    def verify_harness(self, step: dict[str, Any]) -> None:
        manifest_path = self.output / "harness/manifest.json"
        provenance_path = self.output / "harness/provenance.json"
        manifest, error = core.json_object(manifest_path)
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
                notes.append(f"scope={manifest.get('scope')!r}, expected 'full'")

        archive_path = self.output / "harness.tar.gz"
        checksum_path = self.output / "harness.tar.gz.sha256"
        archive_valid = True
        try:
            fields = checksum_path.read_text(encoding="utf-8").split()
            expected_hash, filename = fields[0].lower(), fields[-1]
            archive_valid &= filename == archive_path.name
            archive_valid &= re.fullmatch(r"[0-9a-f]{64}", expected_hash) is not None
            archive_valid &= core.sha256(archive_path) == expected_hash
            with tarfile.open(archive_path, "r:gz") as archive:
                members = archive.getmembers()
                unsafe = [
                    member.name
                    for member in members
                    if PurePosixPath(member.name).is_absolute()
                    or ".." in PurePosixPath(member.name).parts
                ]
                if unsafe:
                    archive_valid = False
                    notes.append("archive contains unsafe member paths")
                for relative, disk_path in (
                    ("harness/manifest.json", manifest_path),
                    ("harness/provenance.json", provenance_path),
                ):
                    archived = _regular_tar_member(archive, relative, notes)
                    try:
                        current = disk_path.read_bytes()
                    except OSError as exception:
                        current = None
                        notes.append(str(exception))
                    if archived is None or current is None or archived != current:
                        archive_valid = False
                        notes.append(f"archive {relative} does not match report directory")
        except (OSError, IndexError, tarfile.TarError) as exception:
            archive_valid = False
            notes.append(str(exception))

        valid &= archive_valid
        if not archive_valid:
            notes.append("harness archive or checksum is invalid")
        self.check(
            "baseline harness evidence",
            valid,
            "manifest, provenance, and archive verified" if valid else "; ".join(notes),
        )

    def _verify_tool_provenance(
        self, provenance: dict[str, Any] | None, notes: list[str]
    ) -> bool:
        tools = provenance.get("tools") if provenance else None
        valid = isinstance(tools, dict)
        if not valid:
            notes.append("matrix tool provenance is missing")
            return False
        bin_dir = self.build / "bin"
        for name in ("clang", "llvm-objdump", "llvm-nm"):
            entry = tools.get(name)
            if not isinstance(entry, dict):
                valid = False
                notes.append(f"missing {name} provenance")
                continue
            try:
                actual = _resolve_tool(bin_dir, name)
                actual_hash = core.sha256(actual)
            except (OSError, FileNotFoundError) as exception:
                valid = False
                notes.append(str(exception))
                continue
            reported_path = entry.get("path")
            reported_hash = entry.get("sha256")
            version = entry.get("version")
            if not isinstance(reported_path, str) or _normalized_path(reported_path) != _normalized_path(actual):
                valid = False
                notes.append(f"{name} path does not identify the built tool")
            if not isinstance(reported_hash, str) or reported_hash.lower() != actual_hash:
                valid = False
                notes.append(f"{name} hash does not match the built tool")
            if not isinstance(version, str) or not version.strip():
                valid = False
                notes.append(f"{name} version provenance is empty")
        return valid

    def _verify_matrix_rows(
        self, directory: Path, notes: list[str]
    ) -> bool:
        manifest_path = directory / "manifest.tsv"
        try:
            with manifest_path.open("r", encoding="utf-8", newline="") as stream:
                reader = csv.DictReader(stream, delimiter="\t")
                fieldnames = tuple(reader.fieldnames or ())
                rows = list(reader)
        except (OSError, csv.Error) as exception:
            notes.append(str(exception))
            return False

        valid = True
        field_set = frozenset(fieldnames)
        duplicate_fields = sorted(
            {field for field in fieldnames if fieldnames.count(field) > 1}
        )
        if duplicate_fields:
            valid = False
            notes.append(
                "matrix manifest has duplicate fields: " + ", ".join(duplicate_fields)
            )
        missing_fields = sorted(REQUIRED_MATRIX_FIELDS - field_set)
        if missing_fields:
            valid = False
            notes.append(
                "matrix manifest is missing fields: " + ", ".join(missing_fields)
            )
        unexpected_fields = sorted(field_set - REQUIRED_MATRIX_FIELDS)
        if unexpected_fields:
            valid = False
            notes.append(
                "matrix manifest has unexpected fields: "
                + ", ".join(unexpected_fields)
            )
        if (
            not duplicate_fields
            and not missing_fields
            and not unexpected_fields
            and fieldnames != MATRIX_FIELDS
        ):
            valid = False
            notes.append("matrix manifest fields are not in release schema order")

        malformed_rows = [
            line_number
            for line_number, row in enumerate(rows, start=2)
            if None in row or any(value is None for value in row.values())
        ]
        if malformed_rows:
            valid = False
            rendered = ", ".join(str(line) for line in malformed_rows[:8])
            if len(malformed_rows) > 8:
                rendered += ", ..."
            notes.append(f"matrix manifest has malformed rows at lines {rendered}")

        expected = _expected_rows()
        expected_cells = list(expected)
        cells = [row.get("cell", "") for row in rows]
        actual_cells = set(cells)
        if len(rows) != MATRIX_CELLS or len(actual_cells) != MATRIX_CELLS:
            valid = False
            notes.append(f"matrix manifest is not {MATRIX_CELLS} unique rows")
        missing = sorted(set(expected) - actual_cells)
        unexpected = sorted(actual_cells - set(expected))
        if missing:
            valid = False
            notes.append(f"matrix manifest omits {len(missing)} release cells")
        if unexpected:
            valid = False
            notes.append(f"matrix manifest contains {len(unexpected)} unexpected cells")
        if cells != expected_cells:
            valid = False
            notes.append("matrix manifest rows are not in release matrix order")

        for row in rows:
            cell = row.get("cell", "")
            expected_row = expected.get(cell)
            if expected_row is None:
                continue
            for key, value in expected_row.items():
                if row.get(key) != value:
                    valid = False
                    notes.append(f"{cell}: {key}={row.get(key)!r}, expected {value!r}")
                    break

            try:
                seconds = float(row.get("seconds", ""))
            except (TypeError, ValueError):
                seconds = -1.0
            if not math.isfinite(seconds) or seconds < 0:
                valid = False
                notes.append(f"{cell}: invalid elapsed time")

            object_path = directory / "objects" / f"{cell}.o"
            log_path = directory / "logs" / f"{cell}.log"
            disassembly_path = directory / "disassembly" / f"{cell}.txt"
            reported_log = row.get("log")
            if (
                not isinstance(reported_log, str)
                or _normalized_path(reported_log) != _normalized_path(log_path)
            ):
                valid = False
                notes.append(f"{cell}: log path does not match the matrix output")

            for artifact, label, size_field, hash_field in (
                (object_path, "object", "bytes", "sha256"),
                (log_path, "log", "log_bytes", "log_sha256"),
                (
                    disassembly_path,
                    "disassembly",
                    "disassembly_bytes",
                    "disassembly_sha256",
                ),
            ):
                try:
                    recorded_size = int(row.get(size_field, ""))
                except (TypeError, ValueError):
                    recorded_size = -1
                if recorded_size <= 0:
                    valid = False
                    notes.append(f"{cell}: invalid {label} size")

                if artifact.is_symlink():
                    valid = False
                    notes.append(f"{cell}: {label} artifact is a symlink")
                    continue
                if not artifact.is_file():
                    valid = False
                    notes.append(f"{cell}: missing {label} artifact")
                    continue

                try:
                    actual_size = artifact.stat().st_size
                    actual_hash = core.sha256(artifact)
                except OSError as exception:
                    valid = False
                    notes.append(f"{cell}: {exception}")
                    continue

                if recorded_size != actual_size:
                    valid = False
                    notes.append(
                        f"{cell}: recorded {label} size does not match artifact"
                    )
                recorded_hash = row.get(hash_field)
                if (
                    not isinstance(recorded_hash, str)
                    or recorded_hash.lower() != actual_hash
                ):
                    valid = False
                    notes.append(
                        f"{cell}: recorded {label} hash does not match artifact"
                    )
        return valid

    def verify_matrix(self, step: dict[str, Any]) -> None:
        directory = self.output / "compiler-matrix"
        summary, summary_error = core.json_object(directory / "summary.json")
        provenance, provenance_error = core.json_object(directory / "provenance.json")
        self.matrix_summary, self.matrix_provenance = summary, provenance
        notes = [note for note in (summary_error, provenance_error) if note]
        valid = step["returncode"] == 0 and summary is not None and provenance is not None

        for key, expected in (
            ("total", MATRIX_CELLS),
            ("passed", MATRIX_CELLS),
            ("failed", 0),
        ):
            value = summary.get(key) if summary else None
            if type(value) is not int or value != expected:
                valid = False
                notes.append(f"{key}={value!r}, expected integer {expected}")

        expected_summary = {
            "manifest": str(directory / "manifest.tsv"),
            "failures": str(directory / "failures.json"),
            "provenance": str(directory / "provenance.json"),
        }
        if summary is not None:
            expected_fields = {
                "total",
                "passed",
                "failed",
                *expected_summary,
            }
            if set(summary) != expected_fields:
                valid = False
                notes.append("matrix summary does not match the release schema")
            for key, expected in expected_summary.items():
                if summary.get(key) != expected:
                    valid = False
                    notes.append(
                        f"summary {key}={summary.get(key)!r}, expected {expected!r}"
                    )

        if not provenance or provenance.get("schema") != 1:
            valid = False
            notes.append("unsupported or missing matrix provenance schema")
        if not provenance or provenance.get("cell_count") != MATRIX_CELLS:
            valid = False
            notes.append("wrong provenance cell count")
        if not provenance or provenance.get("dimensions") != MATRIX:
            valid = False
            notes.append("matrix dimensions are not the release dimensions")
        if not provenance or provenance.get("output") != str(directory.resolve()):
            valid = False
            notes.append("matrix output provenance does not match the report")
        if not provenance or provenance.get("timeout_seconds") != self.args.matrix_timeout:
            valid = False
            notes.append("matrix timeout provenance does not match the invocation")
        if not provenance or provenance.get("discard_objects") is not False:
            valid = False
            notes.append("matrix discarded release evidence objects")

        corpus = self.source / "ia16-tests/matrix-smoke.c"
        if (
            not provenance
            or provenance.get("source") != str(corpus.resolve())
            or provenance.get("source_sha256") != core.sha256(corpus)
        ):
            valid = False
            notes.append("matrix corpus provenance does not match the checkout")

        valid &= self._verify_tool_provenance(provenance, notes)

        try:
            failures = json.loads((directory / "failures.json").read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exception:
            failures = None
            notes.append(str(exception))
        if failures != []:
            valid = False
            notes.append("failures.json is not empty")

        valid &= self._verify_matrix_rows(directory, notes)
        self.check(
            "full compiler matrix",
            valid,
            f"{MATRIX_CELLS}/{MATRIX_CELLS} cells and artifacts verified"
            if valid
            else "; ".join(notes[:32]),
        )

    def artifact_hashes(self) -> list[dict[str, Any]]:
        result = super().artifact_hashes()
        existing = {entry.get("path") for entry in result}
        for path in (
            Path(__file__).resolve(),
            Path(__file__).with_name("run-release-acceptance.py").resolve(),
        ):
            if str(path) in existing:
                continue
            try:
                result.append(
                    {"path": str(path), "bytes": path.stat().st_size, "sha256": core.sha256(path)}
                )
            except OSError as error:
                result.append({"path": str(path), "error": str(error)})
        return result


def main(argv: list[str] | None = None) -> int:
    try:
        return Run(core.parse_args(argv)).execute()
    except (FileExistsError, FileNotFoundError, NotADirectoryError, ValueError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
