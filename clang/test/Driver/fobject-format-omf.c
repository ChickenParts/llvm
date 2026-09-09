// Verify that -fobject-format=omf produces a real OMF object for the
// ia16 target without baking the format into the triple, and that
// -fobject-format=elf keeps the ELF default.

// REQUIRES: x86-registered-target

// RUN: %clang --target=ia16-pc-msdos -fobject-format=omf -c %s -o %t.omf
// RUN: llvm-objdump --file-headers %t.omf | FileCheck --check-prefix=OMF %s
// OMF: file format omf-i86

// RUN: %clang --target=ia16-pc-msdos -fobject-format=elf -c %s -o %t.o
// RUN: llvm-objdump --file-headers %t.o | FileCheck --check-prefix=ELF %s
// GNU IA-16 ELF uses the standard EM_386 identity.
// ELF: file format elf32-i386

// RUN: not %clang --target=ia16-pc-msdos -fobject-format=bogus -c %s -o %t.x 2>&1 \
// RUN:   | FileCheck --check-prefix=BAD %s
// BAD: invalid value 'bogus' in '-fobject-format=bogus'

int x;
