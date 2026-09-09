// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos-omf -emit-obj \
// RUN:   -mrelocation-model static -fembed-bitcode=all %s -o %t.o
// RUN: llvm-readobj --sections %t.o | FileCheck %s
//
// Match the IA-16 driver static relocation model; OMF has no PIC ABI.
// OMF can carry named data segments. Use the generic embedded-bitcode
// names rather than reaching BitcodeWriter's unhandled-format trap.

static int value = 7;
int read_value(void) { return value; }

// CHECK: Format: OMF-i86
// CHECK: Name: .llvmbc
// CHECK: Name: .llvmcmd
