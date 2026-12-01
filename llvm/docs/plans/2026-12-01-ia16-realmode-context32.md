# IA16 real-mode context transfer implementation plan

**Goal:** Restore the client-edited real-mode callback context in LLVM #378.

**Architecture:** Expose an IA16-only no-return transfer accepting the existing
full-width real-mode register image plus word IP, CS, SP and SS. Lower through
an SS-relative private record whose first 42 bytes are the destination frame.

1. Add a red Clang test for the new type, noreturn call, ISA/model diagnostics,
   and the 16-bit-address restore sequence.
2. Stage seven dwords followed by DS, ES, FS, GS, IP, CS and normalized FLAGS.
   Stage SP and SS after the frame. In the X86 terminal pseudo use ES:DI
   addressing and 16-bit subtraction. Load SS and zero-extend the staged
   stack offset into ESP in the next instruction. Pop the full GPRs and word
   segments, then complete the transfer with IRET.
3. Run a C-only real foreign entry and edited continuation in DOS, checking
   the exact writable stack boundary, full outputs and a wrong-result control.
4. Verify existing protected-mode and word transfers, integrate by rebase,
   rebuild the shared SDK, and send the qualified hashes to ChickenDOS.
