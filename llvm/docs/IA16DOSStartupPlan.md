# Bounded IA-16 DOS startup qualification (#316)

This document records the bounded startup implementation and qualification
for [LLVM #316](https://github.com/ChickenParts/llvm/issues/316)
and [ChickenDOS #169](https://github.com/ChickenParts/ChickenDOS/issues/169).

The initial source audit reviewed `libgloss/ia16/dos-models-crt0.S` from
`ChickenParts/ia16-newlib` at `903835101aa906fb474aaca7a702d836dcf0299d`,
SHA-256 `b100a3fe93420de19e7ae09de886b7b8b16cb66356e8fd38475ee8ba4626d61e`.
It matches the file at runtime revision `259e74f44fd779df21198f8dc92fedd44cce69f1`.
The [published consumer analysis](https://github.com/ChickenParts/chickendos-evidence/blob/431263d9758098b2909340b57564034af388373a/planner-resources-20261114/startup-analysis.json)
contains the initial source observations.

## Implemented contract

There are five Clang DOS runtime profiles: tiny, small, medium, compact and
large. `huge` is a pointer qualifier/address space, not a sixth model profile.
Do not treat an unrecognized memory-model string as a large-model alias.

All five profiles use a bounded register-only preflight before block resizing,
BSS clearing, environment copying or argument/environment vector construction. It validates
the DOS 3+ trailer count and bounded path terminator, environment terminators
and entry count, PSP tail length and CR, argument count, segment ranges and
checked stack-cost arithmetic. DOS 2 path omission and null-environment
semantics are preserved in the reference contract.

An empty environment is valid only when its first two bytes are NUL. A leading
empty entry followed by later strings is malformed and is refused. The Ruby
reference preserves the assembly parser's backslash behavior before argument
separators and at the PSP carriage return.

The default limits are 4096 environment bytes and 128 nonempty entries, 260
program-path bytes including NUL, a 126-byte PSP tail and 64 argument pointers
including `argv[0]`. The default startup reserve is 1024 bytes; the first
interrupt-frame minimum is 128 bytes. The accounting includes copied strings,
near and far pointer vectors, parser scratch, `main` arguments, profile-specific
near/far call frames and null-environment padding. Tiny uses the verified
`__heap_end_minimum` stack floor; MZ layouts use their linker-provided near-data
floor. Offset zero represents a 64KB stack top for the MZ profiles.

Insufficient space or malformed input returns status 255 before startup
mutates BSS or builds vectors. If the incoming stack is too small even for
the first DOS interrupt, startup reports the refusal on its own loaded
emergency stack. The startup reserve covers the accounted startup path and
the call to `main`. Applications must still size their stack for their
constructors, callbacks, and interrupt requirements.

## Qualification evidence

The named `test-ia16-dos-startup` Ninja target builds and runs each of the five
profiles through a genuine FreeDOS 1.4 `EXEC` parent. The guest pathname is 88
bytes including NUL, produced from eight nested DOS 8.3 directories. The
parent verifies ordinary quoted/escaped arguments, maximum environment and
PSP tail inputs, `argv[0]`/`envp`, constructor stack sampling, and cleared BSS
with an untouched stack-floor sentinel. It also passes a malformed leading-
empty environment and requires status 255 with both sentinels unchanged. For
each model it verifies an exact stack fit and a one-byte-larger reserve refusal
with both sentinels preserved.

In a second FreeDOS lane, a test entry shim supplies a guarded environment
with 4096 bytes of variables and a controlled program-path trailer. All five
models accept 260 stored bytes including NUL and refuse 261 with status 255
and intact BSS, stack-floor, and environment guards. A separate tiny COM
test constrains the child's DOS allocation to less than 64KB and verifies
refusal with the adjacent parent-owned DOS block intact.

The Ruby reference covers DOS 2 behavior and the segment-wrap and
arithmetic-wrap controls. The guest runs use FreeDOS 1.4. The generated manifest
pins LLVM and Newlib revisions, compiler/linker and qualification tool hashes,
runtime and fixture sources, per-profile objects, linker maps and images, and
the FreeDOS image and kernel. Default-configuration link maps assert that the
tiny floor tracks `__heap_end_minimum` and MZ floors track `__stack_start`,
with the default reserve and top encoding intact. Boundary guests use a
computed floor to exercise exact fit and refusal.

The shared IA-16 DOS SDK was rebuilt from
[Newlib `ddef4074`](https://github.com/ChickenParts/ia16-newlib/commit/ddef4074df43c4510799aeb8f796470c6c7a5e0f)
with Clang `c8348cccf9c3`. The installed SDK passed both the compiler-driver
link and direct LLD link guest tests for each memory model.

## Acceptance

- [x] Ruby reference and named Ninja targets cover exact fit, one-past input
  limits, segment wrap, environment/path trailer, quote/backslash parsing,
  and combined profile costs.
- [x] Before-copy preflight and linker stack-floor configuration are
  implemented for all five profiles; maps and 8086 objects are built in the
  qualification target.
- [x] Genuine FreeDOS 1.4 EXEC qualification covers normal arguments, the
  88-byte pathname, maximum environment/tail, exact fit, and one-byte-over
  refusal with untouched BSS/stack sentinels for all five profiles.
- [x] All five FreeDOS path-boundary guests verify the exact 260-byte trailer
  and 261-byte refusal with guards. The tiny low-memory guest verifies that
  refusal preserves an adjacent DOS allocation.
- [x] Constructor stack is sampled before `main`; this measures the tested
  fixture's startup path and does not bound arbitrary application callbacks.
- [x] Rebase the runtime and qualification sources into their canonical
  branches, rebuild the five sysroots, and verify the installed SDK.
