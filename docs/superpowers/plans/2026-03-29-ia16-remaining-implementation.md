# IA-16 Remaining Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Complete every remaining item from the IA-16 design spec — interrupt handlers, DOS/BIOS builtins, calling conventions, output formats, hosted targets, NEC V20 support, OMF, and comprehensive testing. Priority order: DOS ecosystem first (user is porting a DOS clone from ASM to C).

**Architecture:** The IA-16 backend already has end-to-end proof (C→QEMU "OK"). Remaining work is: (A) interrupt/system programming builtins for DOS/BIOS work, (B) additional calling conventions, (C) per-model DataLayout, (D) output formats (ELKS, ROM, OMF), (E) hosted targets, (F) advanced CPU features, (G) comprehensive testing.

**Tech Stack:** LLVM 23 (X86 backend), Clang, LLD, QEMU/DOSBox for testing

---

## Sprint 1: DOS System Programming (Highest Priority)

### Task 1: Interrupt/System Builtins

Implement the builtins from spec Section 8 that enable DOS/BIOS programming.

**Files:**
- Modify: `clang/include/clang/Basic/BuiltinsX86.td`
- Modify: `clang/lib/CodeGen/TargetBuiltins/X86.cpp`
- Modify: `llvm/include/llvm/IR/IntrinsicsX86.td`
- Modify: `llvm/lib/Target/X86/X86ISelLowering.cpp`
- Modify: `llvm/lib/Target/X86/X86InstrCompiler.td`
- Test: `llvm/test/CodeGen/X86/ia16/builtins.ll`
- Test: `clang/test/CodeGen/ia16-builtins.c`

- [ ] **Step 1: Add INT n builtin** — `__builtin_ia16_int(imm8)` emits `INT n`. Define in BuiltinsX86.td, lower to `X86ISD::INT` node, pattern to `INT16` instruction. Gate with `In16BitMode`.

- [ ] **Step 2: Add CLI/STI/HLT builtins** — `__builtin_ia16_cli()`, `__builtin_ia16_sti()`, `__builtin_ia16_hlt()`. Direct instruction emission.

- [ ] **Step 3: Add port I/O builtins** — `__builtin_ia16_inb/inw/outb/outw(port, [val])`. Lower to `IN8rr`/`IN16rr`/`OUT8rr`/`OUT16rr` instructions. The port operand goes in DX.

- [ ] **Step 4: Add i386+ port I/O builtins** — `__builtin_ia32_inb/inw/inl/outb/outw/outl`. Same pattern, available on all X86 targets (spec Section 8 bonus).

- [ ] **Step 5: Write tests** — Clang codegen test verifying IR, llc test verifying instruction selection.

- [ ] **Step 6: Commit**

### Task 2: Interrupt Handler Attribute

Implement `__attribute__((interrupt))` for IA-16 (spec Section 9).

**Files:**
- Modify: `llvm/lib/Target/X86/X86ISelLowering.cpp` — CC detection
- Modify: `llvm/lib/Target/X86/X86FrameLowering.cpp` — ISR prologue/epilogue
- Modify: `llvm/lib/Target/X86/X86CallingConv.td` — X86_INTR16 CC
- Modify: `llvm/lib/Target/X86/X86ExpandPseudo.cpp` — IRET expansion
- Modify: `llvm/include/llvm/IR/CallingConv.h` — CC enum
- Test: `llvm/test/CodeGen/X86/ia16/interrupt.ll`

- [ ] **Step 1: Add X86_INTR16 calling convention** — All GPRs + DS + ES callee-saved. Args: FLAGS, CS, IP already on stack from CPU. Return via IRET.

- [ ] **Step 2: ISR prologue** — PUSH AX, CX, DX, BX, SI, DI, DS, ES. Optionally set up DS from DGROUP.

- [ ] **Step 3: ISR epilogue** — POP ES, DS, DI, SI, BX, DX, CX, AX. IRET (not RET).

- [ ] **Step 4: Exception variant** — `__attribute__((exception))` adds error code parameter. Pop error code before IRET.

- [ ] **Step 5: chain_intr builtin** — `__builtin_ia16_chain_intr(far_ptr)`: restore all regs, JMP FAR to old handler (no IRET — the old handler does it).

- [ ] **Step 6: loadds attribute** — `__attribute__((loadds))`: PUSH DS / MOV AX,DGROUP / MOV DS,AX on entry, POP DS before return.

- [ ] **Step 7: Write lit test** — Test ISR with register save/restore, IRET, chain_intr.

- [ ] **Step 8: Commit**

### Task 3: DOS Hosted Target

Make `clang --target=ia16-pc-msdos -o hello.exe hello.c` work end-to-end.

**Files:**
- Modify: `clang/lib/Driver/ToolChains/` — DOS toolchain driver
- Create: `clang/lib/Driver/ToolChains/MSDOS.h`
- Create: `clang/lib/Driver/ToolChains/MSDOS.cpp`
- Modify: `clang/lib/Driver/Driver.cpp` — register DOS toolchain
- Modify: `lld/ELF/Driver.cpp` — default to MZ for DOS triple
- Create: `ia16-tests/dos-hello/main.c`
- Test: `clang/test/Driver/ia16-dos.c`

- [ ] **Step 1: Create MSDOS toolchain** — Derives from Generic_ELF. Sets default output format to MZ EXE. Links CRT0 automatically. Sets `-mmemory-model=small` default.

- [ ] **Step 2: Register in Driver.cpp** — For `ia16-pc-msdos` triple, use MSDOS toolchain.

- [ ] **Step 3: DOS CRT0 for MZ** — `ia16-tests/crt0-dos-mz.S`: far entry, set up DS/SS, call main, INT 21h AH=4Ch exit.

- [ ] **Step 4: Smart defaults in LLD** — When linking for DOS triple, default to MZ output format.

- [ ] **Step 5: End-to-end test** — Compile hello.c with `--target=ia16-pc-msdos`, link to MZ EXE, run in DOSBox, verify output.

- [ ] **Step 6: Commit**

---

## Sprint 2: Calling Conventions and Data Layout

### Task 4: Additional Calling Conventions

Implement __pascal, __stdcall, __watcall, __fastcall (spec Section 4).

**Files:**
- Modify: `llvm/lib/Target/X86/X86CallingConv.td`
- Modify: `llvm/lib/Target/X86/X86ISelLoweringCall.cpp`
- Modify: `llvm/include/llvm/IR/CallingConv.h`
- Test: `llvm/test/CodeGen/X86/ia16/calling-conventions.ll`

- [ ] **Step 1: __pascal CC** — L-to-R args on stack, callee cleanup, RET n / RETF n. Add `CC_IA16_Pascal` and `RetCC_IA16_Pascal`.

- [ ] **Step 2: __stdcall CC** — R-to-L args on stack, callee cleanup, RET n / RETF n.

- [ ] **Step 3: __watcall CC** — Registers AX,DX,BX,CX then stack. Callee cleanup. No varargs support. This is key for Watcom compat.

- [ ] **Step 4: __fastcall CC** — Context-dependent: Borland (-fborland-extensions) vs Microsoft (-fms-extensions) register assignment.

- [ ] **Step 5: Tests** — Lit tests for each CC verifying arg order, cleanup, return convention.

- [ ] **Step 6: Commit**

### Task 5: Per-Model DataLayout Strings

Implement distinct DataLayout per memory model (spec Section 1).

**Files:**
- Modify: `clang/lib/Basic/Targets/X86.h` — IA16TargetInfo constructor
- Modify: `clang/lib/Basic/Targets/X86.cpp` — DataLayout selection
- Modify: `llvm/lib/Target/X86/X86TargetMachine.cpp` — DataLayout from triple/features
- Test: `clang/test/CodeGen/ia16-datalayout.c`

- [ ] **Step 1: Implement per-model DataLayout** — medium: p1:32:32 (code far). compact: p:32:32 (data far). large: both p and p1 32:32. Use exact strings from spec Section 1.

- [ ] **Step 2: Wire in TargetMachine** — X86TargetMachine reads memory model from module flags or target features, selects DataLayout.

- [ ] **Step 3: Test** — Verify `sizeof(void*)`, `sizeof(void(*)())` for each model.

- [ ] **Step 4: Commit**

### Task 6: Huge Pointer Model

Implement `__huge` pointer (AS4) with normalized segment arithmetic (spec Section 3).

**Files:**
- Modify: `llvm/lib/Target/X86/X86ISelLowering.cpp` — huge pointer arithmetic
- Modify: `clang/lib/Basic/Targets/X86.cpp` — __huge qualifier
- Test: `llvm/test/CodeGen/X86/ia16/huge-pointers.ll`

- [ ] **Step 1: Huge pointer add** — Pointer increment normalizes: when offset overflows 16 bits, add 0x1000 to segment and wrap offset. `(seg + (off + n) >> 4) : ((off + n) & 0xF)`.

- [ ] **Step 2: Huge pointer compare** — Linearize both pointers (seg*16 + off), compare as 32-bit.

- [ ] **Step 3: __huge qualifier in Clang** — Maps to AS4. `sizeof(__huge void*) == 4`.

- [ ] **Step 4: Tests and commit**

---

## Sprint 3: Output Formats

### Task 7: Multi-Segment MZ EXE

Enhance MZ EXE with relocation table for medium/large models.

**Files:**
- Modify: `lld/ELF/Writer.cpp` or `lld/ELF/Arch/IA16.cpp` — MZ relocation table
- Test: `lld/test/ELF/ia16-mz-reloc.s`

- [ ] **Step 1: Collect segment relocations** — Scan R_IA16_SEG16 relocations during linking.

- [ ] **Step 2: Write MZ relocation table** — After header, before image. Each entry: (offset, segment) pair.

- [ ] **Step 3: Multi-segment layout** — .text in one segment, .data in another. Compute initCS, initSS relative to load base.

- [ ] **Step 4: Test and commit**

### Task 8: ELKS a.out Format

Add ELKS executable output for `ia16-unknown-elks` target.

**Files:**
- Create: `lld/ELF/Arch/IA16ELKS.cpp` or extend `IA16.cpp`
- Modify: `lld/ELF/Driver.cpp` — elks output format
- Test: `lld/test/ELF/ia16-elks.s`

- [ ] **Step 1: ELKS a.out header** — Magic, text size, data size, BSS size, entry point, stack size.

- [ ] **Step 2: Section layout** — Text then data, relocated for ELKS loader.

- [ ] **Step 3: Test and commit**

### Task 9: BIOS Option ROM Format

Add ROM output for `ia16-none-rom` target.

**Files:**
- Modify: `lld/ELF/Arch/IA16.cpp` — ROM output
- Test: `lld/test/ELF/ia16-rom.s`

- [ ] **Step 1: ROM header** — 0x55, 0xAA, size in 512-byte blocks.

- [ ] **Step 2: Checksum byte** — Last byte of ROM so all bytes sum to 0.

- [ ] **Step 3: Test and commit**

### Task 10: OMF Object Format

Read and write OMF objects for Watcom/Microsoft interop (spec Section 7).

**Files:**
- Create: `llvm/lib/Object/OMFObjectFile.cpp`
- Create: `llvm/include/llvm/Object/OMF.h`
- Create: `llvm/lib/MC/MCOMFStreamer.cpp`
- Create: `lld/ELF/InputFiles/OMFFile.cpp` — OMF input reader
- Test: `llvm/test/MC/X86/ia16-omf.s`

- [ ] **Step 1: OMF record types** — Define THEADR, MODEND, SEGDEF, GRPDEF, PUBDEF, EXTDEF, LEDATA, FIXUPP, LNAMES record structures.

- [ ] **Step 2: OMF writer** — MC streamer that produces .obj files. Support SEGDEF (segments), PUBDEF (symbols), LEDATA (data), FIXUPP (relocations).

- [ ] **Step 3: OMF reader** — LLD reads .obj and .lib files. Parse segment definitions, public symbols, relocations.

- [ ] **Step 4: Mixed ELF+OMF linking** — LLD links ELF objects alongside OMF objects.

- [ ] **Step 5: Test and commit**

---

## Sprint 4: CPU Features and Segment Overrides

### Task 11: 80186 Instruction Support

Gate 186-specific instructions on Feature186 (spec Section 2).

**Files:**
- Modify: `llvm/lib/Target/X86/X86InstrCompiler.td` — PUSH imm, ENTER/LEAVE, PUSHA/POPA patterns
- Modify: `llvm/lib/Target/X86/X86InstrArithmetic.td` — IMUL reg,reg,imm pattern
- Test: `llvm/test/CodeGen/X86/ia16/186-instructions.ll`

- [ ] **Step 1: PUSH imm16** — Gate on Has186. On 8086, PUSH imm must expand to MOV reg,imm + PUSH reg.

- [ ] **Step 2: ENTER/LEAVE** — Optional frame lowering using ENTER/LEAVE when Has186.

- [ ] **Step 3: PUSHA/POPA** — Use in ISR prologue when Has186 (saves 14 bytes vs individual pushes).

- [ ] **Step 4: IMUL reg,reg,imm** — Three-operand multiply.

- [ ] **Step 5: INS/OUTS** — String I/O instructions. Gate on Has186.

- [ ] **Step 6: Test and commit**

### Task 12: NEC V20/V30 Support

Add V20/V30 bit manipulation instructions (spec Section 2).

**Files:**
- Modify: `llvm/lib/Target/X86/X86.td` — FeatureNECV20
- Modify: `llvm/lib/Target/X86/X86InstrInfo.td` — TEST1, SET1, CLR1, NOT1
- Test: `llvm/test/CodeGen/X86/ia16/v20-instructions.ll`

- [ ] **Step 1: FeatureNECV20** — Add feature flag. V20/V30 CPU definitions get this.

- [ ] **Step 2: Bit manipulation instructions** — TEST1 (test bit), SET1 (set bit), CLR1 (clear bit), NOT1 (toggle bit). These operate on bit positions by register or immediate.

- [ ] **Step 3: ISel patterns** — Match AND/OR/XOR/BT patterns to V20 bit instructions when available.

- [ ] **Step 4: Test and commit**

### Task 13: Segment Override Attributes

Implement `__seg_es`, `__seg_cs`, `__seg_ds`, `__seg_ss` qualifiers (spec Section 3/8).

**Files:**
- Modify: `clang/lib/Basic/Targets/X86.cpp` — segment qualifier macros
- Modify: `clang/lib/Sema/SemaType.cpp` — segment attribute parsing
- Modify: `llvm/lib/Target/X86/X86ISelLowering.cpp` — segment override on loads/stores
- Test: `clang/test/CodeGen/ia16-segment-override.c`

- [ ] **Step 1: Parse __seg_es etc.** — Define as type attributes that attach metadata to pointer types.

- [ ] **Step 2: Emit segment override** — In backend, loads/stores through a __seg_XX pointer emit the corresponding segment prefix.

- [ ] **Step 3: Test and commit**

### Task 14: Clang Attributes and Qualifiers Completion

Ensure all attributes from spec Section 8 have GNU and C23 spellings.

**Files:**
- Modify: `clang/include/clang/Basic/Attr.td` — attribute definitions
- Modify: `clang/lib/Sema/SemaDeclAttr.cpp` — attribute handling
- Test: `clang/test/Sema/ia16-attributes.c`

- [ ] **Step 1: near/far/huge attributes** — GNU `__attribute__((near))` and C23 `[[clang::near]]`.

- [ ] **Step 2: saveregs attribute** — Save all registers on function entry (like interrupt but with RET not IRET).

- [ ] **Step 3: Calling convention keywords** — `__cdecl`, `__pascal`, `__stdcall`, `__watcall`, `__fastcall` keywords.

- [ ] **Step 4: Test and commit**

---

## Sprint 5: Hosted Targets and Runtime

### Task 15: ELKS Hosted Target

Make `clang --target=ia16-unknown-elks -o hello hello.c` work.

**Files:**
- Create: `clang/lib/Driver/ToolChains/ELKS.h`
- Create: `clang/lib/Driver/ToolChains/ELKS.cpp`
- Create: `ia16-tests/crt0-elks.S`
- Test: `clang/test/Driver/ia16-elks.c`

- [ ] **Step 1: ELKS toolchain** — Linux-like syscall conventions. Default output format: ELKS a.out.

- [ ] **Step 2: ELKS CRT0** — Set up stack, call main, exit syscall.

- [ ] **Step 3: Test and commit**

### Task 16: compiler-rt Auto-Linking

Make compiler-rt builtins link automatically.

**Files:**
- Modify: `compiler-rt/lib/builtins/CMakeLists.txt` — IA-16 builtins library
- Modify: `clang/lib/Driver/ToolChains/` — auto-link libgcc-equivalent

- [ ] **Step 1: Build builtins as archive** — `libclang_rt.builtins-ia16.a`

- [ ] **Step 2: Auto-link in driver** — Add builtins lib to link command automatically.

- [ ] **Step 3: 64-bit builtins** — Add `__muldi3`, `__divdi3`, `__udivdi3`, `__moddi3`, `__umoddi3`, `__ashldi3`, `__ashrdi3`, `__lshrdi3`.

- [ ] **Step 4: Far memory helpers** — `__far_memcpy`, `__far_memset`, `__far_memcmp` using ES: overrides.

- [ ] **Step 5: Test and commit**

### Task 17: Segelf Relocations and DGROUP

Implement Phase 2 segelf-style relocations (spec Section 6).

**Files:**
- Modify: `llvm/include/llvm/BinaryFormat/ELFRelocs/IA16.def` — new reloc types
- Modify: `lld/ELF/Arch/IA16.cpp` — relocation handling
- Modify: `lld/ELF/Writer.cpp` — DGROUP symbol emission

- [ ] **Step 1: R_IA16_SEGRELATIVE** — Offset relative to segment base.

- [ ] **Step 2: __seg_ companion symbols** — Parse segment metadata markers.

- [ ] **Step 3: DGROUP symbol** — Linker emits `DGROUP` for data segment base (required by __loadds).

- [ ] **Step 4: 64K segment enforcement** — Diagnose if a segment exceeds 64K.

- [ ] **Step 5: Test and commit**

---

## Sprint 6: Comprehensive Testing

### Task 18: DOSBox Test Harness

Automated testing of .COM and .EXE programs in DOSBox.

**Files:**
- Create: `ia16-tests/run-dosbox-test.sh`
- Create: `ia16-tests/dos-hello/main.c` — Hello world via INT 21h
- Create: `ia16-tests/dos-fileio/main.c` — File I/O test

- [ ] **Step 1: DOSBox harness** — Script that runs DOSBox-X with -exit flag, captures output.

- [ ] **Step 2: DOS hello test** — INT 21h AH=09h "Hello, DOS!\r\n$"

- [ ] **Step 3: Integration test** — Compile + link + run in DOSBox, verify output.

- [ ] **Step 4: Commit**

### Task 19: 86box/Bochs Strict 8086 Testing

Validate with cycle-accurate 8086 emulator.

**Files:**
- Create: `ia16-tests/run-86box-test.sh`

- [ ] **Step 1: 86box config** — Configure 86box for strict 8086 CPU, serial output.

- [ ] **Step 2: Instruction audit** — Compile test suite, disassemble, grep for any 186+ opcodes.

- [ ] **Step 3: Boot test** — Boot in 86box, verify "OK" on serial.

- [ ] **Step 4: Commit**

### Task 20: OpenWatcom Comparison Testing

Binary comparison against reference compiler.

**Files:**
- Create: `ia16-tests/watcom-compare/`

- [ ] **Step 1: Install OpenWatcom** — Set up wcc for comparison builds.

- [ ] **Step 2: Comparison test suite** — Same C source compiled by both compilers. Compare: instruction selection, stack layout, calling convention compliance.

- [ ] **Step 3: Document differences** — Known divergences and rationale.

- [ ] **Step 4: Commit**

### Task 21: Disassembly and MC Round-Trip

Verify encoding correctness (spec Section 6).

**Files:**
- Test: `llvm/test/MC/X86/ia16-encoding.s` — assembly round-trip
- Test: `llvm/test/MC/Disassembler/X86/ia16.txt`

- [ ] **Step 1: Assembly round-trip** — Assemble IA-16 instructions, disassemble, verify match.

- [ ] **Step 2: Far call/ret mnemonics** — Verify `lcallw`/`lretw` display correctly.

- [ ] **Step 3: Segment override display** — Verify `%es:(%bx)` etc.

- [ ] **Step 4: Commit**

---

## Execution Order and Dependencies

```
Sprint 1 (DOS system programming) — no dependencies, start immediately
  Task 1: Builtins (INT, CLI/STI, port I/O)
  Task 2: Interrupt handler attribute
  Task 3: DOS hosted target

Sprint 2 (calling conventions) — depends on Task 2 for __interrupt
  Task 4: Additional CCs (__pascal, __stdcall, __watcall)
  Task 5: Per-model DataLayout
  Task 6: Huge pointer model

Sprint 3 (output formats) — depends on Task 5 for multi-segment
  Task 7: Multi-segment MZ EXE
  Task 8: ELKS a.out
  Task 9: BIOS option ROM
  Task 10: OMF format

Sprint 4 (CPU features) — independent, can parallelize with Sprint 2-3
  Task 11: 80186 instructions
  Task 12: NEC V20/V30
  Task 13: Segment overrides
  Task 14: Attribute completion

Sprint 5 (hosted targets) — depends on Tasks 3, 8, 16
  Task 15: ELKS hosted target
  Task 16: compiler-rt auto-linking
  Task 17: Segelf relocations + DGROUP

Sprint 6 (testing) — depends on all above
  Task 18: DOSBox harness
  Task 19: 86box strict 8086
  Task 20: OpenWatcom comparison
  Task 21: MC round-trip
```

Tasks 1-3 are the critical path for the user's DOS clone port.
