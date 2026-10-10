# Stack aggregate initialization guest check

`run.rb FRONTEND FIXED_LLC OUTPUT_DIRECTORY` runs the aggregate case with two
code generators. `FRONTEND` is an existing IA-16 Clang with the same frontend
semantics; it builds the baseline object and emits optimized LLVM IR. A guest
exit of 35 from the baseline confirms the near-DS `memset` bug; 33 is also
accepted for a frontend that already preserves the stack address space.
`FIXED_LLC` compiles the same retained frontend IR after the backend fix, and
that guest must pass.

The startup code sets DS=CS=0x1000 and SS=0x4000, then fills DS:0xe000 through
DS:0xefff with 0xa5. The guest checks that the aggregate arrived in segment
0x4000 and contains zero bytes, that the DS sentinel remains unchanged, and
that a genuine near memset still works. QEMU's `isa-debug-exit` reports 35 for
the reproduced baseline failure and 33 for a passing guest.
