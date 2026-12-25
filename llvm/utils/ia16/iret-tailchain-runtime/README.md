# IA16 ordinary interrupt IRET tailchain runtime

This fixture qualifies `__ia16_iret_tailchain` in ordinary `[[gnu::interrupt]]`
handlers, both with and without `clang::ia16_loadds`. It installs the generated
C handlers in the real-mode IVT and executes normal IRET and terminal tailchain
paths on an isolated, headless QEMU guest.

The assembly oracle checks the edited and untouched register image, live IF/TF
and DF, original SS:SP and IP:CS:FLAGS hardware frame, stack guards, and the
old handler's IRET. The old handler enters the same vector again before the
outer interrupt returns. The C handler keeps a volatile far target in each
stack frame, so nested invocations also test per-call target staging.

The default matrix covers 8086 O0/O2/Oz, i386 O2, and an optimized LLVM IR
link-time pass followed by IA16 code generation. Every lane boots with
`-display none`; QEMU exits through `isa-debug-exit` after the guest oracle.

Run with a private LLVM build containing the implementation:

```sh
ruby llvm/utils/ia16/iret-tailchain-runtime/run.rb \
  /mnt/build/llvm/issue478 /mnt/build/llvm/issue478/runtime-guest
```

Set `IA16_IRET_TAILCHAIN_LANES=8086-Oz` to select specific comma-separated
lanes while diagnosing a failure. The runner records each guest PID, command,
image and reaped exit status under the output root.
