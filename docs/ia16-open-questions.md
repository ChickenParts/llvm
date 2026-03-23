# IA-16 Open Questions and Known Issues

Things that need review, are uncertain, or need further investigation.

## Frame Lowering (PARTIALLY FIXED)
- ✅ PUSH/POP/MOV in prologue/epilogue now use 16-bit opcodes at -O0 (FastISel path)
- ✅ Stack alignment AND uses 16-bit opcode
- ❌ At -O1, the optimized pipeline still uses `movl %esp, %ebp` — the SelectionDAG ISel frame setup doesn't go through our getFrameMOVrrOpcode() helpers in all paths
- ❌ FastISel generates 32-bit ops for call sequences (subl, movl for arg push, calll). Need 16-bit equivalents in X86FastISel.cpp call lowering.

## Register Info
- Using `X86::EIP` as the PC register in `X86GenRegisterInfo` constructor even for ia16. `X86::IP` exists but lacks its own DwarfRegNum — inherits from EIP. This might cause issues later with DWARF debug info. Need to verify.
- CSR_16 list uses 16-bit register names (SI, DI, BX, BP). Need to verify that the register scavenger and callee-saved spill/restore logic handles these correctly vs the 32-bit CSR_32 list.

## DWARF / Debug Info
- Using ESP/EIP DWARF register numbers for ia16 frame state (they share the same DWARF numbering as SP/IP). Works for now but may need i386 DWARF register mapping for proper 16-bit debug info later.
- Stack growth set to -2 for ia16 in initial frame state. Need to verify this is correct for 16-bit CALL instruction (pushes 2-byte return address).

## Calling Convention (PARTIALLY FIXED)
- ✅ CC_IA16 defined: i8 promoted to i16, all args in 2-byte stack slots
- ✅ RetCC_IA16 defined: i8 in AL, i16 in AX
- ❌ i32 return in DX:AX not yet implemented (needs custom lowering)
- ❌ 64-bit return convention not defined
- ❌ Caller-side arg pushing still uses 32-bit ops at -O0 (FastISel)
- ❌ `callw` not emitted (uses `calll` at -O0)

## Addressing Modes
- 8086 only allows BX, SI, DI, BP as base registers in memory operands. Currently the register allocator can pick any GPR for addressing, producing invalid 8086 code. Needs a constrained register class (GR16_ADDR) and modified ISel address matching.

## ISA Gating
- No mechanism yet to prevent 186+ instructions (PUSH imm, shift-by-immediate, ENTER/LEAVE) from being emitted on 8086. The X86.td Proc definitions have empty feature lists — the feature predicates for individual instructions haven't been added.

## Data Layout
- The data layout string has `i32:16:32` which means 32-bit integers have 16-bit ABI alignment (2 bytes) but 32-bit preferred alignment (4 bytes). This matches the historical 16-bit convention but should be verified against OpenWatcom output.

## CPU Mapping
- `CK_8086` etc. in X86TargetParser.h — these are used by Clang's frontend for CPU feature detection. The `setCPU()` fix in X86TargetInfo uses `Only64Bit = false` for ia16 so parseArchX86 finds our CPUs. Need to verify this doesn't accidentally enable 32-bit features.
- The Processors table entries have empty FeatureBitset (`FeatureBitset{}`). This means no features are enabled for these CPUs — need to verify this is the right approach vs defining an explicit "no features" bitset.

## Output Format
- LLD hasn't been tested with ia16 objects yet. The ELF objects should be EM_386 with 16-bit relocations.
