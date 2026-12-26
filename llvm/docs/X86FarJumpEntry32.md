# i386 frame-free protected far-JMP entry

`clang::x86_owned_far_jump32` defines a terminal 32-bit protected-mode entry
for a same-privilege far `JMP`. This first contract supports same-CPL ring 0
with an incoming 32-bit stack (`SS.B=1`). It has no CALL return address or
interrupt frame and does not change privilege level.

```c
#include <x86interruptintrin.h>

extern unsigned char provider_stack_top[] __attribute__((aligned(16)));

[[clang::x86_owned_far_jump32(provider_stack_top, 32, 40)]]
[[noreturn]] void provider_entry(
    x86_owned_far_jump32_state_t const *incoming) {
  (void)incoming;
  for (;;) {}
}
```

The stack-top symbol is an external linker symbol and a 16-byte-aligned
provider stack offset. The data and stack selectors must be non-null ring-0
GDT selectors. Their descriptors may use different selectors, but must have
the same base so the stack-resident state pointer is valid through the C data
segment. The data selector must be readable and its limit must cover the
snapshot; the stack selector must be present and writable, with its limit
covering the initial stack area. The provider stack needs 68 bytes below its
top for the initial snapshot and C argument frame, plus the space required by
the C body and its callees.

The compiler captures a packed, read-only 48-byte snapshot. Its fields are
eight dwords `eax`, `ebx`, `ecx`, `edx`, `esi`, `edi`, `ebp`, and `esp`; six
words `ds`, `es`, `fs`, `gs`, `ss`, and `cs`; then a dword `eflags`. The
snapshot is valid only while the C body runs. It contains no inferred entry
EIP, return address, or interrupt frame.

The first instruction is `PUSHFD`; `CLI` follows it, before any other save or
segment change. The caller must enter with IF clear and keep maskable
interrupts disabled through capture and the stack/segment switch. `PUSHFD`
records the incoming EFLAGS before the bridge executes `CLI`. NMI and fault
handling remain the caller's responsibility during the transition.

The bridge writes exactly 60 bytes in `[ESP-60, ESP)`: four bytes for EFLAGS,
32 bytes for `PUSHAD`, then six zero-extended selector dwords. That range must
be writable, physically disjoint from live data, and must not wrap the
incoming SS limit: incoming `ESP` must be at least 60 and `ESP-60` through
`ESP-1` must be valid within that segment. The provider snapshot range must
not overlap this scratch image. The incoming stack must use `SS.B=1`; 16-bit
stack offsets, wrap behavior, and their exception handling are separate work
tracked by issue #382. The bridge does not read any word below or above
incoming ESP as a return frame.

The visible incoming segment selectors are recorded as values but are not
loaded again. In particular, a VCPI server can leave an SS selector visible
whose descriptor came from the server GDT; after the client GDT is installed,
that selector may be invalid even though the processor's cached SS descriptor
still permits stack access. The bridge keeps that cached descriptor active
while it copies the scratch image to provider DS with explicit SS source
overrides. Only after the last source read does it load provider SS and ESP.
Incoming DS, ES, FS and GS likewise need not be loadable in the active GDT,
because this terminal entry never reloads them.

This exception is specific to the terminal far-JMP entry. The returning
`x86_owned_far_entry32` and `x86_owned_far_entry32_cs_relative` entries also
capture their far-CALL state through cached SS and SS overrides, but their
epilogues restore the caller's data selectors and SS before `LRET`. Those
selectors must be loadable when the epilogue restores them, and the caller's
CS must be valid for `LRET`. The owned interrupt and exception entries have
similar selector requirements for their reloads and `IRETD` return. A
returning entry can therefore use a cached descriptor while capturing, but it
must restore a descriptor table in which the saved selectors are valid before
resuming the caller. A terminal far-JMP has no such requirement because it
never restores the incoming selectors.

The snapshot occupies provider offsets `[provider_stack_top-52,
provider_stack_top-4)`. The synthetic near C frame starts at
`provider_stack_top-68`, with the unused return word at its ESP and the state
pointer at ESP+4. Ordinary C stack growth proceeds downward from that point,
leaving the snapshot above the active stack. Before C runs, the bridge loads
provider DS and ES, switches to provider SS and ESP, sets FS and GS to zero,
and clears DF. The SS load is adjacent to the ESP update.

The function cannot be called as an ordinary C function and must not return.
Use it only as the destination of a real same-CPL far JMP. The compiler has no
outbound transfer responsibility in this interface; the caller or test
harness must perform the far JMP and own the continuation.
