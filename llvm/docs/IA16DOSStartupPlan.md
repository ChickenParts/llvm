# Bounded IA-16 DOS startup qualification (#316)

This is a design and acceptance plan, not a demonstrated corruption report or
an implemented runtime contract. Consumer stack reservations must remain
unchanged until the runtime is qualified. Coordination: [LLVM #316](https://github.com/ChickenParts/llvm/issues/316)
and [ChickenDOS #169](https://github.com/ChickenParts/ChickenDOS/issues/169).

The reviewed startup is `libgloss/ia16/dos-models-crt0.S` from
`ChickenParts/ia16-newlib` at `903835101aa906fb474aaca7a702d836dcf0299d`,
SHA-256 `b100a3fe93420de19e7ae09de886b7b8b16cb66356e8fd38475ee8ba4626d61e`.
It matches the file at runtime revision `259e74f44fd779df21198f8dc92fedd44cce69f1`.
The [published consumer analysis](https://github.com/ChickenParts/chickendos-evidence/blob/431263d9758098b2909340b57564034af388373a/planner-resources-20261114/startup-analysis.json)
contains the pinned source observations; no oversized-environment guest test
was reported.

## Verified source scope

There are five Clang DOS runtime profiles: tiny, small, medium, compact and
large. `huge` is a pointer qualifier/address space, not a sixth model profile.
Do not treat an unrecognized memory-model string as a large-model alias.

Environment/trailer scans and subsequent stack copies/vector pushes have no
general before-copy stack-floor check in the reviewed source. The command
parser follows CR rather than validating the PSP length byte. These are
source-level missing checks, not proof of a valid launch corrupting memory.
Tiny requires an explicit verified image/heap-to-stack boundary; the MZ
profiles have linker stack boundaries after near BSS. Compact and large also
retain near vectors while building far-pointer vectors. Medium and large use
far call frames. One near-pointer accounting rule cannot cover all profiles.

## Proposed common preflight

- Bound environment and optional DOS 3+ trailer scans, validating terminators
  without segment-offset wrap. Preserve DOS 2 and null-environment semantics.
- Validate PSP command-tail length/CR and count arguments with the existing
  quote/backslash rules before writing strings or vectors.
- Compute copied bytes, rounding, near and far vectors, scratch/call frames
  and a configurable constructor/main/interrupt reserve with checked arithmetic.
  Compare combined cost against the actual entry stack and verified linker
  floor; account explicitly for a stack top represented as offset zero.
- Perform refusal checks before environment copying, vector pushes, BSS clear
  or memory-block resizing. Prefer a register-only preflight. Qualify the entry
  interrupt-frame minimum separately: even the initial DOS version query uses
  stack space before later checks.
- On malformed input, arithmetic overflow or insufficient space, propose the
  existing no-room exit status 255, without truncating inputs or entering
  constructors/main. Finalize and test this contract before consumers rely on it.

The reserve value and default, constructor peak, interrupt assumptions,
environment-allocation bounds and tiny boundary enforcement still require
implementation decisions and evidence. A reserve at constructor entry cannot
guarantee space at main after arbitrary callbacks. Account for heap growth as
well as the initial startup copy; do not silently reuse the old allocator gap
as a measured interrupt/constructor bound.

## Acceptance

- [ ] Implement a Ruby accounting/parser reference and a named Ninja test
  target for empty/ordinary, exact-fit/one-past, segment-wrap, many-entry,
  quote/backslash, path/trailer and combined-boundary cases.
- [ ] Implement the common before-copy preflight and linker configuration for
  every profile; verify executable maps and 8086 instruction compatibility.
- [ ] Use a genuine DOS parent EXEC harness and pinned DOS 2/DOS 3+ controls
  where those contracts remain supported. Validate argv/envp/program-name
  bytes and null terminators, combined limits, refusal status and untouched
  application data/stack-floor sentinels for all five profiles.
- [ ] Observe startup peaks before main. Post-main stack painting alone does
  not validate earlier copies, pointer vectors or constructor frames.
- [ ] Review, integrate by rebase, rebuild/stage the supported runtime, and
  publish supported bounds and exact qualification results before closure.
