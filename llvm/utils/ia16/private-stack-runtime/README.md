# IA-16 Private-Stack ISR Runtime Harness

This directory contains the source-level fixture for testing the IA-16 private-stack interrupt runtime. It is designed to work with a completed compiler build that implements the `[[gnu::interrupt, clang::ia16_private_stack(bottom, top, scratch)]]` attribute and the associated intrinsics from `<ia16intrin.h>`.

## Overview

The harness provides a complete, repeatable test environment for the private-stack ISR runtime contract, covering:

- **Normal mutable-frame IRET case**: The handler edits the hardware interrupt frame and returns normally.
- **True terminal tail-chain case**: The handler jumps to a recording old vector without returning.
- **All nine saved registers** (AX, BX, CX, DX, SI, DI, BP, DS, ES) edited through `ia16_interrupt_registers()`.
- **Hardware frame fields** (IP, CS, FLAGS) edited through `ia16_interrupt_frame_ptr_t`.
- **Foreign SS/DS/ES** handling (the runtime preserves the caller's segment context).
- **CF/IF/TF/DF flag handling** with explicit tail-chain flag distinction.
- **Private-stack and scratch guards** with linker assertions.
- **Explicit per-word 16-bit wrap** at ordinary, 0xfffe, and 0xffff incoming SP offsets.
- **Negative control** that deliberately changes one expected value to prove the oracle works.

## Source Files

- `handler.c`: The normal IRET handler (golden expectations).
- `negative_control.c`: The negative control (single value mutation).
- `start.S`: The actual 8086 boot loader and runtime driver. It loads the
  linked image from the floppy, installs the IVT entry, sets up foreign
  segments, loads the incoming SP variant, seeds entry FLAGS, and provides the
  recording old vector and capture checks.
- `boot.asm`: A contract note retained for fixture compatibility; it is not
  assembled and does not provide the boot loader.
- `runtime.ld`: The linker script that exports `__resident_stack_bottom[]`, `__resident_stack_top[]`, and `__resident_irq_scratch[16]` with alignment, non-overlap, guard, and size assertions.
- `lanes.py`: Lane matrix generation (24 lanes: O0/O2/Oz × tiny/small × ordinary/odd/wrapped-fffe/wrapped-ffff).
- `oracle.py`: Standalone source-level parser for inspecting golden constants;
  it is not called by the runtime runner.
- `run.py`: The main test runner that builds, runs, and validates the fixture using QEMU.

## Build and Run

The harness is designed to be run by the caller after they have a completed compiler build. The `run.py` script supports the following options:

```
--build          Build the test binaries (requires a working compiler).
--out DIR        Output directory for artifacts (default: ./out).
--optimization O Optimization level (O0, O2, Oz).
--memory-model M Memory model (tiny, small).
--stack-pointer SP Incoming SP variant (ordinary, odd, wrapped-fffe, wrapped-ffff).
--negative-control Run the negative control lane.
```

The default matrix runs all 24 lanes (O0/O2/Oz × tiny/small × ordinary/odd/wrapped-fffe/wrapped-ffff) without negative control.

## Design Notes

- **8086 syntax only**: All assembly uses 8086 instructions; no 80186 or later instructions, no repeat-prefixed `MOVSW` (`REP` + `MOVSW`), and no `LSS`.
- **Guard protection**: The private stack and scratch regions are surrounded by guard words (0xA55A/0x5AA5 and 0xC33C/0x3CC3) to detect overruns.
- **QEMU limitation**: QEMU is not a physical 8086/NMI release oracle; NMI-gap coverage is left as an explicit limitation unless it can be mechanically injected.
- **Executed oracle**: `run.py` compiles and links each lane, boots the image
  under QEMU, and requires the inline checks in `start.S` to emit the expected
  PASS/FAIL marker and isa-debug-exit status (33 for PASS, 67 for the deliberate
  negative control). The inline checks compare every saved register, frame word,
  FLAGS value, segment, stack/scratch/capture guard, and wrapped offset. The
  standalone `oracle.py` parser is available for review but is not part of
  this execution path.

## License

This fixture is part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
