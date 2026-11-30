# i386 owned interrupt entry implementation plan

The compiler provides a separate opt-in protected-mode entry for ChickenDOS #42 and LLVM #374. The baseline is `4c844efad2d2`.

## Public contract

Declare a freestanding i386 C function as follows. The two selector operands are nonzero, ring-0 GDT selector constants. The external stack symbol is a 16-byte-aligned offset relative to the provider SS base.

```c
#include <x86interruptintrin.h>

extern unsigned char monitor_stack_top[] __attribute__((aligned(16)));

[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 32)]]
void monitor_gate(x86_owned_interrupt32_state_t *state);
```

The second operand selects both provider DS and ES. The third selects provider SS. All three share a base and address valid writable 32-bit data or stack segments. The gate's own code runs in a 32-bit CS. The CPU must enter through a same-CPL ring-0 32-bit interrupt gate with no error code on a writable 32-bit client stack. The client DS, ES and SS need not share bases, and can differ from the provider. SS must also be valid for loading through FS during the transfer. The compiler stages the incoming state before using C memory.

The state is sixteen 32-bit words in this order: ss, gs, fs, es, ds, edi, esi, ebp, esp, ebx, edx, ecx, eax, eip, cs, eflags. Segment selectors are zero-extended. ESP is the value after the CPU pushed the interrupt frame. The state is valid during the handler only. Seven GPR fields and EFLAGS arithmetic bits 0x8d5 may be edited. The compiler restores structural state and non-arithmetic flags from the original entry image. For normal return it restores selectors and the original stack, then executes IRETD. The C body may instead use x86_context_transfer32 for a terminal handoff.

The client needs 52 writable bytes below entry ESP in addition to the hardware frame. The provider stack must reserve the 64-byte record, 16-byte outgoing argument area, the near return address and ordinary C stack space. The provider stack cannot alias the live client stack or be reused by nesting. The interrupt gate masks IF and the entry ensures DF is clear. C must leave IF clear, and compile the handler and callees with -mgeneral-regs-only. FS/GS are null in provider C, which must avoid TLS and any instrumentation requiring those segments. The caller owns NMI and fault policy. No C direct or indirect calls to the gate or unwind through it are supported.

## Implementation

- [ ] Frontend. Add a C declaration attribute, validate target and ABI arguments, expose the state in the existing intrinsic header, reject ordinary C calls and unsupported handler combinations, and emit a plain C machine body marked with stack-top, data-selector and stack-selector IR function attributes. Preserve the gate symbol through optimization. Add red/green Sema and IR tests.
- [ ] Backend. Emit an MC entry wrapper before a private C body label. Use a real near call for the C body, keeping the client stack identity in ordinary C callee-saved registers. Stage the client record using segment-relative accesses before C, then selectively apply edits to the trusted original scratch and interrupt frame. Keep MOV SS / MOV ESP adjacent both directions. Add red/green LLVM IR assembly and verifier tests.
- [ ] Guest. Build an independent C-only headless DOS/QEMU 486 probe with distinct client and provider segment bases and client DS different from SS. Exercise actual INT31 return, register and carry edits, repeated gates and actual INT21 terminal transfer to the existing 16-bit cleanup path. Require guard checks, DOS sentinel and a rejected negative. Exercise -O0, -O2 and -Oz.
- [ ] Integration. Review the emitted machine boundary, run current protected interrupt and IA16 regressions, rebase and push to metachicken, rebuild the shared toolchain incrementally, rerun acceptance and hand off binary and header hashes to ChickenDOS.
