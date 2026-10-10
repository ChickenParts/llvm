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

The M68060 User's Manual, §3.2 and Appendix C, distinguishes the two sizes:
the 32-bit `DIVSL.L` form is implemented, while 64-bit `DIVS.L`/`DIVU.L`
instructions are unimplemented integer instructions handled by the software
package. LLVM will select only the 32-bit form for i32 lowering; MC accepts the
64-bit encoding for M68020+ assembly, without claiming native M68060 execution.

The MC operand coverage in this change is bounded to the safe, unambiguous forms
currently represented by the pair operand classes: data-register direct,
address indirect, postincrement, predecrement, displacement, brief indexed, and
immediate. Absolute short and long are omitted because the current parser does
not distinguish their syntax for this operand and can truncate a long address
to 16 bits. The manual's long-format source table (§4-94) also lists
PC-relative and PC-indexed modes, which are architecturally legal but not
included by these pair MC records; it excludes address-register direct. The
table lists absolute forms as well, which remain omitted for the parser reason
above. Full 68020 memory indirect extensions are not represented by the current
M68k pair operand classes. The table's explicit addressing-mode entries are
used here rather than its surrounding "data alterable" wording, which does not
describe the listed PC-relative modes clearly.

Issue #115 extends this MC subset with explicit absolute widths using GAS-style
`:w` and `:l` suffixes, plus the legacy PC-relative displacement and brief-index
forms. Numeric absolute addresses are range-checked before their 16- or 32-bit
extensions are emitted; unresolved symbols receive `R_68K_16` or `R_68K_32`
relocations. PC-relative displacement symbols use `:w` and PC-index symbols use
`:b` to select the 16- and 8-bit relocations, while numeric values are checked
against those signed ranges. Address-register direct remains illegal. Full
68020 memory-indirect and scaled PC-index extensions remain outside this pair
operand expansion.

References:

- [Motorola M68000 Family Programmer's Reference Manual](https://www.nxp.com/docs/en/reference-manual/M68000PRM.pdf), §§4-92–4-95 (long-form addressing table §4-94).
- [Motorola M68060 User's Manual](https://www.nxp.com/docs/en/data-sheet/MC68060UM.pdf), §3.2 and Appendix C.
- GNU Binutils 2.45 `m68k-suse-linux-as` and `m68k-suse-linux-objdump` probe recorded during this work.

## Architecture

1. Add a division pair operand that parses and prints `Dr:Dq` independently
   of the existing multiply pair. Describe the signed native 32/32 result
   form (`DIVSL.L`) and the 64/32 pair form (`DIVS.L`) with explicit encoded
   register fields and M68020 feature predicates. Add the corresponding
   unsigned MC forms using the same pair machinery; unsigned remainder
   lowering is outside this change.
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
  order, all supported pair source modes, and rejection on M68000; retain
  quotient-only encoding checks for the #92 register alias. Test native 32-bit
  pair encoding on M68060 separately from the 64-bit forms.
- Add M68k CodeGen IR checks for signed remainder-only, quotient-only,
  quotient-plus-remainder, and register pressure with a live D0 value. Check
  native `divsl.l` selection on M68020/M68060 and helper fallback on M68000.
  Also cover remainder comparisons that must test Dr after division because
  DIVSL condition codes describe the quotient, and retain a narrow i16
  quotient/remainder regression.
- The independent guest differential harness covers defined positive and
  negative signed operands and survivor values. ROM relinking and any linked
  image size claim remain a separate acceptance step.
