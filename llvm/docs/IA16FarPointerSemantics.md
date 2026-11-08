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
