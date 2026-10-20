# Original RELEASE kernel final-link checkpoint

2026-10-20, #82/#97. The maintained external CMake/Ninja overlay now includes
original version generation, generic swap compilation, and the complete ordered
MH_PRELOAD link. The link has been attempted and fails on four unresolved
symbols. No source-built kernel image or boot is accepted at this checkpoint.

## Maintained targets and inputs

Reuse the qualified consumer at
`/mnt/build/llvm/kernel-scoped-20261018/consumer`:

```sh
ninja -C /mnt/build/llvm/kernel-scoped-20261018/consumer kernel-image-validation-test
ninja -C /mnt/build/llvm/kernel-scoped-20261018/consumer \
  kernel-release-version-object kernel-release-mach-swap
ninja -C /mnt/build/llvm/kernel-scoped-20261018/consumer -j6 kernel-release-image
```

The first two commands pass; the final command fails strictly at the link.
The consumer intentionally retains its qualified feature compiler identity,
which is pinned by the matching MIG/offset receipts. Updating the canonical
shared compiler does not authorize relabeling those receipts.

- All 809 inventoried original kernel inputs retain identical bytes. RELEASE,
  MIG, target-executed offsets and original FPSP identities pass their maintained
  checks before linking. No original, staged or generated kernel source is
  patched, apart from the explicitly authorized version-string suffix below.
- `conf/newvers.sh` runs unchanged in the owned `kernel/RELEASE` directory with
  its four original version inputs. Its `char version[128]` and `vers.suffix`
  are retained. The helper appends a 12-hex LLVM overlay Git revision before the
  existing newline and rejects strings exceeding the original array, including
  NUL. The observed source banner is `NeXT Mach 2.0`; the retained binary kernel
  used in earlier boot acceptance is a separate version.
- The new `vers.o` uses the RELEASE C profile. Original `next/swapgeneric.c`
  compiles with that same profile; `mach.swap` is its byte-identical object copy.
  Both swap files have SHA-256
  `c1d76c849ebca88ae7f20c6150d1f85aa33221ae31d4770622fbc04ff40c7227`.
- The link uses `locore.o`, the literal 254-member generated `OBJS` assignment
  (253 selected C/assembly objects, then FPSP), `ioconf.o`, `vers.o`, `mach.swap`.
  There are no libraries, omitted objects, injected functions or forced exports.
  Flags preserve the original recipe:
  `-arch m68k -static -preload -e _start -segaddr __TEXT 0x04000000 -segalign 4`.
- The image checker tests big-endian M68040 MH_PRELOAD format, load commands,
  adjacent TEXT/DATA payloads, section/segment extents, alignment, entry symbol
  and thread PC agreement, unresolved symbols, original input order, and exact
  swap-copy identity. A passing synthetic image and five independent malformed
  mutations pass the maintained Ninja checker test. Failure-cleanup controls
  also cover stale outputs, linker failure, checker failure and success; a
  failed operation removes its owned image and receipt. These tests qualify
  the build helpers, not a real kernel image.

## Remaining link failures

| Symbol | Finding and tracking |
|---|---|
| `_memcpy` | Compiler-generated aggregate copies use memcpy; the original compiler/runtime contract uses `bcopy(src,dst,size)`. The original kernel already defines bcopy. [#194](https://github.com/ChickenParts/llvm/issues/194) tracks target-scoped lowering and argument-order qualification. |
| `___umodsi3` | M68040 unsigned i32 remainder still takes a helper path; the unsigned hardware register-pair codegen path is missing. [#195](https://github.com/ChickenParts/llvm/issues/195), following signed remainder #113. |
| `_sync_vp`, `_fd_attach_com` | Providers have prior static declarations followed by unqualified definitions, while other files call them externally. Archived GNU C1.36 source suggests different visibility merging. [#196](https://github.com/ChickenParts/llvm/issues/196) requires empirical original-compiler probes and bounded compatibility qualification. |

The final link reports all four and produces neither `mach.sys` nor its
validation receipt. No compatibility mode was expanded and no source-level
workaround was added in this batch. The remaining linker layout and relocation
gates cannot be claimed passed until these symbols resolve through supported
compiler behavior. Source-built kernel boot follows successful static image
qualification; earlier ROM/standalone boots used a retained kernel.

Evidence: `/mnt/build/llvm/next-kernel-image-20261020/`, including
`root-validator-tests.log`, `root-version-swap.log`, `root-kernel-link.log`,
the initial link log, and independent `libcall-audit/` and `linkage-audit/`.
The earlier complete object checkpoint remains documented in
`NeXTSTEPScopedImplicitFunctionAcceptance.md`.
