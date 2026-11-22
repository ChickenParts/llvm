# Bounded IA-16 DOS startup qualification (#316)

This document records the bounded startup implementation and private
qualification for [LLVM #316](https://github.com/ChickenParts/llvm/issues/316)
and [ChickenDOS #169](https://github.com/ChickenParts/ChickenDOS/issues/169).
It does not claim that a valid launch had previously corrupted memory.
Consumer stack reservations remain unchanged.

The reviewed startup is `libgloss/ia16/dos-models-crt0.S` from
`ChickenParts/ia16-newlib` at `903835101aa906fb474aaca7a702d836dcf0299d`,
SHA-256 `b100a3fe93420de19e7ae09de886b7b8b16cb66356e8fd38475ee8ba4626d61e`.
It matches the file at runtime revision `259e74f44fd779df21198f8dc92fedd44cce69f1`.
The [published consumer analysis](https://github.com/ChickenParts/chickendos-evidence/blob/431263d9758098b2909340b57564034af388373a/planner-resources-20261114/startup-analysis.json)
contains the pinned source observations; no oversized-environment guest test
was reported.

## Implemented contract

There are five Clang DOS runtime profiles: tiny, small, medium, compact and
large. `huge` is a pointer qualifier/address space, not a sixth model profile.
Do not treat an unrecognized memory-model string as a large-model alias.

All five Clang DOS profiles—tiny, small, medium, compact and large—now use a
bounded register-only preflight before block resizing, BSS clearing,
environment copying or argument/environment vector construction. It validates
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
mutates BSS or builds vectors. The stack reserve describes the startup path
through constructors and the `main` call frame; it is not a guarantee for
arbitrary application, callback or interrupt stack use. Consumer source and
stack reservations were not changed.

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

The Ruby reference tests the exact 260-byte program-path limit and one byte
over for all five models, along with the other parser and stack boundaries.
The current FreeDOS guest proves the real 88-byte path case; it does not claim
that this image generated a 260-byte DOS trailer. DOS 2 behavior is likewise
covered by the reference tests, not by a DOS 2 guest. The generated manifest
pins LLVM and Newlib revisions, compiler/linker and qualification tool hashes,
runtime and fixture sources, per-profile objects, linker maps and images, and
the FreeDOS image and kernel. Default-configuration link maps assert that the
tiny floor tracks `__heap_end_minimum` and MZ floors track `__stack_start`,
with the default reserve and top encoding intact. Boundary guests use a
computed floor to exercise exact fit and refusal.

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
- [x] Constructor stack is sampled before `main`; this measures the tested
  fixture's startup path and does not bound arbitrary application callbacks.
- [ ] Review, rebase into the canonical integration branch, rebuild/stage the
  supported runtime, and publish the supported bounds before closing #316.
