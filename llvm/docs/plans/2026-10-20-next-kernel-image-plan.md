# Original NeXT RELEASE kernel image

Continue #82/#97 after completing #183. The qualified checkpoint contains
250 selected C objects, three assembly objects, generated ioconf, locore, and
the original-order FPSP relocatable aggregate. No executable or source-built
kernel boot has been accepted yet.

1. Extend the external CMake/Ninja kernel overlay with the original
   `conf/newvers.sh` recipe, executed only in an owned RELEASE output directory.
   Preserve all four original version inputs and `vers.suffix`. Append a clearly
   identified LLVM Git revision to the generated version string, the sole
   user-authorized source edit, with an explicit 128-byte array size guard.
2. Compile original `next/swapgeneric.c` with the existing RELEASE profile and
   copy its object byte-for-byte to `mach.swap`. Compile `vers.o` with that same
   profile. Retain source and generator identity checks.
3. Parse the verified generated Makefile's literal `OBJS` order. Link
   `locore.o`, every selected object in that order (FPSP last), `ioconf.o`,
   `vers.o`, and `mach.swap`, without libraries, replacement symbols, omitted
   inputs, or source adapters:

   ```text
   ld64.lld -arch m68k -static -preload -e _start
     -segaddr __TEXT 0x04000000 -segalign 4 ... -o mach.sys
   ```

4. Qualify provenance, entry, big-endian MC68040 Mach-O MH_PRELOAD header,
   segment order, addresses and extents, alignment, and unresolved-symbol
   closure. Keep static image qualification separate from boot acceptance.
   Real link failures must remain visible and become compiler/linker findings;
   do not suppress them or patch the original kernel.
5. Review, test, commit and immediately push the overlay changes; integrate
   tested work through rebasing. Record actual results in #82/#97. A kernel
   boot attempt follows only when the linked image passes inspection.

The original recipe audit is retained at
`/mnt/build/llvm/kernel-closure-20261018/KERNEL-LINK-PLAN.md`.
Reuse `/mnt/build/llvm/kernel-scoped-20261018/consumer`; its current compiler
identity is intentionally pinned by MIG/offset receipts. Do not switch that
consumer's compiler merely because the canonical shared compiler is newer.
