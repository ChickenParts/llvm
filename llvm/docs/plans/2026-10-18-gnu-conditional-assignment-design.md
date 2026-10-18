# Issue 184: conditional bitfield assignment design

## Evidence and reproduced failure

The archived NeXT reference is `NeXTMach/mk-108.1/next/pmap.c`. Its `PTE(pte, field)` macro at lines 115–117 expands to a conditional between `pt3_040_entry` and `pt2_030_entry` fields. The macro is assigned at lines 1573–1602 and 1643. In `next/pmap.h`, `cm` is a `u_long` bitfield of width 2 in `pt3_040_entry` and width 1 in `pt2_030_entry` (lines 86–119). The compiler must keep the selected arm's bitfield designator through the store; making a pointer or merged lvalue for the conditional would lose the per-arm bitfield layout.

`conditional-bitfield-repro.c` is a source-independent reduction. Clang from `/mnt/build/llvm/ce-arm-validation-20261011/bin/clang` rejects it with `expression is not assignable`, both with default GNU C mode and with `-fgnu-lvalue-casts`. The current conditional-expression AST converts both bitfield arms to rvalues, so the existing cast-lvalue extension does not apply.

## Proposed language mode

Add default-off `-fgnu-conditional-lvalues` (and its automatically paired `-fno-` form). It enables this behavior in C and Objective-C only; C++ and Objective-C++ keep their existing rules even if the flag is passed. Keep it independent of `-fgnu-lvalue-casts`.

Initially recognize only a direct, parenthesized ordinary `?:` expression used as the left operand of simple `=`. Do not make general C conditional expressions lvalues. Leave compound assignments, prefix/postfix increment/decrement, address-of, GNU omitted-middle `?:`, and conditional expressions in other contexts unchanged. The archived `pmap.c` uses simple assignments for these conditional destinations; a wider lvalue feature would add behavior without evidence from this case.

Accept only two modifiable scalar object lvalues with the same canonical type and top-level qualifiers. Preserve matching `volatile`; reject const-qualified arms, atomic types, mismatched types or qualifiers, and non-object/non-lvalue arms. Bitfields are supported, including arms with different declared widths when their declared type matches. This admits the archived `cm` fields while rejecting cases where there is no single assignment type. Explicit casts that make an arm a prvalue are not treated as designators.

For an accepted assignment, evaluate the RHS exactly once before evaluating the condition, matching the old cc31.1 `build_modify_expr` behavior identified for this use. Then evaluate the condition once, evaluate only the selected arm (including its base/index side effects) once, and perform one ordinary assignment through that arm. The ordinary assignment conversion and bitfield store must use the selected arm's own type and width. The assignment expression yields the normal assignment value for the common arm type.

## Sema and AST/codegen shape

Add the flag to `clang/include/clang/Basic/LangOptions.def` and `clang/include/clang/Options/Options.td`, following the existing `-fgnu-lvalue-casts` pattern. In `clang/lib/Sema/SemaExpr.cpp`, recognize the conditional LHS in `Sema::CreateBuiltinBinOp` before ordinary modifiable-lvalue validation rejects it. Strip only parentheses and implicit conditional value conversions when recovering the original true/false arm expressions; validate those original designators and their types before building the special form.

Represent the assignment as a `PseudoObjectExpr`, following the existing GNU cast-assignment helper. Its first semantic expression is an `OpaqueValueExpr` bound to the RHS, so codegen evaluates the RHS once first. Its result semantic expression is a normal `ConditionalOperator` whose true and false expressions are separate ordinary `BO_Assign` nodes using the original arm lvalues and the shared RHS opaque value. The conditional branches therefore execute only one arm's normal assignment and bitfield store. Keep the source-facing syntax as the original assignment expression.

This reuses `EmitPseudoObjectRValue` sequencing and ordinary conditional/assignment codegen; no new AST node or custom LLVM IR lowering should be needed. In particular, do not codegen a merged conditional lvalue: branch assignment expressions let existing bitfield lowering retain each field's width and address.

## Mechanical tests

Add Sema/driver checks for: default rejection; success with the new flag; `-fno-gnu-conditional-lvalues`; C and Objective-C enablement; unchanged C++ and Objective-C++ behavior; same-type acceptance; and rejection of const, mismatched-type/qualifier, non-lvalue, aggregate, and atomic arms. Also check that `-fgnu-lvalue-casts` alone does not enable this feature.

Add a standalone native runtime test under `clang/test/CodeGen`, run at `-O0` and `-O2`, without NeXT headers or sources. Use two records with neighboring fields and selected bitfields of widths 1 and 2. Make the RHS, condition, and arm accessors record an event sequence and call counts. Assert RHS runs first and once, condition runs second and once, only the selected accessor runs once, exactly the selected bitfield changes with its own width's truncation, and neighboring/unselected fields stay unchanged. Exercise both condition outcomes.

## Ownership and risks

Expected implementation files are `clang/include/clang/Basic/LangOptions.def`, `clang/include/clang/Options/Options.td`, `clang/lib/Sema/SemaExpr.cpp`, `clang/docs/LanguageExtensions.md`, and new tests under `clang/test/{Sema,Driver,CodeGen}`. CodeGen/AST changes should be unnecessary unless PseudoObject semantics cannot preserve the requested ordering.

The intentional RHS-before-condition order is a historical opt-in rule, while ordinary C leaves the relative evaluation order of assignment operands unspecified. Keep the option default-off and gate it out of both C++ modes. Recovering the original arms from Clang's already-converted conditional AST is the main Sema risk; only implicit conversions introduced for the conditional may be stripped, and bitfield object kind/type must be revalidated on the recovered arm. Runtime coverage at two optimization levels protects the ordering and one-store contract.
