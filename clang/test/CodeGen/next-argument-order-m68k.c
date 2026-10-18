// REQUIRES: m68k-registered-target
// RUN: %clang_cc1 -triple m68k-next-nextstep -target-cpu M68040 \
// RUN:   -fnext-argument-evaluation-order -O0 -emit-llvm -o - \
// RUN:   %S/next-argument-order.c | FileCheck %S/next-argument-order.c --check-prefix=RTL
// Reuse the independent call values to check M68k parameter positions as well
// as evaluation order. The generic test retains its ordinary target coverage.
