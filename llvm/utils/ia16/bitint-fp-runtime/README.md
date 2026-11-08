# IA16 `_BitInt` floating conversions

This test builds the maintained compiler-rt builtins from the current source
tree for all five IA16 memory models, then links and runs the same conversion
fixture through both the Clang driver and direct LLD. It does not reuse or copy
an existing builtins archive.

```sh
PATH=/path/to/toolchain/bin:$PATH ruby llvm/utils/ia16/bitint-fp-runtime/run.rb \
  --clang /path/to/clang \
  --profile /path/to/generated-ia16-dos-profile.sh \
  --out /mnt/build/llvm/issue226-bitint-fp-runtime
```

The profile supplies the candidate compiler, DOS sysroots, startup objects,
and libraries for each memory model. Put the matching `ld.lld` on `PATH` for
both the compiler driver and direct-link acceptance. The runner preserves the
`ld.lld` invocation name when it is a symlink to the generic `lld` executable.
The runner uses builtin headers
from this source tree, configures five standalone
compiler-rt builds and invokes their `builtins` Ninja targets. It uses the
source-built archive for both link paths and checks the link maps for the eight
signed and unsigned `float`/`double` conversion helpers, `__clzti2`, and
`__muldi3`.

DOSBox runs offscreen and is stopped after each guest writes its receipt. The
test covers round-to-nearest, ties-to-even for integer-to-floating conversions,
truncation toward zero for floating-to-integer conversions, signed and unsigned
65-, 80-, 127-, and 128-bit values. It exercises every conversion direction
for `float`, `double`, and IA16 `long double`'s binary64 format. Each model must
report `PASS BITINT FP 226` for both driver and direct links.

The runner checks that the generated Ninja graph relinks both images when the
source-built archive changes. It also checks that all nine new helper objects
were compiled with `-march=8086` and audits their 16-bit disassembly for
instructions outside the 8086 instruction set. DOSBox execution uses its 386
CPU model: this verifies runtime behavior on the emulator, while the compiler
flag and object audit qualify the generated code floor. This environment has no
8086-capable execution emulator, so the guest receipts do not claim execution
on a real 8086. No execution timeout is imposed; `guest-ownership.json` records
each emulator process and its reaping state.
