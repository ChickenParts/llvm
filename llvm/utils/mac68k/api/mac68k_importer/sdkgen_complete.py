#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Add macros, public globals, and owned storage to whole-SDK generation."""

from __future__ import annotations

import json
import pathlib
import re
from collections.abc import Mapping, Sequence
from typing import Any

from .common import ImportFailure, stable_json
from .sdk import load_sdk_document
from .sdkgen import (
    GeneratedSDK,
    TypeResolver,
    _declarator,
    write_generated_sdk,
)
from .sdkgen_aggregate import generate_sdk as generate_base_sdk

_IDENTIFIER = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
_SECTION = re.compile(r"^\.[A-Za-z0-9_.]+$")
_RUNTIME_OBJECT_FORMAT = "llvm-mac68k-sdk-runtime-objects"
_RUNTIME_OBJECT_VERSION = 1


def _runtime_objects_path() -> pathlib.Path:
    return pathlib.Path(__file__).resolve().parents[1] / "runtime-objects.json"


def _normalize_type(value: object) -> str:
    return " ".join(str(value).split())


def _load_runtime_object_specs(
    path: pathlib.Path | None = None,
) -> list[dict[str, Any]]:
    source = path or _runtime_objects_path()
    try:
        root = json.loads(source.read_text(encoding="utf-8"))
    except OSError as error:
        raise ImportFailure(f"cannot read runtime-object database {source}: {error}") from error
    except json.JSONDecodeError as error:
        raise ImportFailure(
            f"{source}:{error.lineno}:{error.colno}: {error.msg}"
        ) from error
    if (
        not isinstance(root, dict)
        or root.get("format") != _RUNTIME_OBJECT_FORMAT
        or root.get("version") != _RUNTIME_OBJECT_VERSION
    ):
        raise ImportFailure(f"{source}: unsupported runtime-object database")
    objects = root.get("objects")
    if not isinstance(objects, list):
        raise ImportFailure(f"{source}: objects must be an array")

    result: list[dict[str, Any]] = []
    names: set[str] = set()
    for index, value in enumerate(objects):
        context = f"{source}:objects[{index}]"
        if not isinstance(value, dict):
            raise ImportFailure(f"{context}: expected an object")
        name = value.get("name")
        if not isinstance(name, str) or _IDENTIFIER.fullmatch(name) is None:
            raise ImportFailure(f"{context}.name: expected a C identifier")
        if name in names:
            raise ImportFailure(f"{source}: duplicate runtime object {name!r}")
        names.add(name)

        accepted = value.get("accepted_types")
        if not isinstance(accepted, list) or not accepted or not all(
            isinstance(item, str) and _normalize_type(item) for item in accepted
        ):
            raise ImportFailure(
                f"{context}.accepted_types: expected a nonempty string array"
            )
        accepted_types = sorted({_normalize_type(item) for item in accepted})

        size = value.get("size")
        alignment = value.get("alignment")
        if not isinstance(size, int) or isinstance(size, bool) or size <= 0:
            raise ImportFailure(f"{context}.size: expected a positive integer")
        if (
            not isinstance(alignment, int)
            or isinstance(alignment, bool)
            or alignment <= 0
            or alignment & (alignment - 1)
        ):
            raise ImportFailure(
                f"{context}.alignment: expected a positive power of two"
            )

        section = value.get("section")
        if not isinstance(section, str) or _SECTION.fullmatch(section) is None:
            raise ImportFailure(f"{context}.section: invalid assembler section name")
        storage = value.get("storage")
        if storage != "bss":
            raise ImportFailure(
                f"{context}.storage: only application BSS is currently supported"
            )
        visibility = value.get("visibility", "hidden")
        if visibility not in {"default", "hidden"}:
            raise ImportFailure(f"{context}.visibility: expected default or hidden")
        summary = value.get("summary")
        if not isinstance(summary, str) or not summary.strip():
            raise ImportFailure(f"{context}.summary: expected nonempty text")

        result.append(
            {
                "name": name,
                "accepted_types": accepted_types,
                "size": size,
                "alignment": alignment,
                "section": section,
                "storage": storage,
                "visibility": visibility,
                "summary": summary.strip(),
            }
        )
    return sorted(result, key=lambda item: item["name"])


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


def _render_runtime_objects(
    document: Mapping[str, Any],
    unsupported: list[dict[str, str]],
    *,
    specs: Sequence[Mapping[str, Any]] | None = None,
) -> tuple[str, dict[str, Any]]:
    configured = list(specs) if specs is not None else _load_runtime_object_specs()
    resolver = TypeResolver(document)
    variables = {
        item.get("name"): item
        for item in document["declarations"].get("variables", ())
        if isinstance(item, dict) and isinstance(item.get("name"), str)
    }
    lines = [
        "/* Generated application-owned classic Macintosh global storage. */",
        "/* Definitions are selected by api/runtime-objects.json. */",
        "",
    ]
    defined: list[str] = []
    absent: list[str] = []
    rejected: list[str] = []
    for spec in configured:
        name = str(spec["name"])
        variable = variables.get(name)
        if variable is None:
            absent.append(name)
            continue
        type_text = _normalize_type(
            variable.get("canonical_type") or variable.get("type") or ""
        )
        accepted = [str(item) for item in spec["accepted_types"]]
        if type_text not in accepted:
            rejected.append(name)
            unsupported.append(
                {
                    "category": "runtime-object",
                    "name": name,
                    "reason": (
                        f"imported type {type_text!r} does not match configured "
                        f"types {', '.join(repr(item) for item in accepted)}"
                    ),
                }
            )
            continue

        layout = resolver.resolve(type_text)
        if layout is None:
            rejected.append(name)
            unsupported.append(
                {
                    "category": "runtime-object",
                    "name": name,
                    "reason": f"cannot resolve imported layout for type {type_text!r}",
                }
            )
            continue
        expected_layout = (int(spec["size"]), int(spec["alignment"]))
        imported_layout = (layout.size, layout.alignment)
        if imported_layout != expected_layout:
            rejected.append(name)
            unsupported.append(
                {
                    "category": "runtime-object",
                    "name": name,
                    "reason": (
                        f"imported layout size/alignment {imported_layout[0]}/"
                        f"{imported_layout[1]} does not match configured "
                        f"{expected_layout[0]}/{expected_layout[1]}"
                    ),
                }
            )
            continue

        p2align = int(spec["alignment"]).bit_length() - 1
        lines += [
            f"/* {spec['summary']} */",
            f'        .section {spec["section"]},"aw",@nobits',
            f"        .p2align {p2align}",
            f"        .globl  {name}",
        ]
        if spec["visibility"] == "hidden":
            lines.append(f"        .hidden {name}")
        lines += [
            f"        .type   {name},@object",
            f"{name}:",
            f"        .space  {spec['size']}",
            f"        .size   {name},{spec['size']}",
            "",
        ]
        defined.append(name)

    text = "\n".join(lines).rstrip() + "\n" if defined else ""
    return text, {
        "configured": len(configured),
        "defined": defined,
        "absent": absent,
        "rejected": rejected,
    }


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


def _append_runtime_object_reference(
    text: str,
    summary: Mapping[str, Any],
    specs: Sequence[Mapping[str, Any]],
) -> str:
    defined = set(summary["defined"])
    if not defined:
        return text
    by_name = {str(item["name"]): item for item in specs}
    lines = [
        text.rstrip(),
        "",
        "## Generated application-owned storage",
        "",
        "| Variable | Size | Alignment | Section | Meaning |",
        "|---|---:|---:|---|---|",
    ]
    for name in sorted(defined):
        item = by_name[name]
        lines.append(
            f"| `{name}` | {item['size']} | {item['alignment']} | "
            f"`{item['section']}` | {item['summary']} |"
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

    specs = _load_runtime_object_specs()
    runtime_text, runtime_summary = _render_runtime_objects(
        document, extra_unsupported, specs=specs
    )
    runtime_path = pathlib.Path("runtime/toolbox_stubs.s")
    if runtime_text:
        files[runtime_path] = files[runtime_path].rstrip() + "\n\n" + runtime_text

    reference_path = pathlib.Path("API_REFERENCE.md")
    reference = _append_reference_sections(files[reference_path], document)
    files[reference_path] = _append_runtime_object_reference(
        reference, runtime_summary, specs
    )
    unsupported_path = pathlib.Path("UNSUPPORTED.md")
    files[unsupported_path] = _append_unsupported(
        files[unsupported_path], extra_unsupported
    )
    manifest = dict(base.manifest)
    manifest["runtime_objects"] = runtime_summary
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
