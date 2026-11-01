# Original GNU Objective-C frontend semantics for AppKit

Status: proposed; no new compiler behavior is implemented or enabled.
Tracker: #280. Baseline compiler: 52dbf1b91dcd; overlay: b74d5470185d.

## Established differences

The archived ccplus-32/cc/objc-actions.c provides concrete semantic evidence:

- Runtime setup declares `id objc_getClass()` and `id objc_getMetaClass()` even
  without an imported runtime header. AppKit CustomObject, CustomView and
  WindowTemplate rely on these declarations. Clang presently treats their calls
  as implicit functions returning int. Suppressing conversion diagnostics would
  not establish correct return ABI and is not the proposed fix.
- `build_ivar_reference` interprets class-method instance-variable references
  through the current instance type. Constructors routinely assign a newly
  created instance to `self`, then initialize its fields in a class method.
  Modern Clang rejects those references and types class-method self as Class.
- `is_public` allows a class's own implementation to access its instance fields
  through C helper functions inside that implementation. The current Responder
  and Text helper functions fail modern protected-access checks. This is not
  evidence that arbitrary cross-class private access should be permitted.

The existing frontend option `-fno-objc-infer-related-result-type` is currently
ignored by the driver. Forwarding it with `-Xclang` compiles Button and Cursor
unchanged; other constructors reveal the independent self/ivar rules above.
This existing option is separate from the proposed new mode.

## Alternatives

1. Repair each archived constructor/helper and add runtime imports. This changes
   original sources extensively and loses direct compiler compatibility evidence.
2. Suppress pointer/access diagnostics or force runtime headers. This does not
   establish field addressing, return ABI or the archived compiler's behavior.
3. Add one default-off `-fnext-legacy-objc` mode with narrowly specified original
   semantics. This is recommended for unchanged-source qualification.

## Proposed contract

Only Objective-C without ARC or C++ may enable this mode. Ordinary compiler
defaults and Objective-C++ remain unchanged. Enabling it with ARC is rejected.

Class-method self has the historical object-compatible type, retaining the
current self value and pointer calling convention. Direct instance-variable
references in those methods use the current interface's genuine instance layout
and self value. The mode does not prove that a program has replaced a Class
object with an instance before accessing fields, and must not manufacture one.
Explicitly typed unrelated object conversions remain diagnosed normally.

The active implementation context may access its own fields from its C helpers,
matching the archived implementation-context check. This does not grant access
to fields belonging to an unrelated class. Inheritance and categories require
reduced archived-compiler controls before broadening the exact rule.

The two historical class-lookup entry points receive object-returning implicit
declarations only when no visible declaration exists. Genuine visible
prototypes retain their checking and incompatible redeclarations remain errors.
Arguments follow the archived unprototyped/default-promotion rules. Codegen tests
must check the actual return convention, not merely diagnostic disappearance.

The external AppKit overlay opts in only for evidenced files. Original source
and headers remain byte-identical. Existing related-result inference control
remains explicit and no warning suppression is introduced by this design.

## Validation and limits

First record reduced positive and negative probes against the archived compiler
and current Clang: self reassignment/return, class-method field reads/writes,
helper access, unrelated private access, visible lookup prototypes, implicit
lookup calls, and category/inheritance boundaries. Add driver, Sema and CodeGen
regressions with default-off and Objective-C++/ARC controls. Qualify original
AppKit translation units and preserve actual warning output and input receipts.

This does not cover selector-address constant initializers, a local variable
named super, non-scalar lvalue casts, static object redeclarations, old CPP
`#ifdef 0`, AppKit linking, or runtime acceptance. Those differences require
separate reductions and explicit tracking; they are not silently accepted here.
