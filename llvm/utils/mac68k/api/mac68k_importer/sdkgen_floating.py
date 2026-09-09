#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Install classic Pascal floating stack and explicit-register bridges."""

from __future__ import annotations

from collections.abc import Mapping
from typing import Any

from . import sdkgen as _base
from . import sdkgen_aggregate as _aggregate

_EXTENDED_BYTES = 10
_MAX_FRAME_BYTES = 32766
_INSTALLED = False
_CURRENT_FLOAT_LOCALS: dict[int, int] | None = None


def _is_supported_floating_value(info: _base.TypeInfo) -> bool:
    return info.kind == "float" and info.size in {4, 8}


def _is_supported_floating_result(info: _base.TypeInfo) -> bool:
    return _is_supported_floating_value(info)


def _is_supported_register_floating_value(info: _base.TypeInfo) -> bool:
    # An explicitly annotated 68K register carries exactly one 32-bit payload.
    # A Pascal Real therefore has a complete, byte-for-byte register mapping;
    # Double still needs an ordered pair of registers that the imported pragma
    # metadata does not describe.
    return info.kind == "float" and info.size == 4


class _RegisterFloatingResolver:
    """Present one-register Real values as raw 32-bit scalar payloads.

    The public declaration remains ``float``.  This view is used only while
    generating a register-dispatched bridge, allowing the established scalar
    register code to copy the interchange bits without invoking the stack ABI's
    SANE Extended conversion.
    """

    def __init__(self, resolver: _base.TypeResolver):
        self._resolver = resolver

    def resolve(self, value: str) -> _base.TypeInfo | None:
        info = self._resolver.resolve(value)
        if info is not None and _is_supported_register_floating_value(info):
            return _base.TypeInfo(
                size=4, alignment=info.alignment, kind="integer", signed=False
            )
        return info


def _reserve_floating_result(info: _base.TypeInfo) -> list[str]:
    assert _is_supported_floating_result(info)
    if info.size == 4:
        return ["        subq.l  #4,%sp"]

    # Pascal Double uses a four-byte result item containing a pointer to
    # caller-owned eight-byte storage. Keep the temporary immediately above
    # the item so both can be released together after collecting D0/D1.
    return [
        "        subq.l  #8,%sp",
        "        subq.l  #4,%sp",
        "        move.l  %sp,%a0",
        "        addq.l  #4,%a0",
        "        move.l  %a0,(%sp)",
    ]


def _collect_floating_result(info: _base.TypeInfo) -> list[str]:
    """Translate a native Pascal FP result item to the M68k C return ABI."""

    assert _is_supported_floating_result(info)
    if info.size == 4:
        # A Pascal Real is the inline four-byte item itself. The M68k C ABI
        # returns the identical bits in D0.
        return ["        move.l  (%sp)+,%d0"]

    # The trap wrote the Double through the pointer stored in the result item.
    # D0 receives the high-address-order word and D1 the low word on big-endian
    # M68k, matching SelectionDAG's legalized f64 return convention.
    return [
        "        move.l  4(%sp),%d0",
        "        move.l  8(%sp),%d1",
        "        adda.l  #12,%sp",
    ]


def _prepare_floating_parameter(
    source_offset: int, local_offset: int, info: _base.TypeInfo
) -> list[str]:
    """Widen one C float or double into a local 10-byte SANE Extended."""

    assert _is_supported_floating_value(info)
    if info.size == 4:
        return [
            f"        move.l  {source_offset}(%a6),-(%sp)",
            f"        pea     {local_offset}(%a6)",
            "        jsr     __mac68k_float_bits_to_extended",
            "        addq.l  #8,%sp",
        ]

    # The ordinary M68k C frame contains the high-address-order word first.
    # Push the low word, high word, and destination so the helper sees the C
    # signature (destination, high, low).
    return [
        f"        move.l  {source_offset + 4}(%a6),-(%sp)",
        f"        move.l  {source_offset}(%a6),-(%sp)",
        f"        pea     {local_offset}(%a6)",
        "        jsr     __mac68k_double_bits_to_extended",
        "        adda.l  #12,%sp",
    ]


def _floating_parameter_plan(
    routine: Mapping[str, Any], resolver: _base.TypeResolver
) -> tuple[
    list[_base.TypeInfo], _base.TypeInfo, list[int], dict[int, int], int
] | None:
    parameters = routine.get("parameters")
    return_type = routine.get("return_type")
    if not isinstance(parameters, list) or not isinstance(return_type, str):
        return None

    parameter_infos: list[_base.TypeInfo] = []
    for parameter in parameters:
        if not isinstance(parameter, Mapping):
            return None
        info = resolver.resolve(str(parameter.get("type", "")))
        if info is None:
            return None
        parameter_infos.append(info)

    result = resolver.resolve(return_type)
    if result is None:
        return None

    offsets = _aggregate._c_argument_offsets(
        parameter_infos, has_sret=result.kind == "record"
    )
    local_offsets: dict[int, int] = {}
    local_bytes = 0
    for source_offset, info in zip(offsets, parameter_infos):
        if not _is_supported_floating_value(info):
            continue
        local_bytes += _EXTENDED_BYTES
        local_offsets[source_offset] = -local_bytes

    return parameter_infos, result, offsets, local_offsets, local_bytes


def install() -> None:
    """Extend the aggregate bridge layer without weakening its exclusions."""

    global _INSTALLED
    with _aggregate._GENERATION_LOCK:
        if _INSTALLED:
            return

        original_is_supported_parameter = _aggregate._is_supported_stack_parameter
        original_is_supported_result = _aggregate._is_supported_stack_result
        original_stack_push = _aggregate._stack_push
        original_reserve = _aggregate._reserve_stack_result
        original_collect = _base._collect_stack_result
        original_bridge = _aggregate._bridge_routine

        def is_supported_parameter(info: _base.TypeInfo) -> bool:
            if info.kind == "float":
                return _is_supported_floating_value(info)
            return original_is_supported_parameter(info)

        def is_supported_result(info: _base.TypeInfo) -> bool:
            if info.kind == "float":
                return _is_supported_floating_result(info)
            return original_is_supported_result(info)

        def stack_push(offset: int, info: _base.TypeInfo) -> list[str]:
            if info.kind != "float":
                return original_stack_push(offset, info)
            if not _is_supported_floating_value(info):
                return original_stack_push(offset, info)
            if _CURRENT_FLOAT_LOCALS is None or offset not in _CURRENT_FLOAT_LOCALS:
                raise RuntimeError(
                    "floating Pascal parameter emitted outside bridge planning"
                )
            return [f"        pea     {_CURRENT_FLOAT_LOCALS[offset]}(%a6)"]

        def reserve(info: _base.TypeInfo) -> list[str]:
            if info.kind == "float":
                return _reserve_floating_result(info)
            return original_reserve(info)

        def collect(info: _base.TypeInfo) -> list[str]:
            if info.kind == "float":
                return _collect_floating_result(info)
            return original_collect(info)

        def bridge(
            routine: Mapping[str, Any], resolver: _base.TypeResolver
        ) -> tuple[list[str] | None, str]:
            global _CURRENT_FLOAT_LOCALS

            plan = _floating_parameter_plan(routine, resolver)
            if plan is None:
                return original_bridge(routine, resolver)
            parameter_infos, result, offsets, local_offsets, local_bytes = plan

            abi = routine.get("abi")
            kind = abi.get("kind") if isinstance(abi, Mapping) else None
            if kind in {"register-trap", "register-inline"}:
                parameters = routine.get("parameters")
                assert isinstance(parameters, list)
                has_register_float = False
                for parameter, info in zip(parameters, parameter_infos):
                    if info.kind != "float":
                        continue
                    if not _is_supported_register_floating_value(info):
                        return None, (
                            "register-dispatched floating parameter "
                            f"{parameter.get('name')} requires more than one "
                            "68K register"
                        )
                    has_register_float = True

                if result.kind == "float":
                    if not _is_supported_register_floating_value(result):
                        return None, (
                            "register-dispatched floating return requires more "
                            "than one 68K register"
                        )
                    has_register_float = True

                if has_register_float:
                    return original_bridge(
                        routine, _RegisterFloatingResolver(resolver)
                    )
                return original_bridge(routine, resolver)

            if kind not in {"stack-trap", "inline-sequence"}:
                return original_bridge(routine, resolver)
            if not local_offsets:
                return original_bridge(routine, resolver)
            if local_bytes > _MAX_FRAME_BYTES:
                return None, "floating parameter temporaries exceed the local frame"

            preparation: list[str] = []
            for source_offset, info in zip(offsets, parameter_infos):
                local_offset = local_offsets.get(source_offset)
                if local_offset is not None:
                    preparation.extend(
                        _prepare_floating_parameter(
                            source_offset, local_offset, info
                        )
                    )

            with _aggregate._GENERATION_LOCK:
                if _CURRENT_FLOAT_LOCALS is not None:
                    raise RuntimeError("nested floating Pascal bridge generation")
                _CURRENT_FLOAT_LOCALS = local_offsets
                try:
                    lines, reason = original_bridge(routine, resolver)
                finally:
                    _CURRENT_FLOAT_LOCALS = None

            if lines is None:
                return None, reason

            frame_line = "        link.w  %a6,#0"
            save_line = "        movem.l %d2-%d7/%a2-%a5,-(%sp)"
            try:
                frame_index = lines.index(frame_line)
                save_index = lines.index(save_line, frame_index + 1)
            except ValueError as error:
                raise RuntimeError(
                    "generated Toolbox bridge has an unexpected prologue"
                ) from error
            lines[frame_index] = f"        link.w  %a6,#-{local_bytes}"
            lines[save_index + 1 : save_index + 1] = preparation
            return lines, reason

        _aggregate._is_supported_stack_parameter = is_supported_parameter
        _aggregate._is_supported_stack_result = is_supported_result
        _aggregate._stack_push = stack_push
        _aggregate._reserve_stack_result = reserve
        _aggregate._bridge_routine = bridge
        _base._collect_stack_result = collect
        _INSTALLED = True


__all__ = ["install"]
