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
data, the control record and the owned stacks at their CS-relative offsets.
The stack-top linker symbol is an even offset. Reserve four consecutive slots
below it. The even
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

An optional sixth constant argument selects a generic overflow result:

```c
[[clang::ia16_dispatched_far_entry(control, service_stack_top, 512,
                                  handle_word, handle_full, 0x80)]]
void service_entry(void) {}
```

The overflow code must be an integer constant from 0 through 255. If omitted,
the fifth invocation retains the original behavior: it sets CF and preserves
all other caller state. If supplied, the fifth invocation returns `AX=0`,
places the selected byte in `BL`, and sets CF. On a 386+ path only those low
parts are changed: the upper halves of EAX and EBX, BH, and every other
register and segment are preserved. A supplied zero is distinct from omitting
the argument. Overflow does not call a handler, reserve a slot, or change
`active_depth`; the original caller FLAGS are restored before CF is set.

Four synchronous invocations may be active at once. On the fifth, the default
overflow path returns via RETF with CF set and no handler call. Each slot
spends 44 bytes on the register record and bridge bookkeeping, plus four bytes
for the near C call and its argument. Budget the remaining bytes for the
handler and its callees. The stack belongs to an active call until it returns.

The bridge saves registers in public ABI order, then uses 16-bit word copies
between the disjoint saved frame and the owned slot. The tested `-Oz` entry
with an overflow byte is 359 bytes of text in both the relocatable fixture
and its LTO-linked guest. This count excludes both C handlers and the slots.

The entry captures incoming FLAGS with PUSHF before CLI. If a maskable IRQ
arrives in that short window, its hardware IP/CS/FLAGS frame is pushed below
the saved FLAGS word and the IRQ runs to completion before the outer entry
updates `active_depth`. The IRQ may temporarily use the first slot because
the outer entry has not reserved one yet; it must return and decrement that
slot before the outer entry resumes and allocates its own. Once the outer
entry masks IRQs, it increments the volatile
`control.active_depth` byte and reserves the matching slot before moving to
that slot's stack. The C handler starts with the slot reserved and IF clear.
It may explicitly enable interrupts in a controlled window; an IRQ that
calls the same entry sees the active count and uses the next slot. The outer
handler must keep its slot-owned state live until nested entries return.

For an IRQ during a handler's STI window, budget the interrupted slot for the
real-mode six-byte hardware frame, the compiler interrupt handler's saved
register/frame area and C call frames, the nested far CALL frame and the
nested entry's incoming save area: 20 bytes on an 8086 path or 42 bytes on a
386 path. The nested invocation uses another slot, with its own 44-byte
record, four-byte near C call frame, handler and callees. In this fixture's
O2 and Oz/LTO builds, the IRQ handler prologue saves 18 bytes and reserves
22 bytes of locals, in addition to the hardware frame, before its first C
call. Other handlers and optimization settings must budget their generated
frames and callees separately. The source-level IRQ regression keeps a guard
in both the interrupted handler and IRQ handler, checks that the nested
invocation returns to the same active depth, and verifies the caller's FLAGS
after the first real IRQ0. Handlers must leave IRQs masked before returning to
the bridge and must reserve space for every supported nested IRQ/call
combination. NMI, concurrent execution on another processor, and unbounded
reentry remain outside this single-CPU ABI.

A C client may use `__ia16_farcall` for a word-register call at the current IF,
or `__ia16_farcall32_on_stack` for a 386+ full-register call with explicit
SS:SP and IF clear. Both take a packed runtime far address. Form that address
from the provider's actual runtime segment and the linked entry offset.
