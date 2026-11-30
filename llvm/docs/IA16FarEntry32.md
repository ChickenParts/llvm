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
