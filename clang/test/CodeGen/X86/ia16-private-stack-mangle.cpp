// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -std=c++23 -Werror=unknown-attributes -emit-llvm -o - %s | FileCheck %s

struct frame { unsigned short ip, cs, flags; };
using frame_ptr = frame __attribute__((address_space(2))) *;
namespace resident {
extern unsigned short bottom[], top[], scratch[6];
[[clang::ia16_private_stack(bottom,top,scratch), gnu::interrupt]]
void irq(frame_ptr f) { f->flags |= 1; }
}
// CHECK: "ia16-private-stack-bottom"="_ZN8resident6bottomE"
// CHECK-SAME: "ia16-private-stack-scratch"="_ZN8resident7scratchE"
// CHECK-SAME: "ia16-private-stack-top"="_ZN8resident3topE"
