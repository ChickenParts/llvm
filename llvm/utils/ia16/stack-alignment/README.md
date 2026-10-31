# IA-16 incoming stack alignment

Build the probes with the compiler under test:

```sh
ruby llvm/utils/ia16/stack-alignment/build.rb \
  --tool-root /path/to/llvm-build --out /mnt/build/llvm/stack-alignment-probes
```

Run `RUN.BAT` inside DOS with this directory mounted as a writable drive. A pass
produces `DONE.TXT` and five receipts, `P0.TXT` through `P4.TXT`, each containing
`PASS`. A failed probe returns status 1 and the batch writes `FAIL.TXT`.

The caller invokes an ordinary, separately compiled `-O0` 64-bit identity
function with each even incoming stack position modulo eight. All four result
words must survive. This exposes over-aligned BP-relative locals whose word
offsets were incorrectly implemented with OR before the base was aligned.

Each frontend memory model gets its own compiler/assembler flags. These small
ABI probes all use MZ containers, including tiny, so the same assembly caller
can test near and far returns without depending on any C runtime or CRT. COM
startup and full runtime acceptance are covered separately.
