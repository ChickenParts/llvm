#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Whole-SDK import, merge, coverage, and bundle support."""

from __future__ import annotations

import concurrent.futures
import copy
import fnmatch
import hashlib
import json
import pathlib
from collections import Counter
from collections.abc import Callable, Mapping, Sequence
from dataclasses import dataclass
from typing import Any

from .common import Diagnostic, ImportFailure, stable_json, validate_import_document

SDK_FORMAT = "llvm-mac68k-sdk-import"
SDK_VERSION = 1
SDK_SCOPE_FORMAT = "llvm-mac68k-sdk-scope"
SDK_SCOPE_VERSION = 1
DECLARATION_CATEGORIES = (
    "typedefs", "records", "enums", "routines", "variables", "macros"
)


@dataclass(frozen=True)
class HeaderFailure:
    header: str
    message: str

    def as_json(self) -> dict[str, str]:
        return {"header": self.header, "message": self.message}


@dataclass(frozen=True)
class SDKImportResult:
    document: dict[str, Any]
    header_documents: Mapping[str, Mapping[str, Any]]

    @property
    def has_errors(self) -> bool:
        coverage = self.document["coverage"]
        return bool(coverage["failed_headers"] or coverage["error_diagnostics"])


def _load_json(path: pathlib.Path) -> dict[str, Any]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except OSError as error:
        raise ImportFailure(f"cannot read {path}: {error}") from error
    except json.JSONDecodeError as error:
        raise ImportFailure(
            f"{path}:{error.lineno}:{error.colno}: {error.msg}"
        ) from error
    if not isinstance(value, dict):
        raise ImportFailure(f"{path}: expected a JSON object")
    return value


def load_scope(path: pathlib.Path | None) -> dict[str, Any]:
    if path is None:
        return {
            "format": SDK_SCOPE_FORMAT,
            "version": SDK_SCOPE_VERSION,
            "header_roots": ["."],
            "include": ["*.h", "**/*.h"],
            "exclude": [],
        }
    value = _load_json(path)
    if value.get("format") != SDK_SCOPE_FORMAT:
        raise ImportFailure(f"{path}: invalid SDK scope format")
    if value.get("version") != SDK_SCOPE_VERSION:
        raise ImportFailure(f"{path}: unsupported SDK scope version")
    for key in ("header_roots", "include", "exclude"):
        entries = value.get(key, [])
        if not isinstance(entries, list) or not all(
            isinstance(item, str) and item for item in entries
        ):
            raise ImportFailure(f"{path}: {key} must be a string array")
    return value


def _matches(path: str, patterns: Sequence[str]) -> bool:
    return any(fnmatch.fnmatchcase(path, pattern) for pattern in patterns)


def discover_headers(
    sdk_root: pathlib.Path,
    *,
    header_roots: Sequence[str],
    include: Sequence[str],
    exclude: Sequence[str],
) -> list[pathlib.Path]:
    sdk = sdk_root.resolve()
    if not sdk.is_dir():
        raise ImportFailure(f"SDK root does not exist: {sdk}")
    discovered: dict[str, pathlib.Path] = {}
    roots = header_roots or (".",)
    includes = include or ("*.h", "**/*.h")
    for root_name in roots:
        root = (sdk / root_name).resolve()
        try:
            root.relative_to(sdk)
        except ValueError as error:
            raise ImportFailure(
                f"header root escapes SDK root: {root_name!r}"
            ) from error
        if not root.is_dir():
            raise ImportFailure(f"header root does not exist: {root}")
        for path in root.rglob("*.h"):
            if not path.is_file():
                continue
            relative = path.resolve().relative_to(sdk).as_posix()
            if not _matches(relative, includes):
                continue
            if exclude and _matches(relative, exclude):
                continue
            discovered[relative] = path.resolve()
    headers = [discovered[name] for name in sorted(discovered)]
    if not headers:
        raise ImportFailure("SDK scope selected no headers")
    return headers


def _semantic_value(value: Any, *, category: str | None = None) -> Any:
    if isinstance(value, dict):
        result: dict[str, Any] = {}
        for key, item in value.items():
            if key in {"source", "origins"}:
                continue
            if category == "routines" and key == "name":
                result[key] = item
                continue
            if category == "routines" and key == "parameters" and isinstance(item, list):
                result[key] = [
                    {
                        nested_key: _semantic_value(nested_value)
                        for nested_key, nested_value in parameter.items()
                        if nested_key != "name"
                    }
                    for parameter in item
                    if isinstance(parameter, dict)
                ]
                continue
            result[key] = _semantic_value(item)
        return result
    if isinstance(value, list):
        return [_semantic_value(item) for item in value]
    return value


def _origin(item: Mapping[str, Any], requested_header: str) -> dict[str, Any]:
    source = item.get("source")
    result: dict[str, Any] = {"requested_header": requested_header}
    if isinstance(source, dict):
        if isinstance(source.get("file"), str):
            result["file"] = source["file"]
        if isinstance(source.get("line"), int):
            result["line"] = source["line"]
        if isinstance(source.get("column"), int):
            result["column"] = source["column"]
    return result


def merge_header_documents(
    documents: Mapping[str, Mapping[str, Any]],
    failures: Sequence[HeaderFailure],
) -> dict[str, Any]:
    if not documents:
        raise ImportFailure("no SDK headers imported successfully")
    ordered_headers = sorted(documents)
    first = documents[ordered_headers[0]]
    profile = first["profile"]
    declarations: dict[str, dict[str, dict[str, Any]]] = {
        category: {} for category in DECLARATION_CATEGORIES
    }
    semantic: dict[str, dict[str, Any]] = {
        category: {} for category in DECLARATION_CATEGORIES
    }
    diagnostics: list[dict[str, Any]] = []
    conflicts: list[dict[str, Any]] = []
    files: dict[str, str] = {}
    header_summaries: list[dict[str, Any]] = []

    for requested_header in ordered_headers:
        document = documents[requested_header]
        validate_import_document(document)
        if document["profile"] != profile:
            raise ImportFailure(
                f"profile mismatch while merging {requested_header}"
            )
        for item in document["source"].get("files", ()):
            if not isinstance(item, dict):
                continue
            path = item.get("path")
            digest = item.get("sha256")
            if not isinstance(path, str) or not isinstance(digest, str):
                continue
            previous = files.get(path)
            if previous is not None and previous != digest:
                conflicts.append(
                    {
                        "category": "source-files",
                        "name": path,
                        "headers": [requested_header],
                        "message": "same SDK path had different content digests",
                    }
                )
            files[path] = digest

        counts: dict[str, int] = {}
        for category in DECLARATION_CATEGORIES:
            values = document["declarations"].get(category, [])
            counts[category] = len(values)
            for item in values:
                name = item["name"]
                normalized = _semantic_value(item, category=category)
                previous = semantic[category].get(name)
                if previous is None:
                    selected = copy.deepcopy(item)
                    selected["origins"] = [_origin(item, requested_header)]
                    declarations[category][name] = selected
                    semantic[category][name] = normalized
                    continue
                selected = declarations[category][name]
                origin = _origin(item, requested_header)
                if normalized == previous:
                    if origin not in selected["origins"]:
                        selected["origins"].append(origin)
                    continue
                conflicts.append(
                    {
                        "category": category,
                        "name": name,
                        "headers": sorted(
                            {
                                requested_header,
                                *(entry["requested_header"] for entry in selected["origins"]),
                            }
                        ),
                        "message": "semantically different declarations share one public name",
                        "variants": [previous, normalized],
                    }
                )
        header_diagnostics = document.get("diagnostics", [])
        diagnostics.extend(copy.deepcopy(header_diagnostics))
        header_summaries.append(
            {
                "path": requested_header,
                "sha256": document["source"]["requested_header_sha256"],
                "included_files": len(document["source"].get("files", ())),
                "declarations": counts,
                "diagnostics": {
                    "errors": sum(
                        item.get("severity") == "error"
                        for item in header_diagnostics
                        if isinstance(item, dict)
                    ),
                    "warnings": sum(
                        item.get("severity") == "warning"
                        for item in header_diagnostics
                        if isinstance(item, dict)
                    ),
                },
            }
        )

    for failure in failures:
        diagnostics.append(
            Diagnostic(
                "error",
                "header-import-failed",
                failure.message,
                failure.header,
            ).as_json()
        )

    merged = {
        category: [
            declarations[category][name]
            for name in sorted(declarations[category])
        ]
        for category in DECLARATION_CATEGORIES
    }
    abi_kinds = Counter(
        str(item.get("abi", {}).get("kind", "unknown"))
        for item in merged["routines"]
    )
    error_diagnostics = sum(
        item.get("severity") == "error"
        for item in diagnostics
        if isinstance(item, dict)
    )
    warning_diagnostics = sum(
        item.get("severity") == "warning"
        for item in diagnostics
        if isinstance(item, dict)
    )
    coverage = {
        "requested_headers": len(documents) + len(failures),
        "imported_headers": len(documents),
        "failed_headers": len(failures),
        "source_files": len(files),
        "declarations": {
            category: len(merged[category])
            for category in DECLARATION_CATEGORIES
        },
        "routine_abi_kinds": dict(sorted(abi_kinds.items())),
        "conflicts": len(conflicts),
        "error_diagnostics": error_diagnostics,
        "warning_diagnostics": warning_diagnostics,
    }
    source_digest = hashlib.sha256(
        "".join(f"{path}\0{files[path]}\n" for path in sorted(files)).encode("utf-8")
    ).hexdigest()
    document = {
        "format": SDK_FORMAT,
        "schema_version": SDK_VERSION,
        "profile": profile,
        "source": {
            "sdk_root_hint": first["source"].get("sdk_root_hint", "SDK"),
            "files": [
                {"path": path, "sha256": files[path]}
                for path in sorted(files)
            ],
            "aggregate_sha256": source_digest,
        },
        "headers": header_summaries,
        "failed_headers": [failure.as_json() for failure in failures],
        "declarations": merged,
        "conflicts": conflicts,
        "diagnostics": diagnostics,
        "coverage": coverage,
        "tool": first.get("tool", {}),
    }
    validate_sdk_document(document)
    return document


def validate_sdk_document(document: Mapping[str, Any]) -> None:
    if document.get("format") != SDK_FORMAT:
        raise ImportFailure(f"SDK import format must be {SDK_FORMAT!r}")
    if document.get("schema_version") != SDK_VERSION:
        raise ImportFailure(f"SDK import schema version must be {SDK_VERSION}")
    if not isinstance(document.get("profile"), dict):
        raise ImportFailure("SDK import has no profile")
    headers = document.get("headers")
    if not isinstance(headers, list):
        raise ImportFailure("SDK import headers must be an array")
    declarations = document.get("declarations")
    if not isinstance(declarations, dict):
        raise ImportFailure("SDK import has no declarations")
    for category in DECLARATION_CATEGORIES:
        values = declarations.get(category)
        if not isinstance(values, list):
            raise ImportFailure(f"SDK declarations.{category} must be an array")
        names: set[str] = set()
        for item in values:
            if not isinstance(item, dict) or not isinstance(item.get("name"), str):
                raise ImportFailure(f"SDK declarations.{category} contains an invalid item")
            if item["name"] in names:
                raise ImportFailure(
                    f"duplicate SDK {category} declaration {item['name']!r}"
                )
            names.add(item["name"])
    if not isinstance(document.get("coverage"), dict):
        raise ImportFailure("SDK import has no coverage summary")
    if not isinstance(document.get("diagnostics"), list):
        raise ImportFailure("SDK diagnostics must be an array")
    if not isinstance(document.get("conflicts"), list):
        raise ImportFailure("SDK conflicts must be an array")


def import_sdk(
    args: Any,
    import_one: Callable[[Any], Mapping[str, Any]],
) -> SDKImportResult:
    scope = load_scope(args.scope)
    header_roots = args.header_root or list(scope.get("header_roots", []))
    include = args.include_glob or list(scope.get("include", []))
    exclude = [*scope.get("exclude", []), *args.exclude_glob]
    headers = discover_headers(
        args.sdk_root,
        header_roots=header_roots,
        include=include,
        exclude=exclude,
    )
    sdk_root = args.sdk_root.resolve()

    def worker(header: pathlib.Path) -> tuple[str, Mapping[str, Any] | None, str | None]:
        relative = header.relative_to(sdk_root).as_posix()
        local = copy.copy(args)
        local.header = header
        local.allow_errors = True
        try:
            return relative, import_one(local), None
        except ImportFailure as error:
            return relative, None, str(error)

    documents: dict[str, Mapping[str, Any]] = {}
    failures: list[HeaderFailure] = []
    jobs = max(1, int(args.jobs))
    with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as executor:
        futures = [executor.submit(worker, header) for header in headers]
        for future in concurrent.futures.as_completed(futures):
            relative, document, error = future.result()
            if document is not None:
                documents[relative] = document
            else:
                failures.append(HeaderFailure(relative, error or "unknown import failure"))
    failures.sort(key=lambda item: item.header)
    merged = merge_header_documents(documents, failures)
    return SDKImportResult(merged, dict(sorted(documents.items())))


def _safe_document_path(header: str) -> pathlib.Path:
    return pathlib.Path("headers") / (header + ".json")


def render_coverage(document: Mapping[str, Any]) -> str:
    validate_sdk_document(document)
    coverage = document["coverage"]
    profile = document["profile"]
    lines = [
        "# Classic Macintosh SDK import coverage",
        "",
        f"Profile: `{profile.get('id', 'unknown')}` (`{profile.get('target', 'unknown')}`).",
        "",
        "## Summary",
        "",
        "| Metric | Count |",
        "|---|---:|",
        f"| Requested headers | {coverage['requested_headers']} |",
        f"| Imported headers | {coverage['imported_headers']} |",
        f"| Failed headers | {coverage['failed_headers']} |",
        f"| Source files | {coverage['source_files']} |",
    ]
    for category in DECLARATION_CATEGORIES:
        lines.append(
            f"| {category.capitalize()} | {coverage['declarations'][category]} |"
        )
    lines += [
        f"| Semantic conflicts | {coverage['conflicts']} |",
        f"| Error diagnostics | {coverage['error_diagnostics']} |",
        f"| Warning diagnostics | {coverage['warning_diagnostics']} |",
        "",
        "## Routine ABI classification",
        "",
        "| ABI kind | Routines |",
        "|---|---:|",
    ]
    for kind, count in coverage["routine_abi_kinds"].items():
        lines.append(f"| `{kind}` | {count} |")
    lines += [
        "",
        "## Headers",
        "",
        "| Header | Typedefs | Records | Enums | Routines | Variables | Macros | Errors | Warnings |",
        "|---|---:|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for header in document["headers"]:
        counts = header["declarations"]
        diagnostics = header["diagnostics"]
        lines.append(
            f"| `{header['path']}` | {counts['typedefs']} | {counts['records']} | "
            f"{counts['enums']} | {counts['routines']} | "
            f"{counts['variables']} | {counts['macros']} | "
            f"{diagnostics['errors']} | {diagnostics['warnings']} |"
        )
    if document["failed_headers"]:
        lines += ["", "## Failed headers", ""]
        for failure in document["failed_headers"]:
            lines.append(f"- `{failure['header']}` — {failure['message']}")
    if document["conflicts"]:
        lines += ["", "## Semantic conflicts", ""]
        for conflict in document["conflicts"]:
            lines.append(
                f"- `{conflict['category']}:{conflict['name']}` — {conflict['message']}"
            )
    return "\n".join(lines).rstrip() + "\n"


def write_sdk_bundle(result: SDKImportResult, output: pathlib.Path) -> None:
    output.mkdir(parents=True, exist_ok=True)
    (output / "sdk.json").write_text(
        stable_json(result.document), encoding="utf-8", newline="\n"
    )
    (output / "SDK_COVERAGE.md").write_text(
        render_coverage(result.document), encoding="utf-8", newline="\n"
    )
    for header, document in result.header_documents.items():
        path = output / _safe_document_path(header)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(stable_json(document), encoding="utf-8", newline="\n")


def load_sdk_document(path: pathlib.Path) -> dict[str, Any]:
    if path.is_dir():
        path = path / "sdk.json"
    value = _load_json(path)
    validate_sdk_document(value)
    return value
