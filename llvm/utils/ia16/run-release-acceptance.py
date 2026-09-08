#!/usr/bin/env python3
"""Run every IA-16 release gate against one clean, pinned checkout."""
from __future__ import annotations

import os
import sys
from pathlib import Path
from typing import Any

_MODULE_DIR = Path(__file__).resolve().parent
if str(_MODULE_DIR) not in sys.path:
    sys.path.insert(0, str(_MODULE_DIR))

import _ia16_release_acceptance as implementation


def _normalized_path(path: str | Path) -> str:
    return os.path.normcase(os.path.realpath(os.fspath(path)))


class Run(implementation.Run):
    """Add top-level binding checks for matrix summary references."""

    def _verify_summary_paths(
        self, summary: dict[str, Any] | None, directory: Path, notes: list[str]
    ) -> bool:
        if summary is None:
            notes.append("matrix summary is missing")
            return False

        valid = True
        checked = 0
        for field, expected in (
            ("manifest", directory / "manifest.tsv"),
            ("failures", directory / "failures.json"),
            ("provenance", directory / "provenance.json"),
        ):
            reported = summary.get(field)
            # Older development fixtures predate these informational fields.
            # The base verifier still reads and validates the canonical paths
            # directly, so absence cannot redirect the evidence it consumes.
            if reported is None:
                continue
            checked += 1
            if not isinstance(reported, str) or _normalized_path(
                reported
            ) != _normalized_path(expected):
                valid = False
                notes.append(
                    f"summary {field} path does not match the matrix output"
                )
        if not checked:
            notes.append("summary paths absent; canonical report paths used")
        return valid

    def verify_matrix(self, step: dict[str, Any]) -> None:
        super().verify_matrix(step)
        directory = self.output / "compiler-matrix"
        summary, error = implementation.core.json_object(directory / "summary.json")
        notes = [error] if error else []
        valid = self._verify_summary_paths(summary, directory, notes)
        self.check(
            "compiler matrix summary evidence",
            valid,
            "manifest, failure list, and provenance paths verified"
            if valid and not notes
            else "; ".join(notes),
        )


def main(argv: list[str] | None = None) -> int:
    try:
        return Run(implementation.core.parse_args(argv)).execute()
    except (
        FileExistsError,
        FileNotFoundError,
        NotADirectoryError,
        ValueError,
    ) as error:
        print(f"error: {error}", file=sys.stderr)
        return 2


__all__ = ["Run", "main"]

if __name__ == "__main__":
    raise SystemExit(main())
