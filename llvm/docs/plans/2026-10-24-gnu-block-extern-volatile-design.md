# Bounded GNU block-extern volatile qualification

## Problem and evidence

Unchanged `libc-34.1/libc/ANSI_TEST.c` includes a header declaring
`extern int errno`, then its `kludge` function declares
`extern volatile int errno`. This is the remaining compiler error in the
mandatory original ANSI declaration checker for #217. No original source or
header change is authorized. The existing `-fgnu-object-redecl-qualifiers`
mode currently supports a separate file-scope const-definition case and
explicitly does not cover this volatile case.

The pinned m68k GCC 1.36-derived `cc1` accepts the exact reduced declaration
shape at O0 and O1. Twelve authored probes ran at both levels: all 24 compiler
exits are zero; optimized read/write/read assembly retains the three accesses.
The legacy compiler accepts broader shapes too; this proposal deliberately
does not implement all of them. Source inspection locates the old block-scope
extern path in `cc-31.1/cc/c-decl.c` and type comparison in `c-typeck.c`.

Evidence: `/mnt/build/llvm/next217-archive-20261024/QUALIFIER-ORACLE.json` and
`qualifier-oracle-final/results/`. The extracted compiler hash is
`498cd83c165bdc7d6e72bb10e3019b315c252972c5a884b88f7d6a36881bbcdb`;
all twelve extracted input files match the host's preprocessed inputs. The
first harness attempt left a comment in `.i` input and failed parsing; it is
not used as qualifier evidence. Normalization uses the maintained preprocessor
through Ninja; it changes only our authored probes, never original sources.

## Proposed rule

Extend the existing default-off mode; add no new compiler flag. Preserve its
existing const-definition rule. Add a separate Sema predicate requiring:

- C or Objective-C, the option enabled, and neither pedantic mode active.
- A visible prior file-scope `extern` with external linkage, declaration only,
  and an unqualified type.
- A new block-scope `extern` with external linkage, declaration only, whose
  type differs only by adding top-level `volatile` to exactly the same type.
- The previous declaration is visible for merging; a prior incompatible
  declaration in the same block cannot activate this exception.

Keep the new block declaration volatile and the original file declaration
unqualified. This must produce volatile LLVM accesses inside that block and
ordinary accesses through the original declaration outside it. Do not drop
volatile, change storage, create a definition, or change any ABI/layout.

Default mode, C++, pedantic mode, reverse qualifier direction, const-only block
changes, definition/tentative-definition predecessors, nested pointer qualifier
changes, base-type changes, non-CV qualifier changes and unrelated linkage
conflicts retain existing behavior. The flag is selected only for original
ANSI_TEST in the archive targets after the extension is qualified.

## Validation and alternatives

Sema tests cover the positive case plus those boundaries and repeated block
declarations. CodeGen tests at O0/O1 verify volatile loads/stores inside the
block and nonvolatile references before/after it. Existing mode tests and
driver rejection for C++ remain. Then build the unchanged full ANSI_TEST with
`-femit-all-decls`, verify its required standard function references, and
resume original archive/IND_LIST/indr and guest runtime qualification.

Patching the original errno declarations is outside the authorized scope.
Inventing an ANSI whitelist or substituting an old-compiler object would
bypass the maintained LLVM declaration probe. Keeping current compiler
behavior is valid but leaves this original archive gate blocked. The proposed
opt-in extension retains source identity and checks the intended accesses.

## Approval

Bryce approved “Extend existing mode (Recommended)” on 2026-10-24 after reviewing
this scoped proposal. Implementation and regression/runtime validation remain
required; approval does not broaden the rule to the other legacy oracle cases.
