# IA16 real-mode C interrupt handlers

The interface targets the 8086 real-mode IP/CS/FLAGS interrupt frame. It does
not implement protected-mode privilege transitions or CPU exception error codes.

```c
#include <ia16intrin.h>

[[gnu::interrupt, clang::ia16_loadds]]
void handler(ia16_interrupt_frame_ptr_t frame) {
  auto regs = ia16_interrupt_registers();
  regs->ax = 0;
  frame->flags &= (unsigned short)~1u;
}
```

A handler must return void and accept one SS-qualified pointer to a complete
six-byte record. Variadic functions, ordinary DS pointers and direct calls are
rejected. The public `_t` typedefs keep address-space syntax out of handlers.

`ia16_interrupt_frame_t` contains IP, CS and FLAGS. Its pointer typedef uses
address space 2 (SS). Changes affect the hardware frame used by IRET. LLVM IR
uses a `byref` argument: a `byval` copy permits dead-store elimination of FLAGS
edits and is unsuitable for this interface.

`ia16_interrupt_registers()` is valid directly in a handler and returns an
`ia16_saved_registers_ptr_t`. The saved words, in increasing stack addresses,
are ES, DS, AX, CX, DX, BX, SI, DI and BP. Their area is fixed below the hardware
frame and above local allocations. The compiler exposes it through a builtin;
applications must not derive offsets from incidental assembly. Edited values
are restored on exit. SS and SP are preserved, not exposed for modification.

The compiler clears DF for C execution. IRET restores the interrupted FLAGS,
including IF and DF unless the handler changes the frame. The handler uses the
interrupted stack, so callers must provide enough stack space for the C body,
its helpers and firmware. No stack-switch service is implied.

Without `ia16_loadds`, the handler inherits DS. The explicit attribute on an
interrupt handler saves incoming DS and establishes DS=CS for a shared code/data
segment. Use it only when the linked program satisfies that layout. It does not
make arbitrary small-model data segments equal to CS. SS-qualified pointers
remain SS-relative, even when held in BX, SI or DI.

## Mutable far callbacks

A packet-driver callback is declared as a prototyped, non-variadic, void
function with `[[clang::ia16_far, clang::ia16_saveregs]]`. `ia16_far` alone
continues to describe an ordinary far C function. A valid saved-register
callback has a foreign-entry-only function type: ordinary direct and indirect C
calls, and casts that erase the callback type, are errors. The entry must be a
foreign `CALL FAR` and the callback returns with `RETF`.

On entry, the compiler saves the nine-word `ia16_saved_registers_t` image in
the incoming SS. Its fields, in increasing addresses, are ES, DS, AX, CX, DX,
BX, SI, DI and BP. `ia16_interrupt_registers()` returns the existing
SS-qualified address-space-2 pointer to this image; edits to all nine fields
are restored before `RETF`. The image has no return IP, CS or FLAGS fields, and
the foreign SS:SP and the far return address remain distinct and unchanged.

`ia16_loadds` is optional. When present, the callback saves incoming DS and
establishes DS=CS for its C body; the saved DS is restored on return. The
compiler clears DF before C execution. `CALL FAR` supplies no FLAGS image, so
IF and other FLAGS remain as the callback body leaves them; code that needs to
preserve IF must do so explicitly. No private-stack switch or hardware-frame
copying is part of this callback contract. The
`llvm/utils/ia16/far-callback-runtime` fixture checks edited registers, foreign
segments and stack, near data access, RETF, and a negative control in QEMU.

## Calling an existing BIOS vector

`ia16_intrchain(address, regs)` invokes a packed segment:offset vector returning
with IRET. `ia16_regs_t` aliases the existing firmware-call frame: AX, BX, CX, DX,
SI, DI, BP, DS, ES and FLAGS. All fields are inputs and outputs for intrchain.
Use an explicitly SS-qualified pointer when passing a stack frame through helpers
with DS different from SS.

The target sees supplied FLAGS with IF and TF cleared, and an interrupt return
frame containing the original supplied FLAGS. Its returned register state and
FLAGS are copied back. The C caller's registers, segments, stack and IF are
preserved; DF is clear on return. The target must preserve SS:SP and return via
IRET. This operation makes a call to the old vector; it is not a tail transfer of
the interrupted stack. The separate `__ia16_farcall` retains its RETF contract.

## Validation boundaries

Focused Sema, IR verifier, optimizer and machine-code tests cover the contract.
Real-mode fixtures additionally exercise register/segment sentinels, edited
FLAGS in both carry directions, DF, fixed locals, opaque SS pointers and BIOS
chaining. Passing these fixtures does not establish broad LLVM release acceptance
or hardware coverage; retain the per-run results alongside consumer validation.
