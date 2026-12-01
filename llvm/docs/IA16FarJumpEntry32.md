# IA16 386 frame-free far-JMP entry

`clang::ia16_far_jump_entry32` defines a terminal 386-or-later real-mode entry
for a foreign far `JMP`. The incoming stack has no CALL return address or
interrupt frame. The first contract is limited to the tiny and small memory
models and derives provider DS and SS from the runtime entry CS, which supports
relocatable COM images.

```c
#include <ia16intrin.h>

extern unsigned char provider_stack_top[] __attribute__((aligned(2)));

[[clang::ia16_far_jump_entry32(provider_stack_top,
                               IA16_ENTRY_SEGMENT_CS,
                               IA16_ENTRY_SEGMENT_CS)]]
[[noreturn]] void provider_entry(
    ia16_far_jump_entry32_state_ptr_t incoming) {
  /* The C stack and DS are based on the runtime entry CS. */
  (void)incoming;
  for (;;) {}
}
```

Both segment operands must be the named `IA16_ENTRY_SEGMENT_CS` policy. Literal
selector values and linker-resolved segment values are rejected. The stack-top
symbol is a near offset in the runtime CS and must be two-byte aligned. This
first version does not support a provider data segment or stack segment whose
base differs from CS.

The compiler captures a packed, read-only 48-byte snapshot. Its fields are
eight dwords `eax`, `ebx`, `ecx`, `edx`, `esi`, `edi`, `ebp`, and `esp`; six
words `ds`, `es`, `fs`, `gs`, `ss`, and `cs`; then a dword `eflags`. The
snapshot is valid only while the C body runs. It contains no inferred entry
IP, return address, or interrupt frame.

The first instruction is `PUSHFD`; `CLI` follows it, before any other save or
segment change. The caller must enter with IF clear and keep maskable
interrupts disabled through capture and the stack/segment switch. `PUSHFD`
records the incoming EFLAGS before the bridge executes `CLI`. NMI and fault
handling remain the caller's responsibility during the transition.

The bridge writes exactly 48 bytes in `[SP-48, SP)`: four bytes for EFLAGS,
32 bytes for `PUSHA32`, then six segment words. That range must be writable,
disjoint from live data, and must not wrap the 16-bit stack offset. The bridge
does not read any word below or above the incoming SP as a return frame.

The snapshot occupies `[provider_stack_top-52, provider_stack_top-4)`. The
synthetic near C frame starts at `provider_stack_top-68`, with the unused near
return word at its SP and the state offset at SP+2. C stack growth proceeds
downward from there, leaving the snapshot above the active stack. The stack
must have that initial 68-byte range and enough additional space for the C
body and its callees. The snapshot is addressed through the provider SS
segment, which equals the runtime CS in this initial interface. The bridge
sets DS, ES, and SS from CS, sets FS and GS to zero, and clears DF before C.

The function cannot be called as an ordinary C function and must not return.
Use it only as the destination of a real far JMP. The compiler has no outbound
transfer responsibility in this interface; the caller or test harness must
perform the far JMP and own the continuation.
