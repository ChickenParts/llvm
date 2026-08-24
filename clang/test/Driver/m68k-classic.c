// REQUIRES: m68k-registered-target
// RUN: env MAC68K_RUNTIME_DIR=%S/../../../llvm/utils/mac68k \
// RUN:   %clang -### --target=m68k-apple-classic %s -o %t.bin 2>&1 \
// RUN:   | FileCheck %s

// CHECK: "-cc1"
// CHECK-SAME: "-triple" "m68k-apple-classic"
// CHECK-SAME: "-nostdsysteminc"
// CHECK-SAME: "-ffreestanding"
// CHECK-SAME: "-fno-builtin"
// CHECK-SAME: "-ffunction-sections"
// CHECK-SAME: "-fdata-sections"
// CHECK-SAME: "-target-feature" "+reserve-a4"
// CHECK-SAME: "-target-feature" "+reserve-a5"
// CHECK-SAME: "-fvisibility=hidden"
// CHECK: "-internal-isystem" "{{.*}}llvm/utils/mac68k/include"
// CHECK: "{{.*}}python3{{.*}}"
// CHECK-SAME: "{{.*}}llvm/utils/mac68k/mac68k_link.py"
// CHECK-SAME: "--mac68k-clang"
// CHECK-SAME: "{{.*}}clang{{.*}}"
// CHECK-SAME: "--mac68k-ld-lld"
// CHECK-SAME: "{{.*}}ld.lld{{.*}}"
// CHECK-SAME: "--mac68k-runtime-dir"
// CHECK-SAME: "{{.*}}llvm/utils/mac68k"
// CHECK-SAME: "-o" "[[OUTPUT:.*\.bin]]"
// CHECK-SAME: "--"
// CHECK-SAME: "{{.*}}\.o"

int main(void) { return 0; }
