# Win16 NE imports and executable acceptance (#295)

Implement the linker and object-reader work requested in #295. Keep compiler
inputs unchanged and use LLVM/Clang/LLD throughout. The user explicitly leaves
the import declaration interface to implementation judgment.

The selected design is a repeatable explicit NE import mapping from an ELF
symbol to a module and ordinal or procedure name. Symbols otherwise retain
normal undefined-symbol diagnostics. The writer emits module references,
length-prefixed imported names, and per-segment loader fixups. It preserves
the distinction between offsets, selectors and far pointers, and supports
internal references and additive fixups without applying ELF flat addresses
as Windows selectors. Validate field widths and output ranges rather than
truncating them. Application defaults must provide Windows API flags,
MULTIPLEDATA, automatic data/stack segments and expected Windows version.

The independent reader exposes the actual format tables and relocations to
llvm-readobj, including malformed-file diagnostics and checked file ranges.
Use published format documentation and independent generated fixtures;
do not derive export signatures or ordinals from Wine or ReactOS tables.

## Work

- [ ] Writer: reproduce missing imports, implement mapping/tables/fixups and
  usable Windows application layout, add positive/negative LLD tests.
- [ ] Reader: parse imports and segment fixups, expose them to llvm-readobj,
  test malformed lengths, references, offsets and truncated records.
- [ ] Build each feature privately using Ninja and shared generated headers
  and archives; do not alter the shared compiler during experiments.
- [ ] Integrate by rebase; build C IA-16 direct-call and function-pointer
  fixtures, verify their actual relocation records and import identities.
- [ ] Boot an owned headless Windows 95 OSR2 guest on a private overlay,
  demonstrate the imported calls and visible MessageBox, dismiss it and prove
  successful completion. Repeat with the imported far function pointer.
- [ ] Review, push each commit, deploy tested code incrementally with Ninja,
  rerun shared-toolchain acceptance and report results on #295 before closure.

Use Terra 6.1 High implementation agents for the separate writer and reader
domains. Keep sources, builds, worktrees, VM overlays and evidence beneath
`/mnt/build/llvm/`. Preserve existing guests and other sessions' active files.
No program runtime limits, GUI windows, or Python helpers are needed.
