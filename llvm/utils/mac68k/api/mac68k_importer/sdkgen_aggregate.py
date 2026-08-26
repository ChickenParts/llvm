#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Whole-SDK bridge support for classic Pascal by-value aggregates.

The base generator handles scalar stack and register traps.  This layer extends
stack-based Pascal bridges to records and fixed arrays whose byte representation
can be copied verbatim.  Aggregate results and register-dispatched aggregates
remain deliberately unsupported because they require different ABI machinery.
"""

from __future__ import annotations

import re
import threading
from collections.abc import Mapping, Sequence
from typing import Any

from . import sdkgen as _base

_MAX_BY_VALUE_AGGREGATE = 256
_GENERATION_LOCK = threading.RLock()


def _align_up(value: int, alignment: int) -> int:
    return (value + alignment - 1) & -alignment


def _is_supported_stack_parameter(info: _base.TypeInfo) -> bool:
    if info.bridge_scalar:
        return info.size in {1, 2, 4}
    return (
        info.kind in {"record", "array"}
        and 0 < info.size <= _MAX_BY_VALUE_AGGREGATE
        and info.size % 2 == 0
        and info.alignment <= 2
    )


def _c_argument_offsets(infos: Sequence[_base.TypeInfo]) -> list[int]:
    """Return formal argument offsets for LLVM's current M68k C ABI.

    Scalars no wider than 32 bits occupy four-byte slots.  Clang's default M68k
    ABI lowers records by value and the backend's CC_M68k_Common uses
    CCPassByVal<4, 4>, so aggregate storage is rounded to a four-byte slot.
    Offsets are measured from A6 after the standard LINK prologue.
    """

    offset = 8
    result: list[int] = []
    for info in infos:
        result.append(offset)
        size = 4 if info.bridge_scalar else _align_up(info.size, 4)
        offset += size
    return result


def _aggregate_stack_push(offset: int, info: _base.TypeInfo) -> list[str]:
    """Copy one aggregate from the C frame into a Pascal parameter slot.

    Chunks are pushed from the end toward the beginning.  Because the 68000 is
    big-endian and the stack grows downward, the final bytes at SP retain the
    source record's exact field order.
    """

    assert info.kind in {"record", "array"}
    assert info.size > 0 and info.size % 2 == 0
    lines: list[str] = []
    remaining = info.size
    while remaining >= 4:
        remaining -= 4
        lines.append(f"        move.l  {offset + remaining}(%a6),-(%sp)")
    if remaining == 2:
        lines.append(f"        move.w  {offset}(%a6),-(%sp)")
    return lines


def _stack_push(offset: int, info: _base.TypeInfo) -> list[str]:
    if not info.bridge_scalar:
        return _aggregate_stack_push(offset, info)
    if info.size == 1:
        lines = [
            "        moveq   #0,%d0",
            f"        move.b  {offset + 3}(%a6),%d0",
        ]
        if info.signed:
            lines += ["        ext.w   %d0", "        ext.l   %d0"]
        lines.append("        move.w  %d0,-(%sp)")
        return lines
    if info.size == 2:
        return [f"        move.w  {offset + 2}(%a6),-(%sp)"]
    return [f"        move.l  {offset}(%a6),-(%sp)"]


def _bridge_routine(
    routine: Mapping[str, Any], resolver: _base.TypeResolver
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

    parameter_infos: list[_base.TypeInfo] = []
    for parameter in parameters:
        info = resolver.resolve(str(parameter.get("type", "")))
        if info is None:
            return None, f"unknown parameter layout for {parameter.get('name')}"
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
    if not all(
        isinstance(word, str) and re.fullmatch(r"0x[0-9A-Fa-f]{4}", word)
        for word in inline_words
    ):
        return None, "invalid inline instruction sequence"

    offsets = _c_argument_offsets(parameter_infos)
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
        for parameter, info in zip(parameters, parameter_infos):
            if not _is_supported_stack_parameter(info):
                if info.kind in {"record", "array"} and info.size % 2:
                    return None, (
                        f"odd-sized by-value aggregate {parameter.get('name')} "
                        "has no modeled Pascal padding rule"
                    )
                if info.kind in {"record", "array"} and info.size > _MAX_BY_VALUE_AGGREGATE:
                    return None, (
                        f"by-value aggregate {parameter.get('name')} exceeds "
                        f"the {_MAX_BY_VALUE_AGGREGATE}-byte bridge limit"
                    )
                return None, f"unsupported by-value parameter {parameter.get('name')}"
        if result.kind != "void":
            slot = 2 if result.size <= 2 else 4
            lines.append(f"        subq.l  #{slot},%sp")
        for offset, info in zip(offsets, parameter_infos):
            lines.extend(_stack_push(offset, info))
        lines.extend(f"        .word   {word}" for word in inline_words)
        if result.kind != "void":
            lines.extend(_base._collect_stack_result(result))

    elif kind in {"register-trap", "register-inline"}:
        for parameter, info in zip(parameters, parameter_infos):
            if not info.bridge_scalar or info.size not in {1, 2, 4}:
                return None, (
                    f"register-dispatched aggregate parameter "
                    f"{parameter.get('name')} is not supported"
                )
        for offset, parameter, info in zip(offsets, parameters, parameter_infos):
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
            if info.size == 1:
                lines += [
                    f"        moveq   #0,%{register}",
                    f"        move.b  {offset + 3}(%a6),%{register}",
                ]
                if info.signed:
                    lines += [
                        f"        ext.w   %{register}",
                        f"        ext.l   %{register}",
                    ]
            elif info.size == 2:
                lines.append(f"        move.w  {offset + 2}(%a6),%{register}")
                lines += _base._extend_integer_result(register, info)
            else:
                lines.append(f"        move.l  {offset}(%a6),%{register}")
        lines.extend(f"        .word   {word}" for word in inline_words)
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
                lines += _base._extend_integer_result(destination, result)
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


def generate_sdk(document: Mapping[str, Any]) -> _base.GeneratedSDK:
    # The base renderer resolves _bridge_routine through its module globals.
    # Serialize the temporary substitution so concurrent in-process SDK builds
    # cannot observe each other's bridge policy.
    with _GENERATION_LOCK:
        original = _base._bridge_routine
        _base._bridge_routine = _bridge_routine
        try:
            return _base.generate_sdk(document)
        finally:
            _base._bridge_routine = original


__all__ = ["generate_sdk"]
