# Mixed-width protected-mode context regression

Run with a Clang and LLD built from this tree, a bootable DOS floppy image,
Ninja, mtools, QEMU and Ruby:

```sh
ruby llvm/utils/ia16/context-transfer32-runtime/run.rb TOOLCHAIN DOS_IMAGE NEW_OUTPUT
ruby llvm/utils/ia16/context-transfer32-runtime/run.rb --negative TOOLCHAIN DOS_IMAGE NEW_NEGATIVE_OUTPUT
```

The runner builds a C23-only 16-bit monitor and a separate 32-bit C client.
It checks their LLVM IR contains the transfer intrinsics and no inline
assembly, and checks that the client starts with INT3. It uses a 486 guest,
32-bit protected interrupt gate, 32-bit code and stack descriptors, and a
16-bit ring-0 monitor. Descriptor bases deliberately wrap modulo 2^32 when
necessary so both client EIP and ESP have a nonzero high word even when DOS
loads the COM image below 64 KB. Paging stays disabled.

For each of two entries QEMU's interrupt trace is checked for EAX through
EBP, EIP, ESP and EFLAGS before the 32-bit C handler runs. That handler
checks the 32-bit interrupt frame and transfers to a fresh 16-bit monitor
stack. The monitor checks stack guards, GDTR/IDTR, segment restoration and IF,
then tests DOS INT 21h and terminates with INT 21h/4C00. A second C program
launched by the DOS batch file signals completion. The negative run changes
one EAX bit and requires the trace checker to reject the original expected
value. Input hashes, guest command, PID and result are recorded in each output
receipt. Guests are headless, owned by the runner, reaped without a deadline,
and checked against the visible process list; additionally inspect the host
process list when the runner is inside a process namespace.

This qualifies same-CPL ring-0 operation on QEMU's 486 with the supplied DOS
image. It does not qualify privilege changes, physical hardware, virtual-8086
mode, callback semantics or DPMI service behavior. The caller owns interrupt,
NMI, segment, descriptor and stack policy as described in
`llvm/docs/IA16ContextTransfer.rst`.
