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

`ia16_loadds(data_segment)` instead obtains the DS selector from an external
linker declaration. The operand names a link-time segment origin, not a
variable to read through incoming DS; `R_386_SEG16` converts that origin to a
paragraph selector. The runtime must use that selector for near data.

## Private-stack interrupt handlers

For an 8086 resident handler, declare three distinct,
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

The declarations do not allocate storage. By default the linker must place
the stack and scratch in the handler's CS segment. Stack bounds must name byte or word
objects with at least two-byte alignment; scratch must be writable, complete,
at least 12 bytes, and similarly aligned. Definitions, pointer expressions,
casts, and overlapping or out-of-segment storage do not satisfy this contract.
Clang checks declaration shape and alignment; placement and range sizes remain
the linker's responsibility. All redeclarations must inherit or repeat the
same three symbols.

The optional fourth operand of `ia16_private_stack(bottom, top, scratch,
segment)` is an external linker declaration selecting the segment containing
both scratch and the owned stack. It uses the same segment-origin relocation
contract as `ia16_loadds(segment)`. The three-operand form retains the CS
contract. In near-data models, if `ia16_loadds` is present its chosen segment
must match the private stack segment so ordinary pointers to locals work.
Without `ia16_loadds` the caller must establish compatible DS when needed.

The stack grows downward from the even, one-past `irq_stack_top` offset.
Reserve space for the 30-byte hardware/saved-register frame and metadata,
frame-copy temporaries, locals, maximum call depth, and any supported NMI
handler. Place
guards outside the usable range. Scratch is separate from this stack and from
the interrupted frame. During transitions its 12 bytes stage old SS:SP,
registers, entry FLAGS, and a tail target. The stack must have enough space
for every nested invocation and its call chain. The compiler does not detect
stack overflow.

Before ordinary prologue pushes, the compiler snapshots live FLAGS, disables
maskable interrupts, and uses scratch to select a stack. If incoming SS is the
selected stack segment
and incoming SP lies in the owned range, the entry grows the existing stack;
otherwise it starts at the top. The latter case requires that no other active
invocation owns that stack. An incoming stack in that segment may be recognized as owned
only when its SP lies in the declared range; keep foreign stacks disjoint from
that range. The selection does not diagnose overflow below the bottom. Do not
permit a nested entry after exhausting the owned stack.

The private frame holds this invocation's old SS:SP and live FLAGS. Scratch is
used only while maskable interrupts are disabled during entry and exit, so an
interrupt handler can enable interrupts after entry and permit nesting. Every
stack switch uses adjacent `MOV SS` and `MOV SP` instructions. The existing
AS2 pointers refer to private copies of the hardware frame and register image.
DF is clear for C; `ia16_loadds` independently selects DS for resident near
data. Bounds and scratch operands are linker symbol **addresses**, not values
read from variables; this interface does not provide a runtime stack descriptor.

In every memory model the stack bounds and scratch must be writable in the
selected stack segment. Near-data models additionally require DS=SS while generic
pointers to locals are in use. `ia16_loadds` provides that condition when it
selects the same segment as the stack. In far-data models an AS2
to far-data conversion uses SS. These placement and segment rules are the
linker's and runtime's responsibility; the attribute does not select DGROUP or
an arbitrary runtime-allocated stack segment.

`ia16_interrupted_stack()` is valid directly in a private-stack interrupt
handler. It returns an `unsigned long` snapshot with the interrupted SS in the
high word and SP in the low word. SP points to the original hardware frame's IP
word, followed by CS and FLAGS; the interrupted pre-INT SP is six bytes higher
modulo 65536. Each nested invocation has its own snapshot, which remains stable
when another interrupt uses the transition scratch. The value does not grant
ownership of stack storage. In particular, `__ia16_intcall_on_stack` requires
a separately established writable window that is physically disjoint from live
compiler frames and the other objects described in its contract; the snapshot
alone does not establish a valid supplied-stack position. In particular, a
nonempty image placed at the saved SP overwrites the original hardware frame.

A normal return copies all edited register and hardware-frame words back to
the interrupted stack, restores its SS:SP, pops the nine saved registers, and
executes IRET. The interrupted stack therefore still requires 18 writable
bytes immediately below its six-byte incoming hardware frame, with 16-bit
offset wrap. A foreign stack must not alias the private stack or scratch. The
compiler uses explicit word copies with wrapped offsets rather than a string
copy.

With an explicit private-stack segment, reserve 22 writable bytes immediately
below incoming SP for a terminal tailchain; returning callbacks require 20
bytes, and ordinary interrupt returns require 18. Entry staging itself uses
eight bytes. These ranges wrap at 16 bits, just like the original save area.

Dynamic stack allocation, realignment, unwinding, exceptions, coroutines,
returns-twice control flow, and naked/raw entry are unsupported. Maskable
interrupts may be enabled in the C body. NMI handlers must not share the scratch
or enter this interface during either stack transition.

### Terminal transfer to a saved vector

`__ia16_iret_tailchain(packed_address)` is valid in an IA16 interrupt handler.
The packed 32-bit value contains offset in the low word and segment in the
high word; its expression is evaluated once. The operation never returns. It
restores the edited register image and transfers to the saved vector with the
original hardware frame in place. The old handler returns directly to the
interrupted caller with IRET.

For an ordinary handler, the compiler keeps the incoming FLAGS snapshot and
the target far pointer in that invocation's saved register area on the
interrupted stack. It restores the ordinary register image and uses RETF to
consume the staged pointer, leaving SS:SP at the original hardware frame.
This path needs no resident private stack or shared nesting state. The
private-stack form retains its separate transition implementation. In both
forms the old handler must preserve SS:SP until its IRET.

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
reserved headroom on whichever stack it interrupts. Private-stack NMI handlers
and NMI handlers sharing transition scratch are unsupported. Platforms or CPU
revisions without the required transition protection need a separate
platform workaround before using this interface.

For a CPL0 protected-mode NMI gate using 16-bit code and data descriptors, an
ordinary `[[gnu::interrupt]]` handler can omit `ia16_loadds` when its body has
no data references and makes no calls. The compiler may save registers,
including DS and ES, by pushing them to the active SS stack; it must not load
the interrupted DS or access globals. The handler returns with IRETW. The
`llvm/utils/ia16/mode-switch-runtime` fixture qualifies this exact shape at
O0, Oz and Oz with LTO. It installs a 16-bit NMI gate, injects an NMI while
the protected-mode continuation is halted with IF clear, checks that CF, DF
and IF are restored, and completes DOS recovery on QEMU's 486 CPU profile.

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
establishes the selected DS for its C body; the saved DS is restored on return. The
compiler clears DF before C execution. `CALL FAR` supplies no FLAGS image, so
IF and other FLAGS remain as the callback body leaves them; code that needs to
preserve IF must do so explicitly. A callback may use `ia16_private_stack` with the same linker symbols and segment
placement rules as the interrupt interface. It copies the far return address
and editable register image to the private stack and returns with RETF. A
private callback enters its C body with the caller's IF and returns with that
IF restored and DF clear; the switch itself masks interrupts. Per-invocation
metadata permits nested callbacks and interrupts when all share enough owned
stack space. As with interrupts, NMI must not use the transition scratch.
Without this attribute the callback uses its incoming stack. The
`llvm/utils/ia16/far-callback-runtime` fixture checks edited registers, foreign
segments and stack, near data access, RETF, and a negative control in QEMU.

## Calling a function on an owned stack

`__ia16_call_on_stack(segment, bottom, top, target, context)` calls a far
`__watcall` function of type `__ia16_stack_function_t` with one 16-bit context
word in AX and returns its 16-bit AX result. This typed callback can unpack a
context record and call ordinary C functions with their normal arguments. The
bridge saves the caller's SS:SP and FLAGS, switches with interrupts masked,
restores incoming IF before the call, and restores FLAGS and SS:SP on return.
DF is clear while the target runs. A target must return normally with RETF and
obey the `__watcall` callee-saved register convention. The bridge clobbers the
ordinary caller-saved registers as a call would. The incoming stack needs 18
writable bytes below the bridge's SP for its transition record, in addition to
the caller's normal frame and any interrupt headroom.

The caller supplies a writable stack in `segment` with the nonwrapping range
`[bottom, top)` and enough space for the complete call chain. When the current
SS:SP is within that range, the call grows the existing stack, allowing nested
calls and private entries. Otherwise the range must not already have an active
owner. NMI handlers must allow stack-switch interrupt shadow semantics and not
interfere with a transition. No overflow check is performed. In near-data models
DS must equal the selected stack segment whenever a target forms generic
pointers to locals. Far-data models can use SS-qualified pointers or far
pointers for those objects. The target pointer is always a far function pointer;
its segment must be valid at runtime, including any executable load relocation.

Unlike the static interrupt attribute, the three numeric stack arguments are
runtime values; this is the supported call-on-stack spelling for dynamically
allocated storage. It does not change the separate static interrupt and far
callback entry interfaces into runtime descriptor interfaces.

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

### Redirector calls with a caller-stack word

`__ia16_intcall_push(vector, word, regs)` has the ordinary `__ia16_intcall`
register-image behavior and also pushes one 16-bit word on the caller's current
stack immediately before INT. At handler entry the hardware frame is at
`SS:SP` (`IP`, `CS`, `FLAGS`), and `word` is at `SS:SP+6`. This matches the
MS-DOS redirector convention used by INT 2Fh services such as open and create.

The call does not switch stacks or publish a recovery cookie. The compiler
captures returned FLAGS before removing exactly the pushed word, then restores
the caller's stack, segments, and compiler-visible registers and copies the
normal `ia16_regs_t` outputs back. The input FLAGS field is ignored. The target
must preserve SS:SP and return with IRET; returned IF follows the target and DF
is clear before C resumes. The word is staged through SS memory, so constants
and variables use 8086-compatible PUSH encodings, including when DS differs
from SS. Both 8086 and 386-targeted functions use the register-image API's
corresponding preservation profile.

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
regs)` whenever the BIOS consumes another register or returns another
register. Use `__ia16_intcall_ax_flags` when AX and FLAGS are the only returned
values needed.

### Compact AX-only calls

`__ia16_intcall_ax(vector, ax)` takes a constant byte interrupt vector and a
16-bit AX input, and returns the handler's AX value. Use it for services that
consume and return only AX, such as reading a keystroke with BIOS INT 16h.

```c
unsigned short key = __ia16_intcall_ax(0x16, 0);
```

All other register values on entry are unspecified. The compiler preserves
live C values, BP, DS, ES, and the stack. It clears DF on return and leaves
IF as returned by the handler's IRET. The handler must preserve SS:SP and may
modify memory. The 386 path preserves the upper halves of the general
registers.

### Compact AX-in, AX-and-FLAGS-out calls

`__ia16_intcall_ax_flags(vector, ax)` takes a constant byte interrupt vector
and a 16-bit AX input. It returns an `unsigned long` with the BIOS's returned
FLAGS in bits 31:16 and AX in bits 15:0. This is useful for BIOS services such
as INT 16h AH=01h, which return both AX and a status flag:

```c
unsigned long result = __ia16_intcall_ax_flags(0x16, 0x0100);
unsigned short ax = result;
unsigned short flags = result >> 16;
if (flags & 1) {
  /* CF was set by the BIOS. */
}
```

The BIOS may consume AX; all other registers on entry are unspecified, even
when the surrounding C code initialized them to zero. Use this form only when
the service contract does not consume those other registers. A zero in an
`ia16_regs_t` passed to `__ia16_intcall` remains a real register input; the
compiler cannot infer a smaller BIOS contract from its numeric value or from
whether C observes the returned field. The compiler models the compact call's
other GPR and memory effects, and preserves live C values. BP, DS, ES, and
SS:SP are preserved. Returned FLAGS are captured immediately after IRET,
before DF is cleared for C; IF follows the value returned by the BIOS. The
handler must preserve SS:SP and return with IRET. Memory effects are
unrestricted. On 386-targeted functions, the upper halves of EAX and EDX are
preserved while their low words carry the AX and FLAGS outputs.

### Full-width foreground INT calls

`__ia16_intcall32(vector, regs)` is the ordinary-function 386+ form for BIOS
services such as INT 15h E820. `ia16_regs32_t` is a 28-byte frame containing
EAX, EBX, ECX, and EDX as `unsigned long`, followed by word SI, DI, BP, DS, ES,
and FLAGS. Every field except FLAGS is an input and output. The input FLAGS
field is ignored; returned FLAGS are captured from the BIOS IRET frame.

For services with full-width ESI, EDI, or EBP, use
`__ia16_intcall32_full(vector, regs)` with `ia16_realmode_regs32_t`.
Its 38-byte record carries all seven 32-bit GPRs, DS/ES/FS/GS, and
returned FLAGS. The caller's segment registers and GPRs are restored,
and the FLAGS input and processor IF/DF policy match `__ia16_intcall32`.

The function containing this call must be targeted to 80386 or later. A
dispatcher compiled for the 8086 can keep a runtime-checked path in a separate
targeted ordinary C function:

```c
__attribute__((target("arch=i386"), noinline))
static void e820_call(ia16_regs32_t *regs) {
  __ia16_intcall32(0x15, regs);
}

void query_memory(ia16_regs32_t *regs) {
  if (cpu_is_386_or_later())
    e820_call(regs);
}
```

The compiler stages the frame on SS, preserves the function's full GPR state,
DS, ES and SS:SP around the BIOS, captures the full-width result registers,
and clears DF before returning to C. The caller's IF follows the BIOS's IRET
FLAGS. The BIOS must preserve SS:SP and return with IRET. The public frame can
be in the caller's data segment; the private staging frame remains valid when
DS and SS differ. The vector must be an integer constant in `[0, 255]`, and
memory effects are unrestricted. This interface is available in each of the
five IA-16 memory models; its 386 instruction requirement applies only to the
function containing the call, not to the translation-unit baseline or other
16-bit APIs.

## Resumable invalid-opcode faults

`__builtin_ia16_ud2()` emits the two bytes `0f 0b` as a resumable
invalid-opcode fault on the Intel 80186 and later. An exception handler can
advance the saved IP by two to resume at the next instruction. The builtin
does not adjust SP and is ordered against memory accesses. Use
`__builtin_trap()` when the call never returns to the C program. Both forms
are rejected for the 8086 and NEC V20/V30 targets.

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
from an 8086-targeted IA16 interrupt handler. The 386 helper can use dword
integer registers. Legacy interrupt and saved-register callback bodies keep
word-pair integer lowering to preserve the high halves of their incoming GPRs.
Entry lowering captures full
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

The [HIMEM runtime fixture](../utils/ia16/interrupt-registers32-runtime/README.md#himem-core-and-driver-qualification)
qualifies the same service with `ia16_loadds`, a far SERVICE callback, and
`-Oz -flto -ffunction-sections` in separate small- and tiny-model images.
Both test firmware carry results on an interrupted stack and verify that
the callback sees provider data through DS. The runner records the linked
service32 size, including the fixture's own C logic and the entry, exit, and
chaining code.

The foreground runtime fixture checks two synthetic vectors with distinct
upper-half sentinels, EBX continuation, carry in both directions, and DF
cleanup. It also calls the BIOS INT 15h E820 service with a 24-byte result
buffer. The caller runs with DS different from SS and verifies DS, SS:SP, IF,
and DF after each call. The CodeGen check verifies that the compiler saves and
restores the full GPR set and both data segments around the interrupt. The
linker script fixes the flat boot image at selector `0x1000` with logical
section offsets starting at zero.

Run `llvm/utils/ia16/intcall32-runtime/run.rb` with `IA16_BIN` pointing at a
candidate tool directory. By default it tests O0 and O2 in all five memory
models, plus full and thin LTO in all five models. `IA16_MODELS`, `IA16_OPTS`,
`IA16_LTO_MODELS`, and `IA16_LTO_MODES` select lanes; set `IA16_SKIP_LTO=1` to
run only native-code lanes. The independent dispatch and legacy branches remain
8086-compatible.

## Validation boundaries

Focused Sema, IR verifier, optimizer and machine-code tests cover the contract.
Real-mode fixtures additionally exercise register/segment sentinels, edited
FLAGS in both carry directions, DF, fixed locals, opaque SS pointers and BIOS
chaining. Passing these fixtures does not establish broad LLVM release acceptance
or hardware coverage; retain the per-run results alongside consumer validation.

## Interrupt on a supplied real-mode stack

`<ia16intrin.h>` provides:

```c
__ia16_intcall_on_stack(vector, ss, sp, image, image_words, regs, suspended);
```

`vector` must be an integer constant in 0..255. `ss:sp` is the exact stack
position immediately before the native INT instruction. The intrinsic copies
`image_words` words from `image` upward starting there, preserving their array
order. It installs all nine register inputs from `ia16_regs_t` and normalizes
its input FLAGS to `(flags & 0x0fd5) | 2`. This input-FLAGS contract differs from
the ordinary `__ia16_intcall`, which ignores that field. The normally returning
handler's register words and FLAGS are copied back after restoring the C
caller's SS:SP, registers, DS, ES and IF; C resumes with DF clear.

The native interrupt frame is the only frame below the supplied image. For
DOS INT 24h, use these twelve ascending image words:

```text
AX BX CX DX SI DI BP DS ES caller_IP caller_CS caller_FLAGS
```

At handler entry the stack contains return IP, return CS, hardware FLAGS, then
exactly those words. There is no compiler return cookie, far-call address or
register-save area between the hardware frame and image. The hardware return
address points into a per-invocation executable record on the suspended C
stack: its CS is the original kernel SS, rather than necessarily the original
code segment. Handlers must not interpret the return CS as a kernel data ABI.

The required memory ownership contract is:

- Real mode with executable RAM backing the original C stack. This interface
  does not provide a protected-mode executable-stack mapping or require a
  writable code segment. Ordinary and far code/data models are supported.
- Preserve the suspended compiler frame and its executable record until normal
  return or abandonment. If provided, `suspended` receives `{ss, sp}` before
  entry, identifying a safe floor below that frame. Nested kernel C entries
  must use space below this published floor. The publisher is optional, output
  only, and is never consulted to restore the caller.
- Supply even `sp`, a naturally aligned `ia16_regs_t`, and valid word image
  storage. `image_words` must be at most 32756: its bytes plus the 24-byte
  bootstrap must fit disjointly in the 64 KB offset ring. Additional disjoint
  space is required below `sp` for the handler and asynchronous interrupts.
  Excessive constant image counts are diagnosed; dynamic counts obey the same
  caller precondition. Zero image words are supported without reading `image`.
- Foreign image/bootstrap/handler storage must not physically overlap live
  kernel storage, the source image, register object or suspension publisher.
  Publisher writes must not overlap source data. Distinct segment values do
  not prove disjoint physical memory. Copying does not have memmove semantics.
- A normally returning handler must preserve the exact supplied SS:SP and
  return through the native interrupt frame. A handler may instead unwind
  that frame, terminate the application, or otherwise never resume this call.
  Such a path abandons the suspended C frames: it performs no public register
  copy-out and requires no compiler-anchor cleanup. DOS process ownership and
  kernel-stack reclamation remain the kernel's responsibilities.

Offset arithmetic wraps at 16 bits. In particular, `sp == 0` is valid: INT's
frame starts at FFFA, and the image starts at offset zero. Hardware TF behavior
also applies to the trampoline instructions when input TF is set; debug/NMI
handlers must obey their usual preservation and transition-stack contracts.

The underlying builtin accepts packed segment:offset `unsigned long` values
for image, registers and publisher, so their representation is independent of
the C memory model. The public macro converts pointers to that representation.
Use explicit SS-qualified pointer expressions for stack objects when SS and DS
differ; an ordinary stored near pointer cannot describe a foreign SS object.

The implementation builds an SS-local record, saves the complete compiler
register state (including high halves when GPR32 is enabled), and consumes a
temporary bootstrap with IRET before executing INT. The per-call return
trampoline captures every result before recovering original SS from CS and
restoring SP from its own immediate. It far-jumps to the original code segment,
which captures the result and restores C state. No static recovery pointer is
shared across recursive or abandoned invocations. The operation is neither
`noreturn`, `returns_twice` nor `willreturn`.

The independent fixture in `llvm/utils/ia16/stack-intcall-runtime/` checks the
handler-visible image, all word results, edited FLAGS, distinct CS/DS/SS,
SP=0, recursive entry at the same intrinsic site, hardretn-style abandonment
and a fresh subsequent call. It is compiler real-mode acceptance, not a claim
that every DOS kernel's process-exit or critical-error policy is qualified.

### Call a caller-selected real-mode far procedure

`__ia16_farcall32_on_stack(target, ss, sp, words, count, regs)` is the
procedure-call companion to `__ia16_intrchain32_on_stack`. It is available
only in a function targeted to 80386 or later. `target` is a non-null packed
CS:IP address. The operation copies `count` words in ascending order to
`ss:[sp + 2*i]`; a zero count permits a null `words` pointer. `regs` uses the
same 38-byte `ia16_realmode_regs32_t` image.

The operation uses 46 bytes below `sp`: 36 bytes for the register image, a
six-byte compiler-owned IRET entry frame at `sp-10`, then the target-visible
two-word far-return frame at `sp-4`. The target sees the return IP at
`ss:[sp-4]`, CS at `ss:[sp-2]`, and its first supplied word at entry `SP+4`.
There is no FLAGS word in the target-visible return frame. The hidden IRET
frame loads `((regs->flags & 0x0fd5) | 2) & 0xfcff`, which preserves the
arithmetic flags and DF, forces bit 1, and clears IF and TF as this compiler
interface's entry policy. That IF/TF policy is not a requirement of DPMI 0.9
function 0301h; the DPMI caller and host still own service-specific interrupt
policy.

The target must return with a plain 16-bit RETF that consumes exactly the IP
and CS words, without changing SS:SP. The continuation's first instruction is
PUSHF, which captures live returned FLAGS before CLI, CLD, or arithmetic. The
operation copies the returned GPRs, DS/ES/FS/GS, and FLAGS to `regs`, then
restores the monitor's registers, segments, SS:SP, and IF and clears DF before
ordinary C resumes.

The argument image and 46-byte bootstrap must fit without wrapping in the
64KB SS offset ring; at most 32745 words fit before accounting for stack space
used by the procedure. Keep the monitor stack resident and executable until
the operation returns. The initial contract is synchronous and non-nested;
the caller remains responsible for IRQ, debug, and NMI behavior.

### Call a protected-mode far procedure on a runtime SS:ESP

`__ia16_farcall32_on_pm_stack(target, ss, esp, words, count, regs)` is the
protected-mode counterpart for a host that must call a selected 16-bit code
selector without losing the caller's full ESP. It is available only inside an
IA16 function targeted to 80386 or later. The caller and target must both be
CPL0, the current code selector must be 16-bit, `ss` must be a present writable
stack-data selector at CPL0, and the packed target must name a present 16-bit
CPL0 code selector. The builtin uses LAR on the supplied SS to select its
stack-addressing path, so the same call site supports either SS.B=0 or SS.B=1.

`esp` is the runtime full 32-bit target argument-base offset. The operation
copies `count` words in ascending order to `ss:[esp + 2*i]`; `count` must be a
compile-time constant from 0 through 32739. A zero count permits a null
`words` pointer. The target sees its two-word RETF frame at `ss:[esp-4]` and
`ss:[esp-2]`, with the first argument at entry `SS:SP+4` or `SS:ESP+4`.
Immediately after the arguments is a 12-byte SS-relative continuation record:
old monitor ESP (dword), old monitor SS (word), monitor record offset (word),
and the packed far pointer to the register image (dword). The fixed count
lets the return landing pad locate this record after RETF even if the target
changes DS, ES, FS, or GS.

The 46-byte entry area below `esp` holds 36 bytes of GPR and selector state,
then a six-byte hidden IRET frame, then the four-byte RETF frame. The hidden
IRET FLAGS word is taken from `regs->flags`, masked to preserve arithmetic
flags and DF, force bit 1, and clear IF and TF. No extra FLAGS word is copied
into the first 36 bytes. The continuation captures target FLAGS with PUSHF
before it changes flags, copies the complete 38-byte returned image to `regs`,
and restores the caller's original SS:ESP and selectors with LSS and pops.
Caller IF is restored; DF is cleared before ordinary C resumes. The caller
must have TF clear, and the target must not enable interrupts or single-step
during the call.

For SS.B=0, stack accesses use low SP and preserve the upper half of ESP; the
full supplied value is nevertheless restored at the target and caller
boundaries. The target's first instruction sees that supplied upper ESP and a
low SP equal to the argument-base offset minus four, where the visible RETF
frame resides. After RETF, the return pad sees the original argument-base
offset with the same high ESP. For SS.B=1, stack operations use full ESP.
Ordinary IA16 code still addresses arguments and locals with 16-bit offsets,
so its accessed stack window must fit in the low 64KB; a high-ESP B=1 stack is
suitable only for code that does not use ordinary IA16 stack locals or arguments. The
arguments, 46-byte bootstrap, and metadata must fit the stack selector limit
without wrapping. Source words, target stack, output register object, monitor
record, and saved monitor frame must be physically disjoint; source and output
far-pointer ranges must remain inside their selectors without wrapping. The
compiler's monitor record and saved frame must remain addressable in the
monitor's IA16 SS window
and stay resident until return. The target must preserve exact SS:ESP and return
with a plain RETF that consumes only IP and CS. This initial interface is
synchronous; asynchronous reentry and NMI use of either transition stack are
unsupported.

### Reflect a caller-selected real-mode interrupt on a supplied stack

`__ia16_intrchain32_on_stack(target, ss, sp, image, image_words, regs)` is a
foreground real-mode operation for 386 or later. Resolve the IVT entry in the
caller and pass its packed segment:offset address, with the segment in the
upper word. The target can vary between calls. The intrinsic does not read
the IVT.

The register image `ia16_realmode_regs32_t` contains EAX, EBX, ECX, EDX, ESI,
EDI, and EBP as 32-bit values, followed by DS, ES, FS, GS, and FLAGS as 16-bit
values. All 38 bytes are used for input and output. The handler runs on the
supplied SS, with an ordinary 16-bit IRET frame immediately below `sp`. The
saved FLAGS word is `(flags & 0x0fd5) | 2`. At entry the live flags match
that word with IF and TF cleared. The return IP and CS name an executable
continuation in the suspended monitor stack.

The image words are copied in ascending order starting at the supplied
`ss:sp`. A zero count permits a null image pointer. The caller supplies an
even SP and disjoint physical memory for the image, register object, and
foreign stack. There must be room for 48 bytes below SP for the entry
bootstrap and for any additional stack space consumed by the handler. The
word count must fit the image and bootstrap in a 64 KB offset ring (32744
words maximum before accounting for additional handler use). Offset arithmetic
wraps at 16 bits. Explicit SS-qualified pointers can describe image and
register objects stored on a monitor stack whose SS differs from DS.

The handler must return with IRET and restore the supplied SS:SP as it
consumes its frame. The intrinsic captures the resulting GPRs, segments,
and FLAGS, restores the monitor's stack, registers, segments, and IF, and
clears DF before returning to C. Keep the monitor stack intact and executable
until the call returns. The caller owns IRQ, debug, and NMI policy for both
stacks, including any events enabled by the FLAGS restored by the handler's
IRET. The qualified contract covers synchronous, non-nested reflection and
does not expose a suspended-stack floor for callbacks. This is the interrupt
reflection primitive for DPMI function 0300h. Procedure reflection and the
callback lifecycle are outside this contract.

## Compact IRQ tables and chaining on a selected stack

In freestanding IA16 ELF C, an empty table definition emits contiguous
three-byte real-mode interrupt entries and one shared dispatcher. Use the
tiny or small memory model. Compile the dispatcher and its helpers for the
8086 ABI, without register parameters. The table and dispatcher must be in
the same code segment. Use `-mia16-ss-not-ds` when the interrupted stack can
be in a different segment from driver data.

```c
#include <ia16intrin.h>

static void dispatch(unsigned slot, ia16_saved_registers_ptr_t regs,
                     ia16_interrupt_frame_ptr_t frame) {
  // Resolve the previous vector and select a free stack for this slot.
  ia16_chain_irq_on_stack(previous[slot], pool_segment, stack_top[slot],
                          regs, frame->flags);
}

[[clang::ia16_irq_table(16, dispatch)]] void irq_entries(void) {}
```

`ia16_irq_table_entry(cs, irq_entries, slot)` makes the packed IVT value.
Choose any slot from zero through count minus one. The caller owns IVT vector
mapping and registration. The shared entry sets DS to CS by default and
clears DF. The optional third attribute operand is an external segment
origin with the same relocation contract as `ia16_loadds(segment)`. The C
handler runs on the interrupted stack with both record pointers relative to
SS. Edits to those records are used on the final IRET.

The chain takes the interrupted register image and an explicit FLAGS word.
The prior handler sees those word registers and segments, including the
interrupted DF and arithmetic flags. Its synthetic IRET frame has IF and TF
clear. It must consume that frame with IRET, leave SS and SP intact, and
leave IF and TF clear in the synthetic frame. Any other register or FLAGS
outputs from the prior handler are discarded. When it returns, the compiler
restores the dispatcher's C stack, segments, registers, and FLAGS.

Allow at least 18 writable bytes below the supplied one-past stack top,
plus the previous ISR's own stack requirement. It sees SP at top minus ten
upon entry. The extent cannot wrap, alias the current stack, or overlap
another active pool stack. Each synchronous nested call needs independent
storage. The caller owns pool selection, exhaustion handling, and any NMI
stack requirements.
