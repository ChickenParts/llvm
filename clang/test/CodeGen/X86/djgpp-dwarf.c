// REQUIRES: x86-registered-target
// RUN: %clang -target i386-pc-msdosdjgpp -gdwarf-4 -c %s -o %t.v4.o
// RUN: llvm-readobj --relocations %t.v4.o | FileCheck %s
// RUN: %clang -target i386-pc-msdosdjgpp -gdwarf-5 -c %s -o %t.v5.o
// RUN: llvm-readobj --relocations %t.v5.o | FileCheck %s --check-prefixes=CHECK,DWARF5
// RUN: llvm-dwarfdump --verify %t.v4.o
// RUN: llvm-dwarfdump --verify %t.v5.o

// GO32 places linked debug sections at address zero. DWARF section offsets
// use GO32 DIR32 relocations, including references into .debug_line_str.
// CHECK: .debug_info {
// CHECK-DAG: IMAGE_REL_I386_DIR32 .debug_abbrev
// CHECK-DAG: IMAGE_REL_I386_DIR32 .debug_line
// CHECK: }
// DWARF5: .debug_line {
// DWARF5: IMAGE_REL_I386_DIR32 .debug_line_str

int add_one(int x) { return x + 1; }
