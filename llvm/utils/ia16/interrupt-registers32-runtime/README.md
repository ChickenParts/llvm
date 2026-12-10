# IA-16 full-width interrupt runtime

This fixture runs an 8086-targeted INT 15h dispatcher with a separately
targeted 386+ E820 service helper. It checks distinct high words for EAX,
EBX, ECX, and EDX, SS-qualified state access with SS different from DS,
full-width saved-vector input and output, edited FLAGS, AH=88h, E801h, and
8086-compatible fallback chaining at both O0 and O2.

Run `./run-runtime.rb` with `IA16_BIN` set to the built Clang and
llvm-objcopy directory. The runner uses NASM, GNU ld, Ruby, and QEMU's
`isa-debug-exit` device. QEMU exit 33 means success; other exits identify a
failed fixture assertion. The test program exits QEMU directly on both success
and failure.

`ripley-consumer/run-ripley-consumer.rb` exercises the service boundary with a
C implementation of the pinned RIPLey INT 15h behavior. Set `RIPLEY_SOURCE` to
a local RIPLey checkout and `IA16_BIN` to the built tool directory. The runner
requires commit `627f07d4318d46c9939bba8f0d8ab6794c8826fd`, reads the licensed
probe directly from that checkout, and performs no network fetch. It runs the
E820 and legacy-service slice at O0 and O2, including four 24-byte records, a
valid 20-byte record, invalid-request checks, and high-half fallback chaining.
A negative O2 run corrupts the final continuation high word and must be
rejected. The fixture does not run the probe's later INT 13h disk tests.

For example, from the repository root:

```sh
IA16_BIN=/path/to/llvm/bin RIPLEY_SOURCE=/path/to/RIPLey \
  ruby llvm/utils/ia16/interrupt-registers32-runtime/ripley-consumer/run-ripley-consumer.rb
```

The standalone C consumer uses a 640 KB conventional-memory baseline and
13,920 KB extended-memory range.

## HIMEM CORE and driver qualification

Run `ruby run-himem.rb /path/to/toolchain /path/to/new-output` with NASM,
Ninja and QEMU available. This builds separate small-model CORE and
tiny-model driver fixtures at different real-mode load segments with
`-Oz -flto -ffunction-sections`.

The 8086-targeted INT 15h dispatcher uses `ia16_loadds` on an interrupted
stack whose segment differs from both the caller's DS and the provider's
CS. The out-of-line 386 service chains to synthetic firmware, then calls
a C callback in the separately linked far SERVICE segment. The callback
checks its CS and reads a marker through the provider's DS. The caller
checks the full returned registers, FLAGS and the restored stack, and each
build runs firmware variants for both carry values.

The runner records linked symbol sizes for the hook, service32 function
and far callback. The qualified images measure 347, 1,320, and 20 bytes
respectively. These fixture sizes include the C bodies as well as the
compiler-generated entry and exit sequences. Separate ChickenDOS
integration is outside this fixture.
