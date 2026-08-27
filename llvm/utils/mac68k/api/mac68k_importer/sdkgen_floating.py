#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Install classic Pascal ``Real`` and ``Double`` stack-result bridges."""

from __future__ import annotations

from . import sdkgen as _base
from . import sdkgen_aggregate as _aggregate

_INSTALLED = False


def _is_supported_floating_result(info: _base.TypeInfo) -> bool:
    return info.kind == "float" and info.size in {4, 8}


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


def install() -> None:
    """Extend the aggregate bridge layer without weakening its exclusions."""

    global _INSTALLED
    with _aggregate._GENERATION_LOCK:
        if _INSTALLED:
            return

        original_is_supported = _aggregate._is_supported_stack_result
        original_reserve = _aggregate._reserve_stack_result
        original_collect = _base._collect_stack_result

        def is_supported(info: _base.TypeInfo) -> bool:
            if info.kind == "float":
                return _is_supported_floating_result(info)
            return original_is_supported(info)

        def reserve(info: _base.TypeInfo) -> list[str]:
            if info.kind == "float":
                return _reserve_floating_result(info)
            return original_reserve(info)

        def collect(info: _base.TypeInfo) -> list[str]:
            if info.kind == "float":
                return _collect_floating_result(info)
            return original_collect(info)

        _aggregate._is_supported_stack_result = is_supported
        _aggregate._reserve_stack_result = reserve
        _base._collect_stack_result = collect
        _INSTALLED = True


__all__ = ["install"]
