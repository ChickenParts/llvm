#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Shared data handling for the classic Macintosh header importer."""

from __future__ import annotations

import hashlib
import json
import pathlib
import re
from dataclasses import dataclass
from typing import Any, Iterable, Mapping

IMPORT_FORMAT = "llvm-mac68k-api-import"
IMPORT_VERSION = 1
IDENTIFIER = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
REGISTER = re.compile(r"^[dDaA][0-7]$")
WORD = re.compile(r"^0x[0-9A-Fa-f]{4}$")


class ImportFailure(RuntimeError):
    """Raised when an input cannot be represented without guessing."""


@dataclass(frozen=True)
class Diagnostic:
    severity: str
    code: str
    message: str
    source: str | None = None
    line: int | None = None

    def as_json(self) -> dict[str, Any]:
        result: dict[str, Any] = {
            "severity": self.severity,
            "code": self.code,
            "message": self.message,
        }
        if self.source is not None:
            result["source"] = self.source
        if self.line is not None:
            result["line"] = self.line
        return result


@dataclass(frozen=True)
class ImportProfile:
    profile_id: str
    target: str
    description: str
    predefines: Mapping[str, str | int | bool]

    @classmethod
    def load(
        cls, path: pathlib.Path, profile_id: str, target_override: str | None = None
    ) -> "ImportProfile":
        try:
            root = json.loads(path.read_text(encoding="utf-8"))
        except OSError as error:
            raise ImportFailure(f"cannot read profile database {path}: {error}") from error
        except json.JSONDecodeError as error:
            raise ImportFailure(
                f"{path}:{error.lineno}:{error.colno}: {error.msg}"
            ) from error
        if not isinstance(root, dict) or root.get("format") != "llvm-mac68k-import-profiles":
            raise ImportFailure(f"{path} is not a Mac68k import profile database")
        profiles = root.get("profiles")
        if not isinstance(profiles, list):
            raise ImportFailure(f"{path}: profiles must be an array")
        selected = next(
            (item for item in profiles if isinstance(item, dict) and item.get("id") == profile_id),
            None,
        )
        if selected is None:
            known = ", ".join(
                sorted(str(item.get("id")) for item in profiles if isinstance(item, dict))
            )
            raise ImportFailure(f"unknown import profile {profile_id!r}; known: {known}")
        target = target_override or selected.get("target")
        description = selected.get("description")
        predefines = selected.get("predefines", {})
        if not isinstance(target, str) or not target:
            raise ImportFailure(f"profile {profile_id!r} has no target triple")
        if not isinstance(description, str) or not description:
            raise ImportFailure(f"profile {profile_id!r} has no description")
        if not isinstance(predefines, dict):
            raise ImportFailure(f"profile {profile_id!r} predefines must be an object")
        for key, value in predefines.items():
            if not isinstance(key, str) or not IDENTIFIER.fullmatch(key):
                raise ImportFailure(f"profile {profile_id!r} has invalid macro {key!r}")
            if not isinstance(value, (str, int, bool)):
                raise ImportFailure(
                    f"profile {profile_id!r} macro {key!r} has unsupported value"
                )
        return cls(profile_id, target, description, predefines)

    def as_json(self) -> dict[str, Any]:
        return {
            "id": self.profile_id,
            "target": self.target,
            "description": self.description,
            "predefines": dict(sorted(self.predefines.items())),
        }


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_file(path: pathlib.Path) -> str:
    try:
        return sha256_bytes(path.read_bytes())
    except OSError as error:
        raise ImportFailure(f"cannot read {path}: {error}") from error


def stable_json(value: object) -> str:
    return json.dumps(value, indent=2, sort_keys=True, ensure_ascii=False) + "\n"


def normalize_register(value: str) -> str:
    register = value.removeprefix("__").lower()
    if not REGISTER.fullmatch(register):
        raise ImportFailure(f"invalid 68K register name {value!r}")
    return register


def normalize_word(value: str) -> str:
    word = value.strip()
    if not WORD.fullmatch(word):
        raise ImportFailure(f"invalid 68K inline word {value!r}")
    return f"0x{int(word, 16):04X}"


def is_trap_word(word: str) -> bool:
    return (int(word, 16) & 0xF000) == 0xA000


def normalized_type(value: str) -> str:
    """Normalize harmless Clang spelling differences without changing meaning."""
    text = " ".join(value.replace(" *", "*").replace("*", " * ").split())
    text = text.replace(" * ", " *").strip()
    text = text.replace("struct ", "struct ").replace("enum ", "enum ")
    return text


def source_location(node: Mapping[str, Any], inherited_file: str | None = None) -> dict[str, Any]:
    loc = node.get("loc")
    if not isinstance(loc, dict):
        return {"file": inherited_file} if inherited_file else {}
    file_name = loc.get("file") or inherited_file
    result: dict[str, Any] = {}
    if isinstance(file_name, str):
        result["file"] = file_name
    if isinstance(loc.get("line"), int):
        result["line"] = loc["line"]
    if isinstance(loc.get("col"), int):
        result["column"] = loc["col"]
    return result


def sorted_unique_strings(values: Iterable[str]) -> list[str]:
    return sorted(set(values))


def require_identifier(value: object, context: str) -> str:
    if not isinstance(value, str) or not IDENTIFIER.fullmatch(value):
        raise ImportFailure(f"{context}: expected a C identifier, got {value!r}")
    return value


def validate_import_document(document: Mapping[str, Any]) -> None:
    if document.get("format") != IMPORT_FORMAT:
        raise ImportFailure(f"import format must be {IMPORT_FORMAT!r}")
    if document.get("schema_version") != IMPORT_VERSION:
        raise ImportFailure(f"import schema version must be {IMPORT_VERSION}")
    profile = document.get("profile")
    if not isinstance(profile, dict) or not isinstance(profile.get("id"), str):
        raise ImportFailure("import document has no profile")
    declarations = document.get("declarations")
    if not isinstance(declarations, dict):
        raise ImportFailure("import document has no declarations object")
    for category in ("typedefs", "records", "enums", "routines"):
        values = declarations.get(category)
        if not isinstance(values, list):
            raise ImportFailure(f"declarations.{category} must be an array")
        names: set[str] = set()
        for item in values:
            if not isinstance(item, dict):
                raise ImportFailure(f"declarations.{category} contains a non-object")
            name = require_identifier(item.get("name"), f"declarations.{category}")
            if name in names:
                raise ImportFailure(f"duplicate {category} declaration {name!r}")
            names.add(name)
    diagnostics = document.get("diagnostics")
    if not isinstance(diagnostics, list):
        raise ImportFailure("diagnostics must be an array")


def _semantic_value(value: Any) -> Any:
    if isinstance(value, dict):
        return {
            key: _semantic_value(item)
            for key, item in value.items()
            if key not in {"source"}
        }
    if isinstance(value, list):
        return [_semantic_value(item) for item in value]
    return value


def compare_documents(left: Mapping[str, Any], right: Mapping[str, Any]) -> dict[str, Any]:
    """Return a compact semantic name/signature comparison."""
    validate_import_document(left)
    validate_import_document(right)
    result: dict[str, Any] = {"format": "llvm-mac68k-api-import-diff", "version": 1}
    categories: dict[str, Any] = {}
    for category in ("typedefs", "records", "enums", "routines"):
        left_items = {item["name"]: item for item in left["declarations"][category]}
        right_items = {item["name"]: item for item in right["declarations"][category]}
        added = sorted(right_items.keys() - left_items.keys())
        removed = sorted(left_items.keys() - right_items.keys())
        changed = sorted(
            name
            for name in left_items.keys() & right_items.keys()
            if _semantic_value(left_items[name]) != _semantic_value(right_items[name])
        )
        categories[category] = {"added": added, "removed": removed, "changed": changed}
    result["categories"] = categories
    result["equal"] = all(
        not entry[kind]
        for entry in categories.values()
        for kind in ("added", "removed", "changed")
    )
    return result
