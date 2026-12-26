# C interfaces for 32-bit x86 protected interrupts

Include `<x86interruptintrin.h>` in a freestanding i386 translation unit.
Each entry form specifies its hardware frame and stack requirements. The
monitor owns the descriptors, interrupt policy and stack capacity. Build
the handler and every routine it calls with `-mgeneral-regs-only`.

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

## Reading control registers

`x86_read_cr0()` and `x86_read_cr4()` from `<x86contextintrin.h>` read live
processor state. Each call performs a privileged MOV at the point where it
executes, including when its result is discarded. The caller must run at
CPL0 and must qualify CR4 support before reading CR4. The original 80386
provides CR0 but does not implement CR4.

## Entering a ring-3 context

Include `<x86contextintrin.h>` in a freestanding i386 ELF translation unit.
`x86_ltr(selector)` loads the task register from a valid GDT TSS descriptor and
`x86_str()` reads its visible selector. The provider must install a valid TSS
before enabling privilege transitions.

```c
x86_context32_t client = {
    .eax = 0,
    .ds = 0x2b,
    .es = 0x2b,
    .eip = 0x1234,
    .cs = 0x23,
    .eflags = 0x202,
    .esp = 0x700000,
    .ss = 0x2b,
};
x86_enter_cpl3_32(client); /* does not return */
```

`x86_enter_cpl3_32` copies and stages the supplied `x86_context32_t` on the
current ring-0 stack, constructs the outer-privilege five-dword IRETD frame,
and enters CPL3 without writing to the client stack. The compiler preserves
the requested CF, PF, AF, ZF, SF, TF, IF, DF and OF flags and sets reserved
bit 1. Other EFLAGS bits are cleared, including IOPL, NT, VM, VIF and VIP, so
the initial IOPL policy is zero. The code and stack selectors must name valid
ring-3 descriptors; CS may have D=0 or D=1, and the writable SS descriptor must
have B=1. DS, ES, FS and GS must also be valid selectors when nonzero. The
current provider stack and data segment must address the context object.

The transition is terminal. It requires protected mode, a loaded task register
with a valid SS0:ESP0 pair, and does not configure the TSS, IDT, paging,
interrupt policy, or client descriptors. Invalid descriptors fault according
to the processor architecture.

To restore a saved context that includes EFLAGS.AC, use
`x86_resume_cpl3_32(context)` for B=1 or
`x86_resume_cpl3_16(context, return_ss)` for B=0. These terminal operations
use the same provider stack and descriptor contracts as the corresponding
launch operations, including the B=0 return-stack alias. On a 486 or later,
the client's AC bit follows the supplied context, whether set or clear.
The same privilege mask applies, so IOPL remains zero and NT, VM, VIF and
VIP remain clear. The caller owns CPU qualification and CR0.AM. Normal
launch continues to clear AC.

## CPL3 interrupt entry on the TSS stack

`clang::x86_owned_cpl3_interrupt32(provider_ds, provider_es)` declares an
owned no-error-code interrupt entry reached from CPL3 through a 32-bit
interrupt gate. It is available only to freestanding i386 ELF code.

```c
[[clang::x86_owned_cpl3_interrupt32(0x20, 0x28)]]
void client_service(x86_owned_cpl3_interrupt32_state_t *state) {
  state->eax = (state->eax & 0xffff0000u) | 0x27u;
  state->eflags &= ~1u;
}
```

The processor switches to the active TSS's SS0:ESP0 and pushes the five-dword
outer-privilege frame. The compiler saves client GPRs and data selectors only
on that provider stack; it does not use client-stack scratch. It captures
`ss`, `esp`, `eip`, `cs` and `eflags` from the hardware frame, switches DS and
ES to the supplied ring-0 selectors, nulls FS and GS, clears DF, disables
interrupts, and calls the ordinary i386 C body. SS remains the TSS-selected
ring-0 stack selector. Provider DS and SS must have compatible bases for C
stack and data accesses. Provider ES must be a suitable ring-0 data selector.

The body must be reached by the hardware interrupt gate, not called from C.
Normal return applies only the seven GPR edits and EFLAGS arithmetic-bit mask
`0x8d5`; it restores the original client DS, ES, FS and GS and executes IRETD
using the original hardware EIP, CS, ESP, SS and non-arithmetic EFLAGS. Writes to
`state->ss`, `state->esp`, `state->eip` or `state->cs` do not redirect return.
The handler may instead use `x86_context_transfer32` for a terminal handoff to
a provider continuation.

The gate must be an interrupt gate and the client stack must use SS.B=1. The
provider owns the TSS, descriptors,
IDT, IRQ routing and fault policy. The C body and its callees must use
`-mgeneral-regs-only`, the ordinary stack ABI without `-mregparm`, and disabled
unwind tables and stack protectors. Because FS and GS are null during the body,
it must not use TLS or other FS/GS-based addressing. Nested asynchronous entry,
error-code exception entry and stock Doom's ring-3 CLI/STI behavior are outside
this initial contract. The user context should be entered through
`x86_enter_cpl3_32`, which enforces IOPL=0.


### Mixed-privilege debug entry

```c
[[clang::x86_owned_mixed_debug32(0x20, 0x28, X86_OWNED_DEBUG32_SET_RF |
                                          X86_OWNED_DEBUG32_CLEAR_TF)]]
void debug_entry(x86_owned_mixed_debug32_state_t *state);
```

Install one 32-bit no-error interrupt gate for vector 1. The entry uses
saved CS.RPL to distinguish a CPL0 frame from a CPL3 frame. CPL0 uses the
interrupted provider stack. CPL3 uses TSS SS0:ESP0. Both paths require B=1
stacks, and each possible provider SS must address the same C stack memory
as provider DS. No C call frame or outer SS:ESP is assumed on a same-level
entry.

`state->cs & 3` reports the origin. The state holds the uninterrupted
SS:ESP, selectors and GPRs. For CPL0, ESP is the original value before the
CPU pushed the three-dword frame. For CPL3 the values are read from the
five-dword frame. The bridge returns through that original frame. C can
apply the normal seven GPR and arithmetic-flag edits. Structural edits are
ignored. The other owned CPL3 C and instrumentation constraints also apply.

The third argument is a constant bit mask, or zero for arithmetic flags
only. `X86_OWNED_DEBUG32_SET_RF` allows a handler to set RF by setting bit
16 in the staged flags and preserves any incoming RF. Separately,
`X86_OWNED_DEBUG32_CLEAR_TF` allows C to clear an incoming TF by clearing
bit 8 in the staged flags. The gate cannot set TF. DR6 interpretation,
debug registers, and the ownership of any STI single step remain with the
provider.

### CPL3 error-code exceptions

```c
[[clang::x86_owned_cpl3_exception32(0x20, 0x28)]]
void client_fault(x86_owned_cpl3_exception32_state_t *state,
                  unsigned int error_code);
```

Install this entry in a 32-bit interrupt gate for a CPU exception that
pushes an error dword while transitioning from CPL3 to CPL0 through TSS
SS0:ESP0. It has the same selector, stack, C ABI and instrumentation
requirements as the B=1 no-error entry. The state layout and captured
client SS:ESP are also identical. C receives the CPU error code by value.
Normal return allows edits to EIP as well as the seven GPRs and arithmetic
EFLAGS bits. The bridge discards exactly one error dword before IRETD and
preserves the original CS, SS:ESP, data selectors and non-arithmetic flags.
The entry can also use the ordinary nonreturning provider transfer.

### CPL3 clients with 16-bit stacks

For an `SS.B=0` client, call `x86_enter_cpl3_16(context, return_ss)`
with the existing `x86_context32_t` and a constant ring-0 GDT selector.
Install a 32-bit, no-error DPL3 interrupt gate with:

```c
[[clang::x86_owned_cpl3_interrupt32_stack16(0x20, 0x28, 0x30)]]
void client_service16(x86_owned_cpl3_interrupt32_state_t *state) {
  state->eax &= 0xffff0000u;
}
```

The two operations use the same register, flag and privilege policy as their
32-bit-stack counterparts. The TSS stack remains 32-bit. CS may use D=0 or
D=1. The state records all 32 bits of the interrupted ESP, and normal return
preserves it. No client-stack scratch is used by the bridge.

The launch selector and the gate's third argument each identify a present,
writable, expand-up, DPL0 GDT stack descriptor with B=0 and limit 0xffff.
Its base must equal the relevant provider SS base plus the 64 KB offset window
containing the final return data. The launch's 20-byte IRETD frame or the
gate's contiguous 32-byte POPAD image and 20-byte IRETD frame must fit entirely
inside that window without wrapping. A provider can use one selector for both
operations when their return frames use the same window. The provider owns the
descriptor and must keep it valid, prevent reentry or NMI during the stack
switch, and ensure sufficient space throughout the ordinary ring-0 stack use.

The compiler switches to this alias just before returning to CPL3, using
the client's high ESP and the low SP of the same ring-0 return location.
This prevents processors that preserve the current high ESP during IRETD
to B=0 from exposing part of the provider stack pointer. On processors that
restore full ESP from the frame, the frame contains the same client value.
For no-error interrupts, keep the B=0 `x86_owned_cpl3_interrupt32_stack16`
gate separate from the B=1 `x86_owned_cpl3_interrupt32` gate. Error-code and
vector-table forms have their own entry contracts.

### CPL3 error-code exceptions with a 16-bit provider return alias

The same error-code state and edit rules apply to
`clang::x86_owned_cpl3_exception32_stack16(provider_ds, provider_es, return_ss)`.
Use the 16-bit alias contract above. The error gate can receive CPL3 clients
with either SS.B=0 or SS.B=1 using the same gate entry and return alias. The
TSS-selected ring-0 provider stack remains B=1, and the gate captures the
client's full saved SS:ESP from the hardware frame.

The provider POPAD image, one error dword and the outer IRETD frame together
occupy 56 contiguous bytes in the alias window. After restoring the saved
GPRs, the bridge advances the alias's low SP past the error dword and leaves
the seeded upper ESP unchanged while reading the return frame. For a B=0
client, this preserves the original upper ESP on processors that retain it
across IRETD. For a B=1 client, IRETD loads the full client ESP and SS from the
outer frame. In both cases the gate ignores C edits to structural state
members and returns through the same B=0 ring-0 alias.

This mixed-width behavior is exercised by
`llvm/utils/ia16/cpl3-mixed-width-exception-runtime`: the client raises #GP,
switches to a same-base B=0 stack with a nonzero upper ESP, raises #NP, switches
back to B=1, and raises #GP again. Both exception vectors target the same C
entry; the probe checks the three saved stack images and DOS recovery under
QEMU and a strict Bochs i386 model.

### CPL3 gates shared by an IRQ and an error-code exception

```c
extern unsigned char provider_stack_top[];

[[clang::x86_owned_cpl3_mixed_frame32(0x20, 0x28, 0x30, &provider_stack_top)]]
void shared_gate(x86_owned_cpl3_interrupt32_state_t *state,
                 unsigned has_error, unsigned error_code);
```

Install this entry in a DPL0 32-bit interrupt gate for an outer-CPL
transition from CPL3. The TSS must supply a B=1 ring-0 stack with its
SS-relative ESP0 equal to the value of the external linker symbol named
in the fourth operand. That value must be fixed while the gate is active.
The provider must use separate gates for same-CPL faults and keep
interrupts disabled while executing provider code.

The bridge classifies the raw entry ESP before reading the hardware
frame. ESP0 minus 20 means an IRQ frame and passes zero for both
`has_error` and `error_code`. ESP0 minus 24 means an exception frame and
passes one for `has_error` and the CPU error dword, including zero for
`#GP(0)`. An unexpected extent halts with maskable interrupts disabled.

Both forms use the mandatory B=0 return stack alias and support either
client stack width. The alias must cover the contiguous 60-byte return
area immediately below ESP0 without wrapping. This area includes the
32-byte POPAD image, an internal presence tag, the error dword or an IRQ
placeholder, and the original 20-byte IRETD frame. The provider must also
reserve lower stack space for the full entry and the C handler, and
prevent NMI or reentry during the return alias switch.

The existing CPL3 arithmetic-flag and GPR edit rules apply. Only an
error-code frame honors EIP edits. A normal return consumes just the
five hardware return dwords for IRQs and additionally removes the
hardware error word for exceptions. The handler can use the existing
nonreturning provider transfer.

### Compact CPL3 provider vector table

```c
[[clang::x86_owned_cpl3_interrupt32_table(0x20, 0x28)]]
void client_vector(x86_owned_cpl3_interrupt32_state_t *state,
                   unsigned int vector);
```

This attribute emits an addressable table of
`X86_OWNED_CPL3_INTERRUPT32_TABLE_ENTRIES` (256) provider entry stubs for
32-bit IDT gates reached from CPL3. The function symbol is the base; vector
`n` is at `base + n * X86_OWNED_CPL3_INTERRUPT32_TABLE_STRIDE`, for `n` in
`[0, X86_OWNED_CPL3_INTERRUPT32_TABLE_ENTRIES - 1]`. Each entry is seven
bytes: a `push imm8` vector tag and a near `jmp rel32` to the shared bridge.
The bridge converts the sign-extended tag to an unsigned value and passes it
as the second C argument. It captures the same normalized outer state as
`x86_owned_cpl3_interrupt32`, including the hardware-saved client SS:ESP, and
uses the same register and arithmetic-flag edits and IRETD return.

The processor switches to the active TSS stack before executing the stub, so
the tag and bridge scratch stay on the provider stack. No client-stack scratch
is used. Entries are no-error-code CPL3 IDT targets; do not install this table
for CPL0 delivery or a processor exception that pushes an error code. Use the
separate CPL3 exception entry for those exceptions. This is the provider IDT
ingress table, not a table of client-callable default chains returned by
DPMI 0204h.

The optional third selector selects the #389 SS.B=0 return alias:

```c
[[clang::x86_owned_cpl3_interrupt32_table(0x20, 0x28, 0x30)]]
void client_vector_mixed(x86_owned_cpl3_interrupt32_state_t *state,
                        unsigned int vector);
```

Omit the third argument for clients restricted to SS.B=1. Supply it when a
client may use either width or reload SS with a descriptor of the other
width. One alias-backed table handles both widths without changing the IDT.
The bridge applies the same return sequence for every entry. IRETD loads the
full saved ESP for SS.B=1 and preserves the seeded upper half for an SS.B=0
return on CPUs that only load SP in that case. The alias descriptor constraints
above apply, with a 56-byte contiguous return window for POPAD, the vector
tag and IRETD. The provider owns the TSS and ESP0, IDT descriptors, vector
policy, masking and interrupt ownership. Both `<x86interruptintrin.h>` and
`<ia16intrin.h>` provide the stride macro.

### CPL3 return continuations

A provider can give an i386 protected-mode callback a same-privilege
`IRETD` return address that transfers control back to the provider via a
DPL3 interrupt gate. Declare the return address as an empty, non-inline
function on freestanding i386 ELF:

```c
[[clang::x86_cpl3_interrupt_thunk(0x31)]]
void callback_return(void) {}
```

The address of `callback_return` denotes an `INT imm8` instruction followed
by `UD2`. There is no C prologue, call frame, register change, flag change,
or stack access before the interrupt instruction. All vectors from 0 to 255
use the two-byte encoding, including vector 3. Use this address as a code
offset in a suitably mapped CPL3 code segment. Install a DPL3 no-error
interrupt gate for the chosen vector and supply a valid TSS ring-0 stack to
receive the transition. The owned CPL3 handler can then read the actual
callback register and segment state and transfer control to the provider's
continuation without returning. An ordinary return from the gate instead
reaches `UD2`.

Keep the attribute on the first declaration. Take the symbol's address;
ordinary C calls to the thunk are invalid.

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

## Client-callable default interrupt chains

```c
[[clang::x86_cpl3_interrupt_chain_table16(0x31)]]
void defaults16(void) {}

[[clang::x86_cpl3_interrupt_chain_table32(0x31)]]
void defaults32(void) {}
```

These symbols identify two tables of 256 entries. Select a code descriptor
with D=0 for the first table and D=1 for the second. Use the corresponding
`x86_cpl3_interrupt_chain16_offset(vector)` or
`x86_cpl3_interrupt_chain32_offset(vector)` function to find an entry. The
tables occupy 1096 and 1112 bytes, respectively. The provider chooses
linker layout and selectors so every 16-bit entry is representable as a
16-bit offset.

Reach a chain entry at CPL3 with a frame of its operand width, for example
with PUSHF and a same-privilege far CALL. The stub pushes a sign-extended
eight-bit vector in a word or dword and uses a dedicated DPL3 no-error
software gateway. The gateway's saved client SS:ESP points at the tag,
followed by the original IP, CS and FLAGS fields of the requested width.
The gateway return IP is the offset of the first entry in the tag's
32-vector block plus 130. Validate it and the tag, and use the provider's
checked access to the caller frame to apply any desired FLAGS changes.
The table consumes the tag without changing GPRs or flags and returns
through the original chain frame with IRETW or IRETD. The stack must have
two operand-width words of writable scratch beneath that frame.

These are client code addresses. The host owns descriptor mapping,
DPMI 0204h/0205h bookkeeping and the gateway's reflection policy. The
public gateway must use the table tag to route a software chain without
entering a hardware error-code gate for that vector.

## Interrupt entry on an owned provider stack

`clang::x86_owned_interrupt32` is a separate entry contract for a 32-bit
interrupt gate in freestanding i386 ELF. A DPMI provider can use it when the
client's data and stack selectors have different bases from the provider's.

```c
extern unsigned char provider_stack_top[] __attribute__((aligned(16)));

[[clang::x86_owned_interrupt32(provider_stack_top, 0x20, 0x20)]]
void service(x86_owned_interrupt32_state_t *state) {
  state->eax &= 0xffff0000u;
  state->eflags &= ~1u;
}
```

Install the symbol as a same-privilege ring-0 32-bit interrupt gate with no
error-code word. The client must have a writable 32-bit stack with 52 bytes of
scratch below the hardware interrupt frame. Its visible stack selector must be
valid for loading into a data segment register, because the bridge loads it
into FS to retain the original stack base while it runs C on the provider
stack. It must remain valid through return: the bridge reloads it into SS
before restoring the interrupted ESP and executing IRETD. The entry bridge
captures the client state before accessing provider data or invoking C.

The second and third attribute arguments are nonzero ring-0 GDT selector
constants. The second sets both DS and ES, and the third sets SS. Their
descriptors must have compatible bases for ordinary C pointers. The linker
supplies the first argument as a 16-byte-aligned offset relative to the
provider SS base. The provider stack must not overlap the client stack and
must have room for the 64-byte state, 16-byte argument area, near return
address and C frames. The stack is exclusive to one active gate invocation.

The 64-byte state holds the client GPRs, zero-extended selectors, the
entry ESP after the processor pushed the interrupt frame, and EIP and EFLAGS
from that frame. The state pointer is valid only during the C invocation.
Normal return applies edits to the seven GPRs and the CF, PF, AF, ZF, SF and
OF flags. It restores the original selectors, stack, EIP and other flags and
resumes the client with IRETD. A terminal service can instead call
`x86_context_transfer32` to resume a provider continuation on another stack.
The original data selectors must remain valid for the bridge's selector
reloads; IRETD also needs the original code selector. This returning entry
does not accept cached SS state whose visible selector was invalidated by a
GDT switch.

An execute-breakpoint handler can opt in to setting EFLAGS.RF by adding
`[[clang::x86_owned_interrupt32_resume_flag]]` to this no-error entry. With
the opt-in, setting bit 16 in `state->eflags` sets RF in the interrupted frame.
A clear staged bit leaves the original RF value unchanged, as does an entry
without the opt-in. The bridge never permits the state record to clear RF or
edit other control flags through this option. This lets a #DB handler resume
past an execute breakpoint while leaving the debug-address slot armed.

The bridge clears DF and sets FS and GS to null before invoking C. Keep IF
clear until the terminal transfer or the original interrupt return. Compile
the handler and its callees with `-mgeneral-regs-only`, and keep them free of
TLS, stack-protector, or other instrumentation that relies on FS or GS. The
provider owns the descriptors and NMI and fault policy. Enter the function
through the hardware gate. Ordinary C calls and unwinding through the boundary
are unsupported. Build the gate translation unit as freestanding static ELF
with the ordinary i386 stack-argument ABI and unwind tables disabled.

## Error-code exception entry on an owned provider stack

Exceptions whose processor frame contains an error code use a separate entry
contract. Declare a freestanding i386 handler with
`clang::x86_owned_exception32`:

```c
extern unsigned char provider_exception_stack_top[]
    __attribute__((aligned(16)));

[[clang::x86_owned_exception32(provider_exception_stack_top, 0x20, 0x20)]]
void selector_fault(x86_owned_exception32_state_t *state,
                    unsigned int error_code) {
  state->eax = error_code;
}
```

The attribute arguments follow the owned no-error entry: the first names a
16-byte-aligned linker stack-top offset, the second selects provider DS and ES,
and the third selects provider SS. The function type is foreign-only and cannot
be called as an ordinary C function. The body receives the 64-byte
`x86_owned_exception32_state_t` record followed by the copied 32-bit CPU error
code using the ordinary i386 C stack-argument ABI.

Install the symbol as a same-CPL ring-0 32-bit interrupt gate for an exception
that pushes an error code. The client must enter with SS.B=1 and a valid
writable 32-bit stack. Its visible stack selector must be valid for loading
into FS and must remain valid through return, when it is reloaded into SS
before IRETD. The processor frame is error code, EIP, CS and EFLAGS; the
captured `state->esp` points at that error word. In addition to the 16-byte
exception frame, the compiler uses 52 writable scratch bytes below
exception-entry ESP, for 68 writable bytes below the interrupted ESP total.
Client DS and SS may have distinct bases, and both may differ from the
provider's.

The state fields follow the no-error record order and offsets. The seven GPRs
and EFLAGS arithmetic bits `0x8d5` are editable. `state->eip` is also editable
as a 32-bit offset in the original client CS; use it to resume at a valid
client instruction. The compiler preserves the original selectors, ESP, CS
and non-arithmetic EFLAGS, regardless of edits to their state fields. The
`error_code` argument is a copied input value and does not edit the hardware
word. On normal return the compiler restores the client context, discards the
error word exactly once and executes IRETD. A handler may instead call
`x86_context_transfer32` for a terminal transfer to a provider continuation.
To retry the faulting instruction, leave EIP unchanged after repairing the
fault cause.
The restored data selectors must remain valid, and IRETD must be able to load
the original code and stack selectors. A cached SS descriptor with an
invalidated visible selector is insufficient for this returning entry.

The entry clears DF, sets FS and GS to null before C, and expects IF to remain
clear until normal return or terminal transfer. Build the handler and its
callees with `-mgeneral-regs-only`, and avoid TLS, stack protectors, unwind
tables and instrumentation requiring FS or GS. The provider owns descriptor
tables, NMI policy and nested-fault behavior. The exception stack is exclusive
to one active entry; no nesting or fault recovery during the bridge is
supported. This interface does not claim privilege transitions, TSS stack
switching, V86, double-fault recovery, #PF or CR2 support.

## Entries on a 16-bit client stack

`clang::x86_owned_interrupt32_stack16` and
`clang::x86_owned_exception32_stack16` have the same argument and state
contracts as their respective entries above, but require the incoming stack
segment to have SS.B=0. The hardware gate is still a 32-bit same-CPL gate:
its frame contains 32-bit EIP, CS and EFLAGS words, plus a 32-bit error word
for an exception. These entry attributes are distinct from the SS.B=1 forms.

The client stack must provide 52 bytes of writable scratch below the frame.
The complete scratch and 12-byte interrupt frame or 16-byte exception frame
must fit within the writable segment limit and must be contiguous without
16-bit stack-pointer wrap. In particular, frame-start SP must be at least 52,
and the interrupted SP must be representable without wrapping. The saved
`state->esp` contains the full incoming ESP at the beginning of the hardware
frame, including its original upper half. The bridge preserves that full ESP
across normal return. As in the other entries, the stack pointer, segment
selectors and non-arithmetic flags are not editable through the state record.
The provider owns descriptor validity and fault policy.

## Runtime-indexed no-error vector table

`clang::x86_owned_interrupt32_table(stack_top, data_selector, stack_selector)`
declares `void handler(x86_owned_interrupt32_state_t *, unsigned int vector)`.
Its function symbol is the CS-relative base of 256 consecutive entries. Entry
`vector` is at `base + vector * X86_OWNED_INTERRUPT32_TABLE_STRIDE`; the
stride is seven bytes and the index must be in the range 0 through 255. A
mixed-width linker can reference this same symbol when constructing the IDT.
Each entry pushes a private tag and jumps to a shared owned-interrupt bridge.
The second argument is the unsigned vector number, including values above 127.

The #374 owned interrupt contract applies, including its no-error, same-CPL,
ring-0, SS.B=1 restrictions and single active entry. The tag uses four more
writable bytes below the hardware frame, for a total of 56 bytes of scratch;
the snapshot's ESP still identifies the original hardware-frame address. The
tag is removed before IRETD. These entries can also be reached by a compatible
32-bit PUSHFD followed by a far CALL, whose return frame has the same layout.
Such a caller must keep IF clear through the transfer and bridge. Do not use
the table for processor-error-code exceptions or SS.B=0 stacks.

## Local descriptor table register

On i386, include `<x86contextintrin.h>` and call `x86_lldt(selector)` and
`x86_sldt()`. On IA16, include `<ia16intrin.h>` and use `__ia16_lldt(selector)`
and `__ia16_sldt()`. The IA16 forms are available in every memory model
when targeting a 386 or newer. The selector and the result are both
`unsigned short`.

Use these operations in protected mode. LLDT requires ring 0 and raises
`#GP` for a selector outside the current GDT or for the wrong descriptor type.
An LDT descriptor that is not present raises `#NP`. Passing zero invalidates
the LDTR. SLDT reads the visible selector and can raise `#GP` at lower
privilege levels when the processor enables user-mode instruction prevention.
Both instructions raise `#UD` in real and virtual-8086 modes. The caller owns
the descriptors, interrupt policy and fault handling.

Both operations order compiler memory accesses around the instruction.
The intrinsics preserve FLAGS and the loaded data, stack and code selectors.
Loading LDTR does not refresh descriptor state already cached in segment
registers. Reload a client selector before using a changed descriptor.
Save the prior visible LDTR while in protected mode and restore it only
when the GDT contains its valid descriptor. Restore the original GDT and
LDTR together under the monitor's own interrupt policy before leaving
protected mode. These operations do not enter or leave protected mode.

See the [Intel instruction set reference](https://www.intel.com/content/www/us/en/developer/articles/technical/intel-sdm.html)
for LLDT and SLDT exceptions and selector semantics.

## Dedicated virtual-8086 gates

In freestanding 32-bit x86 ELF, use
`[[clang::x86_owned_v86_interrupt32(ds, es)]]` for a no-error-code event or
`[[clang::x86_owned_v86_exception32(ds, es)]]` for an exception with a
hardware error code. As with the owned CPL3 entries, the selectors identify
provider data, and the gate uses the active TSS's 32-bit ring-0 stack. Install
these gates only where an event is guaranteed to originate in V86. The
provider must keep maskable interrupts disabled while these gates could
otherwise receive a protected-mode event.

The handler accepts `x86_owned_v86_interrupt32_state_t *` or
`x86_owned_v86_exception32_state_t *`, with an additional `unsigned int`
error argument for the exception form. The state has the owned interrupt
layout, with the real-mode CS, SS, ES, DS, FS and GS copied from the hardware
frame. No client stack memory is used. The handler may edit GPRs and
arithmetic flags, and the exception handler may edit the low 16 bits of IP.
IRETD uses the original stack, segments and privilege flags. The exception
entry discards exactly one hardware error dword.

`x86_enter_v86(&context)` from `x86contextintrin.h` launches a
`x86_v86_context_t` without returning. It builds the nine-dword CPU frame
on the current ring-0 stack, forces VM and uses the requested IF and IOPL.
Use an active TSS with valid ESP0 and SS0, a 32-bit provider stack, clear
live NT, and user-accessible guest mappings if paging is enabled.

`[[clang::x86_owned_v86_shared32(ds, es, &stack_top)]]` handles a
no-error IRQ and a hardware exception using one V86-origin gate. Set
the active TSS ESP0 to the fixed, SS-relative linker symbol `stack_top`.
The handler takes `x86_owned_v86_shared32_state_t *`, `unsigned has_error`,
and `unsigned error_code`. The latter is zero for an IRQ. The entry
checks the 36- and 40-byte hardware frame depths and saved VM flag.
Unexpected depth or a missing VM flag stops at a masked HLT loop. Install
separate provider-origin gates while running on the provider stack. The
usual GPR and arithmetic-flag edits apply to both frame shapes. Only an
error-code entry may change the low return IP. Both return through IRETD.

An optional fourth operand names a nonreturning diagnostic function:

```c
[[noreturn]] void monitor_fault(unsigned entry_esp, unsigned saved_vm);
[[clang::x86_owned_v86_shared32(ds, es, &stack_top, monitor_fault)]]
void shared_gate(x86_owned_v86_shared32_state_t *, unsigned, unsigned);
```

The callback uses the ordinary C ABI. Before invoking it, the entry masks
interrupts, establishes the specified DS and ES, clears DF, and aligns the
interrupted provider stack. The raw hardware frame at `entry_esp` is left
intact. A classified frame with a clear VM flag passes
`X86_OWNED_V86_OTHER_VM_CLEAR`; an unexpected depth passes
`X86_OWNED_V86_OTHER_VM_UNKNOWN` because the entry cannot safely read a saved
EFLAGS word at an unclassified stack location. The handler can interpret
the raw frame using its own knowledge of the vector and report CR2 for #PF.
It must never return. The current 32-bit provider SS must have the same base
as DS and sufficient mapped writable space below the frame for the C call.
Provider-origin entries must not masquerade as V86 frames at the two fixed
ESP0 depths. No client entry state or IRETD frame is synthesized on this path.
The three-operand form continues to halt on unrecognized entries.
