# IA-16 editable far-callback runtime fixture

This directory is a standalone runtime oracle for the editable IA-16
`CALL FAR`/`RETF` callback contract. It has no production consumer wrappers:
`runtime.asm` is only a foreign packet-driver-style caller and
`callback.c` is the callback being tested.

The fixture starts from a boot sector that loads the linked runtime at
`1000:0000` and enters it with `CS=1000`. The foreign caller then selects
`SS=2000`, `SP=ff00`, `DS=3000`, and `ES=4000`, seeds every general-purpose
register with a distinct word, sets `DF`, and calls the C callback through a
memory far pointer. The callback has `ia16_far`, `ia16_saveregs`, and
`ia16_loadds`; it calls a noinline near C helper, reads and writes a near C
global, and edits `ES`, `DI`, and `CX` through `ia16_interrupt_registers()`.

After `RETF`, the assembly oracle checks the edited outputs and the exact
unchanged `AX`, `BX`, `DX`, `SI`, `BP`, `DS`, `SS`, `SP`, both stack sentinels,
the callback data segment, the continuation marker, and `DF=0`. It uses QEMU's
debug-exit port, so a passing guest exits with 33 (`0x10 * 2 + 1`). Failure
classes are recorded in `runtime.asm`; a register failure exits with 67. The
callback itself rejects a wrong near-data segment with 99 or a malformed
incoming nine-word image with 101.

`run-runtime.sh` builds and runs the normal fixture at `-O0`, `-O2`, and `-Oz`.
It also builds one `-O2 -DNEGATIVE_CONTROL` image in which the callback edits
`BX` unexpectedly; the same assembly oracle must reject it with the register
failure code. Set `IA16_BIN` to the parent compiler's `bin` directory and
`IA16_SRC` to the matching source tree before execution. Use a compiler build
containing the far-callback contract. `IA16_RUNS` selects an external output
directory; it defaults to `runs/` beside the fixture.

The linker keeps all code and callback data in one flat segment. `ia16_loadds`
therefore makes near C accesses use `CS=1000`, while the foreign `DS=3000`
slot at the same offset is preloaded with a different value. The callback's
AS2 register image remains SS-relative and is independent of both data
segments.

## Commands

```sh
IA16_BIN=/path/to/compiler/bin \
IA16_SRC=/path/to/llvm \
  ./run-runtime.sh
```

The script writes each ELF, binary, image, compiler assembly, QEMU log, and
result under `runs/`. `python3 check-oracle.py` re-runs the negative image in
QEMU and checks that the expected register failure is observable. It is safe
to run both commands only after the parent compiler build is available.

The owned-stack callback and typed call-on-stack variants can also be run in
all five memory models at O0, O2, and Oz using the Ruby runner:

```sh
CLANG=/path/to/clang LD_LLD=/path/to/ld.lld \
  OUT_DIR=/mnt/build/llvm/owned-stack-runtime \
  ruby run-owned-stacks.rb
```

These lanes use a single code/data bank and apply the MZ relocation table for
its actual load segment. They exercise nested entries, AX context and result,
IF, DF, foreign segments, register sentinels, and guard words. The runner does
not impose a time limit on a guest; each guest must reach its exit port.
