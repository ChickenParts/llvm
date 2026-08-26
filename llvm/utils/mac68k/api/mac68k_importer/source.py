#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Preprocessor and source-metadata handling for Universal Interfaces imports."""

from __future__ import annotations

import pathlib
import re
from dataclasses import dataclass
from typing import Any, Iterable

from .common import (
    Diagnostic,
    ImportFailure,
    ImportProfile,
    normalize_register,
    normalize_word,
    sha256_file,
)

LINE_MARKER = re.compile(r'^#\s+(\d+)\s+"([^"]+)"(?:\s+.*)?$')
PRAGMA_PARAMETER = re.compile(
    r"^\s*#\s*pragma\s+parameter\s+"
    r"(?:(?P<result>__[dDaA][0-7])\s+)?"
    r"(?P<name>[A-Za-z_][A-Za-z0-9_]*)\s*"
    r"(?:\((?P<args>[^)]*)\))?\s*$"
)


@dataclass(frozen=True)
class RegisterConvention:
    name: str
    return_register: str | None
    parameter_registers: tuple[str, ...]
    source: str | None
    line: int | None

    def as_json(self) -> dict[str, Any]:
        result: dict[str, Any] = {
            "parameter_registers": list(self.parameter_registers),
        }
        if self.return_register is not None:
            result["return_register"] = self.return_register
        if self.source is not None:
            result["source"] = self.source
        if self.line is not None:
            result["line"] = self.line
        return result


def predefine_arguments(profile: ImportProfile, overrides: Iterable[str]) -> list[str]:
    definitions: dict[str, str] = {}
    for key, value in profile.predefines.items():
        if isinstance(value, bool):
            definitions[key] = "1" if value else "0"
        else:
            definitions[key] = str(value)
    for item in overrides:
        key, separator, value = item.partition("=")
        if not key or not key.replace("_", "a").isalnum() or key[0].isdigit():
            raise ImportFailure(f"invalid --define value {item!r}")
        definitions[key] = value if separator else "1"
    return [f"-D{key}={value}" for key, value in sorted(definitions.items())]


def compatibility_prelude() -> str:
    """Return declarations-only macro shims used while parsing historical SDKs."""
    return r"""#ifndef LLVM_MAC68K_IMPORT_PRELUDE
#define LLVM_MAC68K_IMPORT_PRELUDE 1

/*
 * Universal Interfaces 2.x ConditionalMacros.h emits MPW/compiler-specific
 * inline syntax such as "= {0xAxxx}" that Clang cannot parse.  Mask that
 * implementation and recreate its profile switches and inline declarations as
 * semantic annotations.  Command-line/profile definitions win through the
 * #ifndef guards below.
 */
#ifndef __CONDITIONALMACROS__
#define __CONDITIONALMACROS__ 1
#endif
#ifndef UNIVERSAL_INTERFACES_VERSION
#define UNIVERSAL_INTERFACES_VERSION 0x0214
#endif

#ifndef GENERATINGPOWERPC
#define GENERATINGPOWERPC 0
#endif
#ifndef GENERATING68K
#define GENERATING68K 1
#endif
#ifndef GENERATING68881
#define GENERATING68881 0
#endif
#ifndef GENERATINGCFM
#define GENERATINGCFM 0
#endif
#ifndef CFMSYSTEMCALLS
#define CFMSYSTEMCALLS GENERATINGCFM
#endif
#ifndef SystemSevenFiveOrLater
#define SystemSevenFiveOrLater 0
#endif
#ifndef SystemSevenOrLater
#define SystemSevenOrLater 0
#endif
#ifndef SystemSixOrLater
#define SystemSixOrLater 1
#endif
#ifndef OLDROUTINENAMES
#define OLDROUTINENAMES 0
#endif
#ifndef OLDROUTINELOCATIONS
#define OLDROUTINELOCATIONS 1
#endif
#ifndef CGLUESUPPORTED
#define CGLUESUPPORTED 1
#endif
#ifndef USES68KINLINES
#define USES68KINLINES GENERATING68K
#endif
#ifndef USESCODEFRAGMENTS
#define USESCODEFRAGMENTS GENERATINGCFM
#endif
#ifndef USESROUTINEDESCRIPTORS
#define USESROUTINEDESCRIPTORS GENERATINGCFM
#endif

#ifndef pascal
#define pascal __attribute__((annotate("mac68k.callconv:pascal")))
#endif
#ifndef PASCAL
#define PASCAL pascal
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
#ifndef CALLBACK_API_STDCALL
#define CALLBACK_API_STDCALL(result, name) result (*name)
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

#ifndef ONEWORDINLINE
#define ONEWORDINLINE(a) __attribute__((annotate("mac68k.inline:" #a)))
#endif
#ifndef TWOWORDINLINE
#define TWOWORDINLINE(a, b) __attribute__((annotate("mac68k.inline:" #a "," #b)))
#endif
#ifndef THREEWORDINLINE
#define THREEWORDINLINE(a, b, c) __attribute__((annotate("mac68k.inline:" #a "," #b "," #c)))
#endif
#ifndef FOURWORDINLINE
#define FOURWORDINLINE(a, b, c, d) __attribute__((annotate("mac68k.inline:" #a "," #b "," #c "," #d)))
#endif
#ifndef FIVEWORDINLINE
#define FIVEWORDINLINE(a, b, c, d, e) __attribute__((annotate("mac68k.inline:" #a "," #b "," #c "," #d "," #e)))
#endif
#ifndef SIXWORDINLINE
#define SIXWORDINLINE(a, b, c, d, e, f) __attribute__((annotate("mac68k.inline:" #a "," #b "," #c "," #d "," #e "," #f)))
#endif
#ifndef SEVENWORDINLINE
#define SEVENWORDINLINE(a, b, c, d, e, f, g) __attribute__((annotate("mac68k.inline:" #a "," #b "," #c "," #d "," #e "," #f "," #g)))
#endif
#ifndef EIGHTWORDINLINE
#define EIGHTWORDINLINE(a, b, c, d, e, f, g, h) __attribute__((annotate("mac68k.inline:" #a "," #b "," #c "," #d "," #e "," #f "," #g "," #h)))
#endif
#ifndef NINEWORDINLINE
#define NINEWORDINLINE(a, b, c, d, e, f, g, h, i) __attribute__((annotate("mac68k.inline:" #a "," #b "," #c "," #d "," #e "," #f "," #g "," #h "," #i)))
#endif
#ifndef TENWORDINLINE
#define TENWORDINLINE(a, b, c, d, e, f, g, h, i, j) __attribute__((annotate("mac68k.inline:" #a "," #b "," #c "," #d "," #e "," #f "," #g "," #h "," #i "," #j)))
#endif
#ifndef ELEVENWORDINLINE
#define ELEVENWORDINLINE(a, b, c, d, e, f, g, h, i, j, k) __attribute__((annotate("mac68k.inline:" #a "," #b "," #c "," #d "," #e "," #f "," #g "," #h "," #i "," #j "," #k)))
#endif
#ifndef TWELVEWORDINLINE
#define TWELVEWORDINLINE(a, b, c, d, e, f, g, h, i, j, k, l) __attribute__((annotate("mac68k.inline:" #a "," #b "," #c "," #d "," #e "," #f "," #g "," #h "," #i "," #j "," #k "," #l)))
#endif

#ifndef PRAGMA_ALIGN_SUPPORTED
#define PRAGMA_ALIGN_SUPPORTED 0
#endif
#ifndef PRAGMA_IMPORT_SUPPORTED
#define PRAGMA_IMPORT_SUPPORTED 0
#endif
#ifndef PRAGMA_STRUCT_ALIGN
#define PRAGMA_STRUCT_ALIGN 0
#endif
#ifndef PRAGMA_ONCE
#define PRAGMA_ONCE 0
#endif
#ifndef TYPE_LONGLONG
#define TYPE_LONGLONG 1
#endif
#ifndef TYPE_EXTENDED
#define TYPE_EXTENDED 0
#endif
#ifndef FUNCTION_PASCAL
#define FUNCTION_PASCAL 1
#endif
#ifndef ACCESSOR_CALLS_ARE_FUNCTIONS
#define ACCESSOR_CALLS_ARE_FUNCTIONS 0
#endif
#ifndef OPAQUE_TOOLBOX_STRUCTS
#define OPAQUE_TOOLBOX_STRUCTS 0
#endif

#endif
"""


def parse_register_pragmas(
    preprocessed: str,
) -> tuple[dict[str, RegisterConvention], list[Diagnostic]]:
    conventions: dict[str, RegisterConvention] = {}
    diagnostics: list[Diagnostic] = []
    current_file: str | None = None
    current_source_line = 0
    for physical_line, text in enumerate(preprocessed.splitlines(), 1):
        marker = LINE_MARKER.match(text)
        if marker:
            current_source_line = int(marker.group(1)) - 1
            current_file = marker.group(2)
            continue
        current_source_line += 1
        match = PRAGMA_PARAMETER.match(text)
        if match is None:
            continue
        name = match.group("name")
        result = match.group("result")
        args = match.group("args") or ""
        try:
            return_register = normalize_register(result) if result else None
            parameter_registers = tuple(
                normalize_register(item.strip())
                for item in args.split(",")
                if item.strip()
            )
        except ImportFailure as error:
            diagnostics.append(
                Diagnostic(
                    "error",
                    "invalid-register-pragma",
                    str(error),
                    current_file,
                    current_source_line or physical_line,
                )
            )
            continue
        convention = RegisterConvention(
            name,
            return_register,
            parameter_registers,
            current_file,
            current_source_line or physical_line,
        )
        previous = conventions.get(name)
        if previous is not None and previous != convention:
            diagnostics.append(
                Diagnostic(
                    "error",
                    "conflicting-register-pragma",
                    f"conflicting #pragma parameter declarations for {name}",
                    current_file,
                    current_source_line or physical_line,
                )
            )
            continue
        conventions[name] = convention
    return conventions, diagnostics


def imported_source_files(preprocessed: str, sdk_root: pathlib.Path) -> list[dict[str, str]]:
    sdk = sdk_root.resolve()
    paths: set[pathlib.Path] = set()
    for line in preprocessed.splitlines():
        match = LINE_MARKER.match(line)
        if match is None:
            continue
        raw = match.group(2)
        if raw.startswith("<"):
            continue
        path = pathlib.Path(raw)
        try:
            resolved = path.resolve()
            resolved.relative_to(sdk)
        except (OSError, ValueError):
            continue
        if resolved.is_file():
            paths.add(resolved)
    return [
        {
            "path": path.relative_to(sdk).as_posix(),
            "sha256": sha256_file(path),
        }
        for path in sorted(paths)
    ]


def parse_inline_annotation(value: str) -> list[str] | None:
    prefix = "mac68k.inline:"
    if not value.startswith(prefix):
        return None
    words = [normalize_word(item) for item in value[len(prefix) :].split(",")]
    if not words:
        raise ImportFailure("empty inline-word annotation")
    return words


def infer_dispatch(inline_words: list[str]) -> dict[str, Any]:
    trap_words = [word for word in inline_words if (int(word, 16) & 0xF000) == 0xA000]
    result: dict[str, Any] = {
        "inline_words": inline_words,
        "trap_words": trap_words,
    }
    # MOVE.W #selector,-(SP); A-trap is the canonical Package/dispatcher shape.
    if (
        len(inline_words) >= 3
        and inline_words[0] == "0x3F3C"
        and trap_words
    ):
        result["selector"] = inline_words[1]
        result["selector_transport"] = "stack-word"
    return result
