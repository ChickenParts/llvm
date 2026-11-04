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

- [x] Writer: reproduce missing imports, implement mapping/tables/fixups and
  usable Windows application layout, add positive/negative LLD tests.
- [x] Reader: parse imports and segment fixups, expose them to llvm-readobj,
  test malformed lengths, references, offsets and truncated records.
- [x] Build each feature privately using Ninja and shared generated headers
  and archives; do not alter the shared compiler during experiments.
- [x] Integrate by rebase; build C IA-16 direct-call and function-pointer
  fixtures, verify their actual relocation records and import identities.
- [x] Boot an owned headless Windows 95 OSR2 guest on a private overlay,
  demonstrate the imported calls and visible MessageBox, dismiss it and prove
  successful completion. Repeat with the imported far function pointer.
- [x] Review, push each commit, deploy tested code incrementally with Ninja,
  rerun shared-toolchain acceptance and report results on #295 before closure.

Use Terra 6.1 High implementation agents for the separate writer and reader
domains. Keep sources, builds, worktrees, VM overlays and evidence beneath
`/mnt/build/llvm/`. Preserve existing guests and other sessions' active files.
No program runtime limits, GUI windows, or Python helpers are needed.

## Qualified result (2026-11-04)

Integrated on `metachicken` and deployed compiler revision `ca8ea385762b` to the
canonical shared toolchain. The maintained `llvm/utils/ia16/ne-win16` recipe
builds both programs from source with Clang and LLD alone. Shared-toolchain
validation passed 39 IA-16 LLD tests and five focused NE-reader/Pascal tests;
the maintained `builtins` Ninja target also passed. This was focused validation,
not a claim that the entire LLVM test suite was run.

Both shared-built executables ran on retail Windows 95 OSR2. Each displayed the
expected MessageBox, returned successfully from it, emitted its distinct
`LLVM-NE295-DIRECT-PASS` or `LLVM-NE295-INDIRECT-PASS` serial marker and exited
through KERNEL.DOS3CALL. The second executable contains an actual indirect
`lcallw` through the imported far pointer. The owned headless guest was stopped
and reaped after qualification. `llvm-readobj` and `llvm-objdump` successfully
reported both executables and their import fixups.

Acceptance uncovered and fixed two separate IA-16 Pascal ABI bugs: reversing
argument order had also reversed the legalized pieces of far pointers, and BX
was incorrectly treated as preserved across foreign Pascal calls. Parameter
groups now reverse while their pieces retain order; Pascal calls preserve
SI/DI/BP and treat BX as scratch. Regression coverage includes tiny, small,
medium, compact and large memory models and both callers and callees.

The NE writer also reserves imported-name offset zero. Although the published
format describes table offsets without requiring this reservation, the tested
Win95 loader otherwise bound KERNEL calls to its invalid-dynamic-link stub.
The reader remains permissive of existing binaries using offset zero. Independent
reader qualification covered all 375 sampled retail NE files and 1,000 seeded
malformed-input mutations without crashes, including fixups spanning initialized
data and its zero-filled tail.

Output SHA-256 values:

- `direct.exe`: `bc7a56d38e8859f124d1120cc73177f7e69596307a59bb1fea39f1c1f72752ad`
- `indirect.exe`: `e0acf16664dfb28d070705918138fc82ab3bb27d256e7d936548cc572807a984`
