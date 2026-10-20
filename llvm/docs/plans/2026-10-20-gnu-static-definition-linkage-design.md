# GNU static-prototype definition linkage (#196)

Status: user approved extending the existing opt-in mode on 2026-10-20.
Implemented in 9083d826d0a0. Sema, CodeGen, PCH, default-language controls,
and separate-object NeXT guest execution pass. The rebuilt original kernel
exports both providers and its strict link has no remaining linkage failures
for them. Image relocation and boot acceptance remain separate gates under
#82/#97/#210. The original kernel and generated sources remain untouched.

## Empirical contract

The archived GNU C1.36 compiler, SHA-256
`498cd83c165bdc7d6e72bb10e3019b315c252972c5a884b88f7d6a36881bbcdb`,
was executed in a fresh owned NeXT guest. Twelve runs cover four independent
inputs in default O0, default O1 and traditional mode. Every run exits zero.

```c
static int target(void);
int before(void) { return target(); }
int target(void) { return 41; }
```

In all three modes the unqualified definition emits `.globl _target`.
An explicitly static definition remains local. A caller-only static prototype
is accepted and emits a reference to the external assembly name without a
definition. An ordinary external definition remains public. This confirms the
provider/caller behavior needed by `sync_vp` and `fd_attach_com`, without source
changes or forced exports.

Evidence: `/mnt/build/llvm/next-batch-20261020/issue196-oracle.json`,
`linkage-guest-output/`, and the pinned `linkage-launch.json`. The guest runs a
retained kernel; it is only an original-compiler oracle, not a source-kernel boot.

## Recommended policy

Extend the existing default-off `-fgnu-static-redecl` mode to this missing
direction of GNU function-definition merging. Do not change ordinary C,
Objective-C defaults, C++/Objective-C++, or add a new option.

- Only a real file-scope C/Objective-C function definition with no explicit
  storage class can override earlier static function declarations.
- All usual function-type, calling-convention, attribute and redefinition
  checks still run. A prior definition, variable, method, template, declaration
  without a body, or incompatible function type does not qualify.
- An explicit static definition remains static. The mode's existing opposite
  direction (static definition after a prior external declaration) remains
  supported unchanged.
- The definition and its redeclaration chain acquire external linkage,
  including earlier function references and address constants. Invalidate
  linkage caches coherently; preserve the existing serialization/PCH contract.
- No function-name whitelist, alias, export list, missing-definition synthesis,
  header rewrite, or consumer source edit is allowed.

This can export other qualifying functions in a translation unit using the
positive option; that is the archived compiler's rule, not a special treatment
of the two reported names. Default behavior continues to inherit the earlier
static declaration's internal linkage.

The alternative is a separate default-off option for this direction, preserving
the narrower positive-option contract at the cost of another compatibility
switch. Source changes and forced-export workarounds are outside the authorized
source-preservation policy.

## Implementation and acceptance after approval

1. Add failing Sema/CodeGen controls for both provider patterns, earlier calls
   and address constants, caller-only references, explicit-static controls,
   conflicting types, prior definitions, negative/default option behavior and
   PCH/Objective-C handling.
2. In `clang/lib/Sema/SemaDecl.cpp`, capture eligibility before ordinary merging
   can inherit storage class, then apply the approved linkage rule only after
   ordinary declaration compatibility checks succeed. Follow the existing
   GNU static-redeclaration canonical-storage/cache treatment, accounting for
   every affected redeclaration.
3. Verify the new probes against the archived assembly bindings, and link a
   two-object provider/caller fixture. Retain strict C++ option rejection and
   ordinary explicit-declaration diagnostics.
4. Rebuild and requalify the matching original generator outputs with the final
   feature compiler. Attempt the complete strict original kernel link again;
   report any subsequent layout or relocation gap separately from image/boot
   acceptance.
