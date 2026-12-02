# i386 DPMI control transfers implementation plan

> For agentic workers, use subagent-driven development to review and validate changes independently before integration.

Implement the approved freestanding i386 ELF interfaces in the existing public context and interrupt headers. Use real instructions through compiler intrinsics. In the first cross-privilege guest, the monitor owns the GDT, IDT, and 32-bit TSS, and the CPL3 client uses a 32-bit stack with IOPL 0.

- [x] Implement the read-only CR0 and CR4 intrinsics for #386. Verify live code generation and both control-register reads in protected mode. The caller must qualify CR4 availability.
- [x] Implement LTR/STR and the separate launch and owned interrupt entry interfaces for #387. Validate real INT 31h dispatch, GPR and carry edits, the client hardware return frame, and terminal transfer back to DOS.
- [x] Implement the per-handler resume flag opt-in for #388. Check the default behavior and opt-in return sequence. Exercise actual instruction breakpoints and data watchpoints.
- [ ] Run compiler Sema and CodeGen tests, then qualify the combined candidate separately before integrating. Rebase branch work, push commits, and incrementally rebuild and verify the shared SDK from metachicken.

The initial #387 contract covers no-error-code CPL3 gates. Stock Doom's CLI/STI policy needs separate qualification because the TSS I/O bitmap governs port I/O.
