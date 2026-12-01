# Owned i386 error entry with 16-bit client stack

This fixture exercises `x86_owned_exception32_stack16` with 32-bit IDT gates
and SS.B=0. The client triggers real #GP and #SS conditions on a distinct
16-bit stack. GDB seeds upper ESP immediately before a faulting LLDT and checks
it after the repaired instruction resumes; the provider checks the captured
state and error code. Other checks cover writable GPRs and flags, redirected
EIP, retry, guards, cleanup and DOS recovery.

Run with Ruby, a matching private toolchain, a bootable DOS floppy image and a
new output directory, for example:

```
ruby llvm/utils/ia16/owned-stack16-exception-runtime/run.rb --opt=O2 TOOLCHAIN DOS_IMAGE OUTPUT
```

The runner uses Ninja, QEMU with `-display none`, GDB and mtools. It owns and
reaps its guest and records inputs and observations in the output directory.
