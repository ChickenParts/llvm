# Original NeXT atof provider qualification checkpoint

Related: #217 static runtime closure; #254 original overflow-sign finding.

## Source-preserving host qualification

Fresh Ninja experiments at
`/mnt/build/llvm/next217-atof-20261026/` compile unchanged
`libc-34.1/libc/next/gen/atof.c` at O0 and O1 and preprocess/assemble unchanged
`_pdfptodbl.s` with native MC. Both C objects and the assembly object pass.
The historical `next/gen/Makefile` selects both providers. No ANSI atof,
strtod substitution, source translator, header edit or new compatibility mode
is used. Original warnings remain visible.

The C flags inherit the qualified common/soft-float policy: m68k-next-nextstep,
M68040, GNU89, fcommon, writable strings, no builtins/PIC/stack protector/unwind
tables. Assembly preprocessing uses the existing escaped-hash mode and original
STD optimization/debug flags; MC uses M68040 and optional register prefixes.
Soft-float here specifies the C ABI; the original assembly still uses the FPU.

Clang's record-layout dump reports the original packed-decimal structure's
bit-fields in its first 32-bit word and the two mantissa words at offsets 4 and
8 (12-byte structure). The compiled call passes its address on the stack. The
assembly loads that address from sp+4, retains the original raw packed-decimal
instruction words, then transfers the double from FP0 through the stack into
D0/D1. This inspection does not qualify numeric execution or the kernel's
handling of packed-decimal instructions. llvm-objdump currently prints the
original packed-decimal instruction words as unknown.

## Actual diagnostic link results

Both profiles successfully link the existing 200-member diagnostic raw runtime,
the qualified 11-member libdb archive, and these two new objects into an
all-loaded relocatable object. This advances the prior read-only symbol union
to an actual link without duplicate suppression. A second relocatable link
force-loads the two runtime archives and adds original raw CSU and the matching
compiler builtins archive with ordinary archive extraction.

The second link leaves exactly these undefined names in both profiles:

- `_main` (no consumer fixture was supplied)
- `_getpwnam`, `_getpwuid`
- `_getCurrentMallocNodeNumber`, `_getMallocData`, `_resetMalloc`,
  `_setMallocMarkNumber`

The exported atof and packed-decimal helper resolve, as do their ctype, bzero,
errno and floating-point builtin dependencies. The four malloc-debug callbacks
belong to the optional debug-server closure; they must not be replaced with
stubs. Follow-up archive inspection locates all four references exclusively in
malloc_server.o. The historical STD/PROF gen Makefile excludes debug_malloc.o
but retains malloc_server.o; do not remove that member contrary to the recipe.
The callbacks remaining under diagnostic force-loading are not by themselves
an ordinary archive-link blocker: the bounded numeric executables extract the
normal allocator without malloc_server.o and link with no undefined symbols.
The passwd providers still need their genuine NetInfo/MIG/XDR/fallback
closure. These diagnostic links do not certify historical member selection,
ordering/index/indr processing, a final executable or guest runtime acceptance.

## Provenance and reproduction

Source and recipe SHA256:

- atof.c: `553570684244e2dc16a0acc28b5f586dceedddfe4760534e6d179036cb52c519`
- _pdfptodbl.s: `a27e8906740747568653d45d2991f97699333bb03df0d9aed78b86838502a9b4`
- next/gen/Makefile: `1a5768addd10f38e68159fbc946544f60d162708bf858318c4aeed904efa6939`
- Clang: `99bfb4e283a8f448af632a108dc0de05c72a01523c1d9b5ee9434ed1828748a8`

The experiment retains `input-manifest.json`, `whole-pool-inputs.json`, actual
objects, warnings and link logs. Its Ninja files reproduce the bounded checks:

```sh
ninja -C /mnt/build/llvm/next217-atof-20261026
ninja -C /mnt/build/llvm/next217-atof-20261026 -f whole-pool.ninja
ninja -C /mnt/build/llvm/next217-atof-20261026 -f startup-pool.ninja
ninja -C /mnt/build/llvm/next217-atof-20261026 -f layout.ninja
```

These are experiment targets, not a new maintained overlay feature or a shared
runtime rollout. Next steps are maintained object targets with provenance/output
guards and direct exported-function numeric fixtures on the pinned headless
source-kernel guest. Prevent the original stdlib atof macro from redirecting
those fixtures to strtod.

## Original-source finding

At atof.c:169-172 the overflow arm selects positive infinity when the parsed
mantissa sign is negative and negative infinity otherwise. O1 disassembly
retains this behavior. #254 records the source/disassembly finding and pending
guest reproduction. No repair is authorized or applied by this checkpoint.
