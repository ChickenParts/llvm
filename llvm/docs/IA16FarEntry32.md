# IA16 386 foreign far-call entry

`clang::ia16_far_entry32` defines a 16-bit entry point for a real-mode
foreign `CALL FAR` on a 386 or newer. The initial ABI supports the tiny and
small IA16 memory models. Include `<ia16intrin.h>`.

```c
extern unsigned char host_stack_top[] __attribute__((aligned(2)));

[[clang::ia16_far_entry32(host_stack_top)]]
void host_entry(ia16_far_entry32_state_ptr_t incoming) {
  if (!(incoming->eax & 1))
    return;
  /* Set up protected mode and resume through ia16_context_transfer32. */
}
```

The linker supplies the stack-top symbol as a near offset relative to the
entry CS. The entry bridge establishes C DS, ES and SS from CS, clears DF
and masks interrupts while running the C body. Lay out its code, near data,
and writable owned stack to match that segment contract. The bridge uses
34 bytes below the incoming SP for its temporary save and another 56 bytes
on the owned stack for the snapshot and synthetic near frame, before the
ordinary C frame is allocated. Those ranges and the foreign return frame
must stay disjoint. The caller owns NMI policy. The initial ABI assumes
an exclusive owned stack for the duration of the call.
The bridge preserves integer and segment state. Keep the C body and its
callees free of floating-point work when the foreign caller's x87 state
must survive.

The read-only SS-qualified snapshot is valid during the C invocation. It
contains EAX through EBP, full ESP, DS, ES, FS, GS, SS, CS, the entry IP, the
original far return IP and CS, and the incoming FLAGS. ESP is the value on
entry, after the hardware far call pushes its return words. The saved
return IP and CS identify the caller's continuation. The entry IP and CS
identify the current entry point. The compiler keeps the hardware frame
on the original incoming stack.

Returning from the C body is the real-mode failure path. The bridge
restores the original registers and flags, sets CF and issues RETF on the
original incoming stack. Use this path while the original real-mode
environment is still valid. The protected-mode success path uses
[`ia16_context_transfer32`](IA16ContextTransfer.rst) to resume the saved
far continuation with the descriptors and flags supplied by the host.
The C body owns descriptor setup and the mode transition.

Call this entry using the foreign far-call ABI. Clang diagnoses ordinary
direct and indirect C calls.

## CPU-dispatched real-mode far entry

Use `clang::ia16_dispatched_far_entry` in freestanding C with the tiny or
small memory model. The entry begins with the fixed byte sequence
`EB 03 90 90 90`, including in optimized and LTO builds.

```c
#include <ia16intrin.h>

volatile ia16_dispatched_far_control_t control;
extern unsigned char service_stack_top[] __attribute__((aligned(2)));

void handle_word(ia16_dispatched_far_regs16_ptr_t);
void handle_full(ia16_dispatched_far_regs32_ptr_t);

[[clang::ia16_dispatched_far_entry(control, service_stack_top, 512,
                                  handle_word, handle_full)]]
void service_entry(void) {}
```

The provider initializes `control.cpu386` to zero until it has established
that the processor supports the 386 instruction set. A nonzero value selects
the full-width handler. The provider initializes `control.active_depth` to
zero before publishing the entry. The bridge owns that byte thereafter.
Each entry has its own control record and its own stacks. Compile the word
handler and its callees for the 8086 instruction set. Compile the full-width
handler and its callees for the minimum CPU the provider accepts on that path.
The entry and C handlers use the same code segment. The provider maps near
data, the control record and the owned stacks at their CS-relative offsets. The stack-top linker
symbol is an even offset. Reserve four consecutive slots below it. The even
stride must be in the range 128 through 16382, and all four slots must fit in
the segment without wrapping.

The caller makes a real-mode indirect 16:16 far call with a 16-bit stack and
TF clear. The incoming SP must allow 20 writable bytes below the hardware
return frame on the 8086 path, or 42 bytes on the 386 path, without wrap or
overlap with the new slot. Each handler receives a writable SS-qualified
register snapshot on its own stack. It may modify the seven GPR fields and
CF. To return a word on the 386 path, replace only the low half of the
corresponding field. Segment fields describe the incoming state. The bridge
restores the original segments, including FS and GS on the 386 path, the
original caller's SS:SP and ESP high half on the 386 path, all other FLAGS
bits, and the original far return words. The bridge masks interrupts during
both stack switches and calls C with IF and DF clear.

Four synchronous invocations may be active at once. The fifth returns via
RETF with CF set and all other caller state preserved, without calling either
handler. Each slot spends 44 bytes on the register record and bridge
bookkeeping, plus the four bytes for the near C call and its argument.
Budget the remaining bytes for the handler, its callees and, for nesting,
the next far call's frame and incoming save area. The stack belongs to the
active call until it returns. Handlers must return normally, leave IRQs
masked, avoid changing the memory model or processor mode, and avoid
floating-point or vector operations when the caller's state must survive.
Asynchronous reentry, including from an NMI handler, is outside this ABI.

A C client may use `__ia16_farcall` for a word-register call at the current IF,
or `__ia16_farcall32_on_stack` for a 386+ full-register call with explicit
SS:SP and IF clear. Both take a packed runtime far address. Form that address
from the provider's actual runtime segment and the linked entry offset.
