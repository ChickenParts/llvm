// RUN: llvm-mc -triple=i386-pc-linux %s | FileCheck %s --check-prefix=I386
// RUN: llvm-mc -triple=i386-apple-darwin %s | FileCheck %s --check-prefix=DARWIN
// RUN: llvm-mc -triple=ia16-none-elf %s | FileCheck %s --check-prefix=IA16

// Numeric CFI register operands are printed through the target's reverse
// DWARF map. Ordinary i386 must use the canonical 32-bit names, while IA-16
// keeps its native register spellings for the shared DWARF numbers.

f:
        .cfi_startproc
        .cfi_offset 4, -4
        .cfi_offset 5, -8
        .cfi_offset 6, -12
        .cfi_endproc

// I386:        .cfi_offset %esp, -4
// I386-NEXT:   .cfi_offset %ebp, -8
// I386-NEXT:   .cfi_offset %esi, -12

// Darwin's EH register numbering swaps the stack and frame pointer columns.
// DARWIN:      .cfi_offset %ebp, -4
// DARWIN-NEXT: .cfi_offset %esp, -8
// DARWIN-NEXT: .cfi_offset %esi, -12

// IA16 preserves the generated native aliases for its shared DWARF numbers.
// IA16:         .cfi_offset %sp, -4
// IA16-NEXT:    .cfi_offset %ebp, -8
// IA16-NEXT:    .cfi_offset %si, -12
