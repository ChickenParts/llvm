# IA-16 far data pointer arithmetic

Address space 3 represents a 32-bit packed segment:offset far data pointer.
In compact and large models the default data address space also uses this
representation. Pointer arithmetic changes the 16-bit offset modulo 65536 and
preserves the segment word. The ABI representation, integer conversions and
far-pointer comparisons retain the complete packed value. Address space 4
instead uses the normalized linear arithmetic described in
[IA16HugePointerSemantics.md](IA16HugePointerSemantics.md).

The LLVM data layout specifies a 16-bit GEP index for far pointers, while
retaining their 32-bit representation. The wrap rule describes the target
address calculation; it does not make an out-of-bounds C pointer dereference
valid. Programs using implementation-defined segmented addresses must still
observe the applicable object and pointer rules.

Recompile existing IA-16 LLVM IR and LTO bitcode that specifies the older
32-bit far-pointer index layout before linking with this toolchain. The native
pointer representation and calling convention have not changed.

## Complete-bank far objects

Far object storage and far pointer indexing are distinct. Clang allocates
declared far globals in LLVM address space 4, whose allocation address width
can hold a complete 65536-byte segment, then casts their addresses back to the
declaration's far pointer space before source operations. Ordinary far
pointers retain their existing 32-bit segment:offset representation and
16-bit index width; this does not convert them to normalized huge pointers.

The offset in a far pointer wraps without carrying into its segment word.
Consequently source far arithmetic is emitted without LLVM GEP inbounds/nowrap
promises, including accesses in the upper half of a segment. The generic LLVM
global-size verifier and near address widths are unchanged.

The DOS linker packs a complete-bank object at offset zero. All bytes through
65535 remain addressable; an individual object larger than one bank is rejected
by the linker rather than aborting LLVM's module verifier. This segmented
extension does not provide a distinct one-past representation for a complete
bank: advancing its far base by 65536 wraps to that base. Huge-pointer semantics
remain separate. Explicit near storage and near pointer limits are preserved.
