IA16 nonreturning context transfer
=================================

``<ia16intrin.h>`` provides ``ia16_context_t`` and
``ia16_context_transfer(value)`` for the 8086 tiny and small memory models.
The operation evaluates its value once, transfers all fourteen 16-bit words,
and never returns. The fields are AX, BX, CX, DX, SI, DI, BP, DS, ES, SS, SP,
CS, IP, and FLAGS, in that order. ``ia16_context_ss_ptr_t`` names a context
through the SS address space; the operation itself accepts a value.

For dynamic values, the compiler first copies the input into a private SS
record. When all fourteen fields are constants and normalized FLAGS has TF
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
