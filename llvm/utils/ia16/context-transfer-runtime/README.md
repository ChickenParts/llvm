# IA16 context-transfer execution regression

For the constant-transfer fast path and dynamic fallback, a Ruby guest-exit
runner requires Clang, LLD, Ninja, NASM and QEMU:

```sh
ruby llvm/utils/ia16/context-transfer-runtime/constant.rb \
  /path/to/build/bin/clang /path/to/build/bin/ld.lld /fresh/constant-report
```

It uses the resource headers from this source tree and checks destination
registers, segments, FLAGS normalization, normal, odd and wrapped stack
frames, and canaries at and above the final SP. Positive lanes cover tiny and
small models at O0/O2/Oz, volatile sources, once-evaluated aggregate results,
SS pointers, the scalar builtin, full LTO and ThinLTO. A negative lane
deliberately changes a canary so the same oracle must reject it.
The emitted code targets 8086; guest execution uses QEMU's 486 CPU. Guests run
headless without a deadline, and their ownership and reaping are recorded.

Run against a completed assertions-enabled tool build:

```sh
python3 llvm/utils/ia16/context-transfer-runtime/run.py --build /path/to/build --out /fresh/report
python3 llvm/utils/ia16/context-transfer-runtime/run.py --build /path/to/build --out /fresh/negative-report --negative-control
```

Requires QEMU, GDB, NASM, and the build's Clang, LLD, and llvm-nm. The 36
positive cases cover O0/O2/Oz, tiny/small models, literal/dynamic/SS-pointer
inputs, and both IF policies with DF set. Entry uses distinct CS/DS/SS/ES.
A hardware breakpoint at the destination checks all fourteen words and
single evaluation of the input expression. The negative guest deliberately
changes AX; the same oracle must detect exactly that wrong register.

Each report retains guest sources by hash, tool hashes, exact commands, boot
images, ELF files, logs, and captured destination registers. Tools and fixtures
must remain unchanged for the complete run. These are execution regressions;
a release acceptance report must additionally bind them to a clean source SHA.
The boot loader and landing pad are test apparatus, not consumer wrappers.

Use `--optimization`, `--memory-model`, and `--input-mode` to select a lane.
`--flags` and `--stack-pointer` accept 16-bit values in decimal or `0x` notation.
For example, the following checks a restoration frame wrapping across FFFF
and a transfer with TF set:

```sh
python3 llvm/utils/ia16/context-transfer-runtime/run.py --build /path/to/build --out /fresh/wrapped-trace --optimization Oz --memory-model small --input-mode 1 --flags 0xd45 --stack-pointer 0x10
```
