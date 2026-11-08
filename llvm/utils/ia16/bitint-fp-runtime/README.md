# IA16 `_BitInt(128)` floating conversions

This test builds the maintained compiler-rt builtins from the current source
tree for all five IA16 memory models, then links and runs the same conversion
fixture through both the Clang driver and direct LLD. It does not reuse or copy
an existing builtins archive.

```sh
ruby llvm/utils/ia16/bitint-fp-runtime/run.rb \
  --clang /path/to/clang \
  --profile /path/to/generated-ia16-dos-profile.sh \
  --out /mnt/build/llvm/issue226-bitint-fp-runtime
```

The profile supplies the candidate compiler, DOS sysroots, startup objects,
linker, and libraries for each memory model. The runner uses builtin headers
from this source tree, configures five standalone
compiler-rt builds and invokes their `builtins` Ninja targets. It uses the
source-built archive for both link paths and checks the link maps for the eight
signed and unsigned `float`/`double` conversion helpers, `__clzti2`, and
`__muldi3`.

DOSBox runs offscreen and is stopped after each guest writes its receipt. The
test covers round-to-nearest, ties-to-even for integer-to-floating conversions,
truncation toward zero for floating-to-integer conversions, signed and unsigned
values wider than 64 bits, and IA16 `long double`'s binary64 conversion path.
Each model must report `PASS BITINT FP 226` for both driver and direct links.
No execution timeout is imposed; `guest-ownership.json` records each emulator
process and its reaping state.
