#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Dependency planning for generated classic Macintosh C declarations."""

from __future__ import annotations

import re
from collections.abc import Mapping, Sequence
from dataclasses import dataclass
from typing import Any, Literal

from .c_declarator import DeclaratorSyntaxError, TypeShape, type_shape

Category = Literal["typedef", "record"]
_IDENTIFIER = re.compile(r"\b[A-Za-z_][A-Za-z0-9_]*\b")
_TAG_REFERENCE = re.compile(
    r"\b(?:struct|union|enum|class)\s+[A-Za-z_][A-Za-z0-9_]*"
)
_QUALIFIER = re.compile(r"\b(?:const|volatile|restrict|_Atomic|pascal)\b")
_TAG_BASE = re.compile(
    r"^(?:struct|union|class)\s+([A-Za-z_][A-Za-z0-9_]*)$"
)


@dataclass(frozen=True, order=True)
class DeclarationKey:
    category: Category
    name: str

    @property
    def label(self) -> str:
        return f"{self.category}:{self.name}"


@dataclass(frozen=True)
class PlannedDeclaration:
    key: DeclarationKey
    declaration: Mapping[str, Any]


@dataclass(frozen=True)
class UnresolvedDeclaration:
    key: DeclarationKey
    declaration: Mapping[str, Any]
    dependencies: tuple[DeclarationKey, ...]
    error: str | None = None


@dataclass(frozen=True)
class DeclarationPlan:
    ordered: tuple[PlannedDeclaration, ...]
    unresolved: tuple[UnresolvedDeclaration, ...]


@dataclass(frozen=True)
class _ResolvedShape:
    shape: TypeShape
    error: str | None = None


def _type_name_dependencies(
    type_text: str,
    known_typedefs: set[str],
    *,
    self_name: str | None = None,
) -> set[str]:
    # A tag spelling is available from the generated forward declarations. Only
    # bare occurrences need a typedef declaration. Replace each individual tag
    # occurrence rather than subtracting its name globally, because a callback
    # can contain both `struct Foo *` and the bare alias `Foo *`.
    without_tags = _TAG_REFERENCE.sub(" ", type_text)
    values = set(_IDENTIFIER.findall(without_tags)) & known_typedefs
    if self_name is not None:
        values.discard(self_name)
    return values


def _bare_base_name(base: str) -> str:
    value = " ".join(_QUALIFIER.sub(" ", base).split())
    return value


def _resolve_shape(
    type_text: str,
    typedefs: Mapping[str, Mapping[str, Any]],
    *,
    active: tuple[str, ...] = (),
) -> _ResolvedShape:
    try:
        shape = type_shape(type_text)
    except DeclaratorSyntaxError as error:
        return _ResolvedShape(TypeShape(type_text, ()), str(error))

    base_name = _bare_base_name(shape.base)
    alias = typedefs.get(base_name)
    if alias is None:
        return _ResolvedShape(shape)
    if base_name in active:
        cycle = " -> ".join((*active, base_name))
        return _ResolvedShape(shape, f"cyclic typedef shape: {cycle}")
    target = alias.get("type")
    if not isinstance(target, str) or not target:
        target = alias.get("canonical_type")
    if not isinstance(target, str) or not target or target == base_name:
        return _ResolvedShape(shape)
    resolved = _resolve_shape(target, typedefs, active=(*active, base_name))
    return _ResolvedShape(
        TypeShape(
            resolved.shape.base,
            (*resolved.shape.constructors, *shape.constructors),
        ),
        resolved.error,
    )


def _requires_complete_base(shape: TypeShape, *, field: bool) -> bool:
    # Constructors are ordered from the base outwards. An array requires a
    # complete element type. A pointer or function boundary reached first makes
    # the base an incomplete-type-safe referent/return/parameter type. With no
    # constructor, a record field is a by-value object while a typedef is merely
    # an alias and therefore does not require completeness.
    for constructor in shape.constructors:
        if constructor == "array":
            return True
        if constructor in {"pointer", "function"}:
            return False
    return field


def _record_for_base(base: str, known_records: set[str]) -> str | None:
    value = _bare_base_name(base)
    tagged = _TAG_BASE.fullmatch(value)
    if tagged is not None and tagged.group(1) in known_records:
        return tagged.group(1)
    if value in known_records:
        return value
    return None


def _complete_record_dependency(
    type_text: str,
    typedefs: Mapping[str, Mapping[str, Any]],
    known_records: set[str],
    *,
    field: bool,
) -> tuple[str | None, str | None]:
    resolved = _resolve_shape(type_text, typedefs)
    if resolved.error is not None:
        return None, resolved.error
    if not _requires_complete_base(resolved.shape, field=field):
        return None, None
    return _record_for_base(resolved.shape.base, known_records), None


def _dependencies_for_typedef(
    item: Mapping[str, Any],
    typedefs: Mapping[str, Mapping[str, Any]],
    known_typedefs: set[str],
    known_records: set[str],
) -> tuple[set[DeclarationKey], str | None]:
    name = str(item["name"])
    type_text = item.get("type")
    if not isinstance(type_text, str) or not type_text:
        return set(), "missing type spelling"
    dependencies = {
        DeclarationKey("typedef", value)
        for value in _type_name_dependencies(
            type_text, known_typedefs, self_name=name
        )
    }
    record, error = _complete_record_dependency(
        type_text, typedefs, known_records, field=False
    )
    if record is not None:
        dependencies.add(DeclarationKey("record", record))
    return dependencies, error


def _dependencies_for_record(
    item: Mapping[str, Any],
    typedefs: Mapping[str, Mapping[str, Any]],
    known_typedefs: set[str],
    known_records: set[str],
) -> tuple[set[DeclarationKey], str | None]:
    fields = item.get("fields")
    if not isinstance(fields, list):
        return set(), "missing field list"
    dependencies: set[DeclarationKey] = set()
    errors: list[str] = []
    for field in fields:
        if not isinstance(field, Mapping):
            errors.append("non-object field")
            continue
        type_text = field.get("type")
        if not isinstance(type_text, str) or not type_text:
            errors.append(f"{field.get('name', '?')}: missing type spelling")
            continue
        dependencies.update(
            DeclarationKey("typedef", value)
            for value in _type_name_dependencies(type_text, known_typedefs)
        )
        record, error = _complete_record_dependency(
            type_text, typedefs, known_records, field=True
        )
        if record is not None:
            dependencies.add(DeclarationKey("record", record))
        if error is not None:
            errors.append(f"{field.get('name', '?')}: {error}")
    return dependencies, "; ".join(errors) if errors else None


def plan_declarations(
    typedef_declarations: Sequence[Mapping[str, Any]],
    record_declarations: Sequence[Mapping[str, Any]],
) -> DeclarationPlan:
    """Topologically order typedefs and complete record definitions.

    All record tags are expected to have been forward-declared before this plan
    is emitted. Named and anonymous enum definitions are likewise emitted first.
    """

    typedefs = {
        str(item["name"]): item
        for item in typedef_declarations
        if isinstance(item.get("name"), str)
    }
    records = {
        str(item["name"]): item
        for item in record_declarations
        if isinstance(item.get("name"), str)
    }
    known_typedefs = set(typedefs)
    known_records = set(records)
    nodes: dict[DeclarationKey, Mapping[str, Any]] = {}
    dependencies: dict[DeclarationKey, set[DeclarationKey]] = {}
    errors: dict[DeclarationKey, str] = {}

    for name, item in typedefs.items():
        key = DeclarationKey("typedef", name)
        nodes[key] = item
        values, error = _dependencies_for_typedef(
            item, typedefs, known_typedefs, known_records
        )
        dependencies[key] = values
        if error is not None:
            errors[key] = error
    for name, item in records.items():
        key = DeclarationKey("record", name)
        nodes[key] = item
        values, error = _dependencies_for_record(
            item, typedefs, known_typedefs, known_records
        )
        dependencies[key] = values
        if error is not None:
            errors[key] = error

    # Drop references that do not correspond to emitted graph nodes. Bare
    # compiler-provided types can appear in historical headers and must not
    # manufacture phantom declaration blockers.
    known_keys = set(nodes)
    for key in dependencies:
        dependencies[key].intersection_update(known_keys)

    pending = set(nodes)
    emitted: set[DeclarationKey] = set()
    ordered: list[PlannedDeclaration] = []
    while pending:
        ready = sorted(
            (
                key
                for key in pending
                if key not in errors and dependencies[key] <= emitted
            ),
            key=lambda key: (0 if key.category == "typedef" else 1, key.name),
        )
        if not ready:
            break
        for key in ready:
            pending.remove(key)
            emitted.add(key)
            ordered.append(PlannedDeclaration(key, nodes[key]))

    unresolved = tuple(
        UnresolvedDeclaration(
            key,
            nodes[key],
            tuple(
                sorted(
                    dependencies[key] - emitted,
                    key=lambda value: (
                        0 if value.category == "typedef" else 1,
                        value.name,
                    ),
                )
            ),
            errors.get(key),
        )
        for key in sorted(
            pending,
            key=lambda value: (0 if value.category == "typedef" else 1, value.name),
        )
    )
    return DeclarationPlan(tuple(ordered), unresolved)


__all__ = [
    "DeclarationKey",
    "DeclarationPlan",
    "PlannedDeclaration",
    "UnresolvedDeclaration",
    "plan_declarations",
]
