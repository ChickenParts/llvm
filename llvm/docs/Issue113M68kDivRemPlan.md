# Issue #113: M68k long division plan

## Scope and ISA facts

Add M68020-and-later long-division register-pair support and use signed
32-bit divide/remainder for native i32 remainder and div/rem code generation.
Keep quotient-only selection on the existing encoding with `Dr == Dq`, which
preserves the #92 fix.

The Motorola M68000 Family Programmer's Reference Manual, §§4-92–4-95,
distinguishes two signed long forms. `DIVSL.L <ea>,Dr:Dq` divides the 32-bit
value in Dq and returns quotient in Dq and remainder in Dr (size bit 0).
`DIVS.L <ea>,Dr:Dq` uses the 64-bit dividend in Dr:Dq (size bit 1). The manual
limits these long forms to MC68020 and later. GNU binutils 2.45 assembles
`divsl.l %d3,%d0:%d1` as `4c43 1800`, disassembling it as
`divsll %d3,%d0,%d1`; this confirms the source pair order is Dr:Dq. The
existing multiply pair operand is Dq:Dr, so division must express its operand
order separately.

References:

- [Motorola M68000 Family Programmer's Reference Manual](https://www.nxp.com/docs/en/reference-manual/M68000PRM.pdf), §§4-92–4-95.
- GNU Binutils 2.45 `m68k-suse-linux-as` and `m68k-suse-linux-objdump` probe recorded during this work.

## Architecture

1. Add a division pair operand that parses and prints `Dr:Dq` independently
   of the existing multiply pair. Describe the signed native 32/32 result
   form (`DIVSL.L`) and the 64/32 pair form (`DIVS.L`) with explicit encoded
   register fields and M68020 feature predicates. Add the corresponding
   unsigned MC forms only where they share this exact pair machinery; unsigned
   remainder lowering is outside this change.
2. Model signed i32 divide/remainder as a two-result SelectionDAG operation.
   Tie Dq to the input dividend and quotient, and constrain Dr from aliasing
   Dq so the remainder cannot disappear when the quotient is unused. Lower
   i32 `SREM` and combined `SDIVREM` through the native 32-bit-dividend form.
   Preserve the existing scalar `SDIV` path and its `Dr == Dq` encoding.
3. Keep i32 signed remainder/divrem on the existing helper path before
   M68020. Document that divide-by-zero and signed `INT_MIN / -1` are LLVM
   undefined inputs; tests claim arithmetic correctness only for defined
   inputs.

## Regression coverage

- Extend M68k MC tests for signed pair encoding, decoding, source operand
  order, and rejection on M68000; retain quotient-only encoding checks for
  the #92 register alias. Cover unsigned pair MC forms if they are added.
- Add M68k CodeGen IR checks for signed remainder-only, quotient-only,
  quotient-plus-remainder, and register pressure with a live D0 value. Check
  native `divsl.l` selection on M68020+ and helper fallback on M68000.
- The independent guest differential harness covers defined positive and
  negative signed operands and survivor values. ROM relinking and any linked
  image size claim remain a separate acceptance step.
