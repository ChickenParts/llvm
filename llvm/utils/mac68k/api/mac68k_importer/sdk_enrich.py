#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Enrich one semantic header import with macros, globals, and bitfields."""

from __future__ import annotations

import json
import pathlib
import re
import tempfile
from collections.abc import Mapping
from typing import Any

from .ast import _integer_value, _is_user_source, _node_file
from .cli import _common_clang_arguments, run_command
from .common import ImportFailure, ImportProfile, normalized_type, source_location
from .source import compatibility_prelude

_MACRO = re.compile(
    r"^#define\s+([A-Za-z_][A-Za-z0-9_]*)(\(([^\n]*)\))?(?:\s+(.*))?$"
)
_IDENTIFIER = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
_GUARD = re.compile(r"^__[A-Z0-9_]+__$")


def _parse_macros(text: str) -> dict[str, dict[str, Any]]:
    result: dict[str, dict[str, Any]] = {}
    for line in text.splitlines():
        match = _MACRO.match(line)
        if match is None:
            continue
        name = match.group(1)
        if _GUARD.fullmatch(name):
            continue
        parameter_text = match.group(3)
        replacement = " ".join((match.group(4) or "").split())
        entry: dict[str, Any] = {
            "name": name,
            "function_like": parameter_text is not None,
            "replacement": replacement,
        }
        if parameter_text is not None:
            parameters = [
                item.strip() for item in parameter_text.split(",") if item.strip()
            ]
            entry["parameters"] = parameters
            entry["variadic"] = any(
                item == "..." or item.endswith("...") for item in parameters
            )
        result[name] = entry
    return result


def _public_macros(baseline: str, header: str) -> list[dict[str, Any]]:
    before = _parse_macros(baseline)
    after = _parse_macros(header)
    values = [
        entry
        for name, entry in after.items()
        if name not in before or before[name] != entry
    ]
    return sorted(values, key=lambda item: item["name"])


def _bit_width(field: Mapping[str, Any]) -> int | None:
    if not field.get("isBitfield"):
        return None
    for child in field.get("inner", ()):
        if isinstance(child, dict):
            value = _integer_value(child)
            if value is not None:
                return value
    return None


def _extract_globals_and_bitfields(
    ast: Mapping[str, Any], allowed_files: set[str]
) -> tuple[list[dict[str, Any]], dict[str, dict[str, int]]]:
    variables: list[dict[str, Any]] = []
    bitfields: dict[str, dict[str, int]] = {}
    last_top_file: str | None = None
    children = ast.get("inner", ())
    if not isinstance(children, list):
        raise ImportFailure("Clang AST root has no declaration list")
    for node in children:
        if not isinstance(node, dict) or node.get("isImplicit"):
            continue
        explicit_file = source_location(node).get("file")
        if isinstance(explicit_file, str):
            last_top_file = explicit_file
        file_name = _node_file(node, last_top_file)
        if not _is_user_source(file_name, allowed_files):
            continue
        kind = node.get("kind")
        name = node.get("name")
        if kind == "VarDecl":
            if (
                not isinstance(name, str)
                or not _IDENTIFIER.fullmatch(name)
                or name.startswith("__")
                or node.get("storageClass") == "static"
            ):
                continue
            type_info = node.get("type")
            if not isinstance(type_info, dict):
                continue
            type_text = type_info.get("qualType")
            if not isinstance(type_text, str) or not type_text:
                continue
            entry: dict[str, Any] = {
                "name": name,
                "type": normalized_type(type_text),
                "source": source_location(node, file_name),
            }
            if isinstance(type_info.get("desugaredQualType"), str):
                entry["canonical_type"] = normalized_type(
                    type_info["desugaredQualType"]
                )
            if isinstance(node.get("storageClass"), str):
                entry["storage_class"] = node["storageClass"]
            variables.append(entry)
            continue
        if (
            kind != "RecordDecl"
            or not node.get("completeDefinition")
            or not isinstance(name, str)
        ):
            continue
        widths: dict[str, int] = {}
        for child in node.get("inner", ()):
            if not isinstance(child, dict) or child.get("kind") != "FieldDecl":
                continue
            field_name = child.get("name")
            width = _bit_width(child)
            if isinstance(field_name, str) and width is not None:
                widths[field_name] = width
        if widths:
            bitfields[name] = widths
    return sorted(variables, key=lambda item: item["name"]), bitfields


def enrich_document(args: Any, document: dict[str, Any]) -> dict[str, Any]:
    """Add active macro, public-global, variadic, and bitfield facts."""

    sdk_root = args.sdk_root.resolve()
    header = args.header.resolve()
    profile = ImportProfile.load(args.profiles, args.profile, args.target)
    with tempfile.TemporaryDirectory(prefix="llvm-mac68k-sdk-enrich-") as directory:
        temporary = pathlib.Path(directory)
        prelude = temporary / "mac68k_import_prelude.h"
        prelude.write_text(compatibility_prelude(), encoding="utf-8", newline="\n")
        empty = temporary / "empty.c"
        empty.write_text("\n", encoding="utf-8")
        common = _common_clang_arguments(args, profile, prelude)
        preprocess = [item for item in common if item != "-fsyntax-only"]
        baseline_macros = run_command([*preprocess, "-E", "-dM", str(empty)])
        header_macros = run_command([*preprocess, "-E", "-dM", str(header)])
        ast_json = run_command(
            [*common, "-Xclang", "-ast-dump=json", str(header)]
        )
    try:
        ast = json.loads(ast_json)
    except json.JSONDecodeError as error:
        raise ImportFailure(
            f"Clang produced invalid enrichment AST JSON at "
            f"{error.lineno}:{error.colno}: {error.msg}"
        ) from error
    if not isinstance(ast, dict):
        raise ImportFailure("Clang enrichment AST JSON root is not an object")

    allowed_files = {
        str((sdk_root / item["path"]).resolve())
        for item in document["source"].get("files", ())
        if isinstance(item, dict) and isinstance(item.get("path"), str)
    }
    allowed_files.add(str(header))
    variables, bitfields = _extract_globals_and_bitfields(ast, allowed_files)
    declarations = document["declarations"]
    declarations["variables"] = variables
    declarations["macros"] = _public_macros(baseline_macros, header_macros)
    for record in declarations.get("records", ()):
        widths = bitfields.get(record.get("name"))
        if not widths:
            continue
        for field in record.get("fields", ()):
            width = widths.get(field.get("name"))
            if width is not None:
                field["bit_width"] = width
    variadic = set()
    for node in ast.get("inner", ()):
        if (
            not isinstance(node, dict)
            or node.get("kind") != "FunctionDecl"
            or not isinstance(node.get("name"), str)
        ):
            continue
        type_info = node.get("type")
        type_text = (
            type_info.get("qualType", "") if isinstance(type_info, dict) else ""
        )
        if node.get("variadic") is True or "..." in str(type_text):
            variadic.add(node["name"])
    for routine in declarations.get("routines", ()):
        if routine.get("name") in variadic:
            routine["variadic"] = True
    return document
