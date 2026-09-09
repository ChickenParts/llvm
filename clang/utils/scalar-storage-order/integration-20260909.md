# SSO integration checkpoint — 2026-09-09

The integration starts from `9dee120ba793` and merges correctness
`d8515d15d2ac` plus final audit `fe734dcb920f`. The earlier March SSO
implementation was removed before merging to avoid duplicating hooks.
The later single-byte constant regression is retained; the consolidated
constant converter explicitly returns integer objects of eight bits or less
unchanged.

`ec26ff9d0838` and `7ed83dc1b90f` have identical trees, so the old
final-validation history does not need a separate merge. Source-export-only
tips were omitted. Both correctness and audit PCH regression suites are
retained, with the latter named `scalar-storage-order-default.c`.

## Materialization

The documentation, diagnostic/option tables, language options, pragma parser,
attribute subject checking, driver forwarding and constant generation are
folded into their normal source files. The remaining nine complex translation
units retain the existing macro interposition semantics, but their backing
source and helper fragments are expanded textually into the real `.cpp`
files. This exposes upstream code to subsequent three-way merges without
rewriting the feature behavior. Removing the remaining macro interposition is
a separate refactor; edits around occurrence-counted hooks require care.

The historical folding scripts were inspected before use. The diagnostic
fold was corrected to preserve the shared warning group and Sema component
scope. No script modified branch references.

## Checks actually run

- `git diff --check`: passes for the materialization changes.
- `bash -n clang/utils/scalar-storage-order/run-tests.sh`: passes.
- Existing `/mnt/build/llvm-build/bin/clang-tblgen`: Sema diagnostic generation
  and attribute class generation pass against this tree.
- Existing `/mnt/build/llvm-build/bin/llvm-tblgen`: option parser generation
  passes against this tree.
- A mechanical comparison verified that all nine complex translation units
  exactly match textual expansion of their committed wrapper inputs, modulo
  trailing whitespace and materialization boundary comments.

No full Clang build or lit runtime suite was run at this checkpoint. The
combined integration must run the assertions-enabled SSO suite together with
IA16/M68k tests after upstream conflict resolution. The correctness merge
also contains inherited upstream whitespace that `git diff --check` reports
relative to the older integration baseline; that is separate from the clean
materialization diff.
