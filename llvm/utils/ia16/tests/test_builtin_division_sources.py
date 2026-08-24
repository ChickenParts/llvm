#!/usr/bin/env python3
"""Source-level regressions for the IA-16 64-bit division builtins."""
from __future__ import annotations

import random
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
BUILTINS = REPO_ROOT / "compiler-rt/lib/builtins/ia16"
WORD_MASK = 0xFFFF
VALUE_MASK = (1 << 64) - 1


def instructions(name: str) -> list[str]:
    result: list[str] = []
    for raw in (BUILTINS / name).read_text(encoding="utf-8").splitlines():
        line = raw.split("//", 1)[0].strip()
        if not line or line.endswith(":") or line.startswith("."):
            continue
        result.append(" ".join(line.split()))
    return result


def contains_sequence(haystack: list[str], needle: list[str]) -> bool:
    return any(
        haystack[index : index + len(needle)] == needle
        for index in range(len(haystack) - len(needle) + 1)
    )


def split_words(value: int) -> list[int]:
    return [(value >> shift) & WORD_MASK for shift in range(0, 64, 16)]


def join_words(words: list[int]) -> int:
    return sum(word << shift for word, shift in zip(words, range(0, 64, 16)))


def carry_safe_negate(words: list[int]) -> list[int]:
    result: list[int] = []
    carry = 1
    for word in words:
        total = ((~word) & WORD_MASK) + carry
        result.append(total & WORD_MASK)
        carry = total >> 16
    return result


def old_neg_adc_chain(words: list[int]) -> list[int]:
    """Model the former NEG/ADC/NEG sequence, including its lost carry."""
    result = list(words)
    operand = result[0]
    result[0] = (-operand) & WORD_MASK
    carry = int(operand != 0)
    for index in range(1, len(result)):
        operand = (result[index] + carry) & WORD_MASK
        result[index] = (-operand) & WORD_MASK
        carry = int(operand != 0)
    return result


class IA16DivisionBuiltinSourceTests(unittest.TestCase):
    def test_unsigned_helpers_do_not_overlap_saved_registers_with_locals(self) -> None:
        for name, allocation in (("udivdi3.S", 18), ("umoddi3.S", 10)):
            with self.subTest(name=name):
                body = instructions(name)
                for register in ("%si", "%di"):
                    self.assertNotIn(f"pushw {register}", body)
                    self.assertNotIn(f"popw {register}", body)
                self.assertIn(f"subw ${allocation}, %sp", body)
                self.assertTrue(
                    contains_sequence(
                        body, ["movw %bp, %sp", "popw %bp", "retw"]
                    ),
                    body[-8:],
                )

    def test_signed_helpers_use_one_full_width_twos_complement_chain(self) -> None:
        dividend = [
            "notw 4(%bp)",
            "notw 6(%bp)",
            "notw 8(%bp)",
            "notw 10(%bp)",
            "addw $1, 4(%bp)",
            "adcw $0, 6(%bp)",
            "adcw $0, 8(%bp)",
            "adcw $0, 10(%bp)",
        ]
        divisor = [
            "notw 12(%bp)",
            "notw 14(%bp)",
            "notw 16(%bp)",
            "notw 18(%bp)",
            "addw $1, 12(%bp)",
            "adcw $0, 14(%bp)",
            "adcw $0, 16(%bp)",
            "adcw $0, 18(%bp)",
        ]
        result = [
            "notw %ax",
            "notw %dx",
            "notw %cx",
            "notw %bx",
            "addw $1, %ax",
            "adcw $0, %dx",
            "adcw $0, %cx",
            "adcw $0, %bx",
        ]
        for name in ("divdi3.S", "moddi3.S"):
            with self.subTest(name=name):
                body = instructions(name)
                self.assertTrue(contains_sequence(body, dividend))
                self.assertTrue(contains_sequence(body, divisor))
                self.assertTrue(contains_sequence(body, result))
                self.assertFalse(any(line.startswith("negw ") for line in body))

    def test_negation_carries_across_ffff_middle_words(self) -> None:
        adversarial = 0xD8BCC894FFFF14A2
        expected = (-adversarial) & VALUE_MASK
        self.assertEqual(
            join_words(carry_safe_negate(split_words(adversarial))), expected
        )
        self.assertNotEqual(
            join_words(old_neg_adc_chain(split_words(adversarial))), expected
        )

        values = [
            0,
            1,
            0xFFFF,
            0xFFFFFFFF,
            0xFFFFFFFFFFFFFFFF,
            0x8000000000000000,
            0xFFFF0000FFFFFFFF,
            adversarial,
        ]
        generator = random.Random(0x1A16)
        values.extend(generator.getrandbits(64) for _ in range(4096))
        for value in values:
            with self.subTest(value=f"0x{value:016x}"):
                self.assertEqual(
                    join_words(carry_safe_negate(split_words(value))),
                    (-value) & VALUE_MASK,
                )


if __name__ == "__main__":
    unittest.main()
