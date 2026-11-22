# IA16 interrupt-chain FLAGS transfer check

`intrchain.c` and `intrchain.asm` qualify the FLAGS image passed to an interrupt
handler and the FLAGS image returned to its caller. The NASM handler checks
that live handler FLAGS equal the input image with TF and IF cleared, checks
that the synthetic IRET frame still contains the input FLAGS, and returns a
separate FLAGS image. The C caller checks the returned image.

Run the maintained Ruby/Ninja harness from the repository root:

```sh
ruby llvm/utils/ia16/interrupt-runtime/run-intrchain.rb \
  /mnt/build/llvm-chickenparts \
  /mnt/build/llvm/interrupt-regressions/flags-transfer
```

The harness runs 27 headless QEMU lanes: direct SS pointer, plain local pointer,
and opaque SS pointer at O0/O2/Oz for each FLAGS profile. The default profile is
input `0x0747`, returned `0x0446`. The `af-positive` profile uses input
`0x0757` and returned `0x0456`, so the handler must receive AF set and the
returned frame must copy AF back. The `af-return-set` profile uses input
`0x0747` and returned `0x0456`; this distinguishes copying AF from the input
from capturing AF in the returned frame. The handler-entry, input-frame, and
returned-frame images are checked under `0x0fd5`; the handler-entry expectation
also clears TF and IF.

To run one profile without replacing the full matrix's `results.json`, select it
with `IA16_FLAGS_PROFILES` and use the same output directory. For example:

```sh
IA16_FLAGS_PROFILES=af-return-set ruby \
  llvm/utils/ia16/interrupt-runtime/run-intrchain.rb \
  /mnt/build/llvm-chickenparts \
  /mnt/build/llvm/interrupt-regressions/flags-transfer
```

This writes `results-af-return-set.json` and the nine lanes under
`af-return-set/`.

The toolchain must provide `clang`, `ld.lld`, and `llvm-objcopy`. NASM, Ninja,
and `qemu-system-i386` must be available on `PATH`; set `NASM`, `NINJA`, or
`QEMU_I386` to override those executables. There is no guest timeout. The output
directory keeps each lane's Ninja file, build log, LLVM IR, assembly, object,
linked image, QEMU log, and guest-ownership record. QEMU exit 33 means success.
