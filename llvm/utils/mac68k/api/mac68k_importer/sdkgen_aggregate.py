#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Whole-SDK bridge support for classic Pascal aggregates.

The base generator handles scalar stack and register traps.  This layer extends
stack-based Pascal bridges to records and fixed arrays whose parameter bytes can
be copied verbatim, plus native caller-owned record result items.  Register-
dispatched routines can additionally carry fixed four-byte records, each in one
explicitly annotated 68K register; larger or ambiguously packed aggregates stay
unsupported.
"""

from __future__ import annotations

import re
import threading
from collections.abc import Mapping, Sequence
from typing import Any

from . import sdkgen as _base

_MAX_BY_VALUE_AGGREGATE = 256
_REGISTER_AGGREGATE_SIZE = 4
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


def _is_supported_stack_result(info: _base.TypeInfo) -> bool:
    if info.kind == "void":
        return True
    if info.bridge_scalar:
        return info.size in {1, 2, 4}
    if info.kind != "record" or info.size <= 0:
        return False
    # Results larger than four bytes use a pointer to caller storage. Inline
    # results are written directly into a word-aligned Pascal stack item.
    return info.size > 4 or info.alignment <= 2


def _is_supported_register_aggregate(
    info: _base.TypeInfo, *, result: bool = False
) -> bool:
    """Return whether one explicit 68K register can carry the aggregate.

    A four-byte record has an unambiguous byte-for-byte mapping to a 32-bit
    68K register.  C array parameters decay to pointers.  Smaller aggregates
    need a documented high/low justification rule.  Larger values need
    multiple-register metadata, which ``#pragma parameter`` does not provide.
    Register results are stored through
    the C ABI's hidden sret pointer, so require the normal two-byte Macintosh
    record alignment for a safe longword store on a 68000.
    """

    if info.kind != "record":
        return False
    if info.size != _REGISTER_AGGREGATE_SIZE:
        return False
    return not result or info.alignment >= 2


def _register_aggregate_reason(
    info: _base.TypeInfo, *, parameter: str | None = None, result: bool = False
) -> str:
    subject = (
        "register-dispatched aggregate return"
        if result
        else f"register-dispatched aggregate parameter {parameter}"
    )
    if info.kind == "array":
        return f"{subject} has no modeled rule after C array-parameter decay"
    if info.size <= 0:
        return f"{subject} has no fixed layout"
    if info.size < _REGISTER_AGGREGATE_SIZE:
        return f"{subject} has no modeled register justification rule"
    if info.size > _REGISTER_AGGREGATE_SIZE:
        return f"{subject} requires more than one 68K register"
    if result and info.alignment < 2:
        return f"{subject} requires at least two-byte destination alignment"
    return f"{subject} is not supported"


def _c_argument_offsets(
    infos: Sequence[_base.TypeInfo], *, has_sret: bool = False
) -> list[int]:
    """Return formal argument offsets for LLVM's current M68k C ABI.

    Scalars no wider than 32 bits occupy four-byte slots.  Clang's default M68k
    ABI lowers records by value and the backend's CC_M68k_Common uses
    CCPassByVal<4, 4>, so aggregate storage is rounded to a four-byte slot.
    An aggregate result contributes a leading four-byte hidden sret pointer.
    Offsets are measured from A6 after the standard LINK prologue.
    """

    offset = 12 if has_sret else 8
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


def _reserve_stack_result(info: _base.TypeInfo) -> list[str]:
    if info.kind == "void":
        return []
    slot = 2 if info.size <= 2 else 4
    lines = [f"        subq.l  #{slot},%sp"]
    if info.kind == "record" and info.size > 4:
        # The native Pascal item contains the C caller's destination pointer.
        lines.append("        move.l  8(%a6),(%sp)")
    return lines


def _collect_stack_aggregate_result(info: _base.TypeInfo) -> list[str]:
    """Translate a native Pascal result item back to the M68k C sret ABI."""

    assert info.kind == "record" and info.size > 0
    lines = ["        move.l  8(%a6),%a0"]
    if info.size == 1:
        lines += [
            "        move.b  (%sp),%d1",
            "        move.b  %d1,(%a0)",
            "        addq.l  #2,%sp",
        ]
    elif info.size == 2:
        lines += [
            "        move.w  (%sp)+,%d1",
            "        move.w  %d1,(%a0)",
        ]
    elif info.size == 3:
        lines += [
            "        move.w  (%sp),%d1",
            "        move.w  %d1,(%a0)",
            "        move.b  2(%sp),%d1",
            "        move.b  %d1,2(%a0)",
            "        addq.l  #4,%sp",
        ]
    elif info.size == 4:
        lines += [
            "        move.l  (%sp)+,%d1",
            "        move.l  %d1,(%a0)",
        ]
    else:
        # The trap wrote through the pointer placed in the four-byte item.
        lines.append("        addq.l  #4,%sp")
    lines.append("        move.l  %a0,%d0")
    return lines


def _collect_register_aggregate_result(
    register: str, info: _base.TypeInfo
) -> list[str]:
    """Store one packed register aggregate through the C hidden sret pointer."""

    assert _is_supported_register_aggregate(info, result=True)
    pointer_register = "a1" if register == "a0" else "a0"
    return [
        f"        move.l  8(%a6),%{pointer_register}",
        f"        move.l  %{register},(%{pointer_register})",
        f"        move.l  %{pointer_register},%d0",
    ]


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

    inline_words = abi.get("inline_words")
    if not isinstance(inline_words, list) or not inline_words:
        return None, "no inline instruction sequence"
    if not all(
        isinstance(word, str) and re.fullmatch(r"0x[0-9A-Fa-f]{4}", word)
        for word in inline_words
    ):
        return None, "invalid inline instruction sequence"

    is_aggregate_result = result.kind == "record"
    if kind in {"stack-trap", "inline-sequence"}:
        if not _is_supported_stack_result(result):
            if result.kind == "record" and result.size <= 0:
                return None, "empty aggregate return is not supported"
            if (
                result.kind == "record"
                and result.size <= 4
                and result.alignment > 2
            ):
                return None, (
                    "inline aggregate return requires at most two-byte "
                    "alignment"
                )
            return None, "unsupported return layout"
    elif kind in {"register-trap", "register-inline"}:
        if is_aggregate_result:
            if not _is_supported_register_aggregate(result, result=True):
                return None, _register_aggregate_reason(result, result=True)
        elif result.kind != "void" and (
            not result.bridge_scalar or result.size not in {1, 2, 4}
        ):
            return None, "unsupported return layout"
    elif result.kind != "void":
        return None, "unsupported return layout"

    offsets = _c_argument_offsets(
        parameter_infos, has_sret=is_aggregate_result
    )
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
                if (
                    info.kind in {"record", "array"}
                    and info.size > _MAX_BY_VALUE_AGGREGATE
                ):
                    return None, (
                        f"by-value aggregate {parameter.get('name')} exceeds "
                        f"the {_MAX_BY_VALUE_AGGREGATE}-byte bridge limit"
                    )
                return None, (
                    f"unsupported by-value parameter {parameter.get('name')}"
                )
        lines.extend(_reserve_stack_result(result))
        for offset, info in zip(offsets, parameter_infos):
            lines.extend(_stack_push(offset, info))
        lines.extend(f"        .short   {word}" for word in inline_words)
        if is_aggregate_result:
            lines.extend(_collect_stack_aggregate_result(result))
        elif result.kind != "void":
            lines.extend(_base._collect_stack_result(result))

    elif kind in {"register-trap", "register-inline"}:
        for parameter, info in zip(parameters, parameter_infos):
            if info.bridge_scalar and info.size in {1, 2, 4}:
                continue
            if _is_supported_register_aggregate(info):
                continue
            if info.kind in {"record", "array"}:
                return None, _register_aggregate_reason(
                    info, parameter=str(parameter.get("name"))
                )
            return None, (
                f"unsupported register parameter {parameter.get('name')}"
            )
        for offset, parameter, info in zip(
            offsets, parameters, parameter_infos
        ):
            register = parameter.get("register")
            if not isinstance(register, str) or not re.fullmatch(
                r"[da][0-7]", register
            ):
                return None, f"missing register for {parameter.get('name')}"
            if register == "a6":
                return None, (
                    f"frame-pointer register parameter for "
                    f"{parameter.get('name')} is unsupported"
                )
            if register == "a7":
                return None, (
                    f"stack-pointer register parameter for "
                    f"{parameter.get('name')} is unsupported"
                )
            if not info.bridge_scalar:
                lines.append(f"        move.l  {offset}(%a6),%{register}")
            elif register.startswith("a") and info.size != 4:
                return None, (
                    f"non-long parameter {parameter.get('name')} uses "
                    f"address register {register}"
                )
            elif info.size == 1:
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
                lines.append(
                    f"        move.w  {offset + 2}(%a6),%{register}"
                )
                lines += _base._extend_integer_result(register, info)
            else:
                lines.append(f"        move.l  {offset}(%a6),%{register}")
        lines.extend(f"        .short   {word}" for word in inline_words)
        if is_aggregate_result:
            register = abi.get("return_register")
            if not isinstance(register, str) or not re.fullmatch(
                r"[da][0-7]", register
            ):
                return None, "missing return register"
            if register == "a6":
                return None, "frame-pointer return register is unsupported"
            if register == "a7":
                return None, "stack-pointer return register is unsupported"
            lines.extend(_collect_register_aggregate_result(register, result))
        elif result.kind != "void":
            register = abi.get("return_register")
            if not isinstance(register, str) or not re.fullmatch(
                r"[da][0-7]", register
            ):
                return None, "missing return register"
            if register == "a6":
                return None, "frame-pointer return register is unsupported"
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
    ]
    if is_aggregate_result:
        # LLVM's current M68k C ABI makes the callee discard only the hidden
        # sret pointer. Preserve the return address while leaving all ordinary
        # C arguments for the caller to remove.
        lines += [
            "        move.l  (%sp),%a1",
            "        addq.l  #4,%sp",
            "        move.l  %a1,(%sp)",
        ]
    lines += [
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
