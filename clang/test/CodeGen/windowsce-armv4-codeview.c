// RUN: %clang -target armv4-unknown-windowsce -mcpu=strongarm1100 -g -gcodeview -c %s -o %t-arm4.obj
// RUN: llvm-readobj --codeview %t-arm4.obj | FileCheck %s --check-prefix=ARM4
// RUN: %clang -target armv4t-unknown-windowsce -mcpu=arm7tdmi -g -gcodeview -c %s -o %t-arm4t.obj
// RUN: llvm-readobj --codeview %t-arm4t.obj | FileCheck %s --check-prefix=ARM4T

// ARM4: Machine: ARM4 (0x61)
// ARM4T: Machine: ARM4T (0x62)

int ce_codeview_cpu_type(int value) { return value + 1; }
