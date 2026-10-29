# NeXTSTEP register-mode aggregate result fix

## Root cause and scope

External hardware breakpoint at 0x2032e matched the exact source-server code
bytes. BPRevealBecause received bp=0x249b20, a caller stack result slot, and
cause=0x28bdac. The latter is the actual node: its first byte is 0x62 (BITPIECE).
Caller chain starts LOrder -> PSOrderWindow -> psExecute. Original piece.030.s
implements PieceRevealBecause as a frameless type dispatch followed by a jump
to the pointer-returning BP/DP routine. It expects only Piece and cause on the
stack and returns the pointer bits in D0. Clang instead emitted a hidden stack
result pointer for the 4-byte union, shifting both visible arguments.

Archived cc-31.1/cc/stmt.c aggregate_value_p uses BLKmode/RETURN_IN_MEMORY and
default-off flag_pcc_struct_return. stor-layout.c agg_mode selects integer modes
up to 64 bits; records/unions require scalar-capable fields (recursive arrays
and records), supported exact sizes, and sufficient alignment. tm-next.h uses
16-bit structure alignment; tm-m68k.h returns scalar modes starting in D0.
Existing Clang M68k uses DefaultABIInfo, which deliberately conforms to no
specific ABI and makes all aggregates indirect. Existing LLVM NeXT backend
already returns pointer/i32 values in D0 and i64 bits in D0/D1.

## Implementation plan

1. Preserve the external trace artifacts under
   /mnt/build/llvm/next267-bitpiece-trace-20261028/; never patch original sources,
   assembly, values in the guest, or assertions to bypass this failure.
2. Add failing Clang IR/assembly regressions for eligible NeXTSTEP 16/32/64-bit
   register-mode record/union results. Include the exact pointer-union dispatcher
   signature, two-word results, nested aggregates/arrays, alignment/block-mode
   exclusions, nontrivial C++ controls and generic M68k/Linux/Mac controls.
3. Add a M68k ABI subclass for NeXTSTEP ordinary C calling convention only.
   Retain C++ ABI return classification. Return already correctly laid-out,
   integer-mode-eligible aggregates directly as the same-size integer, using
   recursive member/constant-array checks. Keep generic argument classification
   and other triples/calling conventions unchanged. Do not special-case Piece.
4. Validate in the existing isolated private Clang build incrementally; preserve
   the old compiler binary through its existing immutable hard-link view. Do not
   mutate the shared compiler/build during feature qualification. Push commits.
5. Build a small independent C/assembly interoperability fixture, then recompile
   the original WindowServer C objects with the feature compiler and replay the
   genuine graph. Re-run VM generation/restore and normal startup with exact
   source identities. Trace the next failure if any, without implying desktop
   acceptance. Review and rebase integration precede shared compiler publication.

Large/memory-mode results require a separate backend A1 sret audit; records with
byte-only layouts also expose minimum-record-alignment differences. This change
must not silently claim those broader ABI cases are repaired. Track them with
source evidence and keep them explicit. No new source-compatibility flag is
needed for the proven native NeXT register-result ABI.
