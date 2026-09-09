#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Generate headers, documentation, and ABI tests from the Mac68k API catalog."""

from __future__ import annotations

import argparse
import difflib
import json
import pathlib
import re
import sys
from collections.abc import Mapping, Sequence
from typing import Any

FORMAT = "llvm-mac68k-api"
VERSION = 1
BUILTINS = {"void", "char"}
C_NAME = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
TRAP = re.compile(r"^0x[0-9A-Fa-f]{4}$")
TYPE_CATEGORIES = (
    "integer_types",
    "aliases",
    "pointer_types",
    "array_types",
    "records",
)
OUTPUTS = (
    pathlib.Path("include/MacTypes.h"),
    pathlib.Path("include/MacTraps.h"),
    pathlib.Path("API_REFERENCE.md"),
    pathlib.Path("api/generated/abi_conformance.c"),
)


class CatalogError(ValueError):
    pass


def require(condition: bool, message: str) -> None:
    if not condition:
        raise CatalogError(message)


def nonempty(value: object, path: str) -> str:
    require(isinstance(value, str) and bool(value), f"{path} must be a nonempty string")
    return value


def identifier(value: object, path: str) -> str:
    result = nonempty(value, path)
    require(bool(C_NAME.fullmatch(result)), f"{path} is not a C identifier")
    return result


def positive(value: object, path: str, *, zero_ok: bool = False) -> int:
    minimum = 0 if zero_ok else 1
    require(
        isinstance(value, int) and not isinstance(value, bool) and value >= minimum,
        f"{path} must be an integer >= {minimum}",
    )
    return value


def module(catalog: Mapping[str, Any], module_id: str) -> Mapping[str, Any]:
    return next(item for item in catalog["modules"] if item["id"] == module_id)


def type_items(catalog: Mapping[str, Any]) -> list[tuple[str, Mapping[str, Any]]]:
    return [
        (category, item)
        for owner in catalog["modules"]
        for category in TYPE_CATEGORIES
        for item in owner.get(category, ())
    ]


def size_map(catalog: Mapping[str, Any]) -> dict[str, tuple[int, int]]:
    return {
        item["name"]: (item["size"], item["alignment"])
        for _category, item in type_items(catalog)
    }


def validate_catalog(catalog: Mapping[str, Any]) -> None:
    require(catalog.get("format") == FORMAT, f"format must be {FORMAT!r}")
    require(catalog.get("schema_version") == VERSION, f"schema_version must be {VERSION}")

    target = catalog.get("target")
    require(isinstance(target, dict), "target must be an object")
    nonempty(target.get("triple"), "target.triple")
    require(target.get("byte_order") in {"big", "little"}, "invalid target.byte_order")
    pointer_bits = positive(target.get("pointer_bits"), "target.pointer_bits")
    pointer_align = positive(target.get("pointer_alignment"), "target.pointer_alignment")
    positive(target.get("aggregate_alignment"), "target.aggregate_alignment")
    nonempty(target.get("default_cpu"), "target.default_cpu")
    nonempty(target.get("description"), "target.description")
    require(pointer_bits % 8 == 0, "pointer width must be byte-addressable")

    references = catalog.get("references")
    require(isinstance(references, dict) and references, "references must be an object")
    for key, value in references.items():
        nonempty(key, "reference ID")
        require(isinstance(value, dict), f"reference {key!r} must be an object")
        for field in ("title", "publisher", "note"):
            nonempty(value.get(field), f"references.{key}.{field}")

    provenance = catalog.get("provenance")
    require(isinstance(provenance, dict), "provenance must be an object")
    nonempty(provenance.get("mode"), "provenance.mode")
    nonempty(provenance.get("policy"), "provenance.policy")
    for source in provenance.get("interface_sources", ()):
        require(source in references, f"provenance references unknown source {source!r}")
    for field in ("retained", "discarded"):
        values = provenance.get(field)
        require(
            isinstance(values, list) and values
            and all(isinstance(value, str) and value for value in values),
            f"provenance.{field} must be a nonempty string array",
        )

    profiles = catalog.get("profiles")
    require(isinstance(profiles, list) and profiles, "profiles must be a nonempty array")
    profile_ids: set[str] = set()
    for index, profile in enumerate(profiles):
        key = nonempty(profile.get("id"), f"profiles[{index}].id")
        require(key not in profile_ids, f"duplicate profile {key!r}")
        profile_ids.add(key)
        for field in ("system", "cpu", "description"):
            nonempty(profile.get(field), f"profiles[{index}].{field}")

    modules = catalog.get("modules")
    require(isinstance(modules, list) and modules, "modules must be a nonempty array")
    module_ids: set[str] = set()
    headers: set[str] = set()
    names: set[str] = set()
    routines: set[str] = set()
    for index, owner in enumerate(modules):
        path = f"modules[{index}]"
        key = nonempty(owner.get("id"), f"{path}.id")
        header = nonempty(owner.get("header"), f"{path}.header")
        guard = nonempty(owner.get("guard"), f"{path}.guard")
        require(key not in module_ids, f"duplicate module {key!r}")
        require(header not in headers, f"duplicate header {header!r}")
        require(bool(re.fullmatch(r"[A-Z][A-Z0-9_]*", guard)), f"invalid guard {guard!r}")
        module_ids.add(key)
        headers.add(header)
        nonempty(owner.get("title"), f"{path}.title")
        nonempty(owner.get("summary"), f"{path}.summary")
        for source in owner.get("references", ()):
            require(source in references, f"{path} references unknown source {source!r}")

        for category in TYPE_CATEGORIES:
            for item in owner.get(category, ()):
                name = identifier(item.get("name"), f"{path}.{category}.name")
                require(name not in names, f"duplicate type name {name!r}")
                names.add(name)
                positive(item.get("size"), f"{name}.size")
                alignment = positive(item.get("alignment"), f"{name}.alignment")
                require(alignment & (alignment - 1) == 0, f"{name} alignment is not a power of two")
                nonempty(item.get("summary"), f"{name}.summary")
        for item in owner.get("routines", ()):
            name = identifier(item.get("name"), f"{path}.routines.name")
            require(name not in routines, f"duplicate routine name {name!r}")
            routines.add(name)
            nonempty(item.get("summary"), f"{name}.summary")

    known = names | BUILTINS
    sizes = size_map(catalog)
    for owner in modules:
        for item in owner.get("integer_types", ()):
            require(item["size"] * 8 == positive(item.get("bits"), f"{item['name']}.bits"),
                    f"{item['name']} size and width disagree")
            require(isinstance(item.get("signed"), bool), f"{item['name']}.signed must be Boolean")
            nonempty(item.get("c_type"), f"{item['name']}.c_type")
        for item in owner.get("aliases", ()):
            require(item.get("target") in known, f"{item['name']} aliases an unknown type")
            require(sizes[item["target"]] == (item["size"], item["alignment"]),
                    f"{item['name']} layout disagrees with {item['target']}")
        for item in owner.get("pointer_types", ()):
            require(item.get("pointee") in known, f"{item['name']} has an unknown pointee")
            require(isinstance(item.get("const_pointee"), bool),
                    f"{item['name']}.const_pointee must be Boolean")
            require(item["size"] * 8 == pointer_bits, f"{item['name']} pointer width is wrong")
            require(item["alignment"] == pointer_align, f"{item['name']} pointer alignment is wrong")
        for item in owner.get("array_types", ()):
            element = item.get("element")
            require(element in known, f"{item['name']} has an unknown element type")
            count = positive(item.get("count"), f"{item['name']}.count")
            require(item["size"] == sizes[element][0] * count, f"{item['name']} size is wrong")
            require(item["alignment"] == sizes[element][1], f"{item['name']} alignment is wrong")
        for record in owner.get("records", ()):
            fields = record.get("fields")
            require(isinstance(fields, list) and fields, f"{record['name']} has no fields")
            field_names: set[str] = set()
            for field in fields:
                name = identifier(field.get("name"), f"{record['name']}.field")
                require(name not in field_names, f"{record['name']} has duplicate field {name!r}")
                field_names.add(name)
                field_type = field.get("type")
                require(field_type in known, f"{record['name']}.{name} has an unknown type")
                offset = positive(field.get("offset"), f"{record['name']}.{name}.offset", zero_ok=True)
                field_size, field_align = sizes[field_type]
                require(offset % field_align == 0, f"{record['name']}.{name} is misaligned")
                require(offset + field_size <= record["size"],
                        f"{record['name']}.{name} extends beyond the record")
        for routine in owner.get("routines", ()):
            require(routine.get("return_type") == "void",
                    f"{routine['name']} uses a return bridge not implemented by schema v1")
            identifier(routine.get("system_name"), f"{routine['name']}.system_name")
            nonempty(routine.get("manager"), f"{routine['name']}.manager")
            parameters = routine.get("parameters")
            require(isinstance(parameters, list), f"{routine['name']}.parameters must be an array")
            for parameter in parameters:
                name = identifier(parameter.get("name"), f"{routine['name']}.parameter")
                parameter_type = parameter.get("type")
                require(parameter_type in known, f"{routine['name']}.{name} has an unknown type")
                require(parameter.get("push") in {"word", "long"},
                        f"{routine['name']}.{name} has an invalid push width")
                require(parameter.get("constraint") in {"d", "a"},
                        f"{routine['name']}.{name} has an invalid constraint")
                expected = 2 if parameter["push"] == "word" else 4
                require(sizes[parameter_type][0] == expected,
                        f"{routine['name']}.{name} push width disagrees with its type")
            bridge = routine.get("bridge")
            require(isinstance(bridge, dict) and bridge.get("kind") == "direct-trap",
                    f"{routine['name']} bridge kind is unsupported")
            words = bridge.get("trap_words")
            require(isinstance(words, list) and words, f"{routine['name']} has no trap words")
            require(all(isinstance(word, str) and TRAP.fullmatch(word) for word in words),
                    f"{routine['name']} has an invalid trap word")
            require(bridge.get("callee_pops_arguments") is True,
                    f"{routine['name']} must use a callee-pop Toolbox bridge")
            for source in routine.get("references", ()):
                require(source in references, f"{routine['name']} references unknown source {source!r}")


def load_catalog(path: pathlib.Path) -> dict[str, Any]:
    try:
        catalog = json.loads(path.read_text(encoding="utf-8"))
    except OSError as error:
        raise CatalogError(f"cannot read {path}: {error}") from error
    except json.JSONDecodeError as error:
        raise CatalogError(f"{path}:{error.lineno}:{error.colno}: {error.msg}") from error
    require(isinstance(catalog, dict), "catalog root must be an object")
    validate_catalog(catalog)
    return catalog


def preamble(filename: str, title: str) -> list[str]:
    return [
        f"//===-- {filename} - {title} " + "-" * max(1, 64 - len(filename) - len(title)) + "===//",
        "//",
        "// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.",
        "// See https://llvm.org/LICENSE.txt for license information.",
        "// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception",
        "//",
        "//===----------------------------------------------------------------------===//",
        "//",
        "// Generated by llvm-mac68k-api from api/catalog.json.",
        "// Do not edit this file directly.",
        "//",
        "// The catalog retains normalized interface facts, concise original",
        "// descriptions, and bibliographic references. Source-header comments,",
        "// formatting, include topology, and helper-macro implementation are not",
        "// part of the generated compatibility surface.",
        "//",
        "//===----------------------------------------------------------------------===//",
        "",
    ]


def comment(summary: str, sources: Sequence[str], catalog: Mapping[str, Any]) -> list[str]:
    lines = ["/**", f" * {summary}"]
    if sources:
        lines.append(" *")
        for source in sources:
            ref = catalog["references"][source]
            lines.append(f" * @see {ref['title']} ({ref['publisher']}).")
    return [*lines, " */"]


def ordered_declarations(owner: Mapping[str, Any]) -> list[tuple[str, Mapping[str, Any]]]:
    pending = [
        (category, item)
        for category in TYPE_CATEGORIES
        for item in owner.get(category, ())
    ]
    declared = set(BUILTINS)
    result: list[tuple[str, Mapping[str, Any]]] = []
    while pending:
        for index, (category, item) in enumerate(pending):
            if category == "integer_types":
                dependencies: set[str] = set()
            elif category == "aliases":
                dependencies = {item["target"]}
            elif category == "pointer_types":
                dependencies = {item["pointee"]}
            elif category == "array_types":
                dependencies = {item["element"]}
            else:
                dependencies = {field["type"] for field in item["fields"]}
            if dependencies <= declared:
                result.append((category, item))
                declared.add(item["name"])
                pending.pop(index)
                break
        else:
            raise CatalogError(
                "unresolved type dependency cycle: "
                + ", ".join(item["name"] for _category, item in pending)
            )
    return result


def render_types(catalog: Mapping[str, Any]) -> str:
    owner = module(catalog, "MacTypes")
    lines = preamble(owner["header"], owner["title"])
    lines += [
        f"#ifndef {owner['guard']}",
        f"#define {owner['guard']}",
        "",
        "#if !defined(__m68k__)",
        '#error "MacTypes.h requires an M68k target"',
        "#endif",
        "",
        "#include <stdint.h>",
        "",
        "/* The compiler-level Pascal ABI is intentionally explicit. */",
        "#define MAC68K_PASCAL __attribute__((m68k_rtd))",
        "#ifndef pascal",
        "#define pascal MAC68K_PASCAL",
        "#endif",
        "#ifndef PASCAL",
        "#define PASCAL MAC68K_PASCAL",
        "#endif",
        "",
    ]
    for category, item in ordered_declarations(owner):
        lines += comment(item["summary"], (), catalog)
        if category == "integer_types":
            lines.append(f"typedef {item['c_type']} {item['name']};")
        elif category == "aliases":
            lines.append(f"typedef {item['target']} {item['name']};")
        elif category == "pointer_types":
            qualifier = "const " if item["const_pointee"] else ""
            lines.append(f"typedef {qualifier}{item['pointee']} *{item['name']};")
        elif category == "array_types":
            lines.append(f"typedef {item['element']} {item['name']}[{item['count']}];")
        else:
            lines.append(f"typedef struct {item['name']} {{")
            lines += [f"  {field['type']} {field['name']};" for field in item["fields"]]
            lines.append(f"}} {item['name']};")
        lines.append("")
    lines += [
        "#if defined(__cplusplus)",
        "#define MAC68K_ABI_STATIC_ASSERT static_assert",
        "#define MAC68K_ABI_ALIGNOF(type) alignof(type)",
        "#else",
        "#define MAC68K_ABI_STATIC_ASSERT _Static_assert",
        "#define MAC68K_ABI_ALIGNOF(type) _Alignof(type)",
        "#endif",
        "",
    ]
    for category in TYPE_CATEGORIES:
        for item in owner.get(category, ()):
            name = item["name"]
            lines.append(
                f'MAC68K_ABI_STATIC_ASSERT(sizeof({name}) == {item["size"]}, '
                f'"classic Mac {name} size changed");'
            )
            lines.append(
                f'MAC68K_ABI_STATIC_ASSERT(MAC68K_ABI_ALIGNOF({name}) == '
                f'{item["alignment"]}, "classic Mac {name} alignment changed");'
            )
    lines += [
        "",
        "#undef MAC68K_ABI_ALIGNOF",
        "#undef MAC68K_ABI_STATIC_ASSERT",
        "",
        f"#endif // {owner['guard']}",
        "",
    ]
    return "\n".join(lines)


def signature(routine: Mapping[str, Any]) -> str:
    parameters = ", ".join(
        f"{item['type']} {item['name']}" for item in routine["parameters"]
    )
    return f"{routine['return_type']} {routine['name']}({parameters or 'void'})"


def trap_body(routine: Mapping[str, Any]) -> list[str]:
    parameters = routine["parameters"]
    words = routine["bridge"]["trap_words"]
    if not parameters:
        body = [f"  MAC68K_TRAP0({words[0]});"]
    else:
        fragments = [
            f"move.{'w' if item['push'] == 'word' else 'l'} %{index},-(%%sp)"
            for index, item in enumerate(parameters)
        ] + [f".short {word}" for word in words]
        body = ["  __asm__ volatile("]
        for index, fragment in enumerate(fragments):
            suffix = "\\n\\t" if index + 1 != len(fragments) else ""
            body.append(f'      "{fragment}{suffix}"')
        body += [
            "      :",
            "      : " + ", ".join(
                f'"{item["constraint"]}"({item["name"]})' for item in parameters
            ),
            "      : " + ", ".join(
                f'"{item}"' for item in routine["bridge"]["clobbers"]
            ) + ");",
        ]
    if routine.get("noreturn"):
        body.append("  __builtin_unreachable();")
    return body


def render_traps(catalog: Mapping[str, Any]) -> str:
    owner = module(catalog, "MacTraps")
    lines = preamble(owner["header"], owner["title"])
    lines += [f"#ifndef {owner['guard']}", f"#define {owner['guard']}", ""]
    lines += [f'#include "{name}"' for name in owner.get("includes", ())]
    lines += [
        "",
        "#define MAC68K_TRAP0(OPCODE) \\",
        '  __asm__ volatile(".short " #OPCODE ::: "cc", "memory")',
        "",
    ]
    for routine in owner["routines"]:
        lines += comment(routine["summary"], routine["references"], catalog)
        if routine.get("noreturn"):
            lines += [
                "#if defined(__cplusplus)",
                "[[noreturn]] static __inline__ __attribute__((__always_inline__))",
                f"{signature(routine)} {{",
                "#else",
                "_Noreturn static __inline__ __attribute__((__always_inline__))",
                f"{signature(routine)} {{",
                "#endif",
            ]
        else:
            lines += [
                "static __inline__ __attribute__((__always_inline__))",
                f"{signature(routine)} {{",
            ]
        lines += trap_body(routine) + ["}", ""]
    lines += [f"#endif // {owner['guard']}", ""]
    return "\n".join(lines)


def md(value: object) -> str:
    return str(value).replace("|", "\\|").replace("\n", " ")


def render_docs(catalog: Mapping[str, Any]) -> str:
    target = catalog["target"]
    provenance = catalog["provenance"]
    lines = [
        "# Classic Macintosh API/ABI Reference",
        "",
        "> Generated by `llvm-mac68k-api` from `api/catalog.json`. Edit the",
        "> machine-readable catalog or its future importer inputs, not this file.",
        "",
        "The catalog is the source of truth for compatibility headers, concise",
        "documentation, and ABI conformance tests.",
        "",
        "## Target ABI",
        "",
        "| Property | Value |",
        "|---|---|",
        f"| Triple | `{target['triple']}` |",
        f"| Description | {md(target['description'])} |",
        f"| Byte order | `{target['byte_order']}` |",
        f"| Pointer width | {target['pointer_bits']} bits |",
        f"| Pointer alignment | {target['pointer_alignment']} bytes |",
        f"| Aggregate alignment | {target['aggregate_alignment']} bytes |",
        f"| Default CPU | `{target['default_cpu']}` |",
        "",
        "## Provenance policy",
        "",
        f"Mode: `{provenance['mode']}`. Policy: `{provenance['policy']}`.",
        "",
        "**Retained semantic facts:** " + ", ".join(provenance["retained"]) + ".",
        "",
        "**Discarded source representation:** " + ", ".join(provenance["discarded"]) + ".",
        "",
        "## Interface profiles",
        "",
        "| Profile | System | CPU | Description |",
        "|---|---|---|---|",
    ]
    for profile in catalog["profiles"]:
        lines.append(
            f"| `{profile['id']}` | {md(profile['system'])} | `{profile['cpu']}` | "
            f"{md(profile['description'])} |"
        )
    for owner in catalog["modules"]:
        lines += ["", f"## {owner['title']}", "", owner["summary"], ""]
        items = [
            *owner.get("integer_types", ()),
            *owner.get("aliases", ()),
            *owner.get("pointer_types", ()),
            *owner.get("array_types", ()),
        ]
        if items:
            lines += [
                "### Types",
                "",
                "| Name | ABI form | Size | Align | Meaning |",
                "|---|---|---:|---:|---|",
            ]
            for item in items:
                if "c_type" in item:
                    form = item["c_type"]
                elif "target" in item:
                    form = f"alias of {item['target']}"
                elif "pointee" in item:
                    form = f"{'const ' if item['const_pointee'] else ''}{item['pointee']} *"
                else:
                    form = f"{item['element']}[{item['count']}]"
                lines.append(
                    f"| `{item['name']}` | `{md(form)}` | {item['size']} | "
                    f"{item['alignment']} | {md(item['summary'])} |"
                )
        for record in owner.get("records", ()):
            lines += [
                "",
                f"### `{record['name']}`",
                "",
                record["summary"],
                "",
                f"Size: **{record['size']} bytes**. Alignment: **{record['alignment']} bytes**.",
                "",
                "| Offset | Field | Type |",
                "|---:|---|---|",
            ]
            lines += [
                f"| {field['offset']} | `{field['name']}` | `{field['type']}` |"
                for field in record["fields"]
            ]
        if owner.get("routines"):
            lines += [
                "### Routines",
                "",
                "| Routine | Manager | Dispatch | Availability | Summary |",
                "|---|---|---|---|---|",
            ]
            for routine in owner["routines"]:
                parameters = ", ".join(
                    f"{item['type']} {item['name']}" for item in routine["parameters"]
                )
                prefix = "[[noreturn]] " if routine.get("noreturn") else ""
                system_name = (
                    "" if routine["system_name"] == routine["name"]
                    else f" (system name `{routine['system_name']}`)"
                )
                lines.append(
                    f"| `{prefix}{routine['return_type']} {routine['name']}"
                    f"({parameters or 'void'})`{system_name} | {md(routine['manager'])} | "
                    f"`{' '.join(routine['bridge']['trap_words'])}` | "
                    f"{md(routine['availability']['minimum_system'])} | "
                    f"{md(routine['summary'])} |"
                )
    lines += [
        "",
        "## Source references",
        "",
        "These references describe the interface being implemented. They are",
        "importer and conformance inputs, not redistributed source material.",
        "",
    ]
    for key, value in catalog["references"].items():
        lines += [
            f"### `{key}` — {value['title']}",
            "",
            f"Publisher: {value['publisher']}.",
            "",
            value["note"],
            "",
        ]
    return "\n".join(lines).rstrip() + "\n"


def render_conformance(catalog: Mapping[str, Any]) -> str:
    types = module(catalog, "MacTypes")
    traps = module(catalog, "MacTraps")
    lines = [
        "// Generated by llvm-mac68k-api from api/catalog.json.",
        "// Do not edit this file directly.",
        "",
        "#include <MacTraps.h>",
        "#include <stddef.h>",
        "",
        "#if defined(__cplusplus)",
        "#define MAC68K_API_ASSERT static_assert",
        "#define MAC68K_API_ALIGNOF(type) alignof(type)",
        "#else",
        "#define MAC68K_API_ASSERT _Static_assert",
        "#define MAC68K_API_ALIGNOF(type) _Alignof(type)",
        "#endif",
        "",
    ]
    for category in TYPE_CATEGORIES:
        for item in types.get(category, ()):
            name = item["name"]
            lines.append(f'MAC68K_API_ASSERT(sizeof({name}) == {item["size"]}, "{name} size");')
            lines.append(
                f'MAC68K_API_ASSERT(MAC68K_API_ALIGNOF({name}) == '
                f'{item["alignment"]}, "{name} alignment");'
            )
            for field in item.get("fields", ()):
                lines.append(
                    f'MAC68K_API_ASSERT(offsetof({name}, {field["name"]}) == '
                    f'{field["offset"]}, "{name}.{field["name"]} offset");'
                )
    lines.append("")
    for routine in traps["routines"]:
        parameter_types = ", ".join(item["type"] for item in routine["parameters"])
        lines.append(
            f"static {routine['return_type']} (*const mac68k_api_typecheck_"
            f"{routine['name']})({parameter_types or 'void'}) = &{routine['name']};"
        )
    lines += ["", "void mac68k_api_conformance_exercise(void) {"]
    lines += [
        f"  (void)mac68k_api_typecheck_{routine['name']};"
        for routine in traps["routines"]
    ]
    lines += [
        "}",
        "",
        "#undef MAC68K_API_ALIGNOF",
        "#undef MAC68K_API_ASSERT",
        "",
    ]
    return "\n".join(lines)


def render_outputs(catalog: Mapping[str, Any]) -> dict[pathlib.Path, str]:
    validate_catalog(catalog)
    return {
        pathlib.Path("include/MacTypes.h"): render_types(catalog),
        pathlib.Path("include/MacTraps.h"): render_traps(catalog),
        pathlib.Path("API_REFERENCE.md"): render_docs(catalog),
        pathlib.Path("api/generated/abi_conformance.c"): render_conformance(catalog),
    }


def write_outputs(root: pathlib.Path, outputs: Mapping[pathlib.Path, str]) -> None:
    for relative, content in outputs.items():
        path = root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8", newline="\n")


def check_outputs(root: pathlib.Path, outputs: Mapping[pathlib.Path, str]) -> None:
    stale: list[pathlib.Path] = []
    for relative, expected in outputs.items():
        path = root / relative
        try:
            actual = path.read_text(encoding="utf-8")
        except OSError:
            actual = ""
        if actual == expected:
            continue
        stale.append(relative)
        print(
            "\n".join(
                difflib.unified_diff(
                    actual.splitlines(),
                    expected.splitlines(),
                    fromfile=str(relative),
                    tofile=f"{relative} (generated)",
                    lineterm="",
                )
            ),
            file=sys.stderr,
        )
    if stale:
        raise CatalogError(
            "generated API outputs are stale: "
            + ", ".join(str(path) for path in stale)
            + "; run llvm-mac68k-api generate"
        )


def parser() -> argparse.ArgumentParser:
    result = argparse.ArgumentParser(
        prog="llvm-mac68k-api",
        description=(
            "Validate the normalized classic Macintosh API/ABI database and "
            "generate headers, documentation, and conformance tests."
        ),
    )
    result.add_argument(
        "--root",
        type=pathlib.Path,
        default=pathlib.Path(__file__).resolve().parent,
        help="Mac68k source/install root",
    )
    result.add_argument("--catalog", type=pathlib.Path)
    commands = result.add_subparsers(dest="command", required=True)
    commands.add_parser("validate")
    commands.add_parser("generate")
    commands.add_parser("check")
    dump = commands.add_parser("dump")
    dump.add_argument("-o", "--output", type=pathlib.Path)
    return result


def main(argv: Sequence[str] | None = None) -> int:
    args = parser().parse_args(argv)
    root = args.root.resolve()
    catalog_path = (
        args.catalog.resolve() if args.catalog is not None
        else root / "api" / "catalog.json"
    )
    try:
        catalog = load_catalog(catalog_path)
        outputs = render_outputs(catalog)
        if args.command == "validate":
            print(
                f"{catalog_path}: schema v{catalog['schema_version']}, "
                f"{len(catalog['modules'])} modules, {len(type_items(catalog))} types, "
                f"{sum(len(item.get('routines', ())) for item in catalog['modules'])} routines"
            )
        elif args.command == "generate":
            write_outputs(root, outputs)
            print("\n".join(str(root / path) for path in outputs))
        elif args.command == "check":
            check_outputs(root, outputs)
            print(f"{catalog_path}: generated outputs are current")
        elif args.command == "dump":
            text = json.dumps(catalog, indent=2, sort_keys=True) + "\n"
            if args.output is None:
                sys.stdout.write(text)
            else:
                args.output.parent.mkdir(parents=True, exist_ok=True)
                args.output.write_text(text, encoding="utf-8", newline="\n")
    except CatalogError as error:
        result = parser()
        result.exit(1, f"llvm-mac68k-api: error: {error}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
