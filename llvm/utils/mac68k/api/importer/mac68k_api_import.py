#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Import classic Macintosh C headers into normalized semantic API records.

The importer deliberately does not copy comments, formatting, include topology,
header guards, or declaration order. It asks Clang for semantic declarations,
uses the active preprocessor profile for inline glue, and emits stable JSON that
can later be reviewed and merged into the checked-in Mac68k API catalog.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
from collections.abc import Iterable, Mapping, Sequence
from dataclasses import dataclass
from typing import Any

FORMAT = "llvm-mac68k-api-import"
SCHEMA_VERSION = 1
C_IDENTIFIER = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
REGISTER = re.compile(r"^(?:__)?([dDaA][0-7])$")
PRAGMA_PARAMETER = re.compile(
    r"^\s*#\s*pragma\s+parameter\s+"
    r"(?:(?P<result>__[dDaA][0-7])\s+)?"
    r"(?P<name>[A-Za-z_][A-Za-z0-9_]*)"
    r"(?:\s*\((?P<parameters>[^)]*)\))?\s*$",
    re.MULTILINE,
)
HEX_WORD = re.compile(r"0[xX]([0-9A-Fa-f]{1,4})")
LAYOUT_START = re.compile(r"^\s*0\s+\|\s+(struct|union)\s+(.+?)\s*$")
LAYOUT_FIELD = re.compile(
    r"^\s*(?P<offset>\d+)\s+\|(?P<indent>\s+)"
    r"(?P<type>.+?)\s+(?P<name>[A-Za-z_][A-Za-z0-9_]*)\s*$"
)
LAYOUT_SUMMARY = re.compile(
    r"^\s*\|\s*\[sizeof=(?P<size>\d+),"
    r"(?:\s*dsize=\d+,)?\s*align=(?P<align>\d+)"
)


class ImportFailure(RuntimeError):
    """A source header or normalized import record is invalid."""


@dataclass(frozen=True)
class Profile:
    name: str
    description: str
    defines: Mapping[str, str]


COMMON_DEFINES: dict[str, str] = {
    "TARGET_CPU_68K": "1",
    "TARGET_CPU_PPC": "0",
    "TARGET_OS_MAC": "1",
    "TARGET_OS_WIN32": "0",
    "TARGET_API_MAC_CARBON": "0",
    "TARGET_RT_MAC_CFM": "0",
    "TARGET_RT_MAC_MACHO": "0",
    "GENERATINGCFM": "0",
    "OPAQUE_TOOLBOX_STRUCTS": "0",
    "ACCESSOR_CALLS_ARE_FUNCTIONS": "0",
    "OLDROUTINENAMES": "0",
    "PRAGMA_PARAMETER": "1",
    "PRAGMA_ALIGN_SUPPORTED": "0",
    "PRAGMA_IMPORT_SUPPORTED": "0",
    "PRAGMA_STRUCT_ALIGN": "0",
    "TYPE_BOOL": "0",
    "TYPE_LONGLONG": "1",
}

PROFILES: dict[str, Profile] = {
    "system6-m68000": Profile(
        "system6-m68000",
        "System 6, non-CFM, transparent Toolbox records, 68000 ABI.",
        {**COMMON_DEFINES, "MAC_OS_X_VERSION_MAX_ALLOWED": "0"},
    ),
    "system7-m68000": Profile(
        "system7-m68000",
        "System 7, non-CFM, transparent Toolbox records, 68000 ABI.",
        {**COMMON_DEFINES, "MAC_OS_X_VERSION_MAX_ALLOWED": "0"},
    ),
    "system7-m68020": Profile(
        "system7-m68020",
        "System 7 source surface with the classic 68K ABI and a 68020 CPU.",
        {**COMMON_DEFINES, "MAC_OS_X_VERSION_MAX_ALLOWED": "0"},
    ),
}

PRELUDE = r'''/* Generated temporary parsing prelude. Not an SDK header. */
#ifndef LLVM_MAC68K_API_IMPORT_PRELUDE
#define LLVM_MAC68K_API_IMPORT_PRELUDE 1

#ifndef pascal
#define pascal __attribute__((m68k_rtd))
#endif
#ifndef PASCAL
#define PASCAL __attribute__((m68k_rtd))
#endif
#ifndef EXTERN_API
#define EXTERN_API(result) extern result
#endif
#ifndef EXTERN_API_C
#define EXTERN_API_C(result) extern result
#endif
#ifndef EXTERN_API_STDCALL
#define EXTERN_API_STDCALL(result) extern result
#endif
#ifndef CALLBACK_API
#define CALLBACK_API(result, name) result (*name)
#endif
#ifndef CALLBACK_API_C
#define CALLBACK_API_C(result, name) result (*name)
#endif
#ifndef CALLBACK_API_REGISTER68K
#define CALLBACK_API_REGISTER68K(result, name) result (*name)
#endif
#ifndef STACK_UPP_TYPE
#define STACK_UPP_TYPE(name) name
#endif
#ifndef REGISTER_UPP_TYPE
#define REGISTER_UPP_TYPE(name) name
#endif
#ifndef TVECTOR_UPP_TYPE
#define TVECTOR_UPP_TYPE(name) name
#endif

#define LLVM_MAC68K_IMPORT_INLINE_1(a) \
  __attribute__((annotate("mac68k.inline:" #a)))
#define LLVM_MAC68K_IMPORT_INLINE_2(a,b) \
  __attribute__((annotate("mac68k.inline:" #a "," #b)))
#define LLVM_MAC68K_IMPORT_INLINE_3(a,b,c) \
  __attribute__((annotate("mac68k.inline:" #a "," #b "," #c)))
#define LLVM_MAC68K_IMPORT_INLINE_4(a,b,c,d) \
  __attribute__((annotate("mac68k.inline:" #a "," #b "," #c "," #d)))
#define LLVM_MAC68K_IMPORT_INLINE_5(a,b,c,d,e) \
  __attribute__((annotate("mac68k.inline:" #a "," #b "," #c "," #d "," #e)))
#define LLVM_MAC68K_IMPORT_INLINE_6(a,b,c,d,e,f) \
  __attribute__((annotate("mac68k.inline:" #a "," #b "," #c "," #d "," #e "," #f)))
#define LLVM_MAC68K_IMPORT_INLINE_7(a,b,c,d,e,f,g) \
  __attribute__((annotate("mac68k.inline:" #a "," #b "," #c "," #d "," #e "," #f "," #g)))
#define LLVM_MAC68K_IMPORT_INLINE_8(a,b,c,d,e,f,g,h) \
  __attribute__((annotate("mac68k.inline:" #a "," #b "," #c "," #d "," #e "," #f "," #g "," #h)))

#ifndef ONEWORDINLINE
#define ONEWORDINLINE(a) LLVM_MAC68K_IMPORT_INLINE_1(a)
#endif
#ifndef TWOWORDINLINE
#define TWOWORDINLINE(a,b) LLVM_MAC68K_IMPORT_INLINE_2(a,b)
#endif
#ifndef THREEWORDINLINE
#define THREEWORDINLINE(a,b,c) LLVM_MAC68K_IMPORT_INLINE_3(a,b,c)
#endif
#ifndef FOURWORDINLINE
#define FOURWORDINLINE(a,b,c,d) LLVM_MAC68K_IMPORT_INLINE_4(a,b,c,d)
#endif
#ifndef FIVEWORDINLINE
#define FIVEWORDINLINE(a,b,c,d,e) LLVM_MAC68K_IMPORT_INLINE_5(a,b,c,d,e)
#endif
#ifndef SIXWORDINLINE
#define SIXWORDINLINE(a,b,c,d,e,f) LLVM_MAC68K_IMPORT_INLINE_6(a,b,c,d,e,f)
#endif
#ifndef SEVENWORDINLINE
#define SEVENWORDINLINE(a,b,c,d,e,f,g) LLVM_MAC68K_IMPORT_INLINE_7(a,b,c,d,e,f,g)
#endif
#ifndef EIGHTWORDINLINE
#define EIGHTWORDINLINE(a,b,c,d,e,f,g,h) LLVM_MAC68K_IMPORT_INLINE_8(a,b,c,d,e,f,g,h)
#endif

#endif
'''


def _require(condition: bool, message: str) -> None:
    if not condition:
        raise ImportFailure(message)


def _identifier(value: object, path: str) -> str:
    _require(
        isinstance(value, str) and bool(C_IDENTIFIER.fullmatch(value)),
        f"{path} must be a C identifier",
    )
    return value


def _canonical_path(path: os.PathLike[str] | str) -> str:
    return str(pathlib.Path(path).resolve())


def _sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _normalize_type(value: str) -> str:
    value = re.sub(r"\bpascal\s+", "", value)
    value = re.sub(r"\s*__attribute__\s*\(\(m68k_rtd\)\)", "", value)
    value = re.sub(r"\s+", " ", value).strip()
    value = value.replace("( *", "(*")
    return value


def _node_type(node: Mapping[str, Any]) -> str:
    type_info = node.get("type")
    if not isinstance(type_info, Mapping):
        return ""
    value = type_info.get("desugaredQualType", type_info.get("qualType", ""))
    return _normalize_type(str(value))


def _iter_nodes(node: object) -> Iterable[Mapping[str, Any]]:
    if not isinstance(node, Mapping):
        return
    yield node
    for child in node.get("inner", ()):
        yield from _iter_nodes(child)


def _included_from(node: Mapping[str, Any]) -> str | None:
    candidates: list[object] = [node.get("loc")]
    range_info = node.get("range")
    if isinstance(range_info, Mapping):
        candidates.extend((range_info.get("begin"), range_info.get("end")))
    for candidate in candidates:
        if not isinstance(candidate, Mapping):
            continue
        for location in (
            candidate,
            candidate.get("spellingLoc"),
            candidate.get("expansionLoc"),
        ):
            if not isinstance(location, Mapping):
                continue
            parent = location.get("includedFrom")
            if isinstance(parent, Mapping) and isinstance(parent.get("file"), str):
                return _canonical_path(parent["file"])
    return None


def _location_file(node: Mapping[str, Any]) -> str | None:
    candidates: list[object] = [node.get("loc")]
    range_info = node.get("range")
    if isinstance(range_info, Mapping):
        candidates.extend((range_info.get("begin"), range_info.get("end")))
    for candidate in candidates:
        if not isinstance(candidate, Mapping):
            continue
        for location in (
            candidate,
            candidate.get("spellingLoc"),
            candidate.get("expansionLoc"),
        ):
            if isinstance(location, Mapping) and isinstance(location.get("file"), str):
                return _canonical_path(location["file"])
    return None


def _belongs_to_header(
    node: Mapping[str, Any], header: pathlib.Path, wrapper: pathlib.Path
) -> bool:
    file_name = _location_file(node)
    if file_name == _canonical_path(header):
        return True
    return _included_from(node) == _canonical_path(wrapper)


def _find_value(node: Mapping[str, Any]) -> int | None:
    value = node.get("value")
    if isinstance(value, str):
        try:
            return int(value, 0)
        except ValueError:
            pass
    for child in node.get("inner", ()):
        if isinstance(child, Mapping):
            found = _find_value(child)
            if found is not None:
                return found
    return None


def _function_proto(node: Mapping[str, Any]) -> Mapping[str, Any] | None:
    for candidate in _iter_nodes(node):
        if candidate.get("kind") == "FunctionProtoType":
            return candidate
    return None


def _statement_for_name(preprocessed: str, name: str) -> str:
    match = re.search(rf"\b{re.escape(name)}\s*\(", preprocessed)
    if match is None:
        return ""
    start = max(
        preprocessed.rfind(";", 0, match.start()) + 1,
        preprocessed.rfind("\n", 0, match.start()) + 1,
    )
    end = preprocessed.find(";", match.end())
    if end < 0:
        end = min(len(preprocessed), match.end() + 1024)
    return preprocessed[start : end + 1]


def _parse_inline_words(statement: str) -> list[int]:
    marker = statement.find("mac68k.inline:")
    if marker < 0:
        return []
    annotation_end = statement.find(")))", marker)
    if annotation_end < 0:
        annotation_end = len(statement)
    words = [
        int(value, 16)
        for value in HEX_WORD.findall(statement[marker:annotation_end])
    ]
    _require(
        all(0 <= value <= 0xFFFF for value in words),
        "inline instruction word outside 16-bit range",
    )
    return words


def _parse_register_pragmas(preprocessed: str) -> dict[str, dict[str, Any]]:
    result: dict[str, dict[str, Any]] = {}
    for match in PRAGMA_PARAMETER.finditer(preprocessed):
        name = match.group("name")
        parameters: list[str] = []
        raw_parameters = match.group("parameters") or ""
        values = filter(None, (item.strip() for item in raw_parameters.split(",")))
        for index, value in enumerate(values):
            register = REGISTER.fullmatch(value)
            _require(
                register is not None,
                f"#pragma parameter {name}: invalid register {value!r} at parameter {index}",
            )
            parameters.append(register.group(1).upper())
        raw_result = match.group("result")
        result_register = None
        if raw_result:
            register = REGISTER.fullmatch(raw_result)
            assert register is not None
            result_register = register.group(1).upper()
        pragma: dict[str, Any] = {"parameters": parameters}
        if result_register is not None:
            pragma["result"] = result_register
        _require(name not in result, f"duplicate #pragma parameter for {name}")
        result[name] = pragma
    return result


def parse_record_layouts(text: str) -> dict[tuple[str, str], dict[str, Any]]:
    result: dict[tuple[str, str], dict[str, Any]] = {}
    current_kind: str | None = None
    current_name: str | None = None
    current_fields: dict[str, int] = {}
    for line in text.splitlines():
        start = LAYOUT_START.match(line)
        if start:
            current_kind, current_name = start.group(1), start.group(2)
            current_fields = {}
            continue
        if current_kind is None or current_name is None:
            continue
        field = LAYOUT_FIELD.match(line)
        if field and len(field.group("indent")) == 3:
            current_fields[field.group("name")] = int(field.group("offset"))
            continue
        summary = LAYOUT_SUMMARY.match(line)
        if summary:
            result[(current_kind, current_name)] = {
                "size": int(summary.group("size")),
                "alignment": int(summary.group("align")),
                "field_offsets": current_fields,
            }
            current_kind = current_name = None
            current_fields = {}
    return result


def _extract_declarations(
    ast: Mapping[str, Any],
    *,
    header: pathlib.Path,
    wrapper: pathlib.Path,
    preprocessed: str,
    layouts: Mapping[tuple[str, str], Mapping[str, Any]],
) -> list[dict[str, Any]]:
    pragmas = _parse_register_pragmas(preprocessed)
    declarations: list[dict[str, Any]] = []
    seen: set[tuple[str, str]] = set()

    for node in _iter_nodes(ast):
        kind = node.get("kind")
        if kind not in {
            "TypedefDecl",
            "RecordDecl",
            "EnumConstantDecl",
            "FunctionDecl",
        }:
            continue
        if node.get("isImplicit") or not _belongs_to_header(node, header, wrapper):
            continue
        name = node.get("name")
        if not isinstance(name, str) or not C_IDENTIFIER.fullmatch(name):
            continue

        if kind == "TypedefDecl":
            proto = _function_proto(node)
            if proto is not None:
                inner = [
                    child
                    for child in proto.get("inner", ())
                    if isinstance(child, Mapping)
                ]
                result_type = _node_type(inner[0]) if inner else "void"
                parameters = [{"type": _node_type(child)} for child in inner[1:]]
                item: dict[str, Any] = {
                    "kind": "callback",
                    "name": name,
                    "return_type": result_type,
                    "parameters": parameters,
                    "calling_convention": (
                        "pascal" if proto.get("cc") == "m68k_rtd" else "c"
                    ),
                }
            else:
                item = {
                    "kind": "typedef",
                    "name": name,
                    "type": _node_type(node),
                }
        elif kind == "RecordDecl":
            tag = str(node.get("tagUsed", "struct"))
            fields = [
                {"name": child["name"], "type": _node_type(child)}
                for child in node.get("inner", ())
                if isinstance(child, Mapping)
                and child.get("kind") == "FieldDecl"
                and isinstance(child.get("name"), str)
            ]
            item = {
                "kind": "record",
                "name": name,
                "tag": tag,
                "opaque": not bool(fields),
                "fields": fields,
            }
            layout = layouts.get((tag, name))
            if layout is not None:
                item["size"] = int(layout["size"])
                item["alignment"] = int(layout["alignment"])
                offsets = layout.get("field_offsets", {})
                for field in fields:
                    if field["name"] in offsets:
                        field["offset"] = int(offsets[field["name"]])
        elif kind == "EnumConstantDecl":
            value = _find_value(node)
            if value is None:
                continue
            item = {
                "kind": "constant",
                "name": name,
                "type": _node_type(node),
                "value": value,
            }
        else:
            parameter_nodes = [
                candidate
                for candidate in node.get("inner", ())
                if isinstance(candidate, Mapping)
                and candidate.get("kind") == "ParmVarDecl"
            ]
            parameters = [
                {
                    "name": child.get("name") or f"arg{index}",
                    "type": _node_type(child),
                }
                for index, child in enumerate(parameter_nodes)
            ]
            type_info = node.get("type", {})
            function_type = str(
                type_info.get(
                    "desugaredQualType",
                    type_info.get("qualType", "void ()"),
                )
            )
            return_type = _normalize_type(function_type.split(" (", 1)[0])
            statement = _statement_for_name(preprocessed, name)
            item = {
                "kind": "function",
                "name": name,
                "return_type": return_type,
                "parameters": parameters,
                "calling_convention": (
                    "pascal"
                    if "m68k_rtd" in function_type
                    or re.search(r"\bpascal\b", statement)
                    else "c"
                ),
            }
            words = _parse_inline_words(statement)
            if words:
                dispatch: dict[str, Any] = {
                    "kind": "inline_words",
                    "words": [f"0x{word:04X}" for word in words],
                }
                traps = [word for word in words if word & 0xF000 == 0xA000]
                if traps:
                    dispatch["trap_word"] = f"0x{traps[-1]:04X}"
                item["dispatch"] = dispatch
            if name in pragmas:
                register_abi = pragmas[name]
                _require(
                    len(register_abi["parameters"]) == len(parameters),
                    f"{name}: pragma has {len(register_abi['parameters'])} "
                    f"parameter registers for {len(parameters)} parameters",
                )
                item["register_abi"] = register_abi

        key = (item["kind"], name)
        if key in seen:
            continue
        seen.add(key)
        declarations.append(item)

    declarations.sort(key=lambda item: (item["kind"], item["name"]))
    return declarations


def validate_import(document: Mapping[str, Any]) -> None:
    _require(document.get("format") == FORMAT, f"format must be {FORMAT!r}")
    _require(
        document.get("schema_version") == SCHEMA_VERSION,
        f"schema_version must be {SCHEMA_VERSION}",
    )
    source = document.get("source")
    _require(isinstance(source, Mapping), "source must be an object")
    for field in ("header", "sha256", "profile", "target"):
        _require(
            isinstance(source.get(field), str) and bool(source[field]),
            f"source.{field} must be a nonempty string",
        )
    _require(
        bool(re.fullmatch(r"[0-9a-f]{64}", str(source["sha256"]))),
        "source.sha256 must be lowercase SHA-256",
    )
    declarations = document.get("declarations")
    _require(isinstance(declarations, list), "declarations must be an array")
    keys: set[tuple[str, str]] = set()
    for index, item in enumerate(declarations):
        _require(
            isinstance(item, Mapping),
            f"declarations[{index}] must be an object",
        )
        kind = item.get("kind")
        _require(
            kind in {"typedef", "callback", "record", "constant", "function"},
            f"declarations[{index}].kind is invalid",
        )
        name = _identifier(item.get("name"), f"declarations[{index}].name")
        key = (str(kind), name)
        _require(key not in keys, f"duplicate declaration {kind} {name}")
        keys.add(key)
        if kind == "function":
            parameters = item.get("parameters")
            _require(
                isinstance(parameters, list),
                f"{name}.parameters must be an array",
            )
            register_abi = item.get("register_abi")
            if register_abi is not None:
                _require(
                    isinstance(register_abi, Mapping),
                    f"{name}.register_abi must be an object",
                )
                registers = register_abi.get("parameters")
                _require(
                    isinstance(registers, list)
                    and len(registers) == len(parameters),
                    f"{name}.register_abi parameter count mismatch",
                )
                for register in registers:
                    _require(
                        isinstance(register, str) and REGISTER.fullmatch(register),
                        f"{name} has invalid parameter register {register!r}",
                    )
                if "result" in register_abi:
                    result = register_abi["result"]
                    _require(
                        isinstance(result, str) and REGISTER.fullmatch(result),
                        f"{name} has invalid result register {result!r}",
                    )
        dispatch = item.get("dispatch")
        if dispatch is not None:
            _require(
                isinstance(dispatch, Mapping),
                f"{name}.dispatch must be an object",
            )
            words = dispatch.get("words")
            _require(
                dispatch.get("kind") == "inline_words"
                and isinstance(words, list)
                and bool(words)
                and all(
                    isinstance(word, str)
                    and re.fullmatch(r"0x[0-9A-F]{4}", word)
                    for word in words
                ),
                f"{name}.dispatch is invalid",
            )
    _require(
        declarations
        == sorted(declarations, key=lambda item: (item["kind"], item["name"])),
        "declarations must use normalized kind/name order",
    )


def _profile_defines(profile: Profile, overrides: Sequence[str]) -> dict[str, str]:
    result = dict(profile.defines)
    for value in overrides:
        name, separator, replacement = value.partition("=")
        _identifier(name, "--define name")
        result[name] = replacement if separator else "1"
    return result


def _run(command: Sequence[str], *, description: str) -> str:
    completed = subprocess.run(
        list(command),
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    if completed.returncode != 0:
        rendered = " ".join(command)
        raise ImportFailure(
            f"{description} failed with exit status {completed.returncode}:\n"
            f"command: {rendered}\n{completed.stderr.rstrip()}"
        )
    return completed.stdout


def import_header(
    header: pathlib.Path,
    *,
    clang: str,
    target: str,
    profile: Profile,
    include_dirs: Sequence[pathlib.Path],
    defines: Sequence[str],
    clang_args: Sequence[str],
) -> dict[str, Any]:
    header = header.resolve()
    _require(header.is_file(), f"header does not exist: {header}")
    source_bytes = header.read_bytes()
    active_defines = _profile_defines(profile, defines)

    with tempfile.TemporaryDirectory(prefix="mac68k-api-import-") as directory:
        temporary = pathlib.Path(directory)
        prelude = temporary / "prelude.h"
        wrapper = temporary / "translation-unit.c"
        prelude.write_text(PRELUDE, encoding="utf-8", newline="\n")
        escaped_header = (
            str(header).replace("\\", "\\\\").replace('"', '\\"')
        )
        wrapper.write_text(
            f'#include "{prelude.name}"\n#include "{escaped_header}"\n',
            encoding="utf-8",
            newline="\n",
        )

        common = [
            clang,
            f"--target={target}",
            "-x",
            "c",
            "-std=c11",
            "-Wno-unknown-pragmas",
            "-Wno-macro-redefined",
            "-Wno-ignored-attributes",
            "-fsyntax-only",
        ]
        for name, value in sorted(active_defines.items()):
            common.append(f"-D{name}={value}")
        for include_dir in include_dirs:
            common.extend(("-I", str(include_dir.resolve())))
        common.extend(clang_args)

        ast_text = _run(
            [*common, "-Xclang", "-ast-dump=json", str(wrapper)],
            description="Clang AST import",
        )
        try:
            ast = json.loads(ast_text)
        except json.JSONDecodeError as error:
            raise ImportFailure(
                f"Clang returned malformed AST JSON: {error}"
            ) from error

        layout_text = _run(
            [
                *common,
                "-Xclang",
                "-fdump-record-layouts-complete",
                str(wrapper),
            ],
            description="Clang record-layout import",
        )

        preprocess_common = [
            argument for argument in common if argument != "-fsyntax-only"
        ]
        preprocessed = _run(
            [*preprocess_common, "-E", "-P", str(wrapper)],
            description="Clang preprocessing import",
        )

        declarations = _extract_declarations(
            ast,
            header=header,
            wrapper=wrapper,
            preprocessed=preprocessed,
            layouts=parse_record_layouts(layout_text),
        )

    document = {
        "format": FORMAT,
        "schema_version": SCHEMA_VERSION,
        "source": {
            "header": header.name,
            "sha256": _sha256(source_bytes),
            "profile": profile.name,
            "profile_description": profile.description,
            "target": target,
            "predefines": dict(sorted(active_defines.items())),
        },
        "declarations": declarations,
    }
    validate_import(document)
    return document


def load_document(path: pathlib.Path) -> dict[str, Any]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except OSError as error:
        raise ImportFailure(f"cannot read {path}: {error}") from error
    except json.JSONDecodeError as error:
        raise ImportFailure(
            f"{path}:{error.lineno}:{error.colno}: {error.msg}"
        ) from error
    _require(isinstance(value, dict), f"{path}: root must be an object")
    validate_import(value)
    return value


def render_document(document: Mapping[str, Any]) -> str:
    validate_import(document)
    return json.dumps(document, indent=2, sort_keys=True) + "\n"


def compare_documents(
    old: Mapping[str, Any], new: Mapping[str, Any]
) -> dict[str, Any]:
    validate_import(old)
    validate_import(new)
    old_items = {
        (item["kind"], item["name"]): item for item in old["declarations"]
    }
    new_items = {
        (item["kind"], item["name"]): item for item in new["declarations"]
    }
    old_keys, new_keys = set(old_items), set(new_items)
    changed = [
        {
            "kind": kind,
            "name": name,
            "old": old_items[(kind, name)],
            "new": new_items[(kind, name)],
        }
        for kind, name in sorted(old_keys & new_keys)
        if old_items[(kind, name)] != new_items[(kind, name)]
    ]
    return {
        "format": "llvm-mac68k-api-import-diff",
        "schema_version": 1,
        "added": [new_items[key] for key in sorted(new_keys - old_keys)],
        "removed": [old_items[key] for key in sorted(old_keys - new_keys)],
        "changed": changed,
    }


def _write(path: pathlib.Path | None, text: str) -> None:
    if path is None:
        sys.stdout.write(text)
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8", newline="\n")


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="mac68k-api-import",
        description=(
            "Extract semantic classic Macintosh API facts from user-supplied C "
            "headers without retaining their comments or source representation."
        ),
    )
    commands = parser.add_subparsers(dest="command", required=True)

    import_command = commands.add_parser(
        "import", help="run Clang and import one header"
    )
    import_command.add_argument("header", type=pathlib.Path)
    import_command.add_argument("-o", "--output", type=pathlib.Path)
    import_command.add_argument(
        "--clang", default=os.environ.get("CLANG", "clang")
    )
    import_command.add_argument("--target", default="m68k-unknown-elf")
    import_command.add_argument(
        "--profile",
        choices=sorted(PROFILES),
        default="system7-m68000",
    )
    import_command.add_argument(
        "-I",
        "--include-dir",
        action="append",
        type=pathlib.Path,
        default=[],
    )
    import_command.add_argument("-D", "--define", action="append", default=[])
    import_command.add_argument("--clang-arg", action="append", default=[])

    validate_command = commands.add_parser(
        "validate", help="validate an import JSON file"
    )
    validate_command.add_argument("input", type=pathlib.Path)

    compare_command = commands.add_parser(
        "compare", help="compare two normalized imports"
    )
    compare_command.add_argument("old", type=pathlib.Path)
    compare_command.add_argument("new", type=pathlib.Path)
    compare_command.add_argument("-o", "--output", type=pathlib.Path)
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    parser = _parser()
    args = parser.parse_args(argv)
    try:
        if args.command == "import":
            document = import_header(
                args.header,
                clang=args.clang,
                target=args.target,
                profile=PROFILES[args.profile],
                include_dirs=args.include_dir,
                defines=args.define,
                clang_args=args.clang_arg,
            )
            _write(args.output, render_document(document))
        elif args.command == "validate":
            document = load_document(args.input)
            print(
                f"{args.input}: {len(document['declarations'])} normalized "
                f"declarations, source {document['source']['sha256']}"
            )
        elif args.command == "compare":
            difference = compare_documents(
                load_document(args.old), load_document(args.new)
            )
            _write(
                args.output,
                json.dumps(difference, indent=2, sort_keys=True) + "\n",
            )
    except ImportFailure as error:
        parser.exit(1, f"mac68k-api-import: error: {error}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
