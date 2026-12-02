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

## Protected INT31 register dispatch

Run `run.rb --int31=O0`, `--int31=O2` and `--int31=Oz` with the same three
positional arguments. Each run makes allocate, free and invalid-allocation
INT31 calls on each of two protected-mode entries, then returns to DOS.
The handler calls an ordinary C dispatcher compiled with `-mgeneral-regs-only`
and `-Werror=excessive-regsave`. The C checks cover edits to all seven GPRs,
stack canaries, returned carry and DF, and restoration of live IF/DF. The QEMU trace independently
checks incoming EAX/CX for allocation, EAX/BX for free and full-width
register sentinels for every interrupt. This tests the interrupt boundary
using a small in-guest dispatcher. Live LDT loading and production DPMI
services have separate qualification.

## Live LDT selectors

Run `run.rb --ldt TOOLCHAIN DOS_IMAGE NEW_OUTPUT` to qualify the C-only
LLDT/SLDT API in both the IA16 monitor and i386 client. This uses the same
headless 486 guest, INT3-to-monitor return, DOS call and batch completion check
as the context-transfer lane.

The monitor constructs a GDT LDT descriptor and a writable data entry in its
owned LDT. After entering protected mode it requires the DOS guest's previous
visible LDTR selector to be null, then checks IA16 LLDT/SLDT load and readback.
The i386 client checks SLDT, unloads with selector zero, checks the null
readback, reloads the monitor's LDT selector and checks it again. It transfers
to a C function with DS, ES and SS all set to the live TI=1 selector. The LDT
data descriptor uses a base 0x1000 bytes above the normal GDT data base; the
client adjusts its C effective addresses by the matching amount to read and
write the same probe and stack canaries through that alternate segment base.
After the INT3 transfer back, the monitor verifies the changed probe through
its normal data selector, checks both table guards and stack guards, repeats
the client entry, and unloads LDTR to null before restoring the saved GDT and
returning to DOS.

This lane qualifies the null-prior-selector DOS case and same-CPL ring-0
selector use on QEMU's 486. It does not qualify restoration of a non-null
pre-existing LDTR, faults from malformed descriptors, privilege changes,
physical hardware or production DPMI services. The guest C files use the
public context-transfer and LLDT/SLDT APIs without inline assembly.

## Live control-register reads

Run `ruby run.rb --control-reads TOOLCHAIN DOS_IMAGE NEW_OUTPUT` with the
installed x86 context headers. The headless Pentium guest enters protected
mode twice. The C client reads CR0 and CR4 while GDB checks live values,
toggles CR0.NE, and restores the original value in each visit. The runner
checks the MOV encodings, source and tool hashes, and DOS batch completion.
