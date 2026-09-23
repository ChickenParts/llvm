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
