# Local data MZ companion acceptance (#183)

Repair revision: `f5ec8ad1b430`, integrated on `metachicken`, 2026-10-20.
The consumer and its original kernel/loader require no workaround.

## Cause and repair

The near-word relocations refer to the named local `target_marker` and
`target_marker!` symbols, but the independent segment-word relocation refers
to an anonymous `STT_SECTION` symbol for `.data.target_marker!`. Its ELF symbol
name is empty. The old named-companion test skipped this reference and used
the ordinary zero VMA instead of the physical segment origin.

LLD now recognizes the companion input section directly and derives its output
section's `LMA - VMA`. It preserves local section identity rather than looking
up a global symbol. Named companions, literal absolute companions, and ordinary
ELF arithmetic retain their existing behavior.

## Validation

Evidence root: `/mnt/build/llvm/issue183-20261020/`.

- Replayed the immutable object and recompiled the unchanged C23 source from
  `ChickenParts/chickendos-evidence` revision
  `2ada7bbb61c9e02352c058c7766ecf9491dc4de9`, directory
  `repairs/mz-data-seg16-20261015`. Both reproduced `0000:00C7` before repair.
- Both pass the unchanged strict ChickenDOS pointer auditor with the repaired
  feature linker, shared linker, and installed immutable handoff. The pointer
  is `0043:00C7`, its DOS fixup is at module offset `045E`, and it addresses `A5`.
- The fixed output from the immutable object differs from its original output
  at only three bytes, all segment-word corrections from `00` to `43`.
  The DOS relocation table is unchanged. Recompilation produces the same fixed
  executable SHA-256:
  `c7ee4cd4465b9d3576ba6fba724d05d9e8d57cc3b79c336414766f5cbb42374c`.
- All 40 selected IA16/OMF and NeXT Mach-O linker regression tests pass in both
  feature and shared builds. Coverage includes #90 far calls, local and external
  data companions, scalar segment references, overlapping VMAs with distinct
  LMAs, absolute values, ordinary ELF behavior, alignment/range diagnostics,
  and exact DOS fixup sites. Fixture YAML inputs are not independent tests.
- Real QEMU guest acceptance passes with the original immutable kernel and
  loader. Both feature and shared runs exit with status 33 and print each of
  `MZ_VALID_CHILD_PASS`, `MZ_VALID_RELOC_PASS`, `MZ_BAD_TABLE_REJECT_PASS`,
  `MZ_BAD_TARGET_REJECT_PASS`, and `MZ_RELOC_GUEST_PASS` exactly once.
  No failure markers occur; filesystem checks pass before and after.
  Receipts: `guest-feature/result.json` and `guest-shared/result.json`.

The canonical shared toolchain was updated incrementally through Ninja from
the tested revision. Shared executable SHA-256 values:

| Tool | SHA-256 |
|---|---|
| `bin/clang` | `5af104c5f5b31f8bd71ca22bd3be9bb42f68066cc08d9edb9f3966d963a277e8` |
| `bin/lld` | `d50f72a9b3724d9b0e682f6a4418e27601421020892f4b51a1819b1ea4378665` |

## Consumer configuration

For a pinned consumer, use the newly published read-only handoff:

```sh
export CHICKENDOS_LLVM_ROOT=/mnt/build/llvm/handoffs/ia16-f5ec8ad1b430-20261020
"$CHICKENDOS_LLVM_ROOT/bin/clang" --target=ia16-pc-msdos \
  -march=8086 -mmemory-model=small --rtlib=compiler-rt -print-libgcc-file-name
```

Pass the returned archive path to direct `ld.lld` invocations. Normal driver
linking discovers it automatically. The handoff includes resource headers and
the source-built 8086 small-model runtime; its packaging probe checks relocated
header lookup and ABI sizes. Packaging does not itself replace runtime tests.
`IA16-HANDOFF.json` SHA-256:
`93c5e3d052b8b7f9918ad7057adf09b66af820a95b5dc450d3524cad3e708153`.
The previous published prefix was preserved. Consumers following the latest
tested compiler can instead use `/mnt/build/llvm/metachicken-llvm`.
