# Native aggregate-result interoperability fixture

This independent C/assembly fixture exercises #267 without editing archived
NeXT code. The union-return dispatcher tail-jumps to an ordinary pointer-returning
C function, matching the original Piece dispatch boundary. The assembly also
returns a 16-bit record in D0, a two-word record in D0/D1 and raw float bits in D0.
These cases check the calling convention independently of C-to-C agreement.

Compile `main.c` for `m68k-next-nextstep` at O0 with the SDK headers, assemble
`bridge.s` with llvm-mc, and link with the qualified source-built static startup,
runtime archives and compiler-rt. Use Ninja for the compile/assemble/link targets.
Do not substitute SDK runtime libraries or introduce symbol aliases for this
fixture. Archive ordering and provenance must come from the qualified runtime's
native link plan; no universal machine-specific library path is assumed here.

Run the result in an owned headless NeXT guest. Expected success is exit zero
and `ABI_REGISTER_AGGREGATE_PASS union32 half16 pair64 float32`. With the old
indirect-return classifier, the first call prints `ABI_BAD_ARGUMENTS`, then
`ABI_UNION_FAIL` and exits 11; the bad pointer is deliberately never dereferenced.

2026-10-28 qualification used the exact source-built runtime inputs and receipts
from `next264-shared-acceptance-20261028/native-link-plan.json`. The immutable old
compiler failed with exit 11, and feature revision `cb8dfe475b5f` passed with exit
zero in the same source-kernel guest. Commands, input hashes, binaries and full
resolution screenshots are retained under
`/mnt/build/llvm/next267-bitpiece-trace-20261028/`. This does not qualify large
memory-mode A1 results, packed/bitfield layouts or minimum record alignment;
those remain #268. WindowServer startup is a separate consumer check.
