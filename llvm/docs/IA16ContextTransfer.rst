IA16 nonreturning context transfer
=================================

``<ia16intrin.h>`` provides ``ia16_context_t`` and
``ia16_context_transfer(value)`` for the 8086 tiny and small memory models.
The operation evaluates its value once, transfers all fourteen 16-bit words,
and never returns. The fields are AX, BX, CX, DX, SI, DI, BP, DS, ES, SS, SP,
CS, IP, and FLAGS, in that order. ``ia16_context_ss_ptr_t`` names a context
through the SS address space; the operation itself accepts a value.

For dynamic values, the compiler first copies the input into one private SS
record. The transfer copies the nine consecutive saved-register words with a
counted 16-bit string move, then writes the reordered IRET frame. When all
fourteen fields are constants and normalized FLAGS has TF
clear, it builds the restoration record directly below the destination SP.
Both paths stage the restoration words before changing segments or stack.
It disables interrupts, emits adjacent MOV SS/MOV SP instructions, restores
the registers, and transfers control without an epilogue or any further
access through the source context. Literal CS:IP and FLAGS use POPF and a far
jump; a requested IF is enabled immediately before that jump. Dynamic targets
and requests with TF use IRET. IRET here implements the nonreturning transfer;
it does not require an incoming interrupt frame.

The destination must provide writable stack space for 24 bytes below SP
(20 bytes suffice for the literal far-jump form). That scratch space must not
alias the executing compiler frame or its private context record. The caller
must also provide the stack capacity needed by its destination and interrupts.
Near offsets wrap modulo 65536; the caller owns segment and destination validity.

FLAGS are normalized as ``(value & 0x0fd5) | 0x0002`` for the initial 8086
profile. Bit 1 is fixed to one. Bits 12..15 read as one on an 8086, but the
frame clears them because later processors assign control meaning to some of
those positions (IOPL and NT). The ``IA16_FLAGS_8086_FIXED_ONES`` constant
describes 8086 readback only; ``IA16_FLAGS_DEFAULT`` is the safe frame value
for a request with no writable flags set. Other CPU profiles and far-data
memory models are diagnosed, rather than silently receiving this
normalization. The named ``IA16_FLAGS_*`` constants describe the writable bits
and default profile.

This interface supplies the context-handoff part of issue #29. It does not
itself supply raw entry or private-stack interrupt handling. The separate
raw-entry attribute and incoming snapshot are documented in
``IA16RawEntry.md``; private-stack interrupt handlers are described in ``IA16Interrupts.md``.

Execution regression instructions and the deliberately incorrect guest control
are in ``llvm/utils/ia16/context-transfer-runtime/README.md``. Compiler tests
also check target/model diagnostics, both lowering forms, and the adjacent
stack-switch instructions.

386 same-privilege protected-mode contexts
----------------------------------------

``ia16_context32_t`` and ``ia16_context_transfer32(value)`` provide the
386-or-later protected-mode counterpart in tiny and small models. A 32-bit
client or interrupt handler can use ``x86_context32_t`` and
``x86_context_transfer32(value)`` from ``<x86contextintrin.h>`` to return to
an IA16 monitor. Both evaluate the source once, stage it privately and never
return. The fields supply EAX, EBX, ECX, EDX, ESI, EDI, EBP, EIP, ESP,
EFLAGS and CS, SS, DS, ES, FS and GS selectors. The saved image does not
capture machine state automatically: the caller owns monitor continuation,
stack and register values.

The transfer is for protected mode, equal privilege and a 386 or later. It
requires privilege to execute CLI and load the selected segments; initial
qualification is ring 0. EFLAGS is normalized to ``(eflags & 0x0fd5) | 2``,
so arithmetic flags, TF, IF and DF can be requested, while IOPL, NT, RF, VM
and other control bits are cleared. The caller must arrange IDT, exception,
NMI and interrupt policy; any fault before completion requires a suitable
handler. A pending NMI is not masked. The caller owns paging, mapping, segment
descriptors and device policy. This is not a DPMI host or a privilege switch.

CS must be a present executable same-privilege selector, SS a present writable
same-privilege data selector, and each data selector valid for loading or null.
The destination stack must provide 56 writable bytes below ESP and must not
alias the source frame or executing compiler stack. For a 16-bit stack
segment the stack offset must fit in 16 bits and the record must not wrap;
for a 16-bit code segment EIP must fit its limit. For a 32-bit stack segment,
ESP is a full 32-bit offset. The caller must supply further stack capacity for
interrupts and destination code. The compiler disables maskable interrupts,
stages the restore frame through the selected SS descriptor, uses adjacent
``MOV SS`` and ``MOV ESP``, restores general and data registers, and executes
32-bit IRET. Same-privilege IRET consumes EIP, CS and EFLAGS only; it does not
load SS or ESP. The destination receives the requested stack pointer after the
frame is consumed. The i386 caller must use compatible DS and SS bases for its
ordinary C stack objects. The operation does not restore FPU, SIMD, debug,
control or descriptor-table state.

386 real-mode terminal contexts
--------------------------------

``ia16_realmode_context32_t`` contains the same 38-byte
``ia16_realmode_regs32_t`` image used by real-mode interrupt reflection,
followed by four words named ``ip``, ``cs``, ``sp`` and ``ss``.
``ia16_realmode_context_transfer32(value)`` evaluates the value once and
never returns. It is available to IA16 386-or-later functions in the tiny
and small memory models.

Call it after leaving protected mode, with PE clear, ordinary real-mode
segment caches, 16-bit code and stack defaults, and live TF clear. The
caller owns physical address validity, A20, interrupt and NMI policy,
and any earlier mode switch. Provide a valid real-mode CS:IP and SS:SP.
The destination needs 42 contiguous writable bytes at SS offsets
``[SP - 42, SP)``. SP must be at least 42. The scratch must be physically
disjoint from live monitor storage, the staged context, and any suspended
return records. Provide further stack space for the destination and any
events it enables.

The compiler disables maskable interrupts and stages the seven dword GPRs,
four word data segments, and the six-byte IRET frame through the
destination segment using a 16-bit offset. It loads SS and sets ESP to the
zero-extended scratch offset in the immediately following instruction.
It restores the GPRs and segments and executes a 16-bit IRET. The destination
receives the requested SS:SP with zero upper ESP bits. The 16-bit FLAGS
image is normalized to ``(regs.flags & 0x0fd5) | 2``, including the requested
arithmetic flags, IF, TF and DF. The caller is responsible for any events
enabled upon arrival.

This boundary is used to resume an edited real-mode continuation after a
DPMI callback. The separate protected-mode transfer remains available for
protected continuations.
