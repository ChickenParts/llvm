# IA16 real-mode interrupt reflection implementation plan

**Goal:** Provide the caller-resolved, 386+ foreground reflection operation requested in LLVM #376.

**Architecture:** Use `__ia16_intrchain32_on_stack(target, ss, sp, words, count, regs)` with `ia16_realmode_regs32_t`. Clang stages operands in a per-call record in address space 2. The X86 emitter constructs an entry IRET frame and a separate handler return frame on the foreign stack. The handler's IRET resumes at an executable record on the monitor stack that captures output before restoring the monitor.

1. Add Clang tests for the public image size and offsets, variable target, small and far data models, 386 ISA gating, and runtime word count. Confirm rejection with the current compiler before implementing.
2. Add the builtin, packed-far-pointer wrapper, and IR intrinsic. Lower the record address into SI through the X86 IA16 firmware pseudo. Keep the existing constant-vector paths independent.
3. Construct the input image and two frames below the requested SP. Check the actual saved FLAGS and the live IF/TF state separately. Capture the full output image and restore the monitor stack, segments, GPRs, and C flags contract.
4. Exercise two dynamic targets in headless QEMU with a C-only guest. Check the foreign stack and all inputs and outputs using the guest and host debugger as needed. Include repeated return and legacy stack-call regression tests.
5. Qualify privately, review, rebase onto metachicken, incrementally rebuild the shared SDK, and send the qualified revision and hashes to the ChickenDOS session.
