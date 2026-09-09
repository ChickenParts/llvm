#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Clang AST extraction for normalized classic Macintosh interface facts."""

from __future__ import annotations

import re
from collections.abc import Iterable, Mapping, Sequence
from typing import Any

from .common import (
    Diagnostic,
    ImportFailure,
    normalized_type,
    source_location,
)
from .source import (
    RegisterConvention,
    infer_dispatch,
    parse_inline_annotation,
)

ANNOTATION = re.compile(r'AnnotateAttr\b.*"([^"]+)"')
DECL = re.compile(r"\b([A-Za-z]+Decl)\b")
NAMED_DECL = re.compile(
    r"\b(?:FunctionDecl|TypedefDecl)\b.*?\s([A-Za-z_][A-Za-z0-9_]*)\s+'([^']+)'"
)
LAYOUT_BEGIN = re.compile(r"^\*\*\* Dumping AST Record Layout")
LAYOUT_RECORD = re.compile(r"^\s*0\s+\|\s+(?:struct|union|class)\s+(.+?)\s*$")
LAYOUT_FIELD = re.compile(r"^\s*(\d+)\s+\|\s+\s+.*?([A-Za-z_][A-Za-z0-9_]*)\s*$")
LAYOUT_END = re.compile(r"\[sizeof=(\d+),.*align=(\d+)(?:,|\])")


def annotation_map(ast_text: str) -> dict[str, list[str]]:
    result: dict[str, list[str]] = {}
    current: str | None = None
    current_column = -1
    for line in ast_text.splitlines():
        declaration_name = NAMED_DECL.search(line)
        if declaration_name:
            current = declaration_name.group(1)
            columns = [
                value for value in (line.find("FunctionDecl"), line.find("TypedefDecl"))
                if value >= 0
            ]
            current_column = min(columns)
            result.setdefault(current, [])
            continue
        declaration = DECL.search(line)
        if declaration and current is not None:
            column = line.find(declaration.group(1))
            if column <= current_column and declaration.group(1) != "ParmVarDecl":
                current = None
                current_column = -1
        if current is None or "AnnotateAttr" not in line:
            continue
        annotation = ANNOTATION.search(line)
        if annotation:
            result[current].append(annotation.group(1))
    return result


def parse_record_layouts(text: str) -> dict[str, dict[str, Any]]:
    layouts: dict[str, dict[str, Any]] = {}
    active_name: str | None = None
    fields: dict[str, int] = {}
    for line in text.splitlines():
        record = LAYOUT_RECORD.match(line)
        if record:
            active_name = record.group(1).strip()
            fields = {}
            continue
        if active_name is None:
            continue
        end = LAYOUT_END.search(line)
        if end:
            layouts[active_name] = {
                "size": int(end.group(1)),
                "alignment": int(end.group(2)),
                "field_offsets": fields,
            }
            active_name = None
            fields = {}
            continue
        field = LAYOUT_FIELD.match(line)
        if field:
            fields[field.group(2)] = int(field.group(1))
    return layouts


def _node_file(node: Mapping[str, Any], inherited: str | None) -> str | None:
    location = source_location(node, inherited)
    file_name = location.get("file")
    return file_name if isinstance(file_name, str) else inherited


def _is_user_source(file_name: str | None, allowed_files: set[str]) -> bool:
    if file_name is None:
        return False
    return file_name in allowed_files


def _function_return_type(function_type: str) -> str:
    marker = function_type.find(" (")
    return normalized_type(function_type[:marker] if marker >= 0 else function_type)


def _integer_value(node: Mapping[str, Any]) -> int | None:
    value = node.get("value")
    if isinstance(value, str):
        try:
            return int(value, 0)
        except ValueError:
            pass
    for child in node.get("inner", ()):
        if isinstance(child, dict):
            nested = _integer_value(child)
            if nested is not None:
                return nested
    return None


def extract_declarations(
    ast: Mapping[str, Any],
    annotations: Mapping[str, Sequence[str]],
    register_conventions: Mapping[str, RegisterConvention],
    layouts: Mapping[str, Mapping[str, Any]],
    allowed_files: Iterable[str],
) -> tuple[dict[str, list[dict[str, Any]]], list[Diagnostic]]:
    allowed = set(allowed_files)
    typedefs: list[dict[str, Any]] = []
    records: list[dict[str, Any]] = []
    enums: list[dict[str, Any]] = []
    routines: list[dict[str, Any]] = []
    diagnostics: list[Diagnostic] = []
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
        if not _is_user_source(file_name, allowed):
            continue
        kind = node.get("kind")
        name = node.get("name")
        if kind != "EnumDecl" and (
            not isinstance(name, str) or not name or name.startswith("__")
        ):
            continue
        location = source_location(node, file_name)

        if kind == "TypedefDecl":
            type_info = node.get("type", {})
            if not isinstance(type_info, dict):
                continue
            qual_type = type_info.get("qualType")
            desugared = type_info.get("desugaredQualType", qual_type)
            if not isinstance(qual_type, str):
                continue
            entry: dict[str, Any] = {
                "name": name,
                "type": normalized_type(qual_type),
                "canonical_type": normalized_type(str(desugared)),
                "source": location,
            }
            declaration_annotations = list(annotations.get(name, ()))
            if "(*" in qual_type and ")(" in qual_type.replace(" ", ""):
                entry["kind"] = "callback"
            if "mac68k.callconv:pascal" in declaration_annotations:
                entry["calling_convention"] = "pascal"
            typedefs.append(entry)
            continue

        if kind == "RecordDecl" and node.get("completeDefinition"):
            tag = node.get("tagUsed", "struct")
            fields: list[dict[str, Any]] = []
            layout = layouts.get(name) or layouts.get(f"{tag} {name}") or {}
            offsets = layout.get("field_offsets", {}) if isinstance(layout, dict) else {}
            for child in node.get("inner", ()):
                if not isinstance(child, dict) or child.get("kind") != "FieldDecl":
                    continue
                field_name = child.get("name")
                type_info = child.get("type", {})
                if not isinstance(field_name, str) or not isinstance(type_info, dict):
                    continue
                field: dict[str, Any] = {
                    "name": field_name,
                    "type": normalized_type(str(type_info.get("qualType", ""))),
                }
                if isinstance(offsets, dict) and isinstance(offsets.get(field_name), int):
                    field["offset"] = offsets[field_name]
                fields.append(field)
            record: dict[str, Any] = {
                "name": name,
                "tag": tag,
                "fields": fields,
                "source": location,
            }
            if isinstance(layout, dict):
                if isinstance(layout.get("size"), int):
                    record["size"] = layout["size"]
                if isinstance(layout.get("alignment"), int):
                    record["alignment"] = layout["alignment"]
            records.append(record)
            continue

        if kind == "EnumDecl":
            values: list[dict[str, Any]] = []
            for child in node.get("inner", ()):
                if not isinstance(child, dict) or child.get("kind") != "EnumConstantDecl":
                    continue
                constant_name = child.get("name")
                if not isinstance(constant_name, str):
                    continue
                value = _integer_value(child)
                entry: dict[str, Any] = {"name": constant_name}
                if value is not None:
                    entry["value"] = value
                values.append(entry)
            sorted_values = sorted(values, key=lambda item: item["name"])
            anonymous = not isinstance(name, str) or not name
            if anonymous:
                import hashlib

                identity = ",".join(item["name"] for item in sorted_values).encode("utf-8")
                name = f"anonymous_enum_{hashlib.sha256(identity).hexdigest()[:12]}"
            entry = {
                "name": name,
                "constants": sorted_values,
                "source": location,
            }
            if anonymous:
                entry["anonymous"] = True
            enums.append(entry)
            continue

        if kind != "FunctionDecl":
            continue
        type_info = node.get("type", {})
        if not isinstance(type_info, dict) or not isinstance(type_info.get("qualType"), str):
            continue
        parameters: list[dict[str, Any]] = []
        for index, child in enumerate(node.get("inner", ())):
            if not isinstance(child, dict) or child.get("kind") != "ParmVarDecl":
                continue
            child_type = child.get("type", {})
            parameters.append(
                {
                    "name": child.get("name") or f"argument{index + 1}",
                    "type": normalized_type(str(child_type.get("qualType", "")))
                    if isinstance(child_type, dict)
                    else "",
                }
            )
        function_annotations = list(annotations.get(name, ()))
        callconv = "pascal" if "mac68k.callconv:pascal" in function_annotations else "c"
        inline_words: list[str] | None = None
        for annotation in function_annotations:
            parsed = parse_inline_annotation(annotation)
            if parsed is not None:
                if inline_words is not None and inline_words != parsed:
                    diagnostics.append(
                        Diagnostic(
                            "error",
                            "conflicting-inline-words",
                            f"multiple inline sequences found for {name}",
                            file_name,
                            location.get("line"),
                        )
                    )
                inline_words = parsed
        register = register_conventions.get(name)
        abi: dict[str, Any]
        if register is not None:
            if len(register.parameter_registers) != len(parameters):
                diagnostics.append(
                    Diagnostic(
                        "error",
                        "register-parameter-count",
                        f"{name} has {len(parameters)} parameters but its pragma names "
                        f"{len(register.parameter_registers)} registers",
                        register.source,
                        register.line,
                    )
                )
            for parameter, physical in zip(parameters, register.parameter_registers):
                parameter["register"] = physical
            abi = {"kind": "register"}
            if register.return_register is not None:
                abi["return_register"] = register.return_register
            if inline_words is not None:
                abi.update(infer_dispatch(inline_words))
                abi["kind"] = "register-trap" if abi["trap_words"] else "register-inline"
            else:
                abi["kind"] = "register-external"
        elif inline_words is not None:
            abi = infer_dispatch(inline_words)
            if abi["trap_words"]:
                abi["kind"] = "stack-trap" if callconv == "pascal" else "c-trap"
            else:
                abi["kind"] = "inline-sequence"
        else:
            abi = {"kind": "external"}

        routines.append(
            {
                "name": name,
                "return_type": _function_return_type(type_info["qualType"]),
                "parameters": parameters,
                "calling_convention": callconv,
                "abi": abi,
                "source": location,
            }
        )

    declarations = {
        "typedefs": sorted(typedefs, key=lambda item: item["name"]),
        "records": sorted(records, key=lambda item: item["name"]),
        "enums": sorted(enums, key=lambda item: item["name"]),
        "routines": sorted(routines, key=lambda item: item["name"]),
    }
    return declarations, diagnostics
