# VCPI stale-SS far-JMP witness

This headless BIOS guest reproduces a frame-free protected far jump after a
VCPI-style GDT switch. It first loads SS and the data segments from a server
GDT, then installs a smaller GDT that makes the visible SS selector invalid
without changing the processor's cached SS descriptor. The guest executes an
actual far JMP to `x86_owned_far_jump32`. The C entry checks the captured
registers, selectors and flags, then exits through the QEMU debug-exit device.

Build and run it with the Ruby wrapper, which writes a private Ninja file and
starts Ninja. The compiler-root and output-root arguments select the Clang
installation and keep generated files out of this source tree.

```sh
ruby llvm/utils/x86-owned-far-jump32-stale-ss/replay.rb \
  /mnt/build/llvm-chickenparts \
  /mnt/build/llvm/issue480/shared-replay
```

The expected result is `VCPI cached-SS far-JMP witness PASS cpu=486 exit=33`.
The test uses `nasm`, `qemu-system-i386`, Ruby and the LLD at
`/mnt/build/llvm/powerpc/bin/ld.lld`. Override `linker`, `qemu` or `cpu` in
the generated Ninja file if those tools need different paths.
