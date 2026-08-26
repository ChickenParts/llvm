#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Add macros and public globals to the base whole-SDK generator."""

from __future__ import annotations

import pathlib
import re
from collections.abc import Mapping, Sequence
from typing import Any

from .common import ImportFailure, stable_json
from .sdk import load_sdk_document
from .sdkgen import (
    GeneratedSDK,
    _declarator,
    generate_sdk as generate_base_sdk,
    write_generated_sdk,
)

_IDENTIFIER = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


def _render_macro(item: Mapping[str, Any]) -> tuple[list[str] | None, str]:
    name = item.get("name")
    replacement = item.get("replacement")
    if not isinstance(name, str) or not _IDENTIFIER.fullmatch(name):
        return None, "invalid macro name"
    if not isinstance(replacement, str) or "\n" in replacement:
        return None, "invalid macro replacement"
    if item.get("function_like"):
        parameters = item.get("parameters")
        if not isinstance(parameters, list) or not all(
            isinstance(value, str) and value for value in parameters
        ):
            return None, "invalid function-like macro parameters"
        spelling = f"{name}({','.join(parameters)})"
    else:
        spelling = name
    line = f"#define {spelling}" + (f" {replacement}" if replacement else "")
    return [f"#ifndef {name}", line, "#endif"], "generated"


def _variable_block(
    document: Mapping[str, Any], unsupported: list[dict[str, str]]
) -> str:
    variables = document["declarations"].get("variables", ())
    if not variables:
        return ""
    lines = [
        "#if defined(__cplusplus)",
        'extern "C" {',
        "#endif",
    ]
    for variable in variables:
        name = variable.get("name")
        type_text = variable.get("type")
        if not isinstance(name, str) or not isinstance(type_text, str):
            unsupported.append(
                {
                    "category": "variable",
                    "name": str(name),
                    "reason": "incomplete declaration",
                }
            )
            continue
        try:
            lines.append("extern " + _declarator(type_text, name) + ";")
        except ImportFailure as error:
            unsupported.append(
                {"category": "variable", "name": name, "reason": str(error)}
            )
    lines += [
        "#if defined(__cplusplus)",
        "}",
        "#endif",
        "",
    ]
    return "\n".join(lines)


def _macro_block(
    document: Mapping[str, Any], unsupported: list[dict[str, str]]
) -> str:
    lines: list[str] = []
    for macro in document["declarations"].get("macros", ()):
        rendered, reason = _render_macro(macro)
        if rendered is None:
            unsupported.append(
                {
                    "category": "macro",
                    "name": str(macro.get("name")),
                    "reason": reason,
                }
            )
            continue
        lines.extend(rendered)
    return "\n".join([*lines, ""]) if lines else ""


def _append_reference_sections(
    text: str, document: Mapping[str, Any]
) -> str:
    lines = [text.rstrip(), "", "## Public variables", ""]
    lines += ["| Variable | Type | Source |", "|---|---|---|"]
    for variable in document["declarations"].get("variables", ()):
        source = variable.get("source", {}).get("file", "unknown")
        lines.append(
            f"| `{variable.get('name', '?')}` | `{variable.get('type', '?')}` | `{source}` |"
        )
    lines += ["", "## Active macros", ""]
    lines += ["| Macro | Form | Replacement |", "|---|---|---|"]
    for macro in document["declarations"].get("macros", ()):
        form = "function" if macro.get("function_like") else "object"
        replacement = str(macro.get("replacement", "")).replace("|", "\\|")
        lines.append(
            f"| `{macro.get('name', '?')}` | `{form}` | `{replacement}` |"
        )
    return "\n".join(lines).rstrip() + "\n"


def _append_unsupported(
    text: str, items: Sequence[Mapping[str, str]]
) -> str:
    if not items:
        return text
    lines = [text.rstrip()]
    for item in sorted(
        items, key=lambda value: (value["category"], value["name"], value["reason"])
    ):
        lines.append(
            f"| `{item['category']}` | `{item['name']}` | {item['reason']} |"
        )
    return "\n".join(lines).rstrip() + "\n"


def generate_sdk(document: Mapping[str, Any]) -> GeneratedSDK:
    base = generate_base_sdk(document)
    files = dict(base.files)
    extra_unsupported: list[dict[str, str]] = []
    marker = "#endif // LLVM_MAC68K_GENERATED_MACTOOLBOX_H"
    master_path = pathlib.Path("include/MacToolbox.h")
    master = files[master_path]
    if marker not in master:
        raise ImportFailure("generated MacToolbox.h has no closing guard")
    additions = _variable_block(document, extra_unsupported) + _macro_block(
        document, extra_unsupported
    )
    files[master_path] = master.replace(marker, additions + marker, 1)
    reference_path = pathlib.Path("API_REFERENCE.md")
    files[reference_path] = _append_reference_sections(
        files[reference_path], document
    )
    unsupported_path = pathlib.Path("UNSUPPORTED.md")
    files[unsupported_path] = _append_unsupported(
        files[unsupported_path], extra_unsupported
    )
    manifest = dict(base.manifest)
    manifest["unsupported"] = int(manifest.get("unsupported", 0)) + len(
        extra_unsupported
    )
    files[pathlib.Path("generation.json")] = stable_json(manifest)
    return GeneratedSDK(files, manifest)


def generate_from_path(
    input_path: pathlib.Path, output: pathlib.Path
) -> GeneratedSDK:
    document = load_sdk_document(input_path)
    generated = generate_sdk(document)
    write_generated_sdk(generated, output)
    return generated


__all__ = ["GeneratedSDK", "generate_from_path", "generate_sdk", "write_generated_sdk"]
