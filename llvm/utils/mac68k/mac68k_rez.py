#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Compile and decompile deterministic raw-data classic Mac resources."""

from __future__ import annotations

import argparse
import dataclasses
import pathlib
import string
import sys
from collections.abc import Iterable, Sequence

from mac68k_common import PackError
from mac68k_formats import Resource, build_resource_fork
from mac68k_resources import parse_resource_fork

_ATTRIBUTE_BITS = {
    "sysheap": 0x40,
    "purgeable": 0x20,
    "locked": 0x10,
    "protected": 0x08,
    "preload": 0x04,
    "changed": 0x02,
}
_ATTRIBUTE_ORDER = tuple(_ATTRIBUTE_BITS)
_IDENTIFIER_EXTRA = frozenset("_.$")
_PUNCTUATION = frozenset("(){};,=")
_HEX_DIGITS = frozenset(string.hexdigits)


class RezError(PackError):
    """A source-level resource compiler diagnostic."""


@dataclasses.dataclass(frozen=True)
class _Token:
    kind: str
    value: object
    line: int
    column: int


class _Lexer:
    def __init__(self, text: str, *, source: str) -> None:
        self.text = text
        self.source = source
        self.index = 0
        self.line = 1
        self.column = 1

    def _error(
        self,
        message: str,
        *,
        line: int | None = None,
        column: int | None = None,
    ) -> RezError:
        return RezError(
            f"{self.source}:{line or self.line}:{column or self.column}: "
            f"{message}"
        )

    def _peek(self, distance: int = 0) -> str:
        position = self.index + distance
        return self.text[position] if position < len(self.text) else ""

    def _advance(self) -> str:
        character = self._peek()
        if not character:
            return ""
        self.index += 1
        if character == "\n":
            self.line += 1
            self.column = 1
        else:
            self.column += 1
        return character

    def _skip_layout(self) -> None:
        while True:
            while self._peek().isspace():
                self._advance()

            if self._peek() == "#":
                while self._peek() not in ("", "\n"):
                    self._advance()
                continue

            if self._peek() == "/" and self._peek(1) == "/":
                self._advance()
                self._advance()
                while self._peek() not in ("", "\n"):
                    self._advance()
                continue

            if self._peek() == "/" and self._peek(1) == "*":
                line, column = self.line, self.column
                self._advance()
                self._advance()
                while True:
                    if not self._peek():
                        raise self._error(
                            "unterminated block comment",
                            line=line,
                            column=column,
                        )
                    if self._peek() == "*" and self._peek(1) == "/":
                        self._advance()
                        self._advance()
                        break
                    self._advance()
                continue

            return

    def _read_identifier(self) -> str:
        start = self.index
        while True:
            character = self._peek()
            if not character or not (
                character.isalnum() or character in _IDENTIFIER_EXTRA
            ):
                break
            self._advance()
        return self.text[start : self.index]

    def _read_integer(self) -> int:
        start = self.index
        if self._peek() in ("+", "-"):
            self._advance()

        if self._peek() == "0" and self._peek(1) in ("x", "X"):
            self._advance()
            self._advance()
            digits = self.index
            while self._peek() in _HEX_DIGITS:
                self._advance()
            if self.index == digits:
                raise self._error("hexadecimal integer has no digits")
        else:
            digits = self.index
            while self._peek().isdigit():
                self._advance()
            if self.index == digits:
                raise self._error("integer has no digits")

        spelling = self.text[start : self.index]
        try:
            if "x" in spelling.lower():
                return int(spelling, 16)
            return int(spelling, 10)
        except ValueError as error:
            raise self._error(f"invalid integer {spelling!r}") from error

    def _escape_byte(self, quote: str) -> bytes:
        line, column = self.line, self.column
        escaped = self._advance()
        if not escaped:
            raise self._error(
                "unterminated escape sequence", line=line, column=column
            )
        simple = {
            "0": b"\0",
            "a": b"\a",
            "b": b"\b",
            "f": b"\f",
            "n": b"\n",
            "r": b"\r",
            "t": b"\t",
            "v": b"\v",
            "\\": b"\\",
            '"': b'"',
            "'": b"'",
        }
        if escaped in simple:
            return simple[escaped]
        if escaped == "x":
            digits = self._advance() + self._advance()
            if len(digits) != 2 or any(
                digit not in _HEX_DIGITS for digit in digits
            ):
                raise self._error(
                    "\\x escape requires exactly two hexadecimal digits",
                    line=line,
                    column=column,
                )
            return bytes((int(digits, 16),))
        if escaped == "\n":
            return b""
        if escaped == quote:
            return quote.encode("ascii")
        raise self._error(
            f"unsupported escape sequence \\{escaped}",
            line=line,
            column=column,
        )

    def _read_string(self, quote: str) -> bytes:
        line, column = self.line, self.column
        self._advance()
        output = bytearray()
        while True:
            character = self._peek()
            if not character:
                raise self._error(
                    "unterminated string literal", line=line, column=column
                )
            if character == quote:
                self._advance()
                return bytes(output)
            if character == "\\":
                self._advance()
                output += self._escape_byte(quote)
                continue
            if character in "\r\n":
                raise self._error(
                    "newline in string literal", line=line, column=column
                )
            try:
                output += character.encode("mac_roman")
            except UnicodeEncodeError as error:
                raise self._error(
                    f"character {character!r} is not representable in MacRoman"
                ) from error
            self._advance()

    def _read_hex_string(self) -> bytes:
        line, column = self.line, self.column
        self._advance()
        if self._peek() != '"':
            raise self._error(
                "$ must be followed by a hexadecimal string literal",
                line=line,
                column=column,
            )
        self._advance()
        digits: list[str] = []
        while True:
            character = self._peek()
            if not character:
                raise self._error(
                    "unterminated hexadecimal string literal",
                    line=line,
                    column=column,
                )
            if character == '"':
                self._advance()
                break
            if character in _HEX_DIGITS:
                digits.append(character)
                self._advance()
                continue
            if character.isspace() or character == "_":
                self._advance()
                continue
            raise self._error(
                f"invalid character {character!r} in hexadecimal string"
            )
        if len(digits) % 2:
            raise self._error(
                "hexadecimal string contains an odd number of digits",
                line=line,
                column=column,
            )
        return bytes.fromhex("".join(digits))

    def next(self) -> _Token:
        self._skip_layout()
        line, column = self.line, self.column
        character = self._peek()
        if not character:
            return _Token("eof", None, line, column)
        if character in _PUNCTUATION:
            self._advance()
            return _Token(character, character, line, column)
        if character == "$":
            return _Token("hex", self._read_hex_string(), line, column)
        if character in "'\"":
            return _Token(
                "string", self._read_string(character), line, column
            )
        if character.isdigit() or (
            character in "+-" and self._peek(1).isdigit()
        ):
            return _Token("integer", self._read_integer(), line, column)
        if character.isalpha() or character in _IDENTIFIER_EXTRA:
            return _Token(
                "identifier", self._read_identifier(), line, column
            )
        raise self._error(f"unexpected character {character!r}")


class _Parser:
    def __init__(self, text: str, *, source: str) -> None:
        self.source = source
        self.lexer = _Lexer(text, source=source)
        self.token = self.lexer.next()

    def _error(self, message: str) -> RezError:
        return RezError(
            f"{self.source}:{self.token.line}:{self.token.column}: {message}"
        )

    def _advance(self) -> _Token:
        previous = self.token
        self.token = self.lexer.next()
        return previous

    def _accept(self, kind: str) -> _Token | None:
        if self.token.kind != kind:
            return None
        return self._advance()

    def _expect(
        self, kind: str, description: str | None = None
    ) -> _Token:
        if self.token.kind != kind:
            wanted = description or repr(kind)
            raise self._error(
                f"expected {wanted}, found {self.token.kind!r}"
            )
        return self._advance()

    def _expect_identifier(self, spelling: str) -> None:
        token = self._expect("identifier", spelling)
        if str(token.value).lower() != spelling:
            raise RezError(
                f"{self.source}:{token.line}:{token.column}: expected "
                f"{spelling!r}, found {token.value!r}"
            )

    def _parse_attributes(self) -> tuple[bytes | None, int]:
        name: bytes | None = None
        attributes = 0
        seen: set[str] = set()
        while self._accept(",") is not None:
            if self.token.kind == "string":
                if name is not None:
                    raise self._error("resource header repeats its name")
                name = bytes(self._advance().value)
                continue

            token = self._expect(
                "identifier", "a resource name or attribute"
            )
            spelling = str(token.value).lower()
            if spelling in ("attributes", "attrs"):
                key = "attributes"
                if key in seen:
                    raise RezError(
                        f"{self.source}:{token.line}:{token.column}: "
                        "resource header repeats attributes(...)"
                    )
                self._expect("(")
                value = int(self._expect("integer").value)
                self._expect(")")
                if not 0 <= value <= 0xFF:
                    raise RezError(
                        f"{self.source}:{token.line}:{token.column}: "
                        "resource attributes must fit in one byte"
                    )
                attributes |= value
                seen.add(key)
                continue

            if spelling not in _ATTRIBUTE_BITS:
                raise RezError(
                    f"{self.source}:{token.line}:{token.column}: unknown "
                    f"resource attribute {token.value!r}"
                )
            if spelling in seen:
                raise RezError(
                    f"{self.source}:{token.line}:{token.column}: duplicate "
                    f"resource attribute {token.value!r}"
                )
            attributes |= _ATTRIBUTE_BITS[spelling]
            seen.add(spelling)
        return name, attributes

    def _parse_resource(self) -> Resource:
        self._expect_identifier("data")
        resource_type = bytes(
            self._expect(
                "string", "a four-byte resource type"
            ).value
        )
        if len(resource_type) != 4:
            raise self._error(
                "resource type must contain exactly four MacRoman bytes"
            )
        self._expect("(")
        resource_id = int(
            self._expect("integer", "a resource ID").value
        )
        name, attributes = self._parse_attributes()
        self._expect(")")
        self._expect("{")

        payload = bytearray()
        while self.token.kind != "}":
            if self.token.kind not in ("hex", "string"):
                raise self._error(
                    "expected a string or hexadecimal data literal"
                )
            payload += bytes(self._advance().value)
            self._accept(",")
        self._expect("}")
        self._expect(";")
        return Resource(
            resource_type,
            resource_id,
            bytes(payload),
            attributes=attributes,
            name=name,
        )

    def parse(self) -> tuple[Resource, ...]:
        resources: list[Resource] = []
        seen: set[tuple[bytes, int]] = set()
        while self.token.kind != "eof":
            resource = self._parse_resource()
            key = (resource.resource_type, resource.resource_id)
            if key in seen:
                raise self._error(
                    f"duplicate resource {resource.resource_type!r} "
                    f"{resource.resource_id}"
                )
            seen.add(key)
            resources.append(resource)
        if not resources:
            raise RezError(f"{self.source}: resource source is empty")
        return tuple(resources)


def parse_source(
    text: str, *, source: str = "<memory>"
) -> tuple[Resource, ...]:
    """Parse deterministic raw-data resource declarations."""

    return _Parser(text, source=source).parse()


def compile_sources(paths: Iterable[pathlib.Path]) -> bytes:
    """Compile one or more UTF-8 resource sources into one resource fork."""

    resources: list[Resource] = []
    seen: set[tuple[bytes, int]] = set()
    path_list = tuple(paths)
    if not path_list:
        raise RezError("no resource source files were supplied")
    for path in path_list:
        try:
            text = path.read_text(encoding="utf-8-sig")
        except (OSError, UnicodeError) as error:
            raise RezError(
                f"cannot read resource source {path}: {error}"
            ) from error
        for resource in parse_source(text, source=str(path)):
            key = (resource.resource_type, resource.resource_id)
            if key in seen:
                raise RezError(
                    f"duplicate resource {resource.resource_type!r} "
                    f"{resource.resource_id} across resource source files"
                )
            seen.add(key)
            resources.append(resource)
    resource_fork = build_resource_fork(resources)
    parse_resource_fork(resource_fork)
    return resource_fork


def _quoted(data: bytes, quote: str) -> str:
    output = [quote]
    for byte in data:
        if byte == ord("\\"):
            output.append("\\\\")
        elif byte == ord(quote):
            output.append("\\" + quote)
        elif byte == 0:
            output.append("\\0")
        elif byte == 9:
            output.append("\\t")
        elif byte == 10:
            output.append("\\n")
        elif byte == 13:
            output.append("\\r")
        elif 0x20 <= byte <= 0x7E:
            output.append(chr(byte))
        else:
            output.append(f"\\x{byte:02X}")
    output.append(quote)
    return "".join(output)


def _attribute_spellings(attributes: int) -> tuple[str, ...]:
    remaining = attributes
    result: list[str] = []
    for name in _ATTRIBUTE_ORDER:
        bit = _ATTRIBUTE_BITS[name]
        if remaining & bit:
            result.append(name)
            remaining &= ~bit
    if remaining:
        result.append(f"attributes(0x{remaining:02X})")
    return tuple(result)


def decompile_resources(resources: Iterable[Resource]) -> str:
    """Return canonical raw-data resource source."""

    ordered = sorted(
        tuple(resources),
        key=lambda item: (item.resource_type, item.resource_id),
    )
    if not ordered:
        raise RezError("cannot decompile an empty resource set")

    declarations: list[str] = []
    for resource in ordered:
        header = [str(resource.resource_id)]
        if resource.name is not None:
            header.append(_quoted(resource.name, '"'))
        header.extend(_attribute_spellings(resource.attributes))
        lines = [
            f"data {_quoted(resource.resource_type, chr(39))} "
            f"({', '.join(header)}) {{"
        ]
        if resource.data:
            for offset in range(0, len(resource.data), 32):
                chunk = resource.data[offset : offset + 32]
                lines.append(f'    $"{chunk.hex().upper()}"')
        lines.append("};")
        declarations.append("\n".join(lines))
    return "\n\n".join(declarations) + "\n"


def decompile_resource_fork(data: bytes) -> str:
    return decompile_resources(parse_resource_fork(data))


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(
        dest="command", required=True
    )

    compile_parser = subparsers.add_parser(
        "compile", help="compile raw-data resource source"
    )
    compile_parser.add_argument(
        "inputs", nargs="+", type=pathlib.Path
    )
    compile_parser.add_argument(
        "-o", "--output", required=True, type=pathlib.Path
    )

    decompile_parser = subparsers.add_parser(
        "decompile",
        help="decompile a resource fork to canonical source",
    )
    decompile_parser.add_argument("input", type=pathlib.Path)
    decompile_parser.add_argument(
        "-o", "--output", type=pathlib.Path
    )
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    parser = _parser()
    args = parser.parse_args(argv)
    try:
        if args.command == "compile":
            output = compile_sources(args.inputs)
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_bytes(output)
            return 0

        if args.command == "decompile":
            try:
                data = args.input.read_bytes()
            except OSError as error:
                raise RezError(
                    f"cannot read resource fork {args.input}: {error}"
                ) from error
            source = decompile_resource_fork(data)
            if args.output is None:
                sys.stdout.write(source)
            else:
                args.output.parent.mkdir(
                    parents=True, exist_ok=True
                )
                args.output.write_text(
                    source, encoding="utf-8", newline="\n"
                )
            return 0

        raise AssertionError(f"unknown command {args.command}")
    except (PackError, OSError, UnicodeError) as error:
        parser.exit(1, f"llvm-mac68k-rez: error: {error}\n")


if __name__ == "__main__":
    raise SystemExit(main())
