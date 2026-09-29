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
including IF and DF unless the handler changes the frame. By default, the handler uses the
interrupted stack, so callers must provide enough stack space for the C body,
its helpers and firmware. The optional private-stack contract below moves C
execution to a linker-provided resident stack.

Without `ia16_loadds`, the handler inherits DS. The explicit attribute on an
interrupt handler saves incoming DS and establishes DS=CS for a shared code/data
segment. Use it only when the linked program satisfies that layout. It does not
make arbitrary small-model data segments equal to CS. SS-qualified pointers
remain SS-relative, even when held in BX, SI or DI.

## Private-stack interrupt handlers

For an 8086 tiny- or small-model resident handler, declare three distinct,
external linker symbols and add `ia16_private_stack` to the interrupt function:

```c
extern unsigned char irq_stack_bottom[] __attribute__((aligned(2)));
extern unsigned char irq_stack_top[] __attribute__((aligned(2)));
extern unsigned char irq_scratch[12] __attribute__((aligned(2)));

[[gnu::interrupt, clang::ia16_loadds,
  clang::ia16_private_stack(irq_stack_bottom, irq_stack_top, irq_scratch)]]
void disk_interrupt(ia16_interrupt_frame_ptr_t frame) {
  ia16_saved_registers_ptr_t regs = ia16_interrupt_registers();
  regs->ax = 0;
  frame->flags &= (unsigned short)~1u;
}
```

The declarations do not allocate storage. The linker must place the stack and
scratch in the handler's CS segment. Stack bounds must name byte or word
objects with at least two-byte alignment; scratch must be writable, complete,
at least 12 bytes, and similarly aligned. Definitions, pointer expressions,
casts, and overlapping or out-of-segment storage do not satisfy this contract.
Clang checks declaration shape and alignment; placement and range sizes remain
the linker's responsibility. All redeclarations must inherit or repeat the
same three symbols.

The stack grows downward from the even, one-past `irq_stack_top` offset.
Reserve space for the 24-byte hardware/saved-register frame, frame-copy
temporaries, locals, maximum call depth, and any supported NMI handler. Place
guards outside the usable range. Scratch is separate from this stack and from
the interrupted frame. Its 12 bytes hold old SS, old hardware-frame SP, saved
AX, tail target offset, tail target segment, and live entry FLAGS, respectively.
The scratch and stack support one active private invocation.

Before ordinary prologue pushes, the compiler saves incoming state using CS
accesses, disables maskable interrupts, and switches to SS=CS and
SP=`irq_stack_top-6`. Every stack switch uses adjacent `MOV SS` and `MOV SP`
instructions. It then constructs the standard nine-word register save area
and copies the incoming IP/CS/FLAGS to the private hardware frame. The existing
AS2 pointers refer to these private copies while C runs. DF is clear for C;
`ia16_loadds` independently selects DS=CS for resident near data.

A normal return copies all edited register and hardware-frame words back to
the interrupted stack, restores its SS:SP, pops the nine saved registers, and
executes IRET. The interrupted stack therefore still requires 18 writable
bytes immediately below its six-byte incoming hardware frame, with 16-bit
offset wrap. It must not alias the private stack or scratch. The compiler uses
explicit word copies with wrapped offsets rather than a string copy.

Dynamic stack allocation, realignment, unwinding, exceptions, coroutines,
returns-twice control flow, and naked/raw entry are unsupported. The handler
must not enable interrupts or recursively enter a handler sharing its scratch.
Direct interrupt-enable builtins are diagnosed; called code and arbitrary
inline assembly must also honor this requirement.

### Terminal transfer to a saved vector

`__ia16_iret_tailchain(packed_address)` is valid only in a private-stack
interrupt handler. The packed 32-bit value contains offset in the low word
and segment in the high word; its expression is evaluated once. The operation
never returns. It restores the edited register image and the original SS:SP,
then jumps far to the saved vector with the original hardware frame in place.
The old handler returns directly to the interrupted caller with IRET.

The target sees the live incoming FLAGS, including arithmetic flags and DF,
with IF and TF cleared.
The hardware-frame FLAGS remain separately editable for the eventual IRET.
The target must be a valid saved vector and preserve SS:SP until its IRET.
`ia16_intrchain` below instead makes a returning call with a separate synthetic
frame; use it when C execution must resume after the old handler.

### NMI and validation limits

CLI does not mask NMI. The adjacent SS/SP sequence requires the target's
segment-load interrupt shadow to protect the transition. An ordinary NMI
handler needs its own entry path, must preserve the private scratch, and needs
reserved headroom on whichever stack it interrupts. Nested private handlers
sharing scratch and private-stack NMI handlers are unsupported. Platforms or
CPU revisions without the required transition protection need a separate
platform workaround before using this interface.

Code-generation tests check the adjacent switches and compiler frame layout.
Runtime results must separately identify tested emulator profiles, wrapped
stack offsets, register/frame edits, guard integrity, and tail-vector state.
A boot test alone does not prove instruction-boundary NMI behavior.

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

### Compact AX/BX-only no-output calls

`__ia16_intcall_axbx(vector, ax, bx)` is a separate, compact operation for
BIOS services whose only defined register inputs are AX and BX and whose
returned register values and FLAGS are not needed. For example, a teletype
call that does not inspect BIOS outputs can replace a full register frame:

```c
/* Full frame when the caller needs the service's returned state. */
ia16_regs_t regs = {0};
regs.ax = 0x0e41; /* AH=0Eh, AL='A'. */
regs.bx = 0x0007;
__ia16_intcall(0x10, &regs);

/* Compact call when AX/BX are the only inputs and outputs are discarded. */
__ia16_intcall_axbx(0x10, 0x0e41, 0x0007);
```

The vector must be an integer constant in `[0, 255]`. Registers other than AX
and BX have unspecified values on entry to the BIOS. The compiler preserves
its live general-register state, DS and ES around the interrupt. A target that
uses a stack with SS different from DS is supported because the helper saves
state through implicit stack operations, without DS-relative frame accesses.
The BIOS must preserve SS:SP and return with IRET. It may modify memory, so the
operation has unrestricted memory effects.

On an 8086-only function, the helper saves 16-bit GPRs. When ISA-386 is enabled
for the function, it saves full 32-bit GPRs and therefore preserves their upper
halves as well. Cross-width inlining of callees containing inline assembly is
blocked so the save sequence remains valid for the function's target.

The interrupt's IF state follows the value returned by the BIOS in its IRET
frame. DF is cleared before returning to C. Returned FLAGS and BIOS output
registers are not captured as C outputs. Keep using `__ia16_intcall(vector,
regs)` whenever the BIOS consumes another register, or whenever returned
registers or FLAGS are needed; that full-frame API keeps its input/output
contract unchanged.

## 386+ extended interrupt registers

The default interrupt ABI remains 8086-compatible and exposes the nine saved
16-bit words described above. A 386-only service uses the dedicated
`ia16_interrupt_service32` function attribute and its compiler-managed entry
and exit boundary. Keep the hardware entry and dispatcher at exactly the 8086
target; Sema rejects a helper call from an interrupt handler with another
effective CPU. The helper itself needs an i386-or-later target and an explicit
`no-x87` feature:

```c
[[clang::ia16_interrupt_service32]]
__attribute__((target("arch=i386,no-x87")))
static void e820_service(ia16_saved_registers_ptr_t saved,
                         ia16_interrupt_frame_ptr_t frame,
                         ia16_interrupt_registers32_ptr_t state) {
  if (state->eax != 0xe820UL || state->edx != 0x534d4150UL ||
      state->ecx < 20)
    return;
  state->eax = 0x534d4150UL;
  state->ecx = 20;
  state->ebx = 0;
  (void)saved;
  (void)frame;
}

[[gnu::interrupt]]
void int15(ia16_interrupt_frame_ptr_t frame) {
  ia16_saved_registers_ptr_t saved = ia16_interrupt_registers();
  if (saved->ax == 0xe820) {
    ia16_interrupt_registers32_t state;
    e820_service(saved, frame,
                 (ia16_interrupt_registers32_ptr_t)&state);
  } else {
    /* Keep AH=88h, E801h, and ordinary vector chaining on the 8086 path. */
    handle_legacy_service(saved, frame);
  }
}
```

The helper uses the ordinary IA16 near-call stack layout and three
SS-qualified pointers. Its attribute gives it a distinct calling convention:
it cannot be inlined or called indirectly, and Sema permits direct calls only
from an 8086-targeted IA16 interrupt handler. Entry lowering captures full
EAX, EBX, ECX, and EDX before any body spill or address calculation, then
initializes the state with those high halves, the original low words from the
interrupt save image, ES/DS/SI/DI/BP, and FLAGS from the hardware frame. The
body may edit all fields. Exit lowering commits the 16-bit fields and FLAGS,
then installs the four complete GPR outputs immediately before the 16-bit
function epilogue. The compiler rejects unsupported frame features and unsafe
inline assembly at this boundary.

`ia16_intrchain32(address, state)` is valid only inside this service helper.
It calls a saved vector with the full register state and a synthetic IRET
frame. As with `ia16_intrchain`, the target sees FLAGS with IF and TF clear
while the IRET frame contains the supplied FLAGS. The target's full-width GPRs,
segments, and returned FLAGS are copied back to `state`; the helper's live
registers and IF are preserved, and DF is clear on return. The target must
preserve SS:SP and return with IRET.

The full-width runtime fixture validates four distinct upper halves, all four
full-width inputs and outputs, an SS different from DS, and saved-vector
chaining through a 386+ real-mode path. The independent dispatch and legacy
branches remain 8086-compatible.

## Validation boundaries

Focused Sema, IR verifier, optimizer and machine-code tests cover the contract.
Real-mode fixtures additionally exercise register/segment sentinels, edited
FLAGS in both carry directions, DF, fixed locals, opaque SS pointers and BIOS
chaining. Passing these fixtures does not establish broad LLVM release acceptance
or hardware coverage; retain the per-run results alongside consumer validation.
