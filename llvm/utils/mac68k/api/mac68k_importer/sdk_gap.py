#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Compare machine-readable classic Macintosh SDK unsupported ledgers."""

from __future__ import annotations

import argparse
import json
import pathlib
import sys
from collections import Counter, defaultdict
from collections.abc import Mapping, Sequence
from typing import Any

from .common import ImportFailure, stable_json

_LEDGER_FORMAT = "llvm-mac68k-sdk-unsupported"
_LEDGER_VERSION = 1
_DIFF_FORMAT = "llvm-mac68k-sdk-unsupported-diff"
_DIFF_VERSION = 1

Record = tuple[str, str, str]


def _ledger_path(value: pathlib.Path) -> pathlib.Path:
    """Resolve a ledger file or one of the normal generated SDK layouts."""

    path = value.expanduser().resolve()
    if path.is_file():
        return path
    candidates = (
        path / "unsupported.json",
        path / "generated" / "unsupported.json",
    )
    existing = [candidate for candidate in candidates if candidate.is_file()]
    if len(existing) == 1:
        return existing[0]
    if len(existing) > 1:
        raise ImportFailure(
            f"ambiguous SDK ledger directory {path}: "
            + ", ".join(str(candidate) for candidate in existing)
        )
    raise ImportFailure(
        f"cannot locate unsupported.json at {path} or {path / 'generated'}"
    )


def _profile_id(profile: Mapping[str, Any]) -> str:
    value = profile.get("id")
    return value if isinstance(value, str) and value else "unknown"


def _count_map(value: object, context: str) -> dict[str, int]:
    if not isinstance(value, dict):
        raise ImportFailure(f"{context}: expected an object")
    result: dict[str, int] = {}
    for key, count in value.items():
        if not isinstance(key, str) or not key:
            raise ImportFailure(f"{context}: expected nonempty string keys")
        if not isinstance(count, int) or isinstance(count, bool) or count < 0:
            raise ImportFailure(
                f"{context}.{key}: expected a nonnegative integer"
            )
        result[key] = count
    return dict(sorted(result.items()))


def _load_ledger(value: pathlib.Path) -> tuple[pathlib.Path, dict[str, Any]]:
    path = _ledger_path(value)
    try:
        document = json.loads(path.read_text(encoding="utf-8"))
    except OSError as error:
        raise ImportFailure(f"cannot read {path}: {error}") from error
    except json.JSONDecodeError as error:
        raise ImportFailure(
            f"{path}:{error.lineno}:{error.colno}: {error.msg}"
        ) from error

    if not isinstance(document, dict):
        raise ImportFailure(f"{path}: expected a JSON object")
    if (
        document.get("format") != _LEDGER_FORMAT
        or document.get("version") != _LEDGER_VERSION
    ):
        raise ImportFailure(f"{path}: unsupported SDK ledger format")
    profile = document.get("profile")
    if not isinstance(profile, dict):
        raise ImportFailure(f"{path}: profile must be an object")
    source_hash = document.get("source_aggregate_sha256")
    if (
        not isinstance(source_hash, str)
        or len(source_hash) != 64
        or any(
            character not in "0123456789abcdefABCDEF"
            for character in source_hash
        )
    ):
        raise ImportFailure(f"{path}: invalid source aggregate SHA-256")

    declarations = document.get("declarations")
    if not isinstance(declarations, list):
        raise ImportFailure(f"{path}: declarations must be an array")
    records: list[dict[str, str]] = []
    for index, item in enumerate(declarations):
        context = f"{path}:declarations[{index}]"
        if not isinstance(item, dict):
            raise ImportFailure(f"{context}: expected an object")
        record: dict[str, str] = {}
        for field in ("category", "name", "reason"):
            field_value = item.get(field)
            if not isinstance(field_value, str) or not field_value:
                raise ImportFailure(
                    f"{context}.{field}: expected nonempty text"
                )
            record[field] = field_value
        records.append(record)

    expected_order = sorted(
        records,
        key=lambda item: (item["category"], item["name"], item["reason"]),
    )
    if records != expected_order:
        raise ImportFailure(f"{path}: declarations are not canonically sorted")

    total = document.get("total")
    if (
        not isinstance(total, int)
        or isinstance(total, bool)
        or total != len(records)
    ):
        raise ImportFailure(f"{path}: total does not match declarations")
    by_category = _count_map(
        document.get("by_category"), f"{path}:by_category"
    )
    by_reason = _count_map(document.get("by_reason"), f"{path}:by_reason")
    actual_categories = dict(
        sorted(Counter(item["category"] for item in records).items())
    )
    actual_reasons = dict(
        sorted(Counter(item["reason"] for item in records).items())
    )
    if by_category != actual_categories:
        raise ImportFailure(f"{path}: by_category does not match declarations")
    if by_reason != actual_reasons:
        raise ImportFailure(f"{path}: by_reason does not match declarations")

    normalized = dict(document)
    normalized["profile"] = profile
    normalized["source_aggregate_sha256"] = source_hash.lower()
    normalized["declarations"] = records
    normalized["by_category"] = by_category
    normalized["by_reason"] = by_reason
    return path, normalized


def _record_counter(document: Mapping[str, Any]) -> Counter[Record]:
    return Counter(
        (item["category"], item["name"], item["reason"])
        for item in document["declarations"]
    )


def _record_documents(counter: Counter[Record]) -> list[dict[str, Any]]:
    return [
        {
            "category": category,
            "name": name,
            "reason": reason,
            "count": count,
        }
        for (category, name, reason), count in sorted(counter.items())
        if count
    ]


def _changed_declarations(
    added: Counter[Record], resolved: Counter[Record]
) -> list[dict[str, Any]]:
    added_by_key: dict[tuple[str, str], Counter[str]] = defaultdict(Counter)
    resolved_by_key: dict[tuple[str, str], Counter[str]] = defaultdict(Counter)
    for (category, name, reason), count in added.items():
        added_by_key[(category, name)][reason] += count
    for (category, name, reason), count in resolved.items():
        resolved_by_key[(category, name)][reason] += count

    result: list[dict[str, Any]] = []
    for category, name in sorted(set(added_by_key) & set(resolved_by_key)):
        result.append(
            {
                "category": category,
                "name": name,
                "added_reasons": dict(
                    sorted(added_by_key[(category, name)].items())
                ),
                "resolved_reasons": dict(
                    sorted(resolved_by_key[(category, name)].items())
                ),
            }
        )
    return result


def compare_ledgers(
    baseline_path: pathlib.Path,
    current_path: pathlib.Path,
    *,
    allow_profile_mismatch: bool = False,
) -> dict[str, Any]:
    baseline_file, baseline = _load_ledger(baseline_path)
    current_file, current = _load_ledger(current_path)
    baseline_profile = _profile_id(baseline["profile"])
    current_profile = _profile_id(current["profile"])
    profile_match = baseline_profile == current_profile
    if not profile_match and not allow_profile_mismatch:
        raise ImportFailure(
            "SDK ledger profiles differ: "
            f"{baseline_profile!r} versus {current_profile!r}; "
            "pass --allow-profile-mismatch to compare intentionally"
        )

    baseline_records = _record_counter(baseline)
    current_records = _record_counter(current)
    added = current_records - baseline_records
    resolved = baseline_records - current_records
    unchanged = baseline_records & current_records

    added_documents = _record_documents(added)
    resolved_documents = _record_documents(resolved)
    added_count = sum(added.values())
    resolved_count = sum(resolved.values())
    unchanged_count = sum(unchanged.values())
    return {
        "format": _DIFF_FORMAT,
        "version": _DIFF_VERSION,
        "profile_match": profile_match,
        "baseline": {
            "path": str(baseline_file),
            "profile": baseline["profile"],
            "source_aggregate_sha256": baseline[
                "source_aggregate_sha256"
            ],
            "total": baseline["total"],
        },
        "current": {
            "path": str(current_file),
            "profile": current["profile"],
            "source_aggregate_sha256": current[
                "source_aggregate_sha256"
            ],
            "total": current["total"],
        },
        "summary": {
            "delta": current["total"] - baseline["total"],
            "added": added_count,
            "resolved": resolved_count,
            "unchanged": unchanged_count,
            "regressions": added_count,
            "improvements": resolved_count,
        },
        "added": added_documents,
        "resolved": resolved_documents,
        "changed_declarations": _changed_declarations(added, resolved),
    }


def _markdown_table(
    title: str, records: Sequence[Mapping[str, Any]]
) -> list[str]:
    lines = [f"## {title}", ""]
    if not records:
        return [*lines, "None.", ""]
    lines += [
        "| Category | Name | Count | Reason |",
        "|---|---|---:|---|",
    ]
    for item in records:
        reason = str(item["reason"]).replace("|", "\\|")
        lines.append(
            f"| `{item['category']}` | `{item['name']}` | "
            f"{item['count']} | {reason} |"
        )
    return [*lines, ""]


def render_markdown(document: Mapping[str, Any]) -> str:
    baseline = document["baseline"]
    current = document["current"]
    summary = document["summary"]
    lines = [
        "# Classic Macintosh SDK unsupported-declaration diff",
        "",
        f"- Baseline: `{_profile_id(baseline['profile'])}` — "
        f"{baseline['total']} unsupported",
        f"- Current: `{_profile_id(current['profile'])}` — "
        f"{current['total']} unsupported",
        f"- Net delta: {summary['delta']:+d}",
        f"- Added/regressed records: {summary['added']}",
        f"- Resolved/improved records: {summary['resolved']}",
        f"- Unchanged records: {summary['unchanged']}",
        "",
    ]
    lines += _markdown_table("Added or regressed", document["added"])
    lines += _markdown_table("Resolved or improved", document["resolved"])
    changed = document["changed_declarations"]
    lines += ["## Declarations with changed reasons", ""]
    if not changed:
        lines += ["None.", ""]
    else:
        lines += [
            "| Category | Name | Resolved reasons | Added reasons |",
            "|---|---|---|---|",
        ]
        for item in changed:
            removed = ", ".join(
                f"{reason} ({count})"
                for reason, count in item["resolved_reasons"].items()
            ).replace("|", "\\|")
            added = ", ".join(
                f"{reason} ({count})"
                for reason, count in item["added_reasons"].items()
            ).replace("|", "\\|")
            lines.append(
                f"| `{item['category']}` | `{item['name']}` | "
                f"{removed} | {added} |"
            )
        lines.append("")
    return "\n".join(lines).rstrip() + "\n"


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="llvm-mac68k-sdk diff",
        description="Compare two generated unsupported.json SDK ledgers.",
    )
    parser.add_argument("baseline", type=pathlib.Path)
    parser.add_argument("current", type=pathlib.Path)
    parser.add_argument(
        "--format", choices=("markdown", "json"), default="markdown"
    )
    parser.add_argument("-o", "--output", type=pathlib.Path)
    parser.add_argument(
        "--allow-profile-mismatch",
        action="store_true",
        help="compare ledgers from different SDK profiles intentionally",
    )
    parser.add_argument(
        "--fail-on-regression",
        action="store_true",
        help=(
            "return failure if the current ledger adds any unsupported "
            "record"
        ),
    )
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        document = compare_ledgers(
            args.baseline,
            args.current,
            allow_profile_mismatch=args.allow_profile_mismatch,
        )
        text = (
            stable_json(document)
            if args.format == "json"
            else render_markdown(document)
        )
        if args.output is None:
            print(text, end="")
        else:
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_text(text, encoding="utf-8", newline="\n")
        return int(
            bool(
                args.fail_on_regression
                and document["summary"]["regressions"]
            )
        )
    except (ImportFailure, OSError) as error:
        print(f"llvm-mac68k-sdk diff: error: {error}", file=sys.stderr)
        return 1


__all__ = ["compare_ledgers", "main", "render_markdown"]
