#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Small, deterministic helpers for normalized C abstract declarators."""

from __future__ import annotations

import re
from dataclasses import dataclass

_IDENTIFIER = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
_POINTER_QUALIFIERS = {"const", "volatile", "restrict", "_Atomic"}
_SPECIFIER_CALLS = {
    "_Alignas",
    "_Atomic",
    "__attribute__",
    "__declspec",
    "__typeof__",
    "alignas",
    "decltype",
    "typeof",
}


class DeclaratorSyntaxError(ValueError):
    """Raised when a normalized type spelling has no representable C hole."""


@dataclass(frozen=True)
class TypeShape:
    """A base type and constructors ordered from the base outwards."""

    base: str
    constructors: tuple[str, ...]


def _matching_delimiter(text: str, start: int, opening: str, closing: str) -> int:
    if start >= len(text) or text[start] != opening:
        raise DeclaratorSyntaxError(f"expected {opening!r} at offset {start}")
    depth = 0
    for index in range(start, len(text)):
        value = text[index]
        if value == opening:
            depth += 1
        elif value == closing:
            depth -= 1
            if depth == 0:
                return index
    raise DeclaratorSyntaxError(f"unclosed {opening!r} in {text!r}")


def _preceding_identifier(text: str, offset: int) -> str | None:
    index = offset
    while index and text[index - 1].isspace():
        index -= 1
    end = index
    while index and (text[index - 1].isalnum() or text[index - 1] == "_"):
        index -= 1
    value = text[index:end]
    return value if _IDENTIFIER.fullmatch(value) else None


def split_type_spelling(type_text: str) -> tuple[str, str]:
    """Split a normalized type into declaration specifiers and an abstract declarator."""

    text = " ".join(type_text.strip().split())
    if not text:
        raise DeclaratorSyntaxError("empty type spelling")
    index = 0
    while index < len(text):
        value = text[index]
        if value in "*[":
            break
        if value == "(":
            identifier = _preceding_identifier(text, index)
            if identifier in _SPECIFIER_CALLS:
                index = _matching_delimiter(text, index, "(", ")") + 1
                continue
            break
        index += 1
    base = text[:index].rstrip()
    declarator = text[index:].lstrip()
    if not base:
        raise DeclaratorSyntaxError(f"type spelling has no base type: {type_text!r}")
    return base, declarator


def _consume_pointer_prefix(text: str) -> tuple[str, str, int]:
    index = 0
    count = 0
    while True:
        while index < len(text) and text[index].isspace():
            index += 1
        if index >= len(text) or text[index] != "*":
            break
        count += 1
        index += 1
        while True:
            while index < len(text) and text[index].isspace():
                index += 1
            match = _IDENTIFIER.match(text, index)
            if match is None:
                break
            word = match.group(0)
            if word in _POINTER_QUALIFIERS:
                index = match.end()
                continue
            if word in {"__attribute__", "__declspec"}:
                after = match.end()
                while after < len(text) and text[after].isspace():
                    after += 1
                if after < len(text) and text[after] == "(":
                    index = _matching_delimiter(text, after, "(", ")") + 1
                    continue
            break
    return text[:index], text[index:].lstrip(), count


def _is_grouped_abstract(inner: str) -> bool:
    stripped = inner.lstrip()
    return stripped.startswith(("*", "[", "("))


def _insert_identifier(abstract: str, name: str) -> str:
    text = abstract.strip()
    pointer_prefix, rest, _ = _consume_pointer_prefix(text)
    prefix = pointer_prefix.rstrip()
    if prefix and (prefix[-1].isalnum() or prefix[-1] == "_"):
        prefix += " "

    if rest.startswith("("):
        closing = _matching_delimiter(rest, 0, "(", ")")
        inner = rest[1:closing]
        if _is_grouped_abstract(inner):
            direct = "(" + _insert_identifier(inner, name) + ")"
            return prefix + direct + rest[closing + 1 :]
    if rest and not rest.startswith(("[", "(")):
        raise DeclaratorSyntaxError(
            f"unsupported abstract declarator tail {rest!r} in {abstract!r}"
        )
    return prefix + name + rest


def render_declarator(type_text: str, name: str) -> str:
    """Insert *name* into a normalized Clang abstract type spelling."""

    if not _IDENTIFIER.fullmatch(name):
        raise DeclaratorSyntaxError(f"invalid C identifier {name!r}")
    base, abstract = split_type_spelling(type_text)
    if not abstract:
        return f"{base} {name}"
    return f"{base} {_insert_identifier(abstract, name)}"


def _identifier_outward_operations(abstract: str) -> tuple[str, ...]:
    text = abstract.strip()
    _, rest, pointer_count = _consume_pointer_prefix(text)
    operations: list[str] = []

    if rest.startswith("("):
        closing = _matching_delimiter(rest, 0, "(", ")")
        inner = rest[1:closing]
        if _is_grouped_abstract(inner):
            operations.extend(_identifier_outward_operations(inner))
            rest = rest[closing + 1 :].lstrip()

    while rest:
        if rest.startswith("["):
            closing = _matching_delimiter(rest, 0, "[", "]")
            operations.append("array")
            rest = rest[closing + 1 :].lstrip()
            continue
        if rest.startswith("("):
            closing = _matching_delimiter(rest, 0, "(", ")")
            operations.append("function")
            rest = rest[closing + 1 :].lstrip()
            continue
        raise DeclaratorSyntaxError(
            f"unsupported abstract declarator tail {rest!r} in {abstract!r}"
        )

    operations.extend("pointer" for _ in range(pointer_count))
    return tuple(operations)


def type_shape(type_text: str) -> TypeShape:
    """Return constructors in semantic order, from the base type outwards."""

    base, abstract = split_type_spelling(type_text)
    identifier_outward = _identifier_outward_operations(abstract) if abstract else ()
    return TypeShape(base, tuple(reversed(identifier_outward)))


__all__ = [
    "DeclaratorSyntaxError",
    "TypeShape",
    "render_declarator",
    "split_type_spelling",
    "type_shape",
]
