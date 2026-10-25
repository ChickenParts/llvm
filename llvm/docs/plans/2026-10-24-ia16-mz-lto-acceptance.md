# IA16 small-model DOS MZ LTO acceptance (#243)

## Root cause and maintained changes

LTO emits function sections even when the ordinary native recipe did not.
The runtime script's broad `.text.*` match accidentally absorbs zero-sized
SEGELF companion metadata; the resulting `main!` value triggers its existing
non-SEGELF assertion. The newlib script excludes names ending in `!` or `&`
from that wildcard and retains startup/init/exit fragments with `KEEP`, because
their fall-through edges are invisible to section GC. No original consumer
sources or installed frozen scripts were patched.

The separate Clang change persists IA16 memory-model ABI metadata in bitcode.
That change alone does not repair the MZ assertion. It retains explicit and
default tiny/small/compact/large values rather than hardcoding small.

Source changes:

- LLVM `40bed5991ca1`: IA16 `target-abi` module flag and regression tests.
- LLVM `88c2a73b5685`: true-MZ companion-origin and rejection tests; corrected
  FullLTO ABI-conflict fixtures. No mixed-model ThinLTO diagnostic claim.
- ia16-newlib `b9267a51fa66b72e18ed5d420dcf1b79b890ebb1`: script and
  maintained build/guest fixtures under `libgloss/ia16/tests/mz-lto/`.
- ia16-newlib `8b2d91364334e4180bff5a76f965d434b579540e`: default-off
  `--regenerate-small-linker-script` in the existing Ruby/Ninja packaging helper.
  It pins the template hash and `sh TEMPLATE -nostdlib -mclang-runtime`
  command and preserves the tiny script and unchanged baseline files.

## Compiler and generic runtime verification

The feature compiler passes 77 related IA16 tests and all four focused tests.
After rebase integration, the shared compiler was incrementally rebuilt to
`88c2a73b5685` using Ninja, including its maintained IA16 builtins target.
All four focused tests pass on that shared build too:

```sh
/mnt/build/llvm/metachicken-llvm/bin/llvm-lit -v \
  /mnt/build/llvm/metachicken-source/clang/test/CodeGen/X86/ia16-target-abi-module-flag.c \
  /mnt/build/llvm/metachicken-source/lld/test/ELF/lto/ia16-target-abi-conflict.ll \
  /mnt/build/llvm/metachicken-source/lld/test/ELF/ia16-mz-companion-origins.test \
  /mnt/build/llvm/metachicken-source/clang/test/Driver/ia16/emulated-tls-lto.c
```

The packaging helper passes 8 tests / 64 assertions. It rebuilds the CPU helper
from source, reconstructs the two 46-member archives from verified original
objects, stages queried compiler-rt builtins and generates the selected small
script through Ninja. Every archive member's name, order and bytes match the
qualified #241 archive; outer archive metadata/hashes differ. The CPU object
is byte-identical to #241, and the tiny linker script is unchanged. This is
an incremental runtime release, not a full newlib rebuild or fresh acceptance
of every earlier CPU-classifier case.

Generic native/FullLTO/ThinLTO programs execute constructors, cross-unit TLS,
newlib file I/O, cleanup and destructors with DOS exit 0. A separate FullLTO
case returns DOS exit 23 after cleanup. The unused cross-unit function remains
in native output and is eliminated in both LTO outputs. DOSBox-X runs headless
with `--silent`, dummy video/audio and CPU 8086; guest START/DONE markers,
output and DOS status receipts are checked separately from host exit.

The final staged-prefix executables are byte-identical to these guest-tested
images. Relinks use its installed script, libraries, CRT and headers plus the
existing frozen `7c0a6c568bd6` compiler/header/builtins handoff. The older frozen
compiler and candidate compiler produce identical outputs for all four cases.
No second 425 MB compiler snapshot or redundant guest rerun was needed.

## Actual Preen consumer

Replay pins CPU presentation draft
`1e3d2ef1f50d56f30e64a18b50f40d9ab3d64a0d`, upstream Preen
`eeb2243eee6556311d17677d0fbe95ffda595892` and exactly the recipe's eight
translation units. Native code is 66,064 bytes: 528 bytes above the segment
limit. FullLTO is 63,728 bytes; ThinLTO is 64,448 bytes. Their complete MZ
files are 68,576 and 69,296 bytes respectively; the segment limit is distinct
from whole-file size.

| Mode | EXE SHA-256 |
| --- | --- |
| FullLTO | `876e5bc7727642182cb6ca9d223f8efd9c5eb731724035019319e864c476fd52` |
| ThinLTO | `7fa246262e1090fd4ba5288e733443461fec9750dcb5fc15bee94ae6855889ae` |

Each passes headless DOS `--help` (106-byte stdout, exit 0), `--no-logo`
(408-byte stdout, exit 0) and invalid-option (empty stdout, exit 2) checks.
Invalid-option stderr text was not captured; no UI/rendering claim is made.
The final staged package and frozen compiler reproduce both EXEs exactly.
The consumer owner's active, dirty CPU branch was left untouched.

An earlier nine-unit experiment accidentally included the prepared but unused
`cpu.c` and produced 66,800 native code bytes. Its parent-directory report is
diagnostic only; the exact-eight-unit replay is authoritative. LTO removed the
extra unused unit, so its LTO outputs matched; native overflow claims here use
only the corrected eight-unit recipe.

## Artifacts and limits

- Runtime prefix: `/mnt/build/llvm/issue243-runtime-script-candidate`;
  its historical staging name is retained after sealing. Published contents
  are read-only; do not patch this prefix.
- Companion: `/mnt/build/llvm/issue243-runtime-script-candidate.json`.
- Maintained Ninja plan and seal: `/mnt/build/llvm/issue243-runtime-script-rebuild/`.
- Root generic receipts, final installed-script rebuild and sealing helper:
  `/mnt/build/llvm/issue243-validation-20261024/`.
- Exact Preen replay and guest receipts:
  `/mnt/build/llvm/chickendos-preen-cpu-lto-replay-20261024/exact-eight-unit-replay/`.

Bounded scope: compiler-generated 8086 near small-model MZ inputs using the
maintained recipe. The original `main!`/`environ!` guards, binary output layout
and 64 KB bounds remain. No generic NOLOAD metadata sink was added. Arbitrary
positive-sized companion sections can still reach the binary script's existing
discard rule; true-MZ rejection tests do not extend that script's contract.
No arbitrary SEGELF, far-model runtime, mixed-model ThinLTO diagnostic,
physical-hardware or UI acceptance is claimed.
