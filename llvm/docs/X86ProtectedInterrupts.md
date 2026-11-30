# C interfaces for 32-bit x86 protected interrupts

Include `<x86interruptintrin.h>` in a freestanding i386 translation unit.
The initial contract covers a 32-bit interrupt gate with no error-code word,
executing at ring 0 with no privilege change. The active stack must be a
writable 32-bit stack, and DS and SS must have compatible bases for ordinary
C pointers. The monitor owns the descriptors, interrupt policy and stack
capacity. Build the handler and every routine it calls with
`-mgeneral-regs-only`.

## Foreground call

```c
x86_intcall32_regs_t regs = {.eax = 0, .ecx = 1};
x86_intcall32(0x31, &regs);
```

The vector is an integer constant from 0 through 255. The second argument
points to a writable `x86_intcall32_regs_t` that remains valid across the
interrupt. The compiler loads EAX, EBX, ECX, EDX, ESI, EDI and EBP from the
image. CF, PF, AF, ZF, SF and OF come from the image's EFLAGS. The caller
keeps its other input flags, including IF and DF. The compiler writes the
returned GPRs and observed EFLAGS into the image before restoring the
foreground C ABI state, including its original IF and DF. Inspect the image
for a service's carry or error result. The handler must return normally to
the issuing code on its original stack.

## Interrupt entry

```c
[[gnu::interrupt, clang::x86_interrupt_gprs]]
void handler(x86_interrupt32_frame_t *frame) {
  x86_interrupt32_gprs_t *regs = x86_interrupt_gprs();
  regs->eax = (regs->eax & 0xffff0000u) | 0x27u;
  frame->eflags &= ~1u;
}
```

The explicit attribute gives this handler a compiler-owned register image.
Its fields follow PUSHAD order in memory, with seven editable GPRs and a
reserved saved-ESP slot. Leave the reserved slot unchanged. The existing
hardware frame contains EIP, CS and EFLAGS, with CS in the low 16 bits of
its dword. The builtin returns an image belonging to the current handler
invocation and can only be used inside the marked function. The compiler
clears DF before the C body and uses the edited GPRs and hardware frame on
IRETD. The caller owns the validity of changes to EIP, CS and control flags.

The [IA16/i386 guest fixture](../utils/ia16/context-transfer32-runtime/)
uses INT31 for descriptor-service dispatch and checks register and carry
results before resuming the IA16 monitor. The descriptor table and DPMI
service implementation are consumer-owned.
