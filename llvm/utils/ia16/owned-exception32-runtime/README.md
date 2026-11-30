# Owned i386 exception runtime acceptance

This C-only fixture qualifies the `clang::x86_owned_exception32` error-code
entry on a headless 486 guest. It builds a 16-bit DOS monitor, a separate
32-bit client, and owned C gates for #GP, #SS, and terminal INT21. The runner
rejects inline assembly in emitted LLVM IR.

Run one optimization lane per fresh output directory:

```sh
ruby llvm/utils/ia16/owned-exception32-runtime/run.rb --opt=O0 TOOLCHAIN DOS_IMAGE NEW_OUTPUT
ruby llvm/utils/ia16/owned-exception32-runtime/run.rb --opt=O2 TOOLCHAIN DOS_IMAGE NEW_OUTPUT
ruby llvm/utils/ia16/owned-exception32-runtime/run.rb --opt=Oz TOOLCHAIN DOS_IMAGE NEW_OUTPUT
ruby llvm/utils/ia16/owned-exception32-runtime/run.rb --negative --opt=O2 TOOLCHAIN DOS_IMAGE NEW_OUTPUT
```

`TOOLCHAIN` is the Clang/LLD installation containing headers identical to this
source tree. `DOS_IMAGE` is a bootable DOS floppy image; the runner copies it
before installing the probe and completion program. Each output directory must
be new. The runner builds with Ninja and uses Ruby, mtools, GDB, QEMU, and
`llvm-objdump` alongside Clang and LLD. QEMU uses `-display none`, a local GDB
socket, and retains the interrupt trace used to verify the CPU error codes.

The client first makes two real LLDT operations that raise #GP. The first
repairs its GDT descriptor and retries at the unchanged EIP. The second edits
the saved EIP to an explicit client landing point. Before the first landing
instruction, the host GDB oracle checks the edited EDI sentinel and confirms
that IRETD applies a C-requested CF toggle while preserving the other EFLAGS
bits. The monitor checks both error codes, saved and resumed EIPs, client
selectors and stack state, provider stack use, and guard bytes.

For #SS, a C context transfer enters a compiler-generated `MOV SS` with a
valid target stack selector preloaded in ES. GDB stops at that instruction and
clears the selector descriptor's present bit. The CPU raises #SS with error
0x70; the exception body repairs the descriptor and returns without editing
EIP, so IRETD retries the same instruction. GDB verifies the trigger EIP,
selector registers, EDX source selector, and stack. The positive guest then
uses the terminal INT21 gate to transfer to the 16-bit monitor, which restores
DOS state and runs the batch sentinel. The negative guest expects the wrong
first error code and must be rejected after the same cleanup checks.

The fixture keeps the client's data and stack descriptors distinct for its
LLDT checks. A small provider interrupt gate starts the context-transfer
helper with compatible source DS/SS bases; this avoids making the exception
test depend on a separate context-transfer source-segment assumption. The
provider's exception gates still receive the client's real selectors and
independent stack state.

Each output directory retains `receipt.json`, provider and #SS observations,
the generated Ninja file, disassembly, linker map, DOS disk image, GDB log, and
the QEMU trace when enabled. This qualifies same-CPL ring-0 operation on QEMU's
486 model with the supplied DOS image. It does not qualify privilege changes,
virtual-8086 mode, asynchronous nesting, #PF/CR2 handling, double-fault
recovery, or physical hardware.
