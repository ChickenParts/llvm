# i386 provider-owned exception entry with error codes

## Goal

Add a C-only i386 protected-mode entry for same-CPL ring-0 exceptions whose
processor-pushed frame includes an error-code word. Preserve the existing
no-error `x86_owned_interrupt32` ABI and behavior used by ChickenDOS #374.

## Public interface

Add a separate `clang::x86_owned_exception32(stack_top, data_selector,
stack_selector)` attribute. It uses a freestanding i386 ELF function with the
ordinary i386 C body ABI, but keeps the function type foreign-only so C cannot
call the gate. Its signature is:

```c
[[clang::x86_owned_exception32(provider_stack_top, 32, 32)]]
void fault_gate(x86_owned_exception32_state_t *state,
                unsigned int error_code);
```

`x86_owned_exception32_state_t` is a new 64-byte record with the same ordered
fields and offsets as `x86_owned_interrupt32_state_t`: `ss`, `gs`, `fs`, `es`,
`ds`, `edi`, `esi`, `ebp`, `esp`, `ebx`, `edx`, `ecx`, `eax`, `eip`, `cs`,
`eflags`. Selectors are zero-extended. `esp` records the CPU's exception-entry
ESP, which points at the error-code word. The C `error_code` argument is the
32-bit hardware-pushed value copied before provider setup.

The handler may edit the seven GPR values, `eip`, and arithmetic EFLAGS bits
`0x8d5`. `eip` is an offset in the original client CS and may redirect recovery
to another client instruction. The compiler restores the original selectors,
ESP, CS and non-arithmetic EFLAGS. It ignores edits to those structural fields
and to the by-value error-code argument. The error word is discarded exactly
once before `iretd`. A handler may instead make a terminal
`x86_context_transfer32` to a provider continuation.

## Entry constraints

The CPU enters a same-CPL ring-0 32-bit interrupt gate on a valid writable
32-bit client stack with SS.B=1. Client DS and SS bases may differ from each
other and from the provider. The 16-byte exception frame plus the 52-byte
compiler scratch area require 68 writable bytes below the interrupted ESP; the
provider stack must separately hold the 64-byte state record, two C arguments,
near return address and C frames. The provider stack is exclusive and cannot
be nested. Provider DS/ES and SS have compatible bases for ordinary C pointers.

As with #374, entry clears DF and nulls FS/GS before C, and the gate must keep
IF clear until normal return or terminal transfer. Build the gate and callees
with `-mgeneral-regs-only`; avoid TLS, stack protectors, unwind tables and
instrumentation requiring FS/GS. The provider owns descriptor tables, NMI and
fault policy. This does not cover privilege transitions, TSS stack switching,
V86, double-fault recovery, #PF or CR2.

## Return behavior

The backend captures the error code and exception frame before using provider
segments, stages the public state on the owned stack, and passes `(state,
error_code)` through the ordinary i386 C stack-argument ABI. Normal return
copies the supported edits into the original saved image, restores client
selectors and stack, advances over the error word once, restores GPRs and uses
`iretd`. The unchanged-EIP path retries the faulting instruction after C repairs
its cause; a separate test exercises explicit EIP redirection.

## Qualification

Compiler tests check valid and invalid C declarations, ordinary-call rejection,
state layout, error argument staging, exception-frame offsets, EIP writeback,
one error-word discard and the final `iretd`. Existing #374 tests remain in
place and must pass unchanged.

A separate C-only mixed-width DOS/QEMU 486 fixture exercises repeated #GP and
#SS entry with client/provider segment bases and guarded stacks. C
`x86_lldt` generates #GP; one handler repairs the descriptor and retries with
unchanged EIP, and another redirects EIP. The #SS test uses
`x86_context_transfer32` and a QEMU GDB breakpoint at its emitted `mov ss` to
clear the already-loaded target descriptor's present bit immediately before
the instruction. The resulting hardware #SS is delivered while the original
client SS remains valid; C restores the descriptor and IRETD retries. Positive
coverage also checks captured GPRs/selectors/ESP/EIP/EFLAGS, error codes,
provider writes and stack guards, repeated entry, terminal transfer and DOS
cleanup. A wrong-error control must be rejected. Run guest variants at `-O0`,
`-O2` and `-Oz`; keep #PF/CR2 out of the acceptance claim.
