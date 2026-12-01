# Owned i386 interrupt entry with 16-bit client stack

This fixture exercises the `x86_owned_interrupt32_stack16` attribute with a
32-bit IDT gate and SS.B=0. It uses the existing owned-interrupt C guest shape
with separate client and provider segment bases and a 16-bit client stack.
GDB seeds the upper ESP before each client INT31 and checks it after IRETD;
the provider checks the captured value, edited GPRs and flags. Stack guards,
DOS recovery, repeat calls and an expected failure control are also checked.

Run with Ruby, a matching private toolchain, a bootable DOS floppy image and a
new output directory, for example:

```
ruby llvm/utils/ia16/owned-stack16-interrupt-runtime/run.rb --opt=O2 TOOLCHAIN DOS_IMAGE OUTPUT
```

The runner uses Ninja, QEMU with `-display none`, GDB and mtools. It owns and
reaps its guest and records inputs and observations in the output directory.
