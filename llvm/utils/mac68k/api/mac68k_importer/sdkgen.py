#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Generate a complete compatibility mirror from a whole-SDK import."""

from __future__ import annotations

import hashlib
import pathlib
import re
from collections import Counter
from collections.abc import Mapping, Sequence
from dataclasses import dataclass
from typing import Any

from .c_declarator import DeclaratorSyntaxError, render_declarator
from .common import ImportFailure, stable_json
from .declaration_order import plan_declarations
from .sdk import DECLARATION_CATEGORIES, load_sdk_document, validate_sdk_document

GENERATION_FORMAT = "llvm-mac68k-sdk-generation"
GENERATION_VERSION = 1
_IDENTIFIER = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
_FUNCTION_POINTER = re.compile(r"\(\s*\*\s*\)")
_ARRAY = re.compile(r"^(.*?)(\s*(?:\[[^\]]*\]\s*)+)$")
_QUALIFIERS = re.compile(r"\b(?:const|volatile|restrict|_Atomic)\b")


@dataclass(frozen=True)
class TypeInfo:
    size: int
    alignment: int
    kind: str
    signed: bool | None = None

    @property
    def pointer_like(self) -> bool:
        return self.kind in {"pointer", "callback"}

    @property
    def bridge_scalar(self) -> bool:
        return self.kind in {"integer", "enum", "pointer", "callback"}


@dataclass(frozen=True)
class GeneratedSDK:
    files: Mapping[pathlib.Path, str]
    manifest: Mapping[str, Any]


class TypeResolver:
    def __init__(self, document: Mapping[str, Any]):
        self.document = document
        declarations = document["declarations"]
        self.typedefs = {item["name"]: item for item in declarations["typedefs"]}
        self.records = {item["name"]: item for item in declarations["records"]}
        self.enums = {item["name"]: item for item in declarations["enums"]}
        self._cache: dict[str, TypeInfo | None] = {}
        self._active: set[str] = set()

    @staticmethod
    def _clean(value: str) -> str:
        text = _QUALIFIERS.sub("", value)
        text = " ".join(text.split())
        text = text.replace(" *", "*").replace("*", " * ").replace(" * ", " *")
        return text.strip()

    def resolve(self, value: str) -> TypeInfo | None:
        text = self._clean(value)
        if text in self._cache:
            return self._cache[text]
        if text in self._active:
            return None
        self._active.add(text)
        try:
            result = self._resolve_uncached(text)
            self._cache[text] = result
            return result
        finally:
            self._active.remove(text)

    def _resolve_uncached(self, text: str) -> TypeInfo | None:
        builtins: dict[str, TypeInfo] = {
            "void": TypeInfo(0, 1, "void"),
            "char": TypeInfo(1, 1, "integer", None),
            "signed char": TypeInfo(1, 1, "integer", True),
            "unsigned char": TypeInfo(1, 1, "integer", False),
            "short": TypeInfo(2, 2, "integer", True),
            "short int": TypeInfo(2, 2, "integer", True),
            "signed short": TypeInfo(2, 2, "integer", True),
            "signed short int": TypeInfo(2, 2, "integer", True),
            "unsigned short": TypeInfo(2, 2, "integer", False),
            "unsigned short int": TypeInfo(2, 2, "integer", False),
            "int": TypeInfo(4, 2, "integer", True),
            "signed int": TypeInfo(4, 2, "integer", True),
            "unsigned int": TypeInfo(4, 2, "integer", False),
            "long": TypeInfo(4, 2, "integer", True),
            "long int": TypeInfo(4, 2, "integer", True),
            "signed long": TypeInfo(4, 2, "integer", True),
            "signed long int": TypeInfo(4, 2, "integer", True),
            "unsigned long": TypeInfo(4, 2, "integer", False),
            "unsigned long int": TypeInfo(4, 2, "integer", False),
            "long long": TypeInfo(8, 2, "integer", True),
            "long long int": TypeInfo(8, 2, "integer", True),
            "unsigned long long": TypeInfo(8, 2, "integer", False),
            "unsigned long long int": TypeInfo(8, 2, "integer", False),
            "float": TypeInfo(4, 2, "float"),
            "double": TypeInfo(8, 2, "float"),
        }
        if text in builtins:
            return builtins[text]
        if "(*" in text or _FUNCTION_POINTER.search(text):
            return TypeInfo(4, 2, "callback")
        if text.endswith("*"):
            return TypeInfo(4, 2, "pointer")
        array = _ARRAY.match(text)
        if array:
            element = self.resolve(array.group(1).strip())
            counts = re.findall(r"\[\s*(\d+)\s*\]", array.group(2))
            if element is None or not counts:
                return None
            count = 1
            for value in counts:
                count *= int(value)
            return TypeInfo(element.size * count, element.alignment, "array")
        if text.startswith("struct ") or text.startswith("union "):
            name = text.split(maxsplit=1)[1]
            record = self.records.get(name)
            if record is None:
                return None
            size = record.get("size")
            alignment = record.get("alignment")
            if isinstance(size, int) and isinstance(alignment, int):
                return TypeInfo(size, alignment, "record")
            return None
        if text.startswith("enum "):
            return TypeInfo(4, 2, "enum", True)
        if text in self.records:
            record = self.records[text]
            size = record.get("size")
            alignment = record.get("alignment")
            if isinstance(size, int) and isinstance(alignment, int):
                return TypeInfo(size, alignment, "record")
        if text in self.enums:
            return TypeInfo(4, 2, "enum", True)
        typedef = self.typedefs.get(text)
        if typedef is not None:
            target = typedef.get("canonical_type") or typedef.get("type")
            if isinstance(target, str) and target != text:
                resolved = self.resolve(target)
                if resolved is not None and typedef.get("kind") == "callback":
                    return TypeInfo(4, 2, "callback")
                return resolved
        return None


def _declarator(type_text: str, name: str) -> str:
    try:
        return render_declarator(type_text, name)
    except DeclaratorSyntaxError as error:
        raise ImportFailure(str(error)) from error


def _typedef_declarator(item: Mapping[str, Any]) -> str:
    type_text = str(item["type"])
    rendered = _declarator(type_text, str(item["name"]))
    if (
        item.get("kind") == "callback"
        and item.get("calling_convention") == "pascal"
    ):
        rendered = rendered.replace(
            f"(*{item['name']})", f"(MAC68K_PASCAL *{item['name']})", 1
        )
    return rendered


def _field_declaration(field: Mapping[str, Any]) -> str:
    rendered = _declarator(str(field["type"]), str(field["name"]))
    bit_width = field.get("bit_width")
    if isinstance(bit_width, int):
        rendered += f" : {bit_width}"
    return rendered + ";"


def _record_tag(record: Mapping[str, Any]) -> str:
    tag = record.get("tag", "struct")
    return tag if tag in {"struct", "union"} else "struct"


def _render_master_header(
    document: Mapping[str, Any], resolver: TypeResolver, bridged_names: set[str]
) -> tuple[str, list[dict[str, str]]]:
    declarations = document["declarations"]
    unsupported: list[dict[str, str]] = []
    lines = [
        "//===-- MacToolbox.h - Generated classic Macintosh SDK -------------===//",
        "//",
        "// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.",
        "// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception",
        "//",
        "// Generated from a normalized whole-SDK import. Historical prose,",
        "// formatting, guards, ordering, and helper implementations are absent.",
        "//===----------------------------------------------------------------------===//",
        "",
        "#ifndef LLVM_MAC68K_GENERATED_MACTOOLBOX_H",
        "#define LLVM_MAC68K_GENERATED_MACTOOLBOX_H",
        "",
        "#include <stddef.h>",
        "#include <stdint.h>",
        "",
        "#if !defined(__m68k__)",
        '#error "MacToolbox.h requires an M68k target"',
        "#endif",
        "",
        "#ifndef MAC68K_PASCAL",
        "#define MAC68K_PASCAL __attribute__((m68k_rtd))",
        "#endif",
        "#ifndef pascal",
        "#define pascal MAC68K_PASCAL",
        "#endif",
        "",
    ]

    for record in sorted(
        declarations["records"],
        key=lambda item: (_record_tag(item), str(item.get("name", ""))),
    ):
        name = record["name"]
        if _IDENTIFIER.fullmatch(name):
            lines.append(f"{_record_tag(record)} {name};")
    lines.append("")

    constant_values: dict[str, int | None] = {}
    for enum in sorted(
        declarations["enums"], key=lambda item: str(item.get("name", ""))
    ):
        values = enum.get("constants")
        if not isinstance(values, list) or not values:
            continue
        rendered = []
        for constant in values:
            name = constant.get("name")
            value = constant.get("value")
            if not isinstance(name, str) or not _IDENTIFIER.fullmatch(name):
                continue
            normalized_value = value if isinstance(value, int) else None
            if name in constant_values:
                if constant_values[name] != normalized_value:
                    unsupported.append(
                        {
                            "category": "constant",
                            "name": name,
                            "reason": "conflicting enum values across headers",
                        }
                    )
                continue
            constant_values[name] = normalized_value
            rendered.append(
                f"  {name}" + (f" = {value}" if isinstance(value, int) else "")
            )
        if not rendered:
            continue
        named = not enum.get("anonymous") and _IDENTIFIER.fullmatch(enum["name"])
        lines.append(f"enum {enum['name']} {{" if named else "enum {")
        lines.append(",\n".join(rendered))
        lines += ["};", ""]

    plan = plan_declarations(
        declarations["typedefs"], declarations["records"]
    )
    if plan.unresolved:
        details = []
        for unresolved in plan.unresolved:
            reasons: list[str] = []
            if unresolved.error is not None:
                reasons.append(unresolved.error)
            if unresolved.dependencies:
                reasons.append(
                    "waiting for "
                    + ", ".join(
                        value.label for value in unresolved.dependencies
                    )
                )
            details.append(
                f"{unresolved.key.label}: "
                + ("; ".join(reasons) or "cyclic dependencies")
            )
        raise ImportFailure(
            "cannot order generated C declarations: " + "; ".join(details)
        )
    assertable_records: list[Mapping[str, Any]] = []
    for planned in plan.ordered:
        if planned.key.category == "typedef":
            typedef = planned.declaration
            name = typedef["name"]
            type_text = typedef.get("type")
            if not isinstance(type_text, str) or not type_text:
                unsupported.append(
                    {
                        "category": "typedef",
                        "name": name,
                        "reason": "missing type spelling",
                    }
                )
                continue
            try:
                lines.append("typedef " + _typedef_declarator(typedef) + ";")
            except ImportFailure as error:
                unsupported.append(
                    {"category": "typedef", "name": name, "reason": str(error)}
                )
            continue

        record = planned.declaration
        name = record["name"]
        fields = record.get("fields")
        if not isinstance(fields, list):
            unsupported.append(
                {"category": "record", "name": name, "reason": "missing field list"}
            )
            continue
        lines.append(f"{_record_tag(record)} {name} {{")
        valid = True
        rendered_fields: list[str] = []
        for field in fields:
            try:
                rendered_fields.append("  " + _field_declaration(field))
            except (ImportFailure, KeyError) as error:
                unsupported.append(
                    {
                        "category": "record",
                        "name": name,
                        "reason": f"field could not be rendered: {error}",
                    }
                )
                valid = False
                break
        if valid:
            lines.extend(rendered_fields)
            assertable_records.append(record)
        else:
            lines.append("  unsigned char __mac68k_unrendered_record[1];")
        lines += ["};", ""]

    lines.append("")

    if assertable_records:
        lines += [
            "#if defined(__cplusplus)",
            "#define MAC68K_SDK_STATIC_ASSERT static_assert",
            "#define MAC68K_SDK_ALIGNOF(type) alignof(type)",
            "#else",
            "#define MAC68K_SDK_STATIC_ASSERT _Static_assert",
            "#define MAC68K_SDK_ALIGNOF(type) _Alignof(type)",
            "#endif",
            "",
        ]
        for record in assertable_records:
            name = str(record["name"])
            tagged = f"{_record_tag(record)} {name}"
            size = record.get("size")
            alignment = record.get("alignment")
            if isinstance(size, int):
                lines.append(
                    f'MAC68K_SDK_STATIC_ASSERT(sizeof({tagged}) == {size}, '
                    f'"{name} size");'
                )
            if isinstance(alignment, int):
                lines.append(
                    f'MAC68K_SDK_STATIC_ASSERT(MAC68K_SDK_ALIGNOF({tagged}) == '
                    f'{alignment}, "{name} alignment");'
                )
            for field in record.get("fields", ()):
                offset = field.get("offset")
                if isinstance(offset, int) and not isinstance(field.get("bit_width"), int):
                    field_name = str(field["name"])
                    lines.append(
                        f'MAC68K_SDK_STATIC_ASSERT(offsetof({tagged}, {field_name}) == '
                        f'{offset}, "{name}.{field_name} offset");'
                    )
        lines += [
            "",
            "#undef MAC68K_SDK_ALIGNOF",
            "#undef MAC68K_SDK_STATIC_ASSERT",
            "",
        ]

    lines += [
        "#if defined(__cplusplus)",
        'extern "C" {',
        "#endif",
        "",
    ]
    for routine in declarations["routines"]:
        name = routine["name"]
        return_type = routine.get("return_type")
        parameters = routine.get("parameters")
        if not isinstance(return_type, str) or not isinstance(parameters, list):
            unsupported.append(
                {"category": "routine", "name": name, "reason": "incomplete signature"}
            )
            continue
        try:
            rendered_parameters = ", ".join(
                _declarator(str(parameter["type"]), str(parameter["name"]))
                for parameter in parameters
            ) or "void"
        except (ImportFailure, KeyError) as error:
            unsupported.append(
                {"category": "routine", "name": name, "reason": str(error)}
            )
            continue
        # Automatically generated trap bridges expose the ordinary LLVM M68k
        # C ABI. Only declaration-only historical Pascal entry points retain
        # the Pascal attribute at the call site.
        calling = (
            " MAC68K_PASCAL"
            if name not in bridged_names
            and routine.get("calling_convention") == "pascal"
            else ""
        )
        lines.append(
            f"extern {return_type}{calling} {name}({rendered_parameters});"
        )
    lines += [
        "",
        "#if defined(__cplusplus)",
        "}",
        "#endif",
        "",
        "#endif // LLVM_MAC68K_GENERATED_MACTOOLBOX_H",
        "",
    ]
    return "\n".join(lines), unsupported


def _c_arg_offset(index: int, info: TypeInfo) -> int:
    # The current LLVM M68k C ABI uses a four-byte stack slot for each scalar
    # argument no wider than 32 bits. Larger or aggregate values are rejected
    # before this helper is called.
    del info
    return 8 + index * 4


def _stack_push(index: int, info: TypeInfo) -> list[str]:
    offset = _c_arg_offset(index, info)
    if info.size == 1:
        lines = ["        moveq   #0,%d0", f"        move.b  {offset + 3}(%a6),%d0"]
        if info.signed:
            lines += ["        ext.w   %d0", "        ext.l   %d0"]
        lines.append("        move.w  %d0,-(%sp)")
        return lines
    if info.size == 2:
        return [f"        move.w  {offset + 2}(%a6),-(%sp)"]
    return [f"        move.l  {offset}(%a6),-(%sp)"]


def _extend_integer_result(register: str, info: TypeInfo) -> list[str]:
    if info.pointer_like or info.size == 4:
        return []
    if info.size == 1:
        if info.signed:
            return [f"        ext.w   %{register}", f"        ext.l   %{register}"]
        return [f"        and.l   #0xFF,%{register}"]
    if info.signed:
        return [f"        ext.l   %{register}"]
    return [f"        and.l   #0xFFFF,%{register}"]


def _collect_stack_result(info: TypeInfo) -> list[str]:
    if info.pointer_like:
        return ["        move.l  (%sp)+,%a0"]
    if info.size == 1:
        lines = ["        moveq   #0,%d0", "        move.b  (%sp),%d0", "        addq.l  #2,%sp"]
        if info.signed:
            lines += ["        ext.w   %d0", "        ext.l   %d0"]
        return lines
    if info.size == 2:
        lines = ["        move.w  (%sp)+,%d0"]
        lines += _extend_integer_result("d0", info)
        return lines
    return ["        move.l  (%sp)+,%d0"]


def _bridge_routine(
    routine: Mapping[str, Any], resolver: TypeResolver
) -> tuple[list[str] | None, str]:
    name = str(routine["name"])
    abi = routine.get("abi")
    if not isinstance(abi, dict):
        return None, "missing ABI record"
    kind = abi.get("kind")
    if kind in {"external", "register-external"}:
        return None, "declaration only; no inline implementation was present"
    if routine.get("variadic"):
        return None, "variadic bridge generation is not supported"
    parameters = routine.get("parameters")
    return_type = routine.get("return_type")
    if not isinstance(parameters, list) or not isinstance(return_type, str):
        return None, "incomplete signature"
    parameter_infos: list[TypeInfo] = []
    for parameter in parameters:
        info = resolver.resolve(str(parameter.get("type", "")))
        if info is None:
            return None, f"unknown parameter layout for {parameter.get('name')}"
        if not info.bridge_scalar or info.size not in {1, 2, 4}:
            return None, f"unsupported by-value parameter {parameter.get('name')}"
        parameter_infos.append(info)
    result = resolver.resolve(return_type)
    if result is None:
        return None, "unknown return layout"
    if result.kind != "void" and (
        not result.bridge_scalar or result.size not in {1, 2, 4}
    ):
        return None, "unsupported return layout"
    inline_words = abi.get("inline_words")
    if not isinstance(inline_words, list) or not inline_words:
        return None, "no inline instruction sequence"
    if not all(isinstance(word, str) and re.fullmatch(r"0x[0-9A-Fa-f]{4}", word) for word in inline_words):
        return None, "invalid inline instruction sequence"

    lines = [
        f'        .section .text.mac68k.toolbox.{name},"ax",@progbits',
        "        .p2align 1",
        f"        .globl  {name}",
        f"        .type   {name},@function",
        f"{name}:",
        "        link.w  %a6,#0",
        "        movem.l %d2-%d7/%a2-%a5,-(%sp)",
    ]
    if kind in {"stack-trap", "inline-sequence"}:
        if routine.get("calling_convention") != "pascal":
            return None, f"{kind} is not Pascal stack based"
        if result.kind != "void":
            slot = 2 if result.size <= 2 else 4
            lines.append(f"        suba.l  #{slot},%sp")
        for index, info in enumerate(parameter_infos):
            lines.extend(_stack_push(index, info))
        lines.extend(f"        .short   {word}" for word in inline_words)
        if result.kind != "void":
            lines.extend(_collect_stack_result(result))
    elif kind in {"register-trap", "register-inline"}:
        for index, (parameter, info) in enumerate(zip(parameters, parameter_infos)):
            register = parameter.get("register")
            if not isinstance(register, str) or not re.fullmatch(r"[da][0-7]", register):
                return None, f"missing register for {parameter.get('name')}"
            if register == "a7":
                return None, f"stack-pointer register parameter for {parameter.get('name')}"
            if register.startswith("a") and info.size != 4:
                return None, (
                    f"non-long parameter {parameter.get('name')} uses address register "
                    f"{register}"
                )
            offset = _c_arg_offset(index, info)
            if info.size == 1:
                lines += [
                    f"        moveq   #0,%{register}",
                    f"        move.b  {offset + 3}(%a6),%{register}",
                ]
                if info.signed:
                    lines += [f"        ext.w   %{register}", f"        ext.l   %{register}"]
            elif info.size == 2:
                lines.append(f"        move.w  {offset + 2}(%a6),%{register}")
                lines += _extend_integer_result(register, info)
            else:
                lines.append(f"        move.l  {offset}(%a6),%{register}")
        lines.extend(f"        .short   {word}" for word in inline_words)
        if result.kind != "void":
            register = abi.get("return_register")
            if not isinstance(register, str) or not re.fullmatch(r"[da][0-7]", register):
                return None, "missing return register"
            if register == "a7":
                return None, "stack-pointer return register is unsupported"
            destination = "a0" if result.pointer_like else "d0"
            if register != destination:
                lines.append(f"        move.l  %{register},%{destination}")
            if not result.pointer_like:
                lines += _extend_integer_result(destination, result)
    else:
        return None, f"ABI kind {kind!r} is not automatically bridgeable"
    lines += [
        "        movem.l (%sp)+,%d2-%d7/%a2-%a5",
        "        unlk    %a6",
        "        rts",
        f"        .size   {name},.-{name}",
        "",
    ]
    return lines, "generated"


def _render_stubs(
    document: Mapping[str, Any], resolver: TypeResolver
) -> tuple[str, list[dict[str, str]], Counter[str], set[str]]:
    lines = [
        "/* Generated classic Macintosh Toolbox bridges. */",
        "/* One section per public routine permits --gc-sections. */",
        "",
    ]
    unsupported: list[dict[str, str]] = []
    statuses: Counter[str] = Counter()
    generated_names: set[str] = set()
    for routine in document["declarations"]["routines"]:
        generated, reason = _bridge_routine(routine, resolver)
        if generated is None:
            status = (
                "declaration-only"
                if "declaration only" in reason
                else "unsupported"
            )
            statuses[status] += 1
            unsupported.append(
                {"category": "routine", "name": routine["name"], "reason": reason}
            )
            continue
        statuses["generated"] += 1
        generated_names.add(str(routine["name"]))
        lines.extend(generated)
    return (
        "\n".join(lines).rstrip() + "\n",
        unsupported,
        statuses,
        generated_names,
    )


def _render_api_reference(document: Mapping[str, Any]) -> str:
    lines = [
        "# Complete classic Macintosh API reference",
        "",
        f"Generated from `{document['source']['aggregate_sha256']}` under profile "
        f"`{document['profile'].get('id', 'unknown')}`.",
        "",
        "## Routines",
        "",
        "| Routine | Calling convention | ABI kind | Source |",
        "|---|---|---|---|",
    ]
    for routine in document["declarations"]["routines"]:
        parameters = ", ".join(
            f"{item.get('type', '?')} {item.get('name', '?')}"
            for item in routine.get("parameters", ())
        )
        signature = f"{routine.get('return_type', '?')} {routine['name']}({parameters or 'void'})"
        source = routine.get("source", {}).get("file", "unknown")
        lines.append(
            f"| `{signature}` | `{routine.get('calling_convention', 'c')}` | "
            f"`{routine.get('abi', {}).get('kind', 'unknown')}` | `{source}` |"
        )
    return "\n".join(lines).rstrip() + "\n"


def _render_unsupported(items: Sequence[Mapping[str, str]]) -> str:
    lines = [
        "# SDK declarations requiring manual work",
        "",
        "Nothing is silently omitted. These declarations were retained in the",
        "semantic ABI database but could not yet be emitted or bridged without",
        "additional ABI rules.",
        "",
        "| Category | Name | Reason |",
        "|---|---|---|",
    ]
    for item in sorted(items, key=lambda value: (value["category"], value["name"], value["reason"])):
        lines.append(
            f"| `{item['category']}` | `{item['name']}` | {item['reason']} |"
        )
    return "\n".join(lines).rstrip() + "\n"


def generate_sdk(document: Mapping[str, Any]) -> GeneratedSDK:
    validate_sdk_document(document)
    resolver = TypeResolver(document)
    stubs, bridge_unsupported, statuses, bridged_names = _render_stubs(
        document, resolver
    )
    master, header_unsupported = _render_master_header(
        document, resolver, bridged_names
    )
    unsupported = [*header_unsupported, *bridge_unsupported]
    files: dict[pathlib.Path, str] = {
        pathlib.Path("include/MacToolbox.h"): master,
        pathlib.Path("runtime/toolbox_stubs.s"): stubs,
        pathlib.Path("API_REFERENCE.md"): _render_api_reference(document),
        pathlib.Path("UNSUPPORTED.md"): _render_unsupported(unsupported),
    }
    for header in document["headers"]:
        relative = pathlib.Path(header["path"])
        if relative.name == "MacToolbox.h":
            continue
        guard = "LLVM_MAC68K_FORWARD_" + hashlib.sha256(
            relative.as_posix().encode("utf-8")
        ).hexdigest()[:16].upper()
        files[pathlib.Path("include") / relative] = (
            f"#ifndef {guard}\n#define {guard}\n"
            '#include "MacToolbox.h"\n'
            f"#endif // {guard}\n"
        )
    manifest: dict[str, Any] = {
        "format": GENERATION_FORMAT,
        "version": GENERATION_VERSION,
        "source_aggregate_sha256": document["source"]["aggregate_sha256"],
        "profile": document["profile"],
        "outputs": [path.as_posix() for path in sorted(files)],
        "headers": len(document["headers"]),
        "declarations": {
            category: len(document["declarations"][category])
            for category in DECLARATION_CATEGORIES
        },
        "bridges": dict(sorted(statuses.items())),
        "unsupported": len(unsupported),
    }
    files[pathlib.Path("generation.json")] = stable_json(manifest)
    return GeneratedSDK(files, manifest)


def write_generated_sdk(generated: GeneratedSDK, output: pathlib.Path) -> None:
    output.mkdir(parents=True, exist_ok=True)
    for relative, text in generated.files.items():
        path = output / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8", newline="\n")


def generate_from_path(input_path: pathlib.Path, output: pathlib.Path) -> GeneratedSDK:
    document = load_sdk_document(input_path)
    generated = generate_sdk(document)
    write_generated_sdk(generated, output)
    return generated
