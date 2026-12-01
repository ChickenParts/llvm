# Owned i386 vector table guest

This fixture installs all 256 no-error entries by indexing the link-time table
symbol with the public stride. A same-CPL 32-bit client exercises software
INT 00h, 7Fh, 80h and FFh, then performs a test-only 32-bit PUSHFD and far
CALL to the 80h entry. It checks mutable GPRs and arithmetic flags, IRETD,
original stack-frame ESP against the emulator's incoming state, distinct
client/provider bases, stack guards, DOS recovery and a negative control.
The far-call instruction in the fixture is test-only and is not a public
outbound compiler interface.

Run with Ruby, a matching private toolchain, a bootable DOS floppy image and a
new output directory:

```
ruby llvm/utils/ia16/owned-vector32-runtime/run.rb --opt=O2 TOOLCHAIN DOS_IMAGE OUTPUT
```

The runner uses Ninja, QEMU with `-display none`, GDB and mtools. It owns and
reaps its guest and records inputs and observations in the output directory.
